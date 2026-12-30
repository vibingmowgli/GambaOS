-- Death Roll: reglerna, utan WoW-kod.
-- Man slår 1 till den förras tal. Den som slår 1 är ute, och resten börjar om från
-- starttalet. Sist kvar vinner potten. Vem som börjar lottas, så alla har samma odds.
local _, AB = ...

local D = {}
AB.Death = D

D.MAX_SEATS = 5
D.MAX_BUYIN = 999999
D.STARTS = { 100, 1000, 10000 }
local HISTORY = 8 -- så många slag visas, och får plats i ett meddelande

-- random(n) ger ett heltal 1 till n, alla lika troliga.
function D.New(count, start, stake, random)
	local e = { n = 0, ev = "s", phase = "t", start = start, max = start, stake = stake, round = 1,
		turn = random(count), seats = {}, history = {}, random = random }
	for i = 1, count do e.seats[i] = { out = false, roll = 0 } end
	return e
end

function D.Pot(e) return e.stake * #e.seats end

function D.Alive(e)
	local count = 0
	for _, seat in ipairs(e.seats) do
		if not seat.out then count = count + 1 end
	end
	return count
end

local function Next(e)
	repeat e.turn = e.turn % #e.seats + 1 until not e.seats[e.turn].out
end

-- Fas t: någon ska slå. Fas d: spelet är slut och turn är vinnaren.
function D.Roll(e, i)
	if e.phase ~= "t" or e.turn ~= i then return false end
	local value, seat = e.random(e.max), e.seats[i]
	table.insert(e.history, 1, { seat = i, value = value, max = e.max })
	e.history[HISTORY + 1] = nil
	e.ev, e.max, seat.roll = "r", value, value
	Next(e)
	if value == 1 then
		seat.out = true
		if D.Alive(e) == 1 then
			if e.seats[e.turn].out then Next(e) end
			e.phase = "d"
		else
			e.round, e.max = e.round + 1, e.start
		end
	end
	return true
end

function D.Encode(e)
	local seats, history = {}, {}
	for i, s in ipairs(e.seats) do seats[i] = (s.out and "x" or "a") .. s.roll end
	for i, h in ipairs(e.history) do history[i] = h.seat .. "-" .. h.value .. "-" .. h.max end
	return table.concat({ e.n, e.ev, e.phase, e.turn, e.max, e.start, e.stake, e.round,
		table.concat(seats, ","), table.concat(history, ",") }, ":")
end

-- Ger läget, eller nil om texten inte går att lita på.
function D.Decode(text)
	local n, ev, phase, turn, max, start, stake, round, seats, history =
		text:match("^(%d+):([sr]):([td]):(%d+):(%d+):(%d+):(%d+):(%d+):([ax%d,]+):([%d,%-]*)$")
	if not n then return nil end
	local e = { n = tonumber(n), ev = ev, phase = phase, turn = tonumber(turn), max = tonumber(max),
		start = tonumber(start), stake = tonumber(stake), round = tonumber(round), seats = {}, history = {} }
	for out, roll in seats:gmatch("([ax])(%d+)") do
		e.seats[#e.seats + 1] = { out = out == "x", roll = tonumber(roll) }
	end
	for seat, value, top in history:gmatch("(%d+)%-(%d+)%-(%d+)") do
		seat = tonumber(seat)
		if not e.seats[seat] then return nil end
		e.history[#e.history + 1] = { seat = seat, value = tonumber(value), max = tonumber(top) }
	end
	if not e.seats[e.turn] or ev == "r" and not e.history[1] then return nil end
	e.last = ev == "r" and e.history[1] or nil
	return e
end
