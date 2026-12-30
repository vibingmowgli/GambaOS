-- Tournament: registrering, matcher och resultat för hela partyt eller raiden. Reglerna finns i TournamentRules.lua.
-- Ledarens dator håller ordning, men ingen behöver lita på den: lottningen görs av allas hemliga tal, alla räknar själva
-- fram vilka matcher den ger, och alla ser själva vem som vinner (Fair.lua). Stämmer inte ledarens läge stoppas turneringen.
-- Läget skickas som ett huvud (HD) och delar (P = spelare, M = matcher, K = talen i lottningen) med var sitt
-- versionsnummer: ändras en del skickas bara den, och den som saknar en del ber om den (ASK).
-- Matcherna spelas i de vanliga spelen, med insats 0. Guldet räknas en enda gång, när turneringen är slut.
local _, AB = ...
local R, Fair = AB.TourRules, AB.Fair
local Hash, Forged = Fair.Hash, Fair.Forged

local T = {}
AB.Tour = T

local PREFIX, APP = "ABTour2", "Tournament"
local BEAT, STEP = 8, 2 -- så ofta upprepar ledaren huvudet, och så ofta ser hen över läget
local LOST, AWAY = 45, 20 -- så länge får ledaren vara tyst eller frånkopplad innan partyledaren tar över
local COMMIT, OPEN = 20, 25 -- så länge väntar ledaren på allas låsta tal, och på att de visas
local PART = 225 -- tecken per del (spelets gräns är 255 med allt)

T.GAMES = { { "c", "Candy Slots", "cicon" }, { "d", "Death Roll", "dicon" }, { "s", "Gate of Scholomance", "sicon" }, { "w", "Wailing Caverns", "vicon" }, { "r", "Roulette", "ricon" }, { "g", "Greedy Goblin", "gicon" } }
local GAME = {}
for _, g in ipairs(T.GAMES) do GAME[g[1]] = g end
local BOTS = { "Grizzle", "Snikk", "Boomba", "Fizzle", "Grukk", "Mogra", "Zugg", "Drakka", "Lolly", "Gummi", "Toffee", "Fudge", "Vectus", "Jandice", "Kirtonos", "Krastinov" }

-- e: { id, term, rev, owner (håller i turneringen), boss (skapade den och betalar det extra i potten), phase, buyin, bonus, places, split, games, rounds, advance, players = { { id, name, flag } }, matches }
--   keys: talen i lottningen, för människorna i bokstavsordning efter GUID. Först låsta (fas o), sedan öppna. seed: det de ger
--   phase: l registrering, o lottning, g grupper, k slutspel, d klar, x avbruten
--   flag i registreringen: y med, w ska godkänna insatsen, n nej tack, x svarar inte. Sedan: y med, g har lämnat gruppen
local e
local vers, parts, got = { P = {}, M = {}, K = {} }, { P = {}, M = {}, K = {} }, {} -- versioner och texter jag har, och delar som väntar på sitt huvud
local head -- det senaste huvudet som inte är helt än
local heard, sentAt, dirty, publishing, asking, lostAt = 0, -100, false, false, false, nil
local since = {} -- [match] = när den fick sitt läge (bara hos ledaren)
local alive, told, pending = {}, {}, {} -- när spelarna sist hördes, visade notiser, och svar som ledaren inte bekräftat
local running, asked = false, -100
local draw -- min del av lottningen: { id, r, c, coms = { [guid] = låst tal }, opens = { [guid] = öppet tal }, list, locked, shown, terms }
local proof = {} -- [matchens id] = vinnarens plats, som jag själv räknat fram
local seenAt, claims, called, readied, outs, doubts, away, askedAt = {}, {}, {}, {}, {}, {}, {}, {}
local banned = {} -- turneringar som skyddet stoppat

local function Me() return UnitGUID("player") end
local function IsBot(id) return id:sub(1, 1) == "b" end
local function Refresh() if T.OnChange then T.OnChange() end end
local Post = AB.Outbox(PREFIX, { "END", "HD", "M1", "M2", "M3", "M4", "M5", "M6", "M7", "M8", "M9", "K1", "K2", "K3", "K4", "K5", "K6", "K7", "K8", "K9", "P1", "P2", "P3", "P4", "P5", "P6", "P7", "P8", "P9",
	"BAD", "KEY", "OPEN", "RES", "RDY", "OUT", "IN", "NO", "HI", "RST", "ASK", "SYNC" })

function T.State() return e end
function T.Owner() return e ~= nil and e.owner == Me() end
local Owner = T.Owner
function T.Active() return e ~= nil and (e.phase == "l" or e.phase == "o" or e.phase == "g" or e.phase == "k") end
function T.Playing() return e ~= nil and (e.phase == "g" or e.phase == "k") end
function T.Game(letter) return GAME[letter] end

-- Bara ledaren för partyt eller raiden skapar. Ensam går också, mot bottar.
function T.Leader() return not IsInGroup() or UnitIsGroupLeader("player") end
local function LeaderGuid()
	if not IsInGroup() or UnitIsGroupLeader("player") then return Me() end
	for _, unit in ipairs(AB.Others()) do if UnitIsGroupLeader(unit) then return UnitGUID(unit) end end
end
function T.LeaderName()
	for _, unit in ipairs(AB.Others()) do if UnitIsGroupLeader(unit) then return UnitName(unit) end end
	return "the leader"
end

local function Index(guid)
	for i, p in ipairs(e and e.players or {}) do if p.id == guid then return i end end
end
T.Index = Index
function T.Mine() return Index(Me()) end
function T.Name(i)
	local p = e and e.players[i]
	return p and (p.id == Me() and "You" or p.name) or "?"
end

---------------------------------------------------------------------------
-- Matchens namn i lobbyn: turneringens nummer (6), matchen (2) och försöket (1)
---------------------------------------------------------------------------
local function Key(n) return ("%s%03d%d"):format(e.id, n, e.matches[n].try % 10) end
function T.Match(id)
	if not e or type(id) ~= "string" or #id ~= 10 or id:sub(1, 6) ~= e.id then return nil end
	local n = tonumber(id:sub(7, 9))
	return n, e.matches and e.matches[n]
end
local Match = T.Match

-- Bordets spelare i lobbyns ordning. Bottarna heter b1, b2... där.
local function Table(m)
	local ids, bots = {}, 0
	for i, seat in ipairs(m.seats) do
		local id = e.players[seat].id
		if IsBot(id) then
			bots = bots + 1
			id = "b" .. bots
		end
		ids[i] = id
	end
	return ids
end
function T.BotName(id, bot)
	local _, m = Match(id)
	if not m then return nil end
	for i, other in ipairs(Table(m)) do if other == bot then return e.players[m.seats[i]].name end end
end

local function SeatOf(m, i)
	for s, other in ipairs(m.seats) do if other == i then return s end end
end
local function Ready(m, s) return m.state == "r" and math.floor(m.extra / 2 ^ (s - 1)) % 2 == 1 end
T.IsReady = Ready

---------------------------------------------------------------------------
-- Lottningen och den gemensamma slumpen
---------------------------------------------------------------------------
-- Alla spelare i bokstavsordning, och människorna för sig.
local function Sorted(list)
	local all, people = {}, {}
	for i, p in ipairs(list) do all[i] = p.id end
	table.sort(all)
	for _, id in ipairs(all) do if not IsBot(id) then people[#people + 1] = id end end
	return all, people
end
local function Lock(id, guid, r) return Hash("lott", id, guid, r) end
local function Seed(h)
	local all = Sorted(h.players)
	return Hash("lottning", h.id, table.concat(all, ","), table.concat(h.keys, ","))
end
local function Dice(h, ...) return Fair.Dice(Hash(h.seed, ...)) end
-- Slumpen för en match som ingen spelar: samma svar hos alla.
local function Lot(key, n) return Dice(e, "match", key)(n) end
local function Decider(h) return function(group, wave) return Dice(h, "omspel", group, wave) end end
-- Tar över eller laddar om: det ledaren behöver för att skapa fler matcher.
local function Lead(h)
	if h.seed then h.dice, h.shift = Decider(h), Dice(h, "start")(#h.games) - 1 end
end
-- Spelarnas ordning enligt talen.
local function Order(h) return R.Shuffle((Sorted(h.players)), Dice(h, "ordning")) end
local function Terms(h) return table.concat({ h.boss, h.buyin, h.bonus, h.places, table.concat(h.split, "."), table.concat(h.games), h.rounds }, ";") end

-- Mitt tal för den här turneringen.
local function Draw()
	if not draw or draw.id ~= e.id then draw = { id = e.id, coms = {}, opens = {} } end
	if not draw.r then
		draw.r = Fair.Secret("turnering", e.id)
		draw.c = Lock(e.id, Me(), draw.r)
	end
	return draw
end

-- Platsen som vunnit, när spelet slutat. Har en bot tagit över efter någon som gick får någon som är kvar segern.
local function Winner(key, m, turn, ids)
	local list = {}
	for s, id in ipairs(Table(m)) do
		if ids[s] == id then
			if s == turn then return s end
			list[#list + 1] = s
		end
	end
	return #list > 0 and list[Lot(key, #list)] or turn
end

-- Min match just nu: { nummer, match, plats }
function T.Next()
	local me = T.Playing() and T.Mine()
	if not me then return nil end
	for _, state in ipairs({ "l", "r", "p" }) do
		for n, m in ipairs(e.matches) do
			local s = m.state == state and SeatOf(m, me)
			if s then return n, m, s end
		end
	end
end

-- Lobbyn där matchen pågår hos mig, eller nil.
local function Running(n)
	local m = e.matches[n]
	local L = AB.Lobbies[GAME[m.game][2]]
	return L.game and Match(L.game.id) == n and L or nil
end
T.Running = Running

-- Sitter jag i ett vanligt spel som inte är slut?
local function Busy()
	for _, L in pairs(AB.Lobbies) do
		if L.game and L.game.playing and not L.hooks.Over() and not Match(L.game.id) then return L.hooks.app end
	end
end
T.Busy = Busy

---------------------------------------------------------------------------
-- Text och tillbaka
---------------------------------------------------------------------------
local function Short(guid) return (guid:gsub("^Player%-", "")) end
local function Long(id) return IsBot(id) and id or "Player-" .. id end

local function Pack(kind, list)
	local texts, now = {}, nil
	for _, item in ipairs(list) do
		if now and #now + 1 + #item <= PART then now = now .. "." .. item else
			if now then texts[#texts + 1] = now end
			now = item
		end
	end
	texts[#texts + 1] = now
	local changed = {}
	for i, text in ipairs(texts) do
		if parts[kind][i] ~= text then
			parts[kind][i], vers[kind][i] = text, (vers[kind][i] or 0) % 990 + 1
			changed[#changed + 1] = i
		end
	end
	for i = #texts + 1, #parts[kind] do parts[kind][i], vers[kind][i] = nil, nil end
	return changed
end

local function Head()
	return strjoin(";", e.id, e.term, e.rev, Short(e.owner), Short(e.boss), e.phase, e.buyin, e.bonus, e.places, table.concat(e.split, "."), table.concat(e.games),
		e.rounds, e.advance, table.concat(vers.P, "."), table.concat(vers.M, "."), table.concat(vers.K, "."))
end

local function Save()
	AB.db.tourBook = AB.db.tourBook or {}
	AB.db.tourBook[Me()] = e and { head = Head(), P = { unpack(parts.P) }, M = { unpack(parts.M) }, K = { unpack(parts.K) }, draw = draw and draw.id == e.id and draw or nil, proof = proof, at = time() } or nil
end

local function Numbers(text)
	local list = {}
	for n in (text or ""):gmatch("%d+") do list[#list + 1] = tonumber(n) end
	return list
end

local function ReadHead(text)
	local id, term, rev, owner, boss, phase, buyin, bonus, places, split, games, rounds, advance, p, m, k = strsplit(";", text)
	if not k or #id ~= 6 or not phase:find("^[logkdx]$") then return nil end
	local h = { id = id, term = tonumber(term), rev = tonumber(rev), owner = Long(owner), boss = Long(boss), phase = phase, buyin = tonumber(buyin), bonus = tonumber(bonus),
		places = tonumber(places), split = Numbers(split), games = {}, rounds = tonumber(rounds), advance = tonumber(advance), P = Numbers(p), M = Numbers(m), K = Numbers(k) }
	for c in games:gmatch("%l") do if GAME[c] then h.games[#h.games + 1] = c end end
	if not (h.term and h.rev and h.buyin and h.bonus and h.places and h.rounds and h.advance) or #h.split ~= h.places or #h.games == 0 then return nil end
	local sum = 0
	for _, part in ipairs(h.split) do sum = sum + part end
	return sum == 100 and h.places <= 5 and h or nil
end

-- Bygger läget av huvudet och delarna. have(sort, i, version) ger delens text eller nil.
local function Build(h, have)
	local new, missing = {}, {}
	for _, kind in ipairs({ "P", "M", "K" }) do
		new[kind] = {}
		for i, version in ipairs(h[kind]) do
			local text = have(kind, i, version)
			if text then new[kind][i] = text else missing[#missing + 1] = kind .. i end
		end
	end
	if #missing > 0 then return nil, missing end
	h.players, h.matches, h.keys = {}, {}, {}
	for _, text in ipairs(new.K) do for r in text:gmatch("%x+") do h.keys[#h.keys + 1] = r end end
	for _, text in ipairs(new.P) do
		for id, name, flag in text:gmatch("([^.,]+),([^.,]*),(%l)") do h.players[#h.players + 1] = { id = Long(id), name = name, flag = flag } end
	end
	for _, text in ipairs(new.M) do
		for code in text:gmatch("[^.]+") do
			local m = R.DecodeMatch(code)
			if not m then return nil, {} end
			for _, seat in ipairs(m.seats) do if not h.players[seat] then return nil, {} end end
			h.matches[#h.matches + 1] = m
		end
	end
	if h.phase ~= "l" and h.phase ~= "o" then h.seed = Seed(h) end
	return h, nil, { P = new.P, M = new.M, K = new.K }
end

---------------------------------------------------------------------------
-- Notiser, start av matcher och uträkningen. Körs hos alla vid varje nytt läge.
---------------------------------------------------------------------------
local function Once(key)
	if told[key] then return false end
	told[key] = true
	return true
end

local function Opponents(m, me)
	local names = {}
	for _, s in ipairs(m.seats) do if s ~= me then names[#names + 1] = e.players[s].name end end
	return #names == 2 and names[1] .. " and " .. names[2] or table.concat(names, ", ")
end
T.Opponents = Opponents

function T.Title(m)
	return R.STAGES[m.stage]
end

local function AskMe()
	local id, i = e.id, T.Mine()
	local p = i and e.players[i]
	if e.phase ~= "l" or Owner() or not p or not (p.flag == "w" or p.flag == "y") or not Once("join" .. id .. e.buyin) then return end
	local paid, buyin = e.buyin > 0, e.buyin
	local who = AB.UnitFor(e.owner)
	who = who and UnitName(who) or "The leader"
	AB.Print(who .. " started a tournament. Open " .. AB.NAME .. " to see it.")
	AB.Notify({
		title = APP, icon = "wicon", time = 25,
		body = paid and who .. " started a tournament. Buy in: " .. buyin .. "g. Are you in?" or who .. " started a free tournament and you're in!",
		valid = function()
			local mine = e and e.id == id and e.phase == "l" and e.players[T.Mine() or 0]
			return mine and e.buyin == buyin and mine.flag == (paid and "w" or "y")
		end,
		buttons = paid and { { text = "I'm in", func = function() T.Join() end }, { text = "No thanks", func = function() T.Decline() end } }
			or { { text = "Show", func = function() AB.OpenTournament() end }, { text = "Sit out", func = function() T.Decline() end } },
	})
end

local function CallMe()
	local n, m, s = T.Next()
	if not n or m.state ~= "r" or Ready(m, s) then return end
	local key = Key(n)
	if not Once("match" .. key) then return end
	AB.Notify({
		title = T.Title(m), icon = GAME[m.game][3], time = 40,
		body = "You're up against " .. Opponents(m, m.seats[s]) .. " in " .. GAME[m.game][2] .. "!",
		valid = function()
			local now = e and e.matches and e.matches[n]
			return now and Match(key) == n and now.state == "r" and not Ready(now, s)
		end,
		buttons = { { text = "Ready", func = function()
			AB.OpenTournament()
			T.Ready()
		end }, { text = "Not yet", func = function() end } },
	})
end

-- Första människan vid bordet är värd för matchen.
local function Launch()
	for n, m in ipairs(e.matches) do
		local key = m.state == "l" and Key(n)
		if key and Once("start" .. key) then
			local mine, host = false, nil
			for _, s in ipairs(m.seats) do
				local p = e.players[s]
				mine = mine or p.id == Me()
				if not host and not IsBot(p.id) and p.flag == "y" then host = p.id end
			end
			local L = AB.Lobbies[GAME[m.game][2]]
			if mine and AB.IsOpen() then L.hooks.Open() end
			if host == Me() and not AB.IsBuilt() then AB.Open() end
			if host == Me() and not AB.IsBuilt() then
				told["start" .. key] = nil -- datorn går inte att öppna i strid: försök igen snart
			elseif host == Me() then
				-- De andra ska hinna få läget före spelet.
				C_Timer.After(0.6, function()
					if e and e.matches[n] and Match(key) == n and e.matches[n].state == "l" and Key(n) == key then L.Match(key, Table(e.matches[n])) end
				end)
			end
		end
	end
	-- En match som avgjorts på annat sätt (någon gav upp eller försvann) ska inte fortsätta.
	for _, L in pairs(AB.Lobbies) do
		local n, m = Match(L.game and L.game.id)
		if n and not L.hooks.Over() and (not m or m.state ~= "l" or Key(n) ~= L.game.id) then
			L.Quit(m and m.state == "d" and T.Name(R.Winner(m)) .. (R.Winner(m) == T.Mine() and " win the match." or " wins the match.") or "")
		end
	end
end

local function Finish()
	if e.phase ~= "d" or next(doubts) or not Once("done" .. e.id) then return end
	local list = {}
	local boss = { id = e.boss, name = AB.UnitFor(e.boss) and UnitName(AB.UnitFor(e.boss)) or "The leader" }
	for i, t in ipairs(R.Settle(e, Index(e.boss))) do
		local from, to = e.players[t[1]], e.players[t[2]]
		from, to = from or boss, to or boss
		list[i] = { from.id, to.id, t[3], from.name, to.name }
	end
	AB.Debts.Settle(e.id, APP, list, T.Agreed())
	local places, me = R.Places(e), T.Mine()
	local winner, text = T.Name(places[1]), ""
	if me then
		for place, i in pairs(places) do
			local prize = place <= e.places and R.Prizes(e)[place] or 0
			if i == me and place > 1 then text = " You finished " .. ({ "1st", "2nd", "3rd", "4th", "5th" })[place] .. (prize > 0 and " and get " .. AB.DeathArt.Comma(prize) .. "g." or ".") end
			if i == me and place == 1 and prize > 0 then text = " The prize is " .. AB.DeathArt.Comma(prize) .. "g." end
		end
	end
	AB.Notify({
		title = "We have a winner!", icon = "wicon", time = 20, body = (winner == "You" and "You win the tournament!" or winner .. " wins the tournament!") .. text,
		buttons = { { text = "Show", func = function() AB.OpenTournament() end }, { text = "Close", func = function() end } },
	})
end

-- Den insats jag sagt ja till, för den här turneringen.
function T.Agreed()
	local a = AB.db.tourAgreed and AB.db.tourAgreed[Me()]
	return e ~= nil and a ~= nil and a.id == e.id and a.buyin == e.buyin
end
local function Agree()
	AB.db.tourAgreed = AB.db.tourAgreed or {}
	AB.db.tourAgreed[Me()] = { id = e.id, buyin = e.buyin }
	AB.Debts.Agree(e.id, e.buyin + (Owner() and e.bonus or 0))
end

---------------------------------------------------------------------------
-- Kontrollen av ledaren. Stämmer inte läget stoppar jag turneringen för min del, och då är jag inte skyldig något.
---------------------------------------------------------------------------
local REASONS = {
	draw = "the leader changed the draw",
	left = "the leader left a player out of the draw",
	terms = "the leader changed the rules after the start",
	result = "the leader recorded a wrong result",
	gone = "the leader removed a player who was still here",
	skip = "the leader ended a match too early",
	replay = "the leader restarted a finished match",
}

local function Alarm(code)
	if banned[e.id] then return end
	banned[e.id], head = true, nil
	e.phase, e.why = "x", "Tournament stopped: " .. REASONS[code] .. ".\nYou don't owe anything."
	Post("BAD", e.id, Me(), code)
	AB.Debts.VoidTour(e.id)
	for _, L in pairs(AB.Lobbies) do if L.game and Match(L.game.id) then L.Quit("") end end
	doubts, pending = {}, {}
	AB.Print((e.why:gsub("\n", " ")))
	Save()
	Refresh()
end

-- Är lottningen och matcherna de rätta? Svarar med vad som är fel, annars nil.
local function Wrong(new, old)
	if new.phase == "l" or new.phase == "x" then return nil end
	local all, people = Sorted(new.players)
	local d = draw and draw.id == new.id and draw or nil
	if d and d.terms and d.terms ~= Terms(new) then return "terms" end
	if new.phase == "o" then
		if #new.keys == 0 then return d and d.locked and "draw" end
		if #new.keys ~= #people then return "draw" end
		for i, guid in ipairs(people) do
			if d and (guid == Me() and new.keys[i] ~= d.c or d.coms[guid] and new.keys[i] ~= d.coms[guid]) then return "draw" end
		end
		if d and d.locked and d.locked ~= table.concat(all, ",") .. table.concat(new.keys, ",") then return "draw" end
		return nil
	end
	if #new.keys ~= #people then return "draw" end
	local here = {}
	for _, id in ipairs(all) do
		if here[id] then return "draw" end
		here[id] = true
	end
	for i, guid in ipairs(people) do
		local lock = d and (guid == Me() and d.c or d.coms[guid])
		if #new.keys[i] ~= 32 or lock and Lock(new.id, guid, new.keys[i]) ~= lock then return "draw" end
	end
	if d and d.locked then
		local known = {}
		for _, id in ipairs(d.list) do
			known[id] = true
			-- Den som visat sitt tal ska vara med.
			if not here[id] and (IsBot(id) or id == Me() and d.shown or d.opens[id]) then return "left" end
		end
		for _, id in ipairs(all) do if not known[id] then return "draw" end end
		if new.advance ~= R.Advancing(#all, d.advance) then return "terms" end
	elseif old and here[Me()] then
		return "draw" -- lottat utan att alla låst sina tal först
	end
	local order = Order(new)
	for i, p in ipairs(new.players) do if p.id ~= order[i] then return "draw" end end
	if not R.Check(new, Dice(new, "start"), Decider(new)) then return "draw" end
end

-- Har matcherna fått rätt resultat? old: läget före, eller nil.
local function Results(old)
	local now, me = GetTime(), T.Mine()
	for i, p in ipairs(old and old.phase ~= "l" and old.phase ~= "o" and e.players or {}) do
		if p.flag == "g" and old.players[i].flag ~= "g" and AB.UnitFor(p.id) and now - (T.entered or 0) > 30 and now - (away[p.id] or -999) > 120 then return "gone" end
	end
	for n, m in ipairs(e.matches) do
		local key, was = Key(n), old and old.matches[n]
		if was and (was.stage ~= m.stage or table.concat(was.seats, ",") ~= table.concat(m.seats, ",")) then return "draw" end
		if was and was.state == "d" and (m.state ~= "d" or m.extra ~= was.extra) then return "result" end
		if was and was.try ~= m.try and proof[("%s%03d%d"):format(e.id, n, was.try)] then return "replay" end
		if m.state == "r" then called[key] = called[key] or now end
		if m.state == "d" then
			local bots = true
			for _, seat in ipairs(m.seats) do bots = bots and IsBot(e.players[seat].id) end
			if bots and m.extra ~= Lot(key, #m.seats) then return "result" end
			if proof[key] then
				doubts[key] = nil
				if proof[key] ~= m.extra then return "result" end
			elseif was and was.state ~= "d" and not bots then
				-- Jag såg inte slutet. Gav någon upp, eller försvann, så är det som det ska.
				local fine, mine = false, me and SeatOf(m, me)
				for s, seat in ipairs(m.seats) do
					local p = e.players[seat]
					fine = fine or s ~= m.extra and (p.flag == "g" or outs[key .. p.id])
				end
				if mine and mine ~= m.extra and was.state == "r" and not fine then
					if readied[key] and not Ready(was, m.extra) and not IsBot(e.players[m.seats[m.extra]].id) or not readied[key] and now - (called[key] or 0) < 40 then return "skip" end
				elseif not fine and Fair.Live(key) then
					doubts[key] = doubts[key] or now
				end
			end
		end
	end
end

-- Matcher som ledaren säger är slut, men som jag fortfarande ser pågå.
local function Doubt()
	for key, at in pairs(doubts) do
		Fair.Nudge(key)
		local n, m = Match(key)
		local admit = false -- har någon som förlorade själv sagt vem som vann?
		for guid, seat in pairs(claims[key] or {}) do
			admit = admit or guid ~= "at" and guid ~= Me() and seat == m.extra and e.players[m.seats[seat]].id ~= guid
		end
		if not Fair.Live(key) or admit and not SeatOf(m, T.Mine()) then
			doubts[key] = nil
		elseif GetTime() - at > 45 then
			Alarm("skip")
			return
		end
	end
	Finish()
end

-- Spelet är slut och jag har följt det själv.
local function Prove(id, seat)
	local n, m = Match(id)
	if not m or Key(n) ~= id or proof[id] or not m.seats[seat] then return end
	proof[id], seenAt[id] = seat, GetTime()
	doubts[id] = nil
	Save()
	if not Owner() and m.state == "d" and m.extra ~= seat then Alarm("result") elseif not next(doubts) and e.phase == "d" then Finish() end
end
function T.Seen(id, turn, ids)
	local _, m = Match(id)
	if m and T.Playing() or m and next(doubts) then Prove(id, Winner(id, m, turn, ids)) end
end
-- Värden i en match fuskade och skyddet stoppade spelet. Då förlorar hen.
function T.Cheat(id, guid)
	local _, m = Match(id)
	if not m or not T.Playing() then return end
	local list = {}
	for s, seat in ipairs(m.seats) do if e.players[seat].id ~= guid then list[#list + 1] = s end end
	if #list < #m.seats then Prove(id, list[Lot(id, #list)]) end
end
-- Ska jag följa den matchen? Bara om det är rätt spelare och rätt värd.
function T.Follows(id, ids, host)
	local n, m = Match(id)
	if not m or not T.Playing() or m.state == "d" or Key(n) ~= id or table.concat(ids, ",") ~= table.concat(Table(m), ",") then return false end
	for _, seat in ipairs(m.seats) do
		local p = e.players[seat]
		if not IsBot(p.id) and p.flag == "y" then return p.id == host end
	end
	return false
end
-- Får jag reda på resultatet själv? Då behöver jag inte lita på vad någon annan säger om det.
function T.Knows(id) return banned[id] or e ~= nil and e.id == id and e.phase ~= "x" end

local function Follow()
	for n, m in ipairs(e.matches) do
		local key = Key(n)
		if m.state == "l" then
			Fair.Watch(key)
			if claims[key] and not proof[key] then Fair.Nudge(key) end
			if Owner() and not Fair.Run(key) and GetTime() - (since[m] or GetTime()) > 8 and GetTime() - (askedAt[key] or 0) > 8 then
				askedAt[key] = GetTime()
				Fair.Ask(key)
			end
		elseif m.state == "d" and not doubts[key] and not SeatOf(m, T.Mine()) then
			Fair.Forget(key)
		end
	end
end

-- Lottningen, ett steg i taget: alla låser ett hemligt tal, ledaren visar alla låsta tal, och först då öppnas de.
local function DrawStep()
	if e.phase ~= "o" or not T.Mine() then return end
	local d = Draw()
	d.terms, d.advance = d.terms or Terms(e), d.advance or e.advance
	if #e.keys == 0 then
		d.coms[Me()] = d.c
		if not Owner() then Post("KEY", e.id, Me(), d.c) end
		return
	end
	if not d.locked then
		local all, people = Sorted(e.players)
		d.list, d.locked = all, table.concat(all, ",") .. table.concat(e.keys, ",")
		for i, guid in ipairs(people) do d.coms[guid] = e.keys[i] end
		for guid, r in pairs(d.opens) do if Lock(e.id, guid, r) ~= d.coms[guid] then d.opens[guid] = nil end end
	end
	d.shown, d.opens[Me()] = true, d.r
	Save()
	Post("OPEN", e.id, Me(), d.r)
end

local function Changed()
	if e.phase == "o" then DrawStep() end
	Save()
	AskMe()
	if T.Playing() then
		CallMe()
		Launch()
		Follow()
	end
	Finish()
	Refresh()
end

---------------------------------------------------------------------------
-- Ledaren
---------------------------------------------------------------------------
local Check

local function SendParts(kind, list)
	for _, i in ipairs(list) do Post(kind .. i, e.id, vers[kind][i], parts[kind][i]) end
end

local function Publish()
	publishing, dirty = false, false
	if not Owner() then return end
	local players, matches = {}, {}
	for i, p in ipairs(e.players) do players[i] = Short(p.id) .. "," .. p.name .. "," .. p.flag end
	for i, m in ipairs(e.matches) do matches[i] = R.EncodeMatch(m) end
	local p, m, k = Pack("P", players), Pack("M", matches), Pack("K", e.keys)
	e.rev, sentAt = e.rev + 1, GetTime()
	Post("HD", Head())
	SendParts("M", m)
	SendParts("K", k)
	SendParts("P", p)
	if not T.Active() then -- sista läget: ingen klocka upprepar det sedan
		local id = e.id
		for _, wait in ipairs({ 3, 9, 25 }) do C_Timer.After(wait, function() if Owner() and e.id == id then Post("HD", Head()) end end) end
	end
	Changed()
end

-- Samlar ihop ändringar, så att en stor raid inte fyller kanalen.
local function Touch()
	dirty = true
	if publishing then return end
	publishing = true
	C_Timer.After(IsInRaid() and 2 or IsInGroup() and 0.4 or 0.1, Publish)
	Refresh()
end

local function Flag(p, flag)
	if p.flag == flag then return end
	p.flag = flag
	Touch()
end

-- Alla i gruppen registreras. Den som svarar är med direkt, eller får godkänna insatsen.
local function Register()
	local here = { [Me()] = true }
	if not Index(Me()) then table.insert(e.players, 1, { id = Me(), name = UnitName("player"), flag = "y" }) Touch() end
	for _, unit in ipairs(AB.Others()) do
		local guid = UnitGUID(unit)
		if guid then
			here[guid] = true
			local i = Index(guid)
			if not i and #e.players < R.MAX then
				e.players[#e.players + 1] = { id = guid, name = (UnitName(unit) or "?"):gsub("[.,;]", ""), flag = "x" }
				Touch()
			elseif i and not UnitIsConnected(unit) then
				Flag(e.players[i], "x")
			end
		end
	end
	for i = #e.players, 1, -1 do
		local id = e.players[i].id
		if not IsBot(id) and not here[id] then
			table.remove(e.players, i)
			Touch()
		end
	end
end

local function Set(m, state, extra)
	m.state, m.extra = state, extra or 0
	since[m] = GetTime()
	Touch()
end

local function Gone(seat) return e.players[seat].flag == "g" end

-- Matchen är avgjord. s: vinnarens plats.
local function Win(m, s)
	if m.state == "d" then return end
	Set(m, "d", s)
	while R.Advance(e) do Touch() end
end

-- Är matchen avgjord? Det jag själv sett gäller. Annars vad de vid bordet säger, om de är överens.
local function Judge(n, m)
	local key, now = Key(n), GetTime()
	local said = claims[key]
	if proof[key] then
		if not said and now - (seenAt[key] or 0) < 15 then return false end -- tabellen ska inte avslöja resultatet före spelet
		Win(m, proof[key])
		return true
	end
	if not said or Fair.Live(key) then return false end -- pågår spelet väntar jag tills jag sett slutet
	local seat, agree, admit, silent, waited = nil, true, false, false, now - said.at
	for _, s in ipairs(m.seats) do
		local p = e.players[s]
		if not IsBot(p.id) and p.flag == "y" then
			local says = said[p.id]
			if says then
				agree, seat = agree and (seat == nil or seat == says), seat or says
				admit = admit or #m.seats == 2 and e.players[m.seats[says]].id ~= p.id
			else
				silent = true
			end
		end
	end
	if not seat then
		claims[key] = nil
	elseif agree and (not silent or waited > 120) then
		Win(m, seat)
		return true
	elseif not agree and waited > 30 then -- de säger olika: spela om
		claims[key] = nil
		m.try = (m.try + 1) % 10
		Set(m, "r")
		return true
	elseif admit and waited > 5 then
		for _, s in ipairs(m.seats) do
			local says = said[e.players[s].id]
			if says and m.seats[says] ~= s then
				Win(m, says)
				return true
			end
		end
	end
	return false
end

-- Startar det som går att starta, och ger segern till den som är kvar när någon lämnat gruppen.
local function Pump()
	local busy = {}
	for n, m in ipairs(e.matches) do
		if m.state ~= "d" then
			local left = {}
			for s, seat in ipairs(m.seats) do if not Gone(seat) then left[#left + 1] = s end end
			if #left <= 1 then
				Win(m, left[1] or Lot(Key(n), #m.seats))
				Pump()
				return
			end
		end
		if m.state == "r" or m.state == "l" then for _, seat in ipairs(m.seats) do busy[seat] = true end end
	end
	for n, m in ipairs(e.matches) do
		if m.state == "p" then
			local free = true
			for _, seat in ipairs(m.seats) do free = free and not busy[seat] end
			if free then
				for _, seat in ipairs(m.seats) do busy[seat] = true end
				Set(m, "r")
			end
		end
		if m.state == "r" then
			local mask, all = 0, true
			for s, seat in ipairs(m.seats) do
				local ready = Ready(m, s) or IsBot(e.players[seat].id) or Gone(seat)
				if ready then mask = mask + 2 ^ (s - 1) else all = false end
			end
			if mask ~= m.extra then
				m.extra = mask
				Touch()
			end
			if all then Set(m, "l") end
		elseif m.state == "l" then
			local people = false
			for _, seat in ipairs(m.seats) do people = people or not IsBot(e.players[seat].id) and not Gone(seat) end
			-- Bara bottar kvar vid bordet: lotten avgör, alla har lika stor chans.
			if not people and GetTime() - (since[m] or 0) > 3 then
				Win(m, Lot(Key(n), #m.seats))
				Pump()
				return
			end
			if people and Judge(n, m) then
				Pump()
				return
			end
		end
	end
end

local function Stop(text)
	if not e then return end
	Post("END", e.id)
	e.phase = "x"
	e.why = text
	for _, L in pairs(AB.Lobbies) do if L.game and Match(L.game.id) then L.Quit("") end end
	Touch()
end

-- Ledaren för lottningen framåt när talen har kommit, eller när det dröjt för länge. Den som inte svarar är inte med.
local function Drawing()
	local d, waited = Draw(), GetTime() - (since.draw or 0)
	local locked = #e.keys > 0
	local list, missing = locked and d.opens or d.coms, false
	for _, p in ipairs(e.players) do missing = missing or not IsBot(p.id) and not list[p.id] end
	if missing and waited < (locked and OPEN or COMMIT) then return end
	for i = #e.players, 1, -1 do
		local id = e.players[i].id
		if not IsBot(id) and not list[id] then table.remove(e.players, i) end
	end
	if T.Blocked() then
		Stop("Not enough players answered.")
		return
	end
	local _, people = Sorted(e.players)
	e.keys, since.draw = {}, GetTime()
	for i, guid in ipairs(people) do e.keys[i] = list[guid] end
	if locked then
		e.seed = Seed(e)
		local at = {}
		for i, id in ipairs(Order(e)) do at[id] = i end
		table.sort(e.players, function(x, y) return at[x.id] < at[y.id] end)
		R.Start(e, Dice(e, "start"), Decider(e))
		Pump()
	else
		DrawStep()
	end
	Touch()
end

function Check()
	if e.phase == "o" then
		if not T.Leader() then
			Stop("The party leader changed.")
			return
		end
		if not dirty then Drawing() end
	elseif e.phase == "l" then
		if not T.Leader() then
			Stop("The party leader changed.")
			return
		end
		Register()
	elseif T.Playing() then
		if IsInGroup() then
			lostAt = nil
			for _, p in ipairs(e.players) do
				-- Under laddning kan gruppen se tom ut en kort stund.
				if not IsBot(p.id) and p.id ~= Me() and p.flag == "y" then
					if AB.UnitFor(p.id) then alive[p.id] = nil else
						alive[p.id] = alive[p.id] or GetTime()
						if GetTime() - alive[p.id] > 10 then Flag(p, "g") end
					end
				end
			end
		else
			local others = false
			for _, p in ipairs(e.players) do others = others or p.id ~= Me() and not IsBot(p.id) and p.flag == "y" end
			lostAt = others and (lostAt or GetTime()) or nil
			if lostAt and GetTime() - lostAt > 30 then
				Stop("You left the group.")
				return
			end
		end
		if not lostAt then Pump() end
	end
	if not dirty and GetTime() - sentAt >= (T.Active() and BEAT or 60) then
		sentAt = GetTime()
		Post("HD", Head())
	end
end

-- Den nya partyledaren tar över om den som höll i turneringen försvinner.
local function Watch()
	local unit = AB.UnitFor(e.owner)
	local fine = unit and UnitIsConnected(unit) and GetTime() - heard < LOST
	if fine or not IsInGroup() then
		lostAt = nil
		return
	end
	if unit and UnitIsConnected(unit) then -- hen är här men tyst: fråga, och ge upp till slut
		T.Sync()
		if GetTime() - heard > 180 then
			e.phase, e.why = "x", "Lost contact with the leader."
			Save()
			Refresh()
			return
		end
	end
	lostAt = lostAt or GetTime()
	if GetTime() - lostAt < (unit and AWAY or 5) then return end
	if e.phase == "l" or e.phase == "o" then
		e.phase, e.why = "x", "The leader left."
		Save()
		Refresh()
	elseif T.Leader() then
		lostAt, head = nil, nil
		e.owner, e.term = Me(), e.term + 1
		Lead(e)
		for _, m in ipairs(e.matches) do since[m] = GetTime() end
		AB.Print("You are now running the tournament.")
		Touch()
	end
end

local function Beat()
	running = false
	if next(doubts) then Doubt() end
	if not T.Active() and not next(doubts) then return end
	for _, p in ipairs(e.players) do
		local unit = AB.UnitFor(p.id)
		if not IsBot(p.id) and not (unit and UnitIsConnected(unit)) then away[p.id] = GetTime() end
	end
	if e.phase == "o" then DrawStep() end
	if T.Active() then if Owner() then Check() else Watch() end end
	if T.Playing() then
		Launch()
		Follow()
	end
	-- Svar som ledaren inte bekräftat skickas igen.
	for key, p in pairs(pending) do
		if GetTime() - p.at >= 4 then
			if not e or p.over() then pending[key] = nil else
				p.at = GetTime()
				p.send()
			end
		end
	end
	T.Run()
end
function T.Run()
	if running or not T.Active() and not next(doubts) then return end
	running = true
	C_Timer.After(STEP, Beat)
end

---------------------------------------------------------------------------
-- Ledarens val
---------------------------------------------------------------------------
local function Letters(list)
	local out = {}
	for c in list:gmatch("%l") do if GAME[c] then out[#out + 1] = c end end
	return #out > 0 and out or { "d" }
end

function T.New()
	if not T.Leader() or T.Active() then return end
	local s = AB.db.tourSetup or {}
	e = { id = tostring(math.random(100000, 999999)), term = 0, rev = 0, owner = Me(), boss = Me(), phase = "l", buyin = s.buyin or 0, bonus = s.bonus or 0,
		places = s.places or 1, split = { unpack(R.SPLITS[s.places or 1]) }, games = Letters(s.games or "cdswr"), rounds = s.rounds or 3, advance = 0, players = {}, matches = {}, keys = {} }
	if not IsInGroup() then e.buyin, e.bonus = 0, 0 end
	parts, vers, got, pending, since, head = { P = {}, M = {}, K = {} }, { P = {}, M = {}, K = {} }, {}, {}, {}, nil
	draw, proof, claims, doubts, outs, readied, called = nil, {}, {}, {}, {}, {}, {}
	AB.CheckAddons()
	Register()
	Agree()
	Touch()
	T.Run()
end

-- Allt som ledaren kan ändra före start. Ändras guldet måste alla svara igen.
function T.Setup(change)
	if not Owner() or e.phase ~= "l" then return end
	local gold = e.buyin
	change(e)
	if not IsInGroup() then e.buyin, e.bonus = 0, 0 end
	if e.buyin ~= gold then
		for _, p in ipairs(e.players) do
			if p.id ~= Me() and (p.flag == "y" or p.flag == "w") then p.flag = e.buyin > 0 and "w" or "y" end
		end
	end
	if e.buyin + e.bonus > 0 then -- en bot kan inte betala
		for i = #e.players, 1, -1 do if IsBot(e.players[i].id) then table.remove(e.players, i) end end
	end
	AB.db.tourSetup = { buyin = e.buyin, bonus = e.bonus, places = e.places, games = table.concat(e.games), rounds = e.rounds }
	Agree()
	Touch()
end

function T.AddBot()
	if not Owner() or e.phase ~= "l" or e.buyin + e.bonus > 0 or #e.players >= R.MAX then return end
	for i, name in ipairs(BOTS) do
		if not Index("b" .. i) then
			e.players[#e.players + 1] = { id = "b" .. i, name = name, flag = "y" }
			break
		end
	end
	Touch()
end
function T.Remove(i)
	local p = Owner() and e.phase == "l" and e.players[i]
	if not p or p.id == Me() then return end
	if IsBot(p.id) then table.remove(e.players, i) else p.flag = "n" end
	Touch()
end

function T.Entered()
	local n = 0
	for _, p in ipairs(e.players) do if p.flag == "y" then n = n + 1 end end
	return n
end

-- Varför det inte går att starta, eller nil.
function T.Blocked()
	local n = T.Entered()
	if n < R.MIN then return "You need at least " .. R.MIN .. " players. " .. n .. (n == 1 and " is" or " are") .. " in." end
	if n < e.places then return "You need " .. e.places .. " players to pay " .. e.places .. " places." end
end

function T.Start()
	if not Owner() or e.phase ~= "l" or T.Blocked() then return end
	local list = {}
	for _, p in ipairs(e.players) do if p.flag == "y" then list[#list + 1] = p end end
	table.sort(list, function(x, y) return x.id < y.id end)
	e.players, e.phase, e.keys = list, "o", {}
	since, draw = { draw = GetTime() }, nil
	DrawStep()
	Touch()
end

function T.Cancel()
	if not Owner() or not T.Active() then return end
	Stop("The leader cancelled the tournament.")
end
-- Slut: börja om med tom sida.
function T.Clear()
	if T.Active() then return end
	e = nil
	Save()
	Refresh()
end

-- Hur länge en match väntat (bara hos ledaren), och ledarens sätt att komma vidare.
function T.Waited(m) return Owner() and GetTime() - (since[m] or GetTime()) or 0 end
function T.CanSkip(m)
	if not Owner() then return false end
	if m.state == "r" then return T.Waited(m) > 45 end
	if m.state ~= "l" or T.Waited(m) < 300 then return false end
	for n, other in ipairs(e.matches) do if other == m then return not Fair.Live(Key(n)) end end
	return false
end
-- Den som är redo vinner. Är det flera, eller ingen, avgör lotten bland dem.
function T.Skip(n)
	local m = e and e.matches[n]
	if not m or not T.CanSkip(m) then return end
	local list = {}
	if m.state == "r" then for s in ipairs(m.seats) do if Ready(m, s) then list[#list + 1] = s end end end
	Win(m, proof[Key(n)] or list[1] and list[Lot(Key(n), #list)] or Lot(Key(n), #m.seats))
	Pump()
end

---------------------------------------------------------------------------
-- Allas val. Är jag själv ledare görs det direkt, annars skickas det tills läget visar att det kommit fram.
---------------------------------------------------------------------------
local ACTS = {}
local function Send(kind, over, ...)
	if Owner() then
		ACTS[kind](Me(), ...)
		return
	end
	local args = { ... }
	local function Go() Post(kind, e.id, Me(), unpack(args)) end
	pending[kind] = { at = GetTime(), send = Go, over = over }
	Go()
end

local function Answer(kind, flag)
	local id = e.id
	Send(kind, function()
		local p = e.players[T.Mine() or 0]
		return e.id ~= id or e.phase ~= "l" or not p or p.flag == flag
	end, e.buyin)
	Refresh()
end
function T.Join()
	if not e or e.phase ~= "l" or not T.Mine() then return end
	pending.NO = nil
	Agree()
	Answer("IN", "y")
end
function T.Decline()
	if not e or e.phase ~= "l" or not T.Mine() then return end
	pending.IN = nil
	Answer("NO", "n")
end
function ACTS.IN(guid, buyin)
	local i = Index(guid)
	if i and e.phase == "l" and tonumber(buyin) == e.buyin then Flag(e.players[i], "y") end
end
function ACTS.NO(guid)
	local i = Index(guid)
	if i and e.phase == "l" then Flag(e.players[i], "n") end
end
-- Hens dator har läget: nu är hen registrerad.
function ACTS.HI(guid)
	local i = Index(guid)
	if i and e.phase == "l" and e.players[i].flag == "x" then Flag(e.players[i], e.buyin > 0 and "w" or "y") end
end

-- Redo för min nästa match. Svarar med ett hinder, om det finns något.
function T.Ready()
	local n, m, s = T.Next()
	if not n or m.state ~= "r" or Ready(m, s) then return end
	local other = Busy()
	if other then
		AB.Print("Finish your game of " .. other .. " first.")
		return other
	end
	for _, L in pairs(AB.Lobbies) do
		if L.game and (not L.game.playing or L.hooks.Over()) then L.Leave() end
	end
	local key = Key(n)
	readied[key] = true
	Send("RDY", function()
		local now = e.matches[n]
		return Match(key) ~= n or not now or now.state ~= "r" or Key(n) ~= key or Ready(now, s)
	end, key)
	T.waiting = key
	Refresh()
end
function ACTS.RDY(guid, key)
	local n, m = Match(key)
	local s = m and m.state == "r" and Key(n) == key and SeatOf(m, Index(guid))
	if not s or Ready(m, s) then return end
	m.extra = m.extra + 2 ^ (s - 1)
	Touch()
	Pump()
end

-- Matchen är slut i spelet. Alla vid bordet berättar det, men ledaren litar bara på det om hen inte följt matchen själv.
function T.Result(id, winner, wait)
	local n, m = Match(id)
	if not m or m.state ~= "l" then return end
	local seat
	for s, other in ipairs(Table(m)) do if other == winner then seat = s end end
	-- Tabellen ska inte avslöja resultatet före spelet.
	C_Timer.After((wait or 0) + 2.5, function()
		seat = proof[id] or seat
		if not seat or Match(id) ~= n or Key(n) ~= id then return end
		Send("RES", function() return Match(id) ~= n or e.matches[n].state == "d" or Key(n) ~= id end, id, seat)
	end)
end
function ACTS.RES(guid, key, seat)
	local n, m = Match(key)
	seat = tonumber(seat)
	if not m or m.state ~= "l" and Owner() or Key(n) ~= key or not SeatOf(m, Index(guid)) or not m.seats[seat] then return end
	claims[key] = claims[key] or { at = GetTime() }
	claims[key][guid] = seat
	if Owner() then Pump() end
end

-- Jag lämnar matchen. Mot en ensam motståndare är den förlorad.
function T.Forfeit(id)
	local n, m = Match(id)
	if not m or m.state ~= "l" then return end
	outs[id .. Me()] = true
	Send("OUT", function() return Match(id) ~= n or e.matches[n].state == "d" or #e.matches[n].seats > 2 end, id)
end
function ACTS.OUT(guid, key)
	local n, m = Match(key)
	outs[key .. guid] = true
	if not Owner() then return end
	local s = m and m.state == "l" and Key(n) == key and SeatOf(m, Index(guid))
	if not s or #m.seats > 2 then return end
	Win(m, proof[key] or 3 - s)
	Pump()
end

-- Matchen försvann för alla (till exempel efter en omladdning): spela den på nytt.
function T.CanRestart()
	local n, m = T.Next()
	return n ~= nil and m.state == "l" and not proof[Key(n)] and not claims[Key(n)] and not Fair.Live(Key(n)) and not Running(n) and not pending.RES and GetTime() - (T.entered or 0) > 12 and (T.liveAt or {})[Key(n)] and GetTime() - T.liveAt[Key(n)] > 12
end
function T.Restart()
	if not T.CanRestart() then return end
	local n = T.Next()
	local key = Key(n)
	Send("RST", function() return Match(key) ~= n or Key(n) ~= key end, key)
end
function ACTS.RST(guid, key)
	local n, m = Match(key)
	if not m or m.state ~= "l" or Key(n) ~= key or not SeatOf(m, Index(guid)) or proof[key] or claims[key] or Fair.Live(key) then return end
	m.try = (m.try + 1) % 10
	Set(m, "r")
	Pump()
end

---------------------------------------------------------------------------
-- Mottagna meddelanden
---------------------------------------------------------------------------
-- En del jag redan har, eller en som kommit från den som håller i turneringen.
local function Have(h)
	return function(kind, i, version)
		if e and e.id == h.id and vers[kind][i] == version then return parts[kind][i] end
		local p = got[kind .. i]
		return p and p.id == h.id and p.version == version and not Forged(h.owner, p.sender) and p.text or nil
	end
end
local function Assemble()
	if not head then return end
	local h = head
	local new, missing, texts = Build(h, Have(h))
	if new then
		head = nil
		local old = e and e.id == new.id and e or nil
		if old then new.why = old.why else proof, claims, doubts, outs, readied, called = {}, {}, {}, {}, {}, {} end
		local code = Wrong(new, old)
		if code then
			e = old or new
			Alarm(code)
			return
		end
		e, parts, vers = new, texts, { P = h.P, M = h.M, K = h.K }
		code = Results(old)
		if code then
			Alarm(code)
			return
		end
		T.liveAt = T.liveAt or {}
		for n, m in ipairs(e.matches) do if m.state == "l" then T.liveAt[Key(n)] = T.liveAt[Key(n)] or GetTime() end end
		-- Svara så länge ledaren inte vet att jag har läget.
		local i = T.Mine()
		if e.phase == "l" and i and e.players[i].flag == "x" then Post("HI", e.id, Me()) end
		if e.phase == "l" and i and e.players[i].flag == "w" and T.Agreed() and not pending.NO then Answer("IN", "y") end
		Changed()
		T.Run()
	elseif #missing > 0 and not asking then
		asking = true
		C_Timer.After(1.5 + math.random() * (IsInRaid() and 4 or 1), function()
			asking = false
			if head ~= h then
				if head then Assemble() end
				return
			end
			local _, still = Build(h, Have(h))
			if still and #still > 0 then Post("ASK", h.id, Me(), table.concat(still, ",")) else Assemble() end
		end)
	end
end

local HANDLERS = {}

function HANDLERS.HD(from, text)
	local h = ReadHead(text)
	if not h or h.owner ~= from or from == Me() or banned[h.id] then return end
	if e and e.id == h.id then
		if h.term < e.term or h.term == e.term and h.rev < e.rev then
			if Owner() then Touch() end -- någon har ett gammalt läge och tror sig hålla i turneringen
			return
		end
		if from ~= e.owner then
			-- Bara partyledaren får ta över, och bara om den som höll i turneringen är borta.
			local unit = AB.UnitFor(e.owner)
			local here = unit and UnitIsConnected(unit) and (Owner() and GetTime() - (T.entered or 0) > 90 or not Owner() and GetTime() - heard < 25)
			if here or unit and from ~= LeaderGuid() then return end
		end
		heard = GetTime()
		if h.term == e.term and h.rev == e.rev then return end
	else
		-- En ny turnering: bara från ledaren, och aldrig mitt i en annan som lever.
		if from ~= LeaderGuid() and not h.phase:find("[ogk]") then return end
		if h.phase == "x" or h.phase == "d" or T.Active() and (Owner() or GetTime() - heard < LOST and e.owner ~= from) then return end
		heard, pending = GetTime(), {}
	end
	head = h
	Assemble()
end

function HANDLERS.END(from, id)
	if not e or e.id ~= id or e.owner ~= from or from == Me() or not T.Active() then return end
	e.phase, e.why = "x", "The leader cancelled the tournament."
	for _, L in pairs(AB.Lobbies) do if L.game and Match(L.game.id) then L.Quit("") end end
	Save()
	Refresh()
end

-- Talen i lottningen. Alla hör dem, så att ledaren inte kan byta ut något.
local function Hear(kind, guid, value)
	if not value or #value ~= 32 or e.phase ~= "l" and e.phase ~= "o" then return end
	if not draw or draw.id ~= e.id then draw = { id = e.id, coms = {}, opens = {} } end
	if kind == "KEY" then
		if not draw.locked and not draw.coms[guid] then draw.coms[guid] = value end
	elseif not draw.coms[guid] and not draw.locked or Lock(e.id, guid, value) == draw.coms[guid] then
		draw.opens[guid] = value
	end
	if Owner() and e.phase == "o" and not dirty then Check() end
end
function HANDLERS.KEY(guid, id, _, value) if e and e.id == id then Hear("KEY", guid, value) end end
function HANDLERS.OPEN(guid, id, _, value) if e and e.id == id then Hear("OPEN", guid, value) end end

-- Någons dator har stoppat turneringen.
function HANDLERS.BAD(guid, id, _, code)
	if not e or e.id ~= id or guid == Me() or not REASONS[code] or not Once("bad" .. id .. guid) then return end
	local i = Index(guid)
	AB.Print((i and T.Name(i) or "A player") .. " stopped the tournament: " .. REASONS[code] .. ".")
end

function HANDLERS.SYNC()
	if Owner() then
		sentAt = GetTime()
		Post("HD", Head())
	end
end

function HANDLERS.ASK(_, id, _, list)
	if not Owner() or e.id ~= id then return end
	for kind, i in (list or ""):gmatch("([PMK])(%d)") do
		if parts[kind][tonumber(i)] then SendParts(kind, { tonumber(i) }) end
	end
end

local function Sync()
	if Owner() or not IsInGroup() or GetTime() - asked < 5 then return end
	asked = GetTime()
	Post("SYNC", Me())
end
T.Sync = Sync

local function Load()
	local book = AB.db.tourBook and AB.db.tourBook[Me()]
	if e or not book then return end
	local h = ReadHead(book.head)
	local new, _, texts = nil, nil, nil
	if h and book.K then new, _, texts = Build(h, function(kind, i) return book[kind][i] end) end
	if not new or time() - book.at > 12 * 3600 and new.phase ~= "d" then return end
	e, parts, vers = new, texts, { P = h.P, M = h.M, K = h.K }
	draw, proof = book.draw, book.proof or {}
	told["done" .. e.id] = e.phase == "d" or nil
	if e.phase == "x" then e = nil return end
	if Owner() then
		Lead(e)
		since.draw = GetTime()
	end
	T.liveAt = {}
	for n, m in ipairs(e.matches) do
		since[m] = GetTime()
		if m.state == "l" then
			told["start" .. Key(n)] = true -- spelet pågår hos någon annan, eller startas om med knappen
			T.liveAt[Key(n)] = GetTime()
		end
	end
	T.Run()
	Refresh()
end

C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
local events = CreateFrame("Frame")
for _, event in ipairs({ "CHAT_MSG_ADDON", "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "UNIT_CONNECTION" }) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, prefix, text, channel, sender)
	if event == "PLAYER_ENTERING_WORLD" then
		heard, T.entered, lostAt = GetTime(), GetTime(), nil
		Load()
		C_Timer.After(4, Sync)
	elseif event ~= "CHAT_MSG_ADDON" then
		if Owner() and e.phase == "l" then Check() end
		if not e then Sync() end
		Refresh()
	else
		if issecretvalue and (issecretvalue(prefix) or issecretvalue(text) or issecretvalue(sender)) then return end
		if prefix ~= PREFIX or not AB.Heard(channel) then return end
		local kind, rest = text:match("^(%u+%d?);(.+)$")
		if not kind then return end
		if kind:find("^[PMK]%d$") then
			local id, version, body = strsplit(";", rest)
			if Owner() and e.id == id or not body then return end
			got[kind] = { id = id, version = tonumber(version), text = body, sender = sender }
			Assemble()
			return
		end
		-- Avsändaren måste vara den som meddelandet säger att det är från.
		local guid
		if kind == "HD" then guid = "Player-" .. (select(4, strsplit(";", rest)) or "")
		elseif kind == "END" then guid = e and e.owner
		elseif kind == "SYNC" then guid = rest
		else guid = select(2, strsplit(";", rest)) end
		local unit = guid and AB.UnitFor(guid)
		if not unit or UnitName(unit) ~= strsplit("-", sender or "") or Forged(guid, sender) then return end
		if HANDLERS[kind] then
			if kind == "HD" then HANDLERS.HD(guid, rest) else HANDLERS[kind](guid, strsplit(";", rest)) end
		elseif ACTS[kind] and e and (Owner() or kind == "OUT" or kind == "RES") and guid ~= Me() then
			local id = strsplit(";", rest)
			if id == e.id then ACTS[kind](guid, select(3, strsplit(";", rest))) end
		end
	end
end)
