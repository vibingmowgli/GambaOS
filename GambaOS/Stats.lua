-- Statistiken: vad som hänt i de spel jag själv suttit i. Räknar bara spel med minst två riktiga
-- spelare, annars går siffrorna att fylla på mot bottar. Guldet är vad spelen gav, inte vad som betalats.
local _, AB = ...

local S = {}
AB.Stats = S

local WEEK, LOG = 604800, 12

local function Me() return UnitGUID("player") end
local function IsBot(id) return id:sub(1, 1) == "b" end
local function Week() return math.floor((time() + 3 * 86400) / WEEK) end -- ny vecka natten till måndag

-- Min bok (en per rollfigur).
--   people[guid] = { name, class, games, wins, net }  i guld, jag själv är också med
--   week = { nr, people }   samma sak, bara den här veckan
--   apps[spel] = { games, wins }, log = de senaste spelen, seen[id] = tid (räknat redan)
local function Book()
	AB.db.statBook = AB.db.statBook or {}
	local all, me = AB.db.statBook, Me()
	all[me] = all[me] or { people = {}, apps = {}, log = {}, seen = {}, streak = 0, best = 0 }
	local book = all[me]
	if not book.week or book.week.nr ~= Week() then book.week = { nr = Week(), people = {} } end
	return book
end

local function Count(list, guid, name, class, won, net)
	local p = list[guid] or { games = 0, wins = 0, net = 0 }
	p.name, p.class = name or p.name or "Someone", class or p.class
	p.games, p.wins, p.net = p.games + 1, p.wins + (won and 1 or 0), p.net + net
	list[guid] = p
end

-- t: spelet som Debts minns det ({ app, stake, bank, ids, names, classes }). key: ett eget namn per runda.
function S.Record(t, key, winner)
	local book = Book()
	if book.seen[key] then return end
	local players = {}
	for i, id in ipairs(t.ids) do
		if not IsBot(id) and (i ~= t.bank or id == winner) then players[#players + 1] = id end
	end
	if #players < 2 then return end
	book.seen[key] = time()
	for id, at in pairs(book.seen) do if time() - at > 14 * 86400 then book.seen[id] = nil end end

	local botWon, mine = IsBot(winner), nil
	for _, id in ipairs(players) do
		local won = id == winner
		-- Vinner en bot är ingen skyldig något.
		local net = won and t.stake * (#players - 1) or botWon and 0 or -t.stake
		local class = t.classes and t.classes[id]
		Count(book.people, id, t.names[id], class, won, net)
		Count(book.week.people, id, t.names[id], class, won, net)
		if id == Me() then mine = { app = t.app, won = won, net = net, stake = t.stake, at = time(), others = #players - 1 } end
	end
	if mine then
		local app = book.apps[t.app] or { games = 0, wins = 0 }
		app.games, app.wins = app.games + 1, app.wins + (mine.won and 1 or 0)
		book.apps[t.app] = app
		book.streak = mine.won and book.streak + 1 or 0
		book.best = math.max(book.best, book.streak)
		local other = winner
		if mine.won then other = players[1] == Me() and players[2] or players[1] end
		mine.name = IsBot(other) and "a bot" or t.names[other] or "someone"
		table.insert(book.log, 1, mine)
		book.log[LOG + 1] = nil
	end
	if S.OnChange then S.OnChange() end
end

-- Ett blackjackbord: vinsten är vad var och en gick plus eller minus mot huset. Bottar räknas inte.
function S.Table(t, key)
	local book = Book()
	if book.seen[key] then return end
	local list, house, mine = {}, 0, nil
	for i = 2, #t.ids do
		local id = t.ids[i]
		if not IsBot(id) and t.played[i] then
			local net = t.nets[i] or 0
			house = house - net
			list[#list + 1] = { id, net }
		end
	end
	if #list == 0 or IsBot(t.ids[1]) then return end
	table.insert(list, 1, { t.ids[1], house })
	book.seen[key] = time()
	for _, p in ipairs(list) do
		local id, net = p[1], p[2] > 0 and math.floor(p[2] / 2) or math.ceil(p[2] / 2)
		Count(book.people, id, t.names[id], t.classes[id], p[2] > 0, net)
		Count(book.week.people, id, t.names[id], t.classes[id], p[2] > 0, net)
		if id == Me() then mine = { app = t.app, won = p[2] > 0, net = net, stake = 0, at = time(), others = #list - 1 } end
	end
	if mine then
		local app = book.apps[t.app] or { games = 0, wins = 0 }
		app.games, app.wins = app.games + 1, app.wins + (mine.won and 1 or 0)
		book.apps[t.app] = app
		book.streak = mine.won and book.streak + 1 or 0
		book.best = math.max(book.best, book.streak)
		mine.name = t.names[t.ids[1] == Me() and list[2][1] or t.ids[1]] or "someone"
		table.insert(book.log, 1, mine)
		book.log[LOG + 1] = nil
	end
	if S.OnChange then S.OnChange() end
end

local NONE = { games = 0, wins = 0, net = 0 }
-- Mina egna siffror: { games, wins, net }, veckans net, bästa svit, per spel och de senaste.
function S.Mine()
	local book = Book()
	return book.people[Me()] or NONE, (book.week.people[Me()] or NONE).net, book.best, book.apps, book.log
end

-- which: "week", "all" eller "friends" (min vänlista i WoW). Flest vinster först, sedan mest guld.
function S.Board(which)
	local book, list = Book(), {}
	for guid, p in pairs(which == "week" and book.week.people or book.people) do
		local friend = guid == Me() or C_FriendList and C_FriendList.IsFriend and C_FriendList.IsFriend(guid)
		if which ~= "friends" or friend then
			list[#list + 1] = { guid = guid, name = p.name, class = p.class, games = p.games, wins = p.wins, net = p.net, me = guid == Me() }
		end
	end
	table.sort(list, function(a, b)
		if a.wins ~= b.wins then return a.wins > b.wins end
		if a.net ~= b.net then return a.net > b.net end
		if a.games ~= b.games then return a.games < b.games end
		return a.guid < b.guid
	end)
	return list
end
