-- Reglerna för Wailing Caverns. Ingen WoW-kod här, så att de går att testa separat.
-- Alla betalar samma buy in till potten och snurrar 5 gånger var, turvis. Högst summa vinner.
-- Samma symbol på minst 3 hjul i rad från vänster ger poäng, gånger antalet vägar, gånger multiplikatorn.
-- Vinsten försvinner och nytt faller ned. När inget mer vinner kläcks äggen: de spränger allt runt sig,
-- blir jokrar, höjer multiplikatorn och ger grottan en rad till. Tre baner ger gratissnurr.
local _, AB = ...

local C = {}
AB.Cave = C

C.MAX_SEATS, C.SPINS, C.MAX_BUYIN = 5, 5, 999999
C.REELS, C.ROWS, C.MAX_ROWS = 6, 3, 4
C.NONE = 5 -- poäng när ingenting ger vinst
C.MAX = 25000 -- mest ett snurr kan ge, med gratissnurren
C.FREE, C.MAX_FREE = 5, 8 -- gratissnurr för tre baner, en till för varje extra
C.EGG, C.WILD, C.SCATTER = 10, 11, 12
C.FIRST_HIGH = 5 -- symbolerna före den är bokstäver, som Mutanus äter upp
-- { namn, vikt, { poäng på 3, 4, 5 och 6 hjul } }. Ordningen är densamma som i vsym.
C.SYMBOLS = {
	{ "J", 240, { 10, 15, 20, 25 } },
	{ "Q", 240, { 10, 15, 20, 25 } },
	{ "K", 110, { 10, 15, 25, 30 } },
	{ "A", 90, { 10, 20, 30, 35 } },
	{ "Deviate Thunderhorn", 75, { 15, 25, 35, 50 } },
	{ "Deviate Ravager", 65, { 20, 30, 45, 60 } },
	{ "Mutanus", 55, { 25, 40, 55, 80 } },
	{ "Lady Anacondra", 45, { 30, 50, 75, 110 } },
	{ "Lord Serpentis", 35, { 40, 70, 110, 180 } },
	{ "Deviate Egg", 16 },
	{ "Hatchling", 0 }, -- passar som alla utom ägg och baner, kommer bara ur ägg
	{ "Scatter", 19 },
}
C.MUTANUS_ODDS = 30 -- 1 på så många snurr
-- Uträknat i tools2/cave_rules.lua: snittpoäng, chans till vinst, 1 på så många ger gratissnurr. Räkna om ifall reglerna ändras.
C.AVERAGE, C.HIT, C.FREE_ODDS = 211, 52.1, 40

-- Hela snurret kommer ur två tal, som alla vid bordet tagit fram tillsammans (Fair.lua). Då räcker det att
-- skicka talen, och alla räknar fram exakt samma kedjor. Två generatorer ihop, enligt L'Ecuyer.
local M1, M2 = 2147483563, 2147483399
local function Dice(a, b)
	return function(max)
		a, b = a * 40014 % M1, b * 40692 % M2
		local z = a - b
		if z < 1 then z = z + M1 - 1 end
		return z % max + 1
	end
end

local function Sum(from)
	local sum = 0
	for i = from, #C.SYMBOLS do sum = sum + C.SYMBOLS[i][2] end
	return sum
end
local ALL, HIGH = Sum(1), Sum(C.FIRST_HIGH)
local function Draw(roll, high)
	local left = roll(high and HIGH or ALL)
	for i = high and C.FIRST_HIGH or 1, #C.SYMBOLS do
		left = left - C.SYMBOLS[i][2]
		if left <= 0 then return i end
	end
end
function C.Draw(random) return Draw(random) end

-- Vinsterna på en plan (hjul för hjul, uppifrån och ned), den minsta först: { symbol, len, ways, points }.
function C.Evaluate(board)
	local wins, total = {}, 0
	for symbol = 1, C.EGG - 1 do
		local ways, len = 1, 0
		for reel = 1, C.REELS do
			local count = 0
			for _, cell in ipairs(board[reel]) do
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

function C.Ways(rows) return rows ^ C.REELS end

-- Det som ska bort faller ur, resten faller ned och nytt kommer uppifrån.
-- from[reel][row]: raden symbolen låg på nyss, eller nil om den är ny.
local function Fall(roll, step, rows, high)
	local board, from = {}, {}
	for reel = 1, C.REELS do
		local kept, rowsOf = {}, {}
		for row, symbol in ipairs(step.board[reel]) do
			if not step.gone[reel][row] then
				kept[#kept + 1] = step.act == "h" and symbol == C.EGG and C.WILD or symbol
				rowsOf[#kept] = row
			end
		end
		local new = rows - #kept
		board[reel], from[reel] = {}, {}
		for row = 1, rows do
			if row <= new then
				board[reel][row] = Draw(roll, high)
			else
				board[reel][row], from[reel][row] = kept[row - new], rowsOf[row - new]
			end
		end
	end
	return { board = board, from = from, rows = rows }
end

local function Empty()
	local gone = {}
	for reel = 1, C.REELS do gone[reel] = {} end
	return gone
end

-- Ett snurr med alla kedjor. egg: det finns alltid minst ett ägg (första gratissnurret).
-- Varje steg: { board, from, rows, mult, act, gone, wins, points }. act: w = vinst, h = äggen kläcks,
-- m = Mutanus äter bokstäverna, nil = slut. mult är multiplikatorn innan steget.
local function Game(roll, mult, egg)
	local step = { board = {}, from = Empty(), rows = C.ROWS }
	for reel = 1, C.REELS do
		step.board[reel] = {}
		for row = 1, C.ROWS do step.board[reel][row] = Draw(roll) end
	end
	local mutanus = roll(C.MUTANUS_ODDS) == 1
	local reel, row = roll(C.REELS), roll(C.ROWS)
	if egg then
		local eggs = 0
		for r = 1, C.REELS do for _, symbol in ipairs(step.board[r]) do if symbol == C.EGG then eggs = eggs + 1 end end end
		if eggs == 0 then step.board[reel][row] = C.EGG end
	end
	local game = { start = mult, steps = {}, points = 0, mutanus = mutanus }
	while true do
		step.mult, step.gone, step.wins, step.points = mult, Empty(), {}, 0
		game.steps[#game.steps + 1] = step
		local rows, high = step.rows, false
		local wins, points = C.Evaluate(step.board)
		if mutanus then
			mutanus, high, step.act = false, true, "m"
			for r = 1, C.REELS do for k, symbol in ipairs(step.board[r]) do step.gone[r][k] = symbol < C.FIRST_HIGH or nil end end
		elseif points > 0 then
			step.act, step.wins, step.points = "w", wins, points * mult
			game.points = game.points + step.points
			for _, w in ipairs(wins) do
				for r = 1, w.len do
					for k, symbol in ipairs(step.board[r]) do
						if symbol == w.symbol or symbol == C.WILD then step.gone[r][k] = true end
					end
				end
			end
		else
			local eggs = 0
			for r = 1, C.REELS do
				for k, symbol in ipairs(step.board[r]) do
					if symbol == C.EGG then
						eggs = eggs + 1
						for x = math.max(1, r - 1), math.min(C.REELS, r + 1) do
							for y = math.max(1, k - 1), math.min(rows, k + 1) do
								if step.board[x][y] < C.EGG then step.gone[x][y] = true end
							end
						end
					end
				end
			end
			if eggs == 0 then break end
			step.act, step.eggs = "h", eggs
			mult, rows = mult + eggs, math.min(C.MAX_ROWS, rows + 1)
		end
		step = Fall(roll, step, rows, high)
	end
	local scatters = 0
	for r = 1, C.REELS do for _, symbol in ipairs(step.board[r]) do if symbol == C.SCATTER then scatters = scatters + 1 end end end
	game.mult, game.scatters = mult, scatters
	return game
end

-- Allt i ett snurr, även gratissnurren. final: sista snurret, som börjar på x2.
-- Multiplikatorn börjar om på x1 i det första gratissnurret, och följer sedan med till det sista.
-- Ger { games, free, points, mult }: games[1] är snurret och resten gratissnurren.
function C.Play(a, b, final)
	local roll = Dice(a, b)
	local game = Game(roll, final and 2 or 1, false)
	local last = { a = a, b = b, final = final or false, games = { game }, points = game.points, free = 0 }
	if game.scatters >= 3 then
		last.free = math.min(C.MAX_FREE, C.FREE + game.scatters - 3)
		for i = 1, last.free do
			game = Game(roll, i == 1 and 1 or game.mult, i == 1)
			last.games[i + 1] = game
			last.points = last.points + game.points
		end
	end
	last.mult = game.mult
	last.points = math.min(C.MAX, last.points)
	return last
end

-- Vad snurret är värt.
function C.Worth(last) return last.points > 0 and last.points or C.NONE end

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

-- phase: t = någon ska snurra, d = slut och turn är vinnaren. ev: s = start, p = snurr.
function C.New(count, stake, random)
	local e = { n = 0, ev = "s", phase = "t", stake = stake, limit = C.SPINS, seats = {}, random = random, turn = 1 }
	for i = 1, count do e.seats[i] = { spins = {}, out = false } end
	return e
end

-- Turen går vidare. Har alla snurrat klart är den som har mest vinnare. Lika: de snurrar en gång till.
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
	local spins = e.seats[i].spins
	local a = e.random(M1 - 1)
	local last = C.Play(a, e.random(M2 - 1), #spins + 1 == C.SPINS)
	last.seat = i
	spins[#spins + 1] = C.Worth(last)
	e.last, e.ev = last, "p"
	Advance(e)
	return true
end

---------------------------------------------------------------------------
-- Läget som text, högst 255 tecken. Snurret skickas som sina två tal.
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

function C.Encode(e)
	local last = e.last
	local parts = { e.n, e.ev, e.phase, e.turn, e.stake, e.limit,
		last and table.concat({ last.seat, last.final and 1 or 0, Short(last.a), Short(last.b) }, ".") or "0" }
	for _, seat in ipairs(e.seats) do
		local spins = {}
		for i, points in ipairs(seat.spins) do spins[i] = Short(points) end
		parts[#parts + 1] = (seat.out and 1 or 0) .. ":" .. table.concat(spins, "-")
	end
	return table.concat(parts, "/")
end

-- Samma snurr läses flera gånger i rad, så det senaste sparas.
local known, spin
local function DecodeLast(text, seats)
	if text == known then return spin end
	local seat, final, a, b = text:match("^(%d)%.([01])%.([%da-z]+)%.([%da-z]+)$")
	if not seat or not seats[tonumber(seat)] or #a > 6 or #b > 6 then return nil end
	a, b = tonumber(a, 36), tonumber(b, 36)
	if a < 1 or a >= M1 or b < 1 or b >= M2 then return nil end
	local last = C.Play(a, b, final == "1")
	last.seat = tonumber(seat)
	known, spin = text, last
	return last
end

function C.Decode(text)
	local p = {}
	for part in text:gmatch("[^/]+") do p[#p + 1] = part end
	local v = { n = tonumber(p[1]), ev = p[2], phase = p[3], turn = tonumber(p[4]), stake = tonumber(p[5]), limit = tonumber(p[6]), seats = {} }
	if not (v.n and v.turn and v.stake and v.limit and p[7]) then return nil end
	if not (v.phase == "t" or v.phase == "d") then return nil end
	for i = 8, #p do
		local out, list = p[i]:match("^([01]):([%da-z%-]*)$")
		if not out then return nil end
		local seat = { out = out == "1", spins = {} }
		for number in list:gmatch("[%da-z]+") do seat.spins[#seat.spins + 1] = tonumber(number, 36) end
		v.seats[#v.seats + 1] = seat
	end
	if not v.seats[v.turn] then return nil end
	if p[7] ~= "0" then
		v.last = DecodeLast(p[7], v.seats)
		if not v.last then return nil end
	end
	if v.ev ~= "s" and not v.last then return nil end
	return v
end
