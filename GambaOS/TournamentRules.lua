-- Reglerna för Tournament, utan WoW-kod: lottning, gruppspel, omspel, slutspel och prispott.
-- Spelarna har nummer i lottad ordning. Udda nummer är grupp 1, jämna grupp 2.
-- En match: { stage, wave, game, seats = { nummer }, state, extra, try }
--   stage: "1"/"2" grupp, "3"/"4" omspel i grupp 1/2, Q kvart, S semi, T tredjeplats, V femteplats, F final
--   state: p väntar, r dags att spela (extra = vilka som är redo, en bit per plats), l spelas, d klar (extra = vinnarens plats)
local _, AB = ...

local T = { MIN = 4, MAX = 40, TABLE = 5, POINTS = 3 }
AB.TourRules = T

T.SPLITS = { { 100 }, { 70, 30 }, { 50, 30, 20 }, { 45, 27, 18, 10 }, { 40, 25, 17, 11, 7 } }
T.STAGES = { ["1"] = "Group A", ["2"] = "Group B", ["3"] = "Group A decider", ["4"] = "Group B decider", Q = "Quarterfinal", S = "Semifinal", T = "3rd place", V = "5th place", F = "Final" }

---------------------------------------------------------------------------
-- Upplägget
---------------------------------------------------------------------------
function T.Members(e, group)
	local list = {}
	for i = group, #e.players, 2 do list[#list + 1] = i end
	return list
end

-- Så många går vidare ur varje grupp. want: ledarens val, 0 = välj själv.
function T.Advancing(n, want)
	local small = math.floor(n / 2)
	local best = small >= 8 and 4 or small >= 3 and 2 or 1
	if not want or want == 0 then return best end
	while want > small do want = want / 2 end
	return want
end

-- Matcher per spelare i en grupp med m spelare. Är gruppen udda måste antalet vara jämnt för att alla ska få lika många.
function T.Games(m, want)
	local k = math.min(want, m - 1)
	if m % 2 == 1 and k % 2 == 1 then k = k + 1 end
	return k
end

-- Paren i en grupp: alla får exakt T.Games matcher, aldrig två mot samma.
local function Pairs(list, want)
	local m, out = #list, {}
	local k = T.Games(m, want)
	if m % 2 == 1 then
		for d = 1, k / 2 do
			for i = 1, m do out[#out + 1] = { list[i], list[(i + d - 1) % m + 1] } end
		end
		return out
	end
	for round = 0, k - 1 do -- cirkelmetoden: en sitter still och resten flyttar ett steg
		out[#out + 1] = { list[m], list[round + 1] }
		for i = 1, m / 2 - 1 do out[#out + 1] = { list[(round + i) % (m - 1) + 1], list[(round - i) % (m - 1) + 1] } end
	end
	return out
end

function T.Count(n, want)
	local a = math.ceil(n / 2)
	local b = n - a
	return a * T.Games(a, want) / 2 + b * T.Games(b, want) / 2
end

-- Spelen turas om. Efter gruppspelet beror spelet på vilken match det är, inte på vilken grupp som blev klar först,
-- så att alla kan räkna fram samma matcher ur lottningen och resultaten.
local OFFSET = { ["3"] = 0, ["4"] = 1, Q = 0, S = 4, T = 6, F = 7, V = 8 }
local function Add(e, stage, wave, seats)
	local list = e.matches
	local at = #list
	if OFFSET[stage] then
		at = OFFSET[stage]
		for _, m in ipairs(list) do if m.stage == "1" or m.stage == "2" or m.stage == stage then at = at + 1 end end
	end
	list[#list + 1] = { stage = stage, wave = wave, game = e.games[(at + e.shift) % #e.games + 1], seats = seats, state = "p", extra = 0, try = 0 }
end

local function Shuffle(list, random)
	for i = #list, 2, -1 do
		local j = random(i)
		list[i], list[j] = list[j], list[i]
	end
	return list
end
T.Shuffle = Shuffle

-- e.players ska redan vara lottade. rounds och advance är ledarens val. dice(grupp, omgång): slumpen för ett omspel.
function T.Start(e, random, dice)
	e.dice, e.shift, e.matches, e.phase = dice or function() return random end, random(#e.games) - 1, {}, "g"
	e.advance = T.Advancing(#e.players, e.advance)
	local a, b = Pairs(T.Members(e, 1), e.rounds), Pairs(T.Members(e, 2), e.rounds)
	for i = 1, math.max(#a, #b) do
		if a[i] then Add(e, "1", 0, a[i]) end
		if b[i] then Add(e, "2", 0, b[i]) end
	end
end

function T.Winner(m) return m.state == "d" and m.seats[m.extra] or nil end

---------------------------------------------------------------------------
-- Tabellen: poäng, inbördes möten (när alla på samma poäng har mött varandra), omspel
---------------------------------------------------------------------------
function T.Table(e, group)
	local rows, at, done = {}, {}, true
	for _, i in ipairs(T.Members(e, group)) do
		rows[#rows + 1] = { i = i, played = 0, won = 0, lost = 0, points = 0, meet = 0, extra = 0, inner = 0 }
		at[i] = rows[#rows]
	end
	local base, again, beat = tostring(group), tostring(group + 2), {}
	for _, m in ipairs(e.matches) do
		if m.stage == base or m.stage == again then
			local w = T.Winner(m)
			if not w then
				done = false
			elseif m.stage == again then
				at[w].extra = at[w].extra + 2 ^ -m.wave -- en tidigare omgång väger alltid tyngst
			else
				for _, i in ipairs(m.seats) do
					at[i].played = at[i].played + 1
					if i ~= w then
						at[i].lost = at[i].lost + 1
						beat[w * 100 + i] = true
					end
				end
				at[w].won, at[w].points = at[w].won + 1, at[w].points + T.POINTS
			end
		end
	end
	if done then
		for _, r in ipairs(rows) do
			local met = 0
			for _, o in ipairs(rows) do
				if o ~= r and o.points == r.points then
					met = met + 1
					if beat[r.i * 100 + o.i] then r.meet = r.meet + 1 elseif not beat[o.i * 100 + r.i] then r.inner = 1 end
				end
			end
		end
		for _, r in ipairs(rows) do
			for _, o in ipairs(rows) do
				if o.points == r.points and o.inner == 1 then r.void = true end
			end
		end
		for _, r in ipairs(rows) do if r.void then r.meet = 0 end end
	end
	table.sort(rows, function(x, y)
		if x.points ~= y.points then return x.points > y.points end
		if x.meet ~= y.meet then return x.meet > y.meet end
		if x.extra ~= y.extra then return x.extra > y.extra end
		if x.lost ~= y.lost then return x.lost < y.lost end
		return x.i < y.i
	end)
	return rows, done
end

local function Same(x, y) return x.points == y.points and x.meet == y.meet and x.extra == y.extra end

-- Platserna i gruppen som måste vara avgjorda: de som går vidare, och de som spelar om ett pris.
local function Cuts(e)
	local cuts = { e.advance }
	if e.advance == 1 and e.places >= 3 then cuts[2] = 2 end
	if e.advance < 4 and e.places >= 5 then cuts[#cuts + 1] = 3 end
	return cuts
end

-- Står flera lika runt en gräns spelar de om platserna. Svarar om det behövdes.
local function Decide(e, group, rows)
	for _, cut in ipairs(Cuts(e)) do
		if rows[cut + 1] and Same(rows[cut], rows[cut + 1]) then
			local tied, wave = {}, 0
			for _, r in ipairs(rows) do if Same(r, rows[cut]) then tied[#tied + 1] = r.i end end
			for _, m in ipairs(e.matches) do if m.stage == tostring(group + 2) then wave = math.max(wave, m.wave) end end
			Shuffle(tied, e.dice(group, wave + 1))
			local tables = {}
			for t = 1, math.ceil(#tied / T.TABLE) do tables[t] = {} end
			for i, who in ipairs(tied) do table.insert(tables[i % #tables + 1], who) end
			for _, seats in ipairs(tables) do Add(e, tostring(group + 2), wave + 1, seats) end
			return true
		end
	end
	return false
end

---------------------------------------------------------------------------
-- Slutspelet
---------------------------------------------------------------------------
local function Stage(e, stage)
	local list, done = {}, true
	for _, m in ipairs(e.matches) do
		if m.stage == stage then
			list[#list + 1] = m
			done = done and m.state == "d"
		end
	end
	return list, done and #list > 0
end
T.Stage = Stage

local function Loser(m) return m.seats[3 - m.extra] end

local function Playoffs(e, a, b)
	e.phase = "k"
	local n = e.advance
	if n == 1 then
		Add(e, "F", 0, { a[1].i, b[1].i })
		if e.places >= 3 and a[2] and b[2] then Add(e, "T", 0, { a[2].i, b[2].i }) end
	elseif n == 2 then
		Add(e, "S", 0, { a[1].i, b[2].i })
		Add(e, "S", 0, { b[1].i, a[2].i })
	else -- gruppvinnarna hamnar i var sin halva
		for _, p in ipairs({ { a[1], b[4] }, { b[2], a[3] }, { b[1], a[4] }, { a[2], b[3] } }) do Add(e, "Q", 0, { p[1].i, p[2].i }) end
	end
	if n < 4 and e.places >= 5 and a[3] and b[3] then Add(e, "V", 0, { a[3].i, b[3].i }) end
end

-- Skapar de matcher som resultaten räcker till. Svarar om något ändrades.
function T.Advance(e)
	if e.phase == "g" then
		local a, doneA = T.Table(e, 1)
		local b, doneB = T.Table(e, 2)
		local more = doneA and Decide(e, 1, a)
		if doneB and Decide(e, 2, b) or more then return true end
		if not doneA or not doneB then return false end
		Playoffs(e, a, b)
		return true
	elseif e.phase ~= "k" then
		return false
	end
	local quarter, quarterDone = Stage(e, "Q")
	local semi, semiDone = Stage(e, "S")
	if quarterDone and #semi == 0 then
		Add(e, "S", 0, { T.Winner(quarter[1]), T.Winner(quarter[2]) })
		Add(e, "S", 0, { T.Winner(quarter[3]), T.Winner(quarter[4]) })
		if e.places >= 5 then Add(e, "V", 0, { Loser(quarter[1]), Loser(quarter[2]), Loser(quarter[3]), Loser(quarter[4]) }) end
		return true
	end
	if semiDone and #Stage(e, "F") == 0 then
		Add(e, "F", 0, { T.Winner(semi[1]), T.Winner(semi[2]) })
		if e.places >= 3 then Add(e, "T", 0, { Loser(semi[1]), Loser(semi[2]) }) end
		return true
	end
	if #Stage(e, "F") == 0 then return false end
	for _, m in ipairs(e.matches) do if m.state ~= "d" then return false end end
	e.phase = "d"
	return true
end

-- Räknar om hela turneringen från lottningen och de resultat som finns. Sant om matcherna och fasen är precis de som ska finnas.
function T.Check(e, random, dice)
	local c = { players = e.players, games = e.games, rounds = e.rounds, advance = e.advance, places = e.places, split = e.split, buyin = e.buyin, bonus = e.bonus }
	T.Start(c, random, dice)
	local given, count = {}, {}
	for _, m in ipairs(e.matches) do
		local key = m.stage .. m.wave
		count[key] = (count[key] or 0) + 1
		given[key .. "." .. count[key]] = m
	end
	local at, used = 0, {}
	repeat
		while c.matches[at + 1] do
			at = at + 1
			local m = c.matches[at]
			local key = m.stage .. m.wave
			used[key] = (used[key] or 0) + 1
			local real = given[key .. "." .. used[key]]
			if not real or real.game ~= m.game or table.concat(real.seats, ",") ~= table.concat(m.seats, ",") then return false end
			if real.state == "d" then m.state, m.extra = "d", real.extra end
		end
	until not T.Advance(c)
	return #c.matches == #e.matches and c.phase == e.phase and c.advance == e.advance
end

-- Slutplaceringarna 1-5, så långt de är avgjorda: { [plats] = nummer }
function T.Places(e)
	local out = {}
	if e.phase ~= "k" and e.phase ~= "d" then return out end
	local final, third, fifth = Stage(e, "F")[1], Stage(e, "T")[1], Stage(e, "V")[1]
	if final and final.state == "d" then out[1], out[2] = T.Winner(final), Loser(final) end
	if third and third.state == "d" then out[3], out[4] = T.Winner(third), Loser(third) end
	if fifth and fifth.state == "d" then out[5] = T.Winner(fifth) end
	if e.places >= 5 and not fifth and e.advance < 4 then -- grupperna är olika stora och en trea saknar motståndare
		local a, b = T.Table(e, 1), T.Table(e, 2)
		local r = a[3] or b[3]
		out[5] = r and r.i
	end
	for i = e.places + 1, 5 do if i > 2 then out[i] = nil end end
	return out
end

-- Är spelaren utslagen: inga matcher kvar och inget pris att spela om.
function T.Out(e, i)
	if e.phase ~= "k" and e.phase ~= "d" then
		local again = false
		for _, m in ipairs(e.matches) do
			if m.state ~= "d" then
				for _, s in ipairs(m.seats) do again = again or s == i end
			end
		end
		if again or e.phase ~= "g" then return false end
		local rows, done = T.Table(e, 2 - i % 2)
		if not done then return false end
		local last = 0
		for _, cut in ipairs(Cuts(e)) do last = math.max(last, cut) end
		for place, r in ipairs(rows) do if r.i == i then return place > last end end
		return false
	end
	for _, m in ipairs(e.matches) do
		local inside = false
		for _, s in ipairs(m.seats) do inside = inside or s == i end
		if inside and m.state ~= "d" then return false end
		if inside and T.Winner(m) == i and (m.stage == "S" or m.stage == "Q") then
			if e.phase == "k" and #Stage(e, m.stage == "Q" and "S" or "F") == 0 then return false end
		end
		if inside and m.stage == "S" and e.places >= 3 and #Stage(e, "F") == 0 then return false end
		if inside and m.stage == "Q" and e.places >= 5 and #Stage(e, "S") == 0 then return false end
	end
	for _, who in pairs(T.Places(e)) do if who == i then return false end end
	return true
end

---------------------------------------------------------------------------
-- Guldet
---------------------------------------------------------------------------
function T.Pot(e, n) return e.buyin * (n or #e.players) + e.bonus end

-- Hela guld. Det som blir över vid avrundningen går till vinnaren.
function T.Prizes(e, n)
	local pot, out, left = T.Pot(e, n), {}, nil
	left = pot
	for i = 2, e.places do
		out[i] = math.floor(pot * e.split[i] / 100)
		left = left - out[i]
	end
	out[1] = left
	return out
end

-- Vem betalar vem när turneringen är slut, med så få byten som möjligt: { { from, to, guld } }.
-- boss: den som skapade turneringen, hen betalar det extra i potten. Nummer 0 om hen inte själv spelar.
function T.Settle(e, boss)
	local net, list = {}, {}
	for i = 0, #e.players do net[i] = i > 0 and -e.buyin or 0 end
	local prizes, places, left = T.Prizes(e), T.Places(e), 0
	for i = 1, e.places do
		if places[i] then net[places[i]] = net[places[i]] + prizes[i] else left = left + prizes[i] end
	end
	if places[1] then net[places[1]] = net[places[1]] + left end
	net[boss or 0] = net[boss or 0] - e.bonus
	local owe, get = {}, {}
	for i = 0, #e.players do
		if net[i] < 0 then owe[#owe + 1] = { i, -net[i] } elseif net[i] > 0 then get[#get + 1] = { i, net[i] } end
	end
	table.sort(get, function(x, y) if x[2] ~= y[2] then return x[2] > y[2] end return x[1] < y[1] end)
	table.sort(owe, function(x, y) if x[2] ~= y[2] then return x[2] > y[2] end return x[1] < y[1] end)
	local g = 1
	for _, o in ipairs(owe) do
		while o[2] > 0 and get[g] do
			local part = math.min(o[2], get[g][2])
			list[#list + 1] = { o[1], get[g][1], part }
			o[2], get[g][2] = o[2] - part, get[g][2] - part
			if get[g][2] == 0 then g = g + 1 end
		end
	end
	return list
end

---------------------------------------------------------------------------
-- Matcherna som text: ett tecken per uppgift, så att många får plats i ett meddelande
---------------------------------------------------------------------------
local CHARS = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
local function Char(n) return CHARS:sub(n + 1, n + 1) end
local function Number(c) return (CHARS:find(c, 1, true) or 1) - 1 end

function T.EncodeMatch(m)
	local seats = {}
	for i, s in ipairs(m.seats) do seats[i] = Char(s) end
	return m.stage .. Char(m.wave) .. m.game .. m.state .. Char(m.extra) .. Char(m.try) .. table.concat(seats)
end
function T.DecodeMatch(text)
	local stage, wave, game, state, extra, try, seats = text:match("^([1-4QSTVF])(%w)(%l)([prld])(%w)(%w)(%w+)$")
	if not stage then return nil end
	local m = { stage = stage, wave = Number(wave), game = game, state = state, extra = Number(extra), try = Number(try), seats = {} }
	for c in seats:gmatch(".") do m.seats[#m.seats + 1] = Number(c) end
	if state == "d" and not m.seats[m.extra] then return nil end
	return m
end
