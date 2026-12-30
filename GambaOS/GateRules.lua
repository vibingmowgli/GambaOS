-- Reglerna för Gate of Scholomance. Ingen WoW-kod här, så att de går att testa separat.
-- Alla betalar samma buy in till potten och snurrar 5 gånger var, turvis. Högst summa vinner.
-- Samma symbol på minst 3 hjul i rad från vänster ger poäng, gånger antalet vägar.
-- Vid lika snurrar de som ligger lika ett varv till.
local _, AB = ...

local C = {}
AB.Gate = C

C.MAX_SEATS, C.SPINS, C.MAX_BUYIN = 5, 5, 999999
C.REELS, C.ROWS = 5, 4
C.NONE = 5 -- poäng när ingenting ger vinst
C.MAX = 10000 -- mest ett snurr kan ge, före dubbleringen i Final Exam
C.PICKS = 3
C.DOORS = { 50, 100, 100, 150, 250, 500 } -- det som finns bakom de sex dörrarna
C.CHAMBERS = { "Hall of Secrets", "Vault of the Ravenian", "The Coven", "Hall of the Damned", "Shadow Vault", "Barov Family Vault" }
C.WILD, C.GATE = 9, 10
C.FIRST_HIGH = 5 -- symbolerna före den är runor, som brinner upp i Hellfire
-- { namn, vikt, { poäng på 3, 4 och 5 hjul } }. Ordningen är densamma som i ssym.tga.
C.SYMBOLS = {
	{ "Green rune", 180, { 5, 10, 25 } },
	{ "Blue rune", 180, { 5, 10, 25 } },
	{ "Violet rune", 170, { 5, 15, 30 } },
	{ "Amber rune", 160, { 5, 15, 35 } },
	{ "Blood of Innocents", 90, { 15, 40, 100 } },
	{ "Headmaster's Records", 80, { 20, 50, 125 } },
	{ "Horned skull", 65, { 25, 75, 200 } },
	{ "Darkmaster Gandling", 40, { 50, 150, 500 } },
	{ "Skeleton Key", 25 }, -- passar som alla utom porten, finns inte på första hjulet
	{ "The Gate", 31 },
}
-- Av CHANCE snurr tar de första FIRE eld och de nästa PORTAL en portal. Aldrig båda.
local CHANCE, FIRE, PORTAL = 150, 3, 10
C.FIRE_ODDS, C.PORTAL_ODDS = CHANCE / FIRE, CHANCE / PORTAL -- 1 på så många
-- Uträknat i tools/gate_rules.lua: snittpoäng, chans till vinst, 1 på så många ger porten. Räkna om ifall reglerna ändras.
C.AVERAGE, C.HIT, C.GATE_ODDS = 112, 64.7, 48

-- Drar en symbol bland from till to. first: första hjulet, som inte har någon joker.
local function Draw(random, first, from, to)
	local sum = 0
	for i = from, to do
		if not (first and i == C.WILD) then sum = sum + C.SYMBOLS[i][2] end
	end
	local roll = random(sum)
	for i = from, to do
		if not (first and i == C.WILD) then
			roll = roll - C.SYMBOLS[i][2]
			if roll <= 0 then return i end
		end
	end
end
function C.Draw(random, reel) return Draw(random, reel == 1, 1, #C.SYMBOLS) end

-- Rutorna räknas uppifrån och ned, ett hjul i taget.
function C.Cell(reel, row) return (reel - 1) * C.ROWS + row end

-- Vinsterna på en plan, den minsta först: { symbol, len, ways, points }.
function C.Evaluate(board)
	local wins, total = {}, 0
	for symbol = 1, C.WILD - 1 do
		local ways, len = 1, 0
		for reel = 1, C.REELS do
			local count = 0
			for row = 1, C.ROWS do
				local cell = board[C.Cell(reel, row)]
				if cell == symbol or cell == C.WILD then count = count + 1 end
			end
			if count == 0 then break end
			ways, len = ways * count, reel
		end
		if len >= 3 then
			local points = C.SYMBOLS[symbol][3][len - 2] * ways
			wins[#wins + 1] = { symbol = symbol, len = len, ways = ways, points = points }
			total = total + points
		end
	end
	table.sort(wins, function(a, b)
		if a.points ~= b.points then return a.points < b.points end
		return a.symbol < b.symbol
	end)
	return wins, total
end

-- Bygger ett snurr av det som drogs. Körs likadant hos alla, så att alla ser samma sak.
-- base: rutorna när hjulen stannar. kind: "n", "p" (portal på hjulet reel) eller "f" (eld).
-- take(reel): nästa symbol ur elden. Ger { base, board, burnt, new, wins, points, gates, doors, picks }.
function C.Play(base, kind, reel, take)
	local board, burnt, new = {}, {}, {}
	for i = 1, C.REELS * C.ROWS do
		board[i] = base[i]
		if kind == "p" and math.ceil(i / C.ROWS) == reel then
			board[i] = C.WILD
		elseif kind == "f" and (base[i] < C.FIRST_HIGH or base[i] == C.GATE) then
			board[i], burnt[i] = take(math.ceil(i / C.ROWS)), true
			if not board[i] then return nil end
			new[#new + 1] = board[i]
		end
	end
	local gates = 0
	for _, symbol in ipairs(board) do if symbol == C.GATE then gates = gates + 1 end end
	local wins, points = C.Evaluate(board)
	return { base = base, kind = kind, reel = reel, board = board, burnt = burnt, new = new, wins = wins, points = points,
		gates = gates, doors = { 0, 0, 0, 0, 0, 0 }, picks = {}, exam = false }
end

function C.HasBonus(last) return last.gates >= 3 end
function C.PicksLeft(last) return C.HasBonus(last) and C.PICKS - #last.picks or 0 end

-- Poängen bakom de dörrar spelaren valt.
function C.Bonus(last)
	local sum = 0
	for _, door in ipairs(last.picks) do sum = sum + C.DOORS[last.doors[door]] end
	return sum
end

-- Vad snurret är värt just nu, med valda dörrar och dubblering.
function C.Worth(last)
	local points = math.min(C.MAX, last.points + C.Bonus(last))
	if points == 0 and not C.HasBonus(last) then points = C.NONE end
	return points * (last.exam and 2 or 1)
end

function C.Total(seat)
	local sum = 0
	for _, p in ipairs(seat.spins) do sum = sum + p end
	return sum
end
function C.Pot(e) return e.stake * #e.seats end

-- Nästa på tur: den som är kvar och har snurrat minst.
local function Next(e)
	local pick
	for i, seat in ipairs(e.seats) do
		if not seat.out and #seat.spins < e.limit and (not pick or #seat.spins < #e.seats[pick].spins) then pick = i end
	end
	return pick
end

-- phase: t = någon ska snurra, g = någon väljer dörrar, d = slut och turn är vinnaren.
-- ev: vad som just hände. s = start, p = snurr, k = dörr.
function C.New(count, stake, random)
	local e = { n = 0, ev = "s", phase = "t", stake = stake, limit = C.SPINS, seats = {}, random = random, turn = 1 }
	for i = 1, count do e.seats[i] = { spins = {}, out = false } end
	return e
end

-- Turen går vidare. Har alla snurrat klart är den som har mest vinnare.
local function Advance(e)
	e.phase, e.turn = "t", Next(e)
	if e.turn then return end
	local best, tied = -1, {}
	for k, seat in ipairs(e.seats) do
		if not seat.out then
			local total = C.Total(seat)
			if total > best then best, tied = total, {} end
			if total == best then tied[#tied + 1] = k end
		end
	end
	if #tied == 1 then
		e.phase, e.turn = "d", tied[1]
		return
	end
	for _, seat in ipairs(e.seats) do seat.out = true end
	for _, k in ipairs(tied) do e.seats[k].out = false end
	e.limit = e.limit + 1
	e.turn = Next(e)
end

function C.Spin(e, i)
	if e.phase ~= "t" or e.turn ~= i then return false end
	local base, random = {}, e.random
	for reel = 1, C.REELS do
		for row = 1, C.ROWS do base[C.Cell(reel, row)] = C.Draw(random, reel) end
	end
	local roll = random(CHANCE)
	local kind = roll <= FIRE and "f" or roll <= FIRE + PORTAL and "p" or "n"
	local last = C.Play(base, kind, kind == "p" and random(2, C.REELS) or 0, function(reel)
		return Draw(random, reel == 1, C.FIRST_HIGH, C.WILD)
	end)
	local spins = e.seats[i].spins
	last.seat, last.exam = i, #spins + 1 == C.SPINS
	spins[#spins + 1] = C.Worth(last)
	e.last, e.ev = last, "p"
	if C.HasBonus(last) then e.phase = "g" else Advance(e) end
	return true
end

-- Öppnar en dörr. Vad som finns bakom lottas först nu, bland det som är kvar. Då finns det
-- ingenting att tjuvkika på, och alla dörrar är lika bra.
function C.Pick(e, i, door)
	local last = e.last
	if e.phase ~= "g" or e.turn ~= i or not door or last.doors[door] ~= 0 then return false end
	local function Hide(at)
		local left = {}
		for value = 1, #C.DOORS do
			local used = false
			for _, taken in ipairs(last.doors) do used = used or taken == value end
			if not used then left[#left + 1] = value end
		end
		last.doors[at] = left[e.random(#left)]
	end
	Hide(door)
	last.picks[#last.picks + 1] = door
	local spins = e.seats[i].spins
	spins[#spins] = C.Worth(last)
	e.ev = "k"
	if C.PicksLeft(last) == 0 then
		-- Visa vad som fanns bakom resten.
		for at, value in ipairs(last.doors) do if value == 0 then Hide(at) end end
		Advance(e)
	end
	return true
end

-- En stängd dörr på måfå, åt bottar och den som inte hinner.
function C.AnyDoor(e)
	local closed = {}
	for at, value in ipairs(e.last.doors) do if value == 0 then closed[#closed + 1] = at end end
	return closed[e.random(#closed)]
end

---------------------------------------------------------------------------
-- Meddelanden får vara högst 255 tecken. Tre rutor blir två tecken, två symboler ur elden
-- blir ett, och poängen delas med 5.
---------------------------------------------------------------------------
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function Short(n)
	local text = ""
	repeat
		local d = n % 36
		text = DIGITS:sub(d + 1, d + 1) .. text
		n = (n - d) / 36
	until n == 0
	return text
end

local function Pack(cells)
	local out = {}
	for i = 1, #cells, 3 do
		local n = ((cells[i] - 1) * 10 + (cells[i + 1] or 1) - 1) * 10 + (cells[i + 2] or 1) - 1
		out[#out + 1] = Short(math.floor(n / 36)) .. Short(n % 36)
	end
	return table.concat(out)
end
local function Unpack(text)
	local cells = {}
	for pair in text:gmatch("..") do
		local n = tonumber(pair, 36)
		if not n or n > 999 then return nil end
		for _, d in ipairs({ math.floor(n / 100), math.floor(n / 10) % 10, n % 10 }) do cells[#cells + 1] = d + 1 end
	end
	return cells
end
local function PackNew(new)
	local out = {}
	for i = 1, #new, 2 do out[#out + 1] = Short((new[i] - C.FIRST_HIGH) * 5 + (new[i + 1] or C.FIRST_HIGH) - C.FIRST_HIGH) end
	return table.concat(out)
end

function C.Encode(e)
	local text, last = "0", e.last
	if last then
		text = table.concat({ last.seat, last.kind, last.reel, last.exam and 1 or 0, Pack(last.base), PackNew(last.new),
			table.concat(last.doors), table.concat(last.picks) }, ".")
	end
	local parts = { e.n, e.ev, e.phase, e.turn, e.stake, e.limit, text }
	for _, seat in ipairs(e.seats) do
		local spins = {}
		for i, points in ipairs(seat.spins) do spins[i] = Short(points / 5) end
		parts[#parts + 1] = (seat.out and 1 or 0) .. ":" .. table.concat(spins, "-")
	end
	return table.concat(parts, "/")
end

local function DecodeLast(text, seats)
	local seat, kind, reel, exam, packed, new, doors, picks = text:match("^(%d)%.([npf])%.(%d)%.([01])%.([%da-z]+)%.([%da-z]*)%.([0-6]+)%.([1-6]*)$")
	local base = packed and #packed == 14 and Unpack(packed)
	if not base or not seats[tonumber(seat)] or #doors ~= 6 or #picks > C.PICKS then return nil end
	if kind == "p" and (tonumber(reel) < 2 or tonumber(reel) > C.REELS) then return nil end
	local at = 0
	local last = C.Play(base, kind, tonumber(reel), function()
		at = at + 1
		local pair = tonumber(new:sub(math.ceil(at / 2), math.ceil(at / 2)), 36)
		if not pair or pair > 24 then return nil end
		return (at % 2 == 1 and math.floor(pair / 5) or pair % 5) + C.FIRST_HIGH
	end)
	if not last then return nil end
	for i = 1, 6 do last.doors[i] = tonumber(doors:sub(i, i)) end
	for i = 1, #picks do
		last.picks[i] = tonumber(picks:sub(i, i))
		if last.doors[last.picks[i]] == 0 then return nil end
	end
	last.seat, last.exam = tonumber(seat), exam == "1"
	return last
end

function C.Decode(text)
	local p = {}
	for part in text:gmatch("[^/]+") do p[#p + 1] = part end
	local v = { n = tonumber(p[1]), ev = p[2], phase = p[3], turn = tonumber(p[4]), stake = tonumber(p[5]), limit = tonumber(p[6]), seats = {} }
	if not (v.n and v.turn and v.stake and v.limit and p[7]) then return nil end
	if not (v.phase == "t" or v.phase == "g" or v.phase == "d") then return nil end
	for i = 8, #p do
		local out, list = p[i]:match("^([01]):([%da-z%-]*)$")
		if not out then return nil end
		local seat = { out = out == "1", spins = {} }
		for number in list:gmatch("[%da-z]+") do seat.spins[#seat.spins + 1] = tonumber(number, 36) * 5 end
		v.seats[#v.seats + 1] = seat
	end
	if not v.seats[v.turn] then return nil end
	if p[7] ~= "0" then
		v.last = DecodeLast(p[7], v.seats)
		if not v.last then return nil end
	end
	if (v.phase == "g" or v.ev ~= "s") and not v.last then return nil end
	return v
end
