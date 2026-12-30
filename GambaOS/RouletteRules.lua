-- Scholomance Roulette: reglerna. Ingen WoW-kod här, så att de går att testa för sig.
-- Alla får 100 nya marker varje snurr och satsar samtidigt i hemlighet. Det som kommer tillbaka är poäng.
-- Efter fem snurr tar den som har mest hela potten. Det femte räknas dubbelt. Lika: ett snurr till för dem.
local _, AB = ...

local C = { MAX_SEATS = 5, MAX_BUYIN = 999999, SPINS = 5, CHIPS = 100, STEP = 5, MAX_SPOTS = 10 }
AB.Roulette = C

-- Europeiskt hjul: fickorna medurs, med början vid nollan.
C.ORDER = { 0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10, 5, 24, 16, 33, 1, 20, 14, 31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26 }
C.PLACE = {} -- [nummer] = plats på hjulet, 0 till 36
for i, n in ipairs(C.ORDER) do C.PLACE[n] = i - 1 end
C.RED = {}
for _, n in ipairs({ 1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36 }) do C.RED[n] = true end

-- Rutorna: 0-36 är numren, resten täcker flera.
C.NAMES = { [37] = "Column 3", [38] = "Column 2", [39] = "Column 1", [40] = "1st 12", [41] = "2nd 12", [42] = "3rd 12",
	[43] = "1-18", [44] = "Even", [45] = "Red", [46] = "Black", [47] = "Odd", [48] = "19-36" }
C.LAST = 48
function C.Covers(spot, n)
	if spot <= 36 then return spot == n end
	if n == 0 then return false end
	if spot <= 39 then return n % 3 == (40 - spot) % 3 end -- 37: 3, 6, 9...  39: 1, 4, 7...
	if spot <= 42 then return math.ceil(n / 12) == spot - 39 end
	if spot == 43 then return n <= 18 end
	if spot == 44 then return n % 2 == 0 end
	if spot == 45 then return C.RED[n] == true end
	if spot == 46 then return not C.RED[n] end
	if spot == 47 then return n % 2 == 1 end
	return n >= 19
end
-- Så många gånger insatsen kommer tillbaka: 36 delat med antalet nummer. Alla rutor ger alltså lika mycket i längden.
function C.Pays(spot) return spot <= 36 and 36 or spot <= 42 and 3 or 2 end

function C.Color(n) return n == 0 and "green" or C.RED[n] and "red" or "black" end

-- bets: { [ruta] = marker }
function C.Sum(bets)
	local sum = 0
	for _, amount in pairs(bets) do sum = sum + amount end
	return sum
end
function C.Return(bets, n)
	local sum = 0
	for spot, amount in pairs(bets) do
		if C.Covers(spot, n) then sum = sum + amount * C.Pays(spot) end
	end
	return sum
end

-- Satsningen som text: två tecken per ruta, vilken ruta och hur många steg om fem marker.
local CHARS = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
local function Char(n) return CHARS:sub(n + 1, n + 1) end
local function Num(char) return (CHARS:find(char, 1, true) or 0) - 1 end
function C.Pack(bets)
	local parts = {}
	for spot = 0, C.LAST do
		if bets[spot] then parts[#parts + 1] = Char(spot) .. Char(bets[spot] / C.STEP) end
	end
	return table.concat(parts)
end
-- Ger satsningen, eller nil om den bryter mot reglerna.
function C.Unpack(text)
	if type(text) ~= "string" or #text == 0 or #text % 2 ~= 0 or #text > C.MAX_SPOTS * 2 or text:find("%W") then return nil end
	local bets = {}
	for a, b in text:gmatch("(.)(.)") do
		local spot, amount = Num(a), Num(b) * C.STEP
		if spot > C.LAST or amount <= 0 or bets[spot] then return nil end
		bets[spot] = amount
	end
	return C.Sum(bets) == C.CHIPS and bets or nil
end

function C.New(count, stake, random)
	local e = { n = 0, ev = "s", phase = "b", turn = 1, stake = stake, limit = C.SPINS, hist = {}, seats = {}, random = random }
	for i = 1, count do e.seats[i] = { total = 0 } end
	return e
end
function C.Pot(e) return e.stake * #e.seats end
-- Vilket snurr det satsas på, och hur mycket det snurret är värt.
function C.Spin(e) return #e.hist + 1 end
function C.Times(spin) return spin == C.SPINS and 2 or 1 end

-- Vad en plats fick i det senaste snurret.
function C.Gain(e, i)
	if not e.last or not e.last[i] then return 0 end
	return C.Return(e.last[i], e.hist[#e.hist]) * C.Times(#e.hist)
end

-- Alla har låst, eller tiden är ute. Först nu öppnas satsningarna (e.open), och kulan rullar.
function C.Roll(e)
	if e.phase ~= "b" then return false end
	for i, seat in ipairs(e.seats) do
		if not seat.out then
			seat.bets = seat.locked and C.Unpack(e.open[i]) or e.bots[i] and C.BotBets(e.random) or C.Complete({}, e.random)
		end
	end
	local n, last = e.random(0, 36), {}
	e.hist[#e.hist + 1] = n
	for i, seat in ipairs(e.seats) do
		last[i] = not seat.out and seat.bets or false
		seat.bets, seat.locked, seat.seal = nil, nil, nil
	end
	e.last, e.ev = last, "r"
	local best, count, first = -1, 0, 1
	for i, seat in ipairs(e.seats) do
		seat.total = seat.total + C.Gain(e, i)
		if not seat.out then
			if seat.total > best then best, count, first = seat.total, 0, i end
			if seat.total == best then count = count + 1 end
		end
	end
	if #e.hist < e.limit then return true end
	if count == 1 then
		e.phase, e.turn = "d", first
		return true
	end
	e.limit = e.limit + 1 -- lika: de som delar ledningen snurrar igen
	for _, seat in ipairs(e.seats) do seat.out = seat.out or seat.total < best end
	return true
end

-- En spelare låser sin satsning. Bara fingeravtrycket (seal) syns för de andra. Svarar om det gick.
function C.Lock(e, i, spin, seal)
	local seat = e.seats[i]
	if e.phase ~= "b" or not seat or seat.out or seat.locked or spin ~= C.Spin(e) or not seal then return false end
	seat.locked, seat.seal, e.ev = true, seal, "l"
	return true
end

-- Allt som behövs för att spela vidare, även fingeravtrycken.
function C.Save(e)
	local seals = {}
	for i, seat in ipairs(e.seats) do seals[i] = seat.seal or "-" end
	return C.Encode(e) .. "|" .. table.concat(seals, ",")
end
function C.Load(text)
	local view, seals = text:match("^(.-)|(.*)$")
	local e, i = view and C.Decode(view), 0
	if not e then return nil end
	for seal in seals:gmatch("[^,]+") do
		i = i + 1
		e.seats[i].seal = seal ~= "-" and seal or nil
	end
	return e
end

-- Bottarna: några vanliga sätt att spela. Alla ger samma sak i längden.
local STYLES = { { 100 }, { 50, 50 }, { 50, 25, 25 }, { 25, 25, 25, 25 }, { 50, 10, 10, 10, 10, 10 } }
function C.BotBets(random)
	local bets, wild = {}, random(1, 3)
	for _, amount in ipairs(STYLES[random(1, #STYLES)]) do
		local spot
		repeat spot = (wild == 1 and amount <= 25) and random(0, 36) or random(37, C.LAST) until not bets[spot]
		bets[spot] = amount
	end
	return bets
end
-- Den som inte hinner: det som är kvar läggs på rött eller svart.
function C.Complete(bets, random)
	local left = C.CHIPS - C.Sum(bets)
	if left > 0 then
		local spot = random(45, 46)
		if not bets[spot] then
			local count = 0
			for _ in pairs(bets) do count = count + 1 end
			if count >= C.MAX_SPOTS then for other in pairs(bets) do spot = other break end end
		end
		bets[spot] = (bets[spot] or 0) + left
	end
	return bets
end

-- Vad de andra har satsat finns aldrig med förrän kulan rullar. Bara vem som har låst.
function C.Encode(e)
	local hist, seats, last = {}, {}, {}
	for i, n in ipairs(e.hist) do hist[i] = Char(n) end
	for i, seat in ipairs(e.seats) do
		seats[i] = (seat.out and "x" or seat.locked and "l" or "o") .. seat.total
		last[i] = e.last and e.last[i] and C.Pack(e.last[i]) or ""
	end
	return table.concat({ e.n, e.ev, e.phase, e.turn, e.stake, e.limit, table.concat(hist), table.concat(seats, ","), table.concat(last, ",") }, ":")
end

-- Ger läget, eller nil om texten inte går att lita på.
function C.Decode(text)
	local n, ev, phase, turn, stake, limit, hist, seats, last =
		text:match("^(%d+):([slr]):([bd]):(%d+):(%d+):(%d+):(%w*):([olx%d,]+):([%w,]*)$")
	if not n then return nil end
	local e = { n = tonumber(n), ev = ev, phase = phase, turn = tonumber(turn), stake = tonumber(stake), limit = tonumber(limit), hist = {}, seats = {} }
	for char in hist:gmatch(".") do
		local number = Num(char)
		if number > 36 then return nil end
		e.hist[#e.hist + 1] = number
	end
	for state, total in seats:gmatch("([olx])(%d+)") do
		e.seats[#e.seats + 1] = { out = state == "x" or nil, locked = state == "l" or nil, total = tonumber(total) }
	end
	if #e.hist > 0 then
		e.last = {}
		for part in (last .. ","):gmatch("([^,]*),") do
			local bets = part ~= "" and C.Unpack(part)
			if bets == nil then return nil end
			e.last[#e.last + 1] = bets
		end
		if #e.last ~= #e.seats then return nil end
	elseif ev == "r" then
		return nil
	end
	if not e.seats[e.turn] or #e.seats > C.MAX_SEATS or #e.hist > e.limit or phase == "b" and #e.hist == e.limit then return nil end
	return e
end
