-- Reglerna för Candy Slots. Ingen WoW-kod här, så att de går att testa separat.
-- Alla betalar samma buy in till potten och snurrar 5 gånger var, turvis.
-- En bank är valfri: den håller potten och snurrar inte.
-- Lika godis bredvid varandra på samma rad ger poäng, på alla tre raderna.
-- Tre eller fler spricker, nytt godis faller in och kan ge mer. Paren räknas när kedjan är slut.
-- Högst summa vinner potten. Vid lika snurrar de som ligger lika ett varv till.
local _, AB = ...

local C = {}
AB.Candy = C

C.MAX_SEATS, C.SPINS, C.MAX_BUYIN = 5, 5, 999999
C.REELS, C.ROWS = 6, 3
C.PAY = { [2] = 1, [3] = 4, [4] = 15, [5] = 50, [6] = 100 } -- antal i följd -> värdet gånger
C.NONE = 5 -- poäng när inget på hela planen matchar
C.MAX_NEW = 60 -- så mycket nytt godis ryms i ett snurr (hände aldrig på 200 miljoner snurr)
C.AVERAGE = 90.46 -- snittpoäng per snurr med kedjor, uppmätt på 200 miljoner snurr. Mät om ifall reglerna ändras.
-- { namn i plural, värde, vikt }. Vikterna är tillsammans 100, alltså procent per hjul. Ordningen är densamma som i csym.tga.
C.SYMBOLS = {
	{ "gumdrops", 10, 26 },
	{ "toffees", 15, 22 },
	{ "candy canes", 20, 18 },
	{ "gummy bears", 25, 15 },
	{ "donuts", 40, 12 },
	{ "lollipops", 50, 7 },
}
local WEIGHT = 0
for _, s in ipairs(C.SYMBOLS) do WEIGHT = WEIGHT + s[3] end

-- Chansen i procent att en symbol hamnar i en ruta.
function C.Chance(i) return C.SYMBOLS[i][3] / WEIGHT * 100 end

function C.Draw(random)
	local roll = random(WEIGHT)
	for i, s in ipairs(C.SYMBOLS) do
		roll = roll - s[3]
		if roll <= 0 then return i end
	end
end

-- Ger poängen och en lista med vinster: { row, from, len, symbol, points }.
function C.Evaluate(board)
	local wins, total = {}, 0
	for row = 1, C.ROWS do
		local first = (row - 1) * C.REELS
		local from = 1
		while from < C.REELS do
			local symbol, len = board[first + from], 1
			while from + len <= C.REELS and board[first + from + len] == symbol do len = len + 1 end
			if len >= 2 then
				local points = C.SYMBOLS[symbol][2] * C.PAY[len]
				wins[#wins + 1] = { row = row, from = from, len = len, symbol = symbol, points = points }
				total = total + points
			end
			from = from + len
		end
	end
	return #wins > 0 and total or C.NONE, wins
end

-- Exakt chans att en rad inte har så många som len lika i följd.
local function RowWithout(len)
	local run = {} -- run[s][k]: raden slutar med k av symbol s
	for s, symbol in ipairs(C.SYMBOLS) do run[s] = { symbol[3] / WEIGHT } end
	for _ = 2, C.REELS do
		local all, new = 0, {}
		for _, list in ipairs(run) do for _, p in ipairs(list) do all = all + p end end
		for s, list in ipairs(run) do
			local p, same = C.SYMBOLS[s][3] / WEIGHT, 0
			for _, q in ipairs(list) do same = same + q end
			new[s] = { (all - same) * p }
			for k = 1, math.min(#list, len - 2) do new[s][k + 1] = list[k] * p end
		end
		run = new
	end
	local all = 0
	for _, list in ipairs(run) do for _, p in ipairs(list) do all = all + p end end
	return all
end

-- Exakta odds för ett snurr: chansen (0-1) att få minst len i följd någonstans.
function C.Odds(len) return 1 - RowWithout(len) ^ C.ROWS end

-- De som spricker försvinner, resten faller ned och nytt fylls på uppifrån.
-- Ger nya planen och hur många rader varje ruta föll, eller nil om godiset tog slut.
local function Tumble(board, wins, take)
	local gone, new, fall = {}, {}, {}
	for _, w in ipairs(wins) do
		for col = w.from, w.from + w.len - 1 do gone[(w.row - 1) * C.REELS + col] = true end
	end
	for col = 1, C.REELS do
		local to = C.ROWS
		for row = C.ROWS, 1, -1 do
			local i = (row - 1) * C.REELS + col
			if not gone[i] then
				local k = (to - 1) * C.REELS + col
				new[k], fall[k] = board[i], to - row
				to = to - 1
			end
		end
		for row = to, 1, -1 do
			local k = (row - 1) * C.REELS + col
			new[k], fall[k] = take(), to
			if not new[k] then return nil end
		end
	end
	return new, fall
end

-- Spelar ett helt snurr. take() ger nästa godis: slump hos värden, mottagen lista hos de andra.
-- steps: en per plan i kedjan, { board, fall, wins, pop }. cells: allt godis i den ordning det drogs.
function C.Play(take)
	local cells, board, fall = {}, {}, nil
	local function Take()
		local symbol = take()
		cells[#cells + 1] = symbol
		return symbol
	end
	for i = 1, C.REELS * C.ROWS do
		board[i] = Take()
		if not board[i] then return nil end
	end
	local play = { board = board, cells = cells, steps = {}, wins = {}, points = 0 }
	while true do
		local _, wins = C.Evaluate(board)
		local big, count = {}, 0
		for _, w in ipairs(wins) do
			if w.len >= 3 then
				big[#big + 1] = w
				count = count + w.len
			end
		end
		local pop = count > 0 and #cells - C.REELS * C.ROWS + count <= C.MAX_NEW
		if pop then wins = big end
		play.steps[#play.steps + 1] = { board = board, fall = fall, wins = wins, pop = pop }
		for _, w in ipairs(wins) do
			play.wins[#play.wins + 1] = w
			play.points = play.points + w.points
		end
		if not pop then break end
		board, fall = Tumble(board, wins, Take)
		if not board then return nil end
	end
	if #play.wins == 0 then play.points = C.NONE end
	return play
end

function C.Total(seat)
	local sum = 0
	for _, p in ipairs(seat.spins) do sum = sum + p end
	return sum
end

-- bank: platsen som är bank, eller 0 utan bank. Banken betalar inget buy in.
function C.Payers(count, bank) return count - (bank > 0 and 1 or 0) end
function C.Need(bank) return bank > 0 and 3 or 2 end
function C.Pot(e) return e.stake * C.Payers(#e.seats, e.bank) end

-- Nästa på tur: den som är kvar och har snurrat minst.
local function Next(e)
	local pick
	for i, seat in ipairs(e.seats) do
		if i ~= e.bank and not seat.out and #seat.spins < e.limit
			and (not pick or #seat.spins < #e.seats[pick].spins) then
			pick = i
		end
	end
	return pick
end

-- credits: vad var och en vunnit hittills, 0 från början.
function C.New(credits, bank, stake, random)
	local e = { n = 0, ev = "s", phase = "t", bank = bank, stake = stake, limit = C.SPINS, seats = {}, random = random }
	for i, have in ipairs(credits) do e.seats[i] = { credits = have, spins = {}, out = false } end
	e.turn = Next(e)
	return e
end

function C.Spin(e, i)
	if e.phase ~= "t" or e.turn ~= i then return false end
	local last = C.Play(function() return C.Draw(e.random) end)
	last.seat = i
	local spins = e.seats[i].spins
	spins[#spins + 1] = last.points
	e.last, e.ev = last, "p"

	local turn = Next(e)
	if not turn then
		local best, tied = -1, {}
		for k, seat in ipairs(e.seats) do
			if k ~= e.bank and not seat.out then
				local total = C.Total(seat)
				if total > best then best, tied = total, {} end
				if total == best then tied[#tied + 1] = k end
			end
		end
		if #tied > 1 then
			for _, seat in ipairs(e.seats) do seat.out = true end
			for _, k in ipairs(tied) do e.seats[k].out = false end
			e.limit = e.limit + 1
			turn = Next(e)
		else
			e.phase, turn = "b", tied[1]
		end
	end
	e.turn = turn
	return true
end

-- Potten går till vinnaren. Utan bank gör värden det, med plats 0.
function C.Pay(e, i)
	if e.phase ~= "b" or i ~= e.bank then return false end
	e.seats[e.turn].credits = e.seats[e.turn].credits + C.Pot(e)
	e.phase, e.ev = "d", "w"
	return true
end

-- Meddelanden får vara högst 255 tecken. Därför skrivs poäng (delat med 5) och
-- godis (två per tecken) med siffror och bokstäver.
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
	for i = 1, #cells, 2 do out[#out + 1] = Short((cells[i] - 1) * 6 + (cells[i + 1] or 1) - 1) end
	return table.concat(out)
end
local function Unpack(text)
	local cells = {}
	for char in text:gmatch(".") do
		local n = tonumber(char, 36)
		cells[#cells + 1] = math.floor(n / 6) + 1
		cells[#cells + 1] = n % 6 + 1
	end
	return cells
end

function C.Encode(e)
	local last = e.last and e.last.seat .. "." .. Pack(e.last.cells) or "0"
	local parts = { e.n, e.ev, e.phase, e.turn, e.bank, e.stake, e.limit, last }
	for _, seat in ipairs(e.seats) do
		local spins = {}
		for i, points in ipairs(seat.spins) do spins[i] = Short(points / 5) end
		parts[#parts + 1] = seat.credits .. ":" .. (seat.out and 1 or 0) .. ":" .. table.concat(spins, "-")
	end
	return table.concat(parts, "/")
end

function C.Decode(text)
	local p = {}
	for part in text:gmatch("[^/]+") do p[#p + 1] = part end
	local v = { n = tonumber(p[1]), ev = p[2], phase = p[3], turn = tonumber(p[4]), bank = tonumber(p[5]),
		stake = tonumber(p[6]), limit = tonumber(p[7]), seats = {} }
	if not (v.n and v.turn and v.bank and v.stake and v.limit and p[8]) then return nil end
	if not (v.phase == "t" or v.phase == "b" or v.phase == "d") then return nil end
	for i = 9, #p do
		local credits, out, list = p[i]:match("^(%d+):(%d):([%da-z%-]*)$")
		if not credits then return nil end
		local seat = { credits = tonumber(credits), out = out == "1", spins = {} }
		for number in list:gmatch("[%da-z]+") do seat.spins[#seat.spins + 1] = tonumber(number, 36) * 5 end
		v.seats[#v.seats + 1] = seat
	end
	if not v.seats[v.turn] or not (v.bank == 0 or v.seats[v.bank]) then return nil end
	-- Kedjan spelas upp på nytt här, så att alla ser samma vinster.
	local seat, packed = p[8]:match("^(%d)%.([%da-z]+)$")
	if seat then
		local cells, at = Unpack(packed), 0
		v.last = C.Play(function()
			at = at + 1
			return cells[at]
		end)
		if not v.last or not v.seats[tonumber(seat)] or #cells - at > 1 then return nil end
		v.last.seat = tonumber(seat)
	end
	return v
end
