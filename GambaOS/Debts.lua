-- Skuldboken: vem som är skyldig vem efter spelen. Läser av trade-fönstret och stryker
-- det som betalats. Addonet flyttar aldrig guld självt, det gör spelarna i spelets egen trade.
local _, AB = ...

local D = {}
AB.Debts = D

local PREFIX, GOLD = "ABDebt1", 10000
local DAY = 86400
local RETRY = 6 -- sekunder mellan försöken att nå någon

local quiet = 0 -- visa inget före den här tiden: spelet ska hinna visa vem som vann
local UnitFor = AB.UnitFor
local function Me() return UnitGUID("player") end
local function IsBot(id) return id:sub(1, 1) == "b" end

-- Min bok (en per rollfigur).
--   people[guid] = { name, net, app }  net i koppar: plus = hen är skyldig mig, minus = jag är skyldig
--   seen[id] = tid        skulder och strykningar som redan räknats
--   tables[spel] = { app, stake, ids, names, classes, bank, at }  spel som pågår, eller som jag lämnat
--     Blackjack har i stället en löpande räkning: { game, max, booked, nets, turn, played } per plats, i halva guld
--   out[id] = { to, text, at }  meddelanden som mottagaren inte bekräftat än
local function Book()
	AB.db.debtBook = AB.db.debtBook or {} -- "debts" är fönstrets plats
	local all, me = AB.db.debtBook, Me()
	all[me] = all[me] or { people = {}, seen = {}, tables = {}, out = {} }
	return all[me]
end

function D.Money(copper)
	local gold, silver = math.floor(copper / GOLD), math.floor(copper % GOLD / 100)
	local text = gold > 0 and AB.DeathArt.Comma(gold) .. "g" or ""
	if silver > 0 then text = text .. (gold > 0 and " " or "") .. silver .. "s" end
	return text ~= "" and text or copper > 0 and "less than 1s" or "0g"
end

---------------------------------------------------------------------------
-- Ändringar
---------------------------------------------------------------------------
local waiting = false
local function Changed()
	local wait = quiet - GetTime()
	if wait <= 0 then
		if D.OnChange then D.OnChange() end
	elseif not waiting then
		waiting = true
		C_Timer.After(wait + 0.05, function()
			waiting = false
			Changed()
		end)
	end
end

local function Add(id, guid, name, amount, app)
	local book = Book()
	if book.seen[id] then return end
	book.seen[id] = time()
	local p = book.people[guid] or { net = 0 }
	p.name, p.app, p.net = name or p.name or "Someone", app, p.net + amount
	book.people[guid] = p
	D.fresh[guid] = true
	if p.net == 0 then book.people[guid] = nil end -- ni är kvitt
	Changed()
end
D.fresh = {} -- skulder från den här sessionen visas även om man lämnat partyt

-- Stryker upp till amount av skulden, aldrig mer än vad som är kvar. sign: 1 = de betalar mig, -1 = jag betalar.
local function Strike(guid, amount, sign)
	local book = Book()
	local p = book.people[guid]
	if not p or p.net * sign <= 0 or amount <= 0 then return 0 end
	local part = math.min(amount, p.net * sign)
	p.net = p.net - part * sign
	if p.net == 0 then book.people[guid] = nil end
	if D.OnPaid then D.OnPaid(guid, p.name, part, sign, p.net * sign) end
	Changed()
	return part
end

---------------------------------------------------------------------------
-- Meddelanden som ska komma fram: skickas om tills mottagaren svarar, även efter en omstart.
---------------------------------------------------------------------------
local running, tries = false, 0
local function Flush()
	running = false
	local left = 0
	for id, m in pairs(Book().out) do
		local unit = UnitFor(m.to)
		if unit and UnitIsConnected(unit) then
			left = left + 1
			if left <= 4 then AB.SendGroup(PREFIX, m.text) end
		end
	end
	tries = tries + 1
	if left > 0 and tries < 20 then
		running = true
		C_Timer.After(RETRY, Flush)
	end
end
local function Wake()
	tries = 0
	if running then return end
	running = true
	C_Timer.After(1.5, Flush)
end

local function Send(kind, id, to, amount, app)
	Book().out[id] = { to = to, at = time(), text = strjoin(";", kind, id, Me(), to, amount, app or "") }
	Wake()
end

local HANDLERS = {}

-- Vinnaren påminner. Behövs bara om jag lämnade eller tappade spelet innan det var slut.
-- Godtas bara för ett spel jag suttit i, och bara på den insats jag gick med på.
-- Har jag följt spelet själv vet jag redan vem som vann, och då spelar det ingen roll vad någon påstår.
-- Annars väntar vi en stund. Säger två olika att de vann litar vi inte på någon av dem.
local claims = {} -- [spel] = vem som säger sig ha vunnit, eller false om flera gör det
function HANDLERS.OWE(id, from, amount, app)
	local book, game = Book(), id:match("^(%d+):")
	local t = game and book.tables[game]
	if book.seen[id] or not t or amount ~= t.stake * GOLD or AB.Fair.Knows(game) then return end
	local seated = false
	for _, other in ipairs(t.ids) do seated = seated or other == from end
	if not seated then return end
	if claims[game] ~= nil then
		if claims[game] ~= from then claims[game] = false end
		return
	end
	claims[game] = from
	C_Timer.After(15, function()
		local sure = claims[game] == from
		claims[game] = nil
		if not sure or book.tables[game] ~= t or AB.Fair.Knows(game) then return end
		book.tables[game] = nil
		Add(id, from, t.names[from], -amount, app)
		AB.Stats.Record(t, id:match("^(%d+:%d+)") or id, from) -- jag hade lämnat spelet innan det var slut
	end)
end

-- Den som ska ha pengarna har strukit skulden.
function HANDLERS.CLR(id, from, amount)
	local book = Book()
	if book.seen[id] then return end
	book.seen[id] = time()
	Strike(from, amount, -1)
end

---------------------------------------------------------------------------
-- Blackjack: huset har en löpande räkning med varje spelare
---------------------------------------------------------------------------
local HALF = GOLD / 2 -- summorna i spelet är i halva guld

-- Bokför skillnaden sedan förra gången. n: lägets nummer i spelet, som alltid växer. i: platsen, net: vad hen vunnit (minus: förlorat) mot huset sedan bordet öppnade.
local function Tab(key, t, i, net, n)
	local mine, delta = t.ids[i] == Me(), net - (t.booked[i] or 0)
	t.booked[i], t.turn[i] = net, n
	if delta == 0 then return false end
	local other = mine and t.ids[1] or t.ids[i]
	Add(key .. ":" .. n .. ":" .. i, other, t.names[other], (mine and delta or -delta) * HALF, t.app)
	return true
end

-- Skickar hela räkningen, så att bara den senaste behöver komma fram.
local function SendTab(key, t, i, net, n)
	local to, out = t.ids[i] == Me() and t.ids[1] or t.ids[i], Book().out
	for id, m in pairs(out) do if m.to == to and id:sub(1, #key + 1) == key .. ":" then out[id] = nil end end
	Send("TAB", key .. ":" .. n .. ":" .. i, to, net * HALF, t.app)
end

-- Anropas vid varje nytt läge. seats[1] är huset. wait: sekunder tills resultatet syns.
function D.Table(app, game, e, wait)
	local book, key = Book(), game.id .. "-" .. e.start
	local t = book.tables[key]
	if not t then
		t = { app = app, game = game.id, max = e.max, stake = 0, ids = {}, names = {}, classes = {}, booked = {}, nets = {}, turn = {}, played = {}, at = time() }
		for i, id in ipairs(game.ids) do
			t.ids[i] = id
			local unit = not IsBot(id) and UnitFor(id)
			if unit then t.names[id], t.classes[id] = UnitName(unit), select(2, UnitClass(unit)) end
		end
		book.tables[key] = t
	end
	if t.done then return end
	local house = t.ids[1] == Me()
	for i = 2, #e.seats do
		local id, net = t.ids[i], e.seats[i].net
		if id and not IsBot(id) then
			if e.phase == "e" and #e.seats[i].hands > 0 then t.played[i] = true end
			t.nets[i] = net
			if (house or id == Me()) and net ~= (t.booked[i] or 0) then
				quiet = math.max(quiet, GetTime() + (wait or 0))
				Tab(key, t, i, net, e.n)
				-- Huset säger till alla, om någon missat handen. Är huset borta säger spelaren till när hen är tillbaka.
				local unit = UnitFor(t.ids[1])
				if house or game.ids[1] ~= t.ids[1] or e.gone or not (unit and UnitIsConnected(unit)) then SendTab(key, t, i, net, e.n) end
			end
		end
	end
	if e.phase == "d" then D.CloseTable(game.id) end
end

-- Bordet är slut för min del: räkna det i statistiken.
function D.CloseTable(game)
	for key, t in pairs(Book().tables) do
		if t.game == game and not t.done then
			t.done = true
			AB.Stats.Table(t, key)
		end
	end
end

-- Räkningen från den andra vid bordet. Godtas bara för ett bord jag suttit vid, och aldrig mer än vad händerna kan ge.
function HANDLERS.TAB(id, from, amount)
	local key, n, i = id:match("^(%d+%-%d+):(%d+):(%d)$")
	local t = key and Book().tables[key]
	n, i = tonumber(n), tonumber(i)
	if not t or not t.booked or not t.ids[i] or AB.Fair.Knows(t.game) then return end
	local mine = t.ids[i] == Me() and t.ids[1] == from or t.ids[1] == Me() and t.ids[i] == from
	local before, net = t.turn[i] or 0, amount / HALF
	if not mine or n <= before or net ~= math.floor(net) then return end
	if math.abs(net - (t.booked[i] or 0)) > 10 * t.max * math.ceil((n - before) / 3) then return end -- split, dubbla båda och försäkring. En hand är minst tre lägen
	t.nets[i], t.played[i] = net, true
	Tab(key, t, i, net, n)
end

-- Skyddet stoppade spelet. Ingen blir skyldig något, och ingen kan påstå det efteråt.
function D.Void(game)
	D.CloseTable(game)
	Book().tables[game] = nil
end

-- Har jag suttit i spelet utan att ha sett slutet?
function D.Knows(game)
	local tables = Book().tables
	if tables[game] then return true end
	for _, t in pairs(tables) do if t.game == game then return true end end
	return false
end

---------------------------------------------------------------------------
-- Spelen
---------------------------------------------------------------------------
-- Anropas vid varje nytt läge. new, old: { phase, turn, n }, fas d = slut och turn = vinnaren.
-- start: sant när läget är början på en ny runda. wait: sekunder tills resultatet syns.
function D.Round(app, game, new, old, start, wait)
	local book = Book()
	if start or old and old.phase == "d" and new.phase ~= "d" or not book.tables[game.id] then
		local t = { app = app, stake = game.stake, bank = game.bank, ids = {}, names = {}, classes = {}, at = time() }
		for i, id in ipairs(game.ids) do
			t.ids[i] = id
			local unit = not IsBot(id) and UnitFor(id)
			if unit then t.names[id], t.classes[id] = UnitName(unit), select(2, UnitClass(unit)) end
		end
		book.tables[game.id] = t
	end
	if new.phase ~= "d" then return end

	-- Slut. Alla som var med från början är skyldiga vinnaren sin insats, även den som lämnade.
	local t, winner = book.tables[game.id], game.ids[new.turn]
	book.tables[game.id] = nil
	AB.Stats.Record(t, game.id .. ":" .. new.n, winner)
	AB.Tour.Result(game.id, winner, wait)
	if t.stake <= 0 or IsBot(winner) then return end
	local shown = GetTime() + (wait or 0) + 2.5
	for i, id in ipairs(t.ids) do
		local key = game.id .. ":" .. new.n .. ":" .. i
		if i == t.bank or IsBot(id) or id == winner or book.seen[key] then
			-- banken betalar inget, och bottar har inget att betala med
		elseif winner == Me() then
			quiet = math.max(quiet, shown)
			Add(key, id, t.names[id], t.stake * GOLD, app)
			Send("OWE", key, id, t.stake * GOLD, app)
		elseif id == Me() then
			quiet = math.max(quiet, shown)
			Add(key, winner, t.names[winner], -t.stake * GOLD, app)
		end
	end
end

---------------------------------------------------------------------------
-- Turneringar: en uträkning när allt är slut
---------------------------------------------------------------------------
-- Jag har gått med på insatsen (och är jag ledare på det extra i potten). gold: det mesta jag kan bli skyldig.
function D.Agree(tour, gold)
	local book = Book()
	book.tours = book.tours or {}
	book.tours[tour] = { max = gold * GOLD, at = time() }
end

-- list: { { from, to, guld, namnet på from, namnet på to } } med GUID. Kan anropas flera gånger.
-- agreed: jag har sagt ja till insatsen, annars blir jag aldrig skyldig något.
function D.Settle(tour, app, list, agreed)
	for k, t in ipairs(list) do
		local id = tour .. ":t" .. k
		if Book().seen[id] then
			-- redan bokfört
		elseif t[2] == Me() then
			Add(id, t[1], t[4], t[3] * GOLD, app)
			Send("TRN", id, t[1], t[3] * GOLD, app) -- om hen gick innan turneringen var slut
		elseif t[1] == Me() and agreed then
			Add(id, t[2], t[5], -t[3] * GOLD, app)
		end
	end
end

-- Vinnaren påminner. Godtas bara för en turnering jag gått med i, och aldrig mer än jag gått med på.
function HANDLERS.TRN(id, from, amount, app)
	local book, tour = Book(), id:match("^(%d+):t%d+$")
	local t = tour and book.tours and book.tours[tour]
	if not t or book.seen[id] or amount <= 0 or AB.Tour.Knows(tour) then return end
	local sum = amount
	for key, part in pairs(t.paid or {}) do if key ~= id then sum = sum + part end end
	if sum > t.max then return end
	t.paid = t.paid or {}
	t.paid[id] = amount
	Add(id, from, UnitName(UnitFor(from)), -amount, app)
end

-- Skyddet stoppade turneringen.
function D.VoidTour(tour)
	if Book().tours then Book().tours[tour] = nil end
end

---------------------------------------------------------------------------
-- Trade
---------------------------------------------------------------------------
-- open: { guid, given, taken, agreed = { given, taken }, money, closed }
local open

local function Partner()
	local guid, name = UnitGUID("NPC"), UnitName("NPC")
	if issecretvalue then
		if issecretvalue(guid) then guid = nil end
		if issecretvalue(name) then name = nil end
	end
	if guid then return guid end
	for id, p in pairs(Book().people) do
		if p.name == name then return id end
	end
end

local function Read()
	open.given, open.taken = tonumber(GetPlayerTradeMoney()) or 0, tonumber(GetTargetTradeMoney()) or 0
end

local function Complete()
	local t = open
	open = nil
	if not t or not t.guid then return end
	local paid = t.agreed or t
	Strike(t.guid, paid.given, -1)
	Strike(t.guid, paid.taken, 1)
end

local TRADE = {}
function TRADE.TRADE_SHOW()
	open = { guid = Partner(), given = 0, taken = 0, money = GetMoney() }
	if D.OnTrade then D.OnTrade(true, open.guid ~= nil and Book().people[open.guid] ~= nil) end
end
local function MoneyChanged()
	if not open or open.closed then return end
	Read()
	Changed()
end
TRADE.TRADE_MONEY_CHANGED, TRADE.PLAYER_TRADE_MONEY = MoneyChanged, MoneyChanged
-- Beloppen som gällde när någon senast godkände är de som byter ägare.
function TRADE.TRADE_ACCEPT_UPDATE(mine, theirs)
	if not open or open.closed or mine ~= 1 and theirs ~= 1 then return end
	Read()
	open.agreed = { given = open.given, taken = open.taken }
end
function TRADE.TRADE_CLOSED()
	if not open or open.closed then return end
	open.closed = true
	local this = open
	-- "Trade complete" kan komma strax efter att fönstret stängts.
	C_Timer.After(3, function()
		if open == this then open = nil end
	end)
	if D.OnTrade then D.OnTrade(false) end
	Changed()
	TRADE.PLAYER_MONEY() -- pengarna kan ha bytt ägare redan
end
function TRADE.UI_INFO_MESSAGE(_, text)
	if not open or issecretvalue and issecretvalue(text) then return end
	if text == ERR_TRADE_COMPLETE then Complete() elseif text == ERR_TRADE_CANCELLED then open = nil end
end
-- Reserv om meddelandet uteblir: pengarna i väskan ändrades precis så mycket som avtalat.
function TRADE.PLAYER_MONEY()
	local a = open and open.closed and open.agreed
	if a and a.given ~= a.taken and GetMoney() - open.money == a.taken - a.given then Complete() end
end

-- Bytet som pågår med guid: hur mycket jag lagt i och hur mycket hen lagt i. Annars nil.
function D.Trading(guid)
	if open and not open.closed and open.guid == guid then return open.given, open.taken end
end
function D.IsTrading() return open ~= nil and not open.closed end

---------------------------------------------------------------------------
-- Det som syns
---------------------------------------------------------------------------
-- Alla skulder: { guid, name, net, app, unit }. De jag är skyldig först.
function D.List()
	local list = {}
	for guid, p in pairs(Book().people) do
		list[#list + 1] = { guid = guid, name = p.name, net = p.net, app = p.app, unit = UnitFor(guid) }
	end
	table.sort(list, function(a, b)
		if (a.net < 0) ~= (b.net < 0) then return a.net < 0 end
		return a.name .. a.guid < b.name .. b.guid
	end)
	return list
end

-- Bara den som ska ha pengarna kan stryka en skuld, till exempel om den betalats med posten.
function D.Forgive(guid)
	local p = Book().people[guid]
	if not p or p.net <= 0 then return end
	local amount = p.net
	Send("CLR", "c" .. time() .. math.random(1000, 9999), guid, amount)
	Strike(guid, amount, 1)
end

---------------------------------------------------------------------------
C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)

-- Glömmer sådant som är så gammalt att det inte kan komma tillbaka.
local function Prune()
	local book, now = Book(), time()
	for id, at in pairs(book.seen) do if now - at > 60 * DAY then book.seen[id] = nil end end
	for id, t in pairs(book.tables) do
		if now - t.at > 2 * DAY then
			if t.booked and not t.done then AB.Stats.Table(t, id) end
			book.tables[id] = nil
		end
	end
	for id, t in pairs(book.tours or {}) do if now - t.at > 14 * DAY then book.tours[id] = nil end end
	for id, m in pairs(book.out) do if now - m.at > 30 * DAY then book.out[id] = nil end end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "CHAT_MSG_ADDON", "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "UNIT_CONNECTION" }) do
	events:RegisterEvent(event)
end
for event in pairs(TRADE) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, a, text, _, sender)
	if TRADE[event] then
		TRADE[event](a, text)
	elseif event ~= "CHAT_MSG_ADDON" then
		if event == "PLAYER_ENTERING_WORLD" then Prune() end
		Wake()
		Changed()
	else
		if issecretvalue and (issecretvalue(a) or issecretvalue(text) or issecretvalue(sender)) then return end
		if a ~= PREFIX then return end
		local kind, id, from, to, amount, app = strsplit(";", text)
		if to ~= Me() then return end
		-- Avsändaren måste vara den som meddelandet säger att det är från.
		local unit = UnitFor(from)
		if not unit or UnitName(unit) ~= strsplit("-", sender or "") then return end
		if kind == "GOT" then
			local m = Book().out[id]
			if m and m.to == from then Book().out[id] = nil end
		elseif HANDLERS[kind] and tonumber(amount) then
			HANDLERS[kind](id, from, tonumber(amount), app)
			AB.SendGroup(PREFIX, strjoin(";", "GOT", id, Me(), from))
		end
	end
end)
