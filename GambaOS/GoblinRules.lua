-- Greedy Goblin: reglerna. Ingen WoW-kod här, så att de kan testas fristående.
-- Värden (den som startar spelet) kör reglerna och skickar läget till de andra.
local _, AB = ...

local R = {}
AB.Goblin = R

R.MAX_SEATS = 5
R.JACKPOT = 7 -- så här många olika föremål ger jackpot och avslutar rundan
R.BONUS = 15

-- Föremål n är värt n poäng och finns i n exemplar: dyrt är alltså farligt.
R.ITEMS = {
	{ "Old Skull", "INV_Misc_Bone_HumanSkull_01" },
	{ "Linen Cloth", "INV_Fabric_Linen_01" },
	{ "Rusty Key", "INV_Misc_Key_03" },
	{ "Strange Herb", "INV_Misc_Herb_07" },
	{ "Odd Potion", "INV_Potion_51" },
	{ "Bent Hammer", "INV_Hammer_01" },
	{ "Dented Shield", "INV_Shield_04" },
	{ "Sharp Sword", "INV_Sword_04" },
	{ "Gold Ring", "INV_Jewelry_Ring_03" },
	{ "Big Emerald", "INV_Misc_Gem_Emerald_01" },
	{ "Huge Diamond", "INV_Misc_Gem_Diamond_01" },
	{ "Dragon Head", "INV_Misc_Head_Dragon_01" },
}
-- P = +5 poäng, D = dubblare, L = Lucky Charm, S = Steal, V = Shove, Z = Freeze
R.SPECIALS = { P = 3, D = 2, L = 3, S = 4, V = 4, Z = 3 }

-- Föremål skrivs som en hexsiffra, 1-c.
function R.Value(code) return code:find("^[1-9a-c]$") and tonumber(code, 16) or nil end

local function Has(seat, code) return seat.items:find(code, 1, true) ~= nil end

function R.Points(seat)
	if seat.status == "x" then return 0 end
	local sum = 0
	for code in seat.items:gmatch(".") do sum = sum + R.Value(code) end
	sum = sum * (1 + seat.double) + 5 * seat.plus
	if #seat.items >= R.JACKPOT then sum = sum + R.BONUS end
	return sum
end

-- Korten i fast ordning: 1-c och sedan specialkorten. Ett kort dras på måfå ur det som är kvar, först när det
-- behövs. Då finns ingen färdig hög som någon skulle kunna tjuvkika i.
local ORDER = "123456789abcPDLSVZ"
local function Sort(cards)
	table.sort(cards, function(a, b) return ORDER:find(a, 1, true) < ORDER:find(b, 1, true) end)
	return cards
end

local function Draw(s)
	if #s.deck == 0 then s.deck, s.discard = Sort(s.discard), {} end
	return table.remove(s.deck, s.random(#s.deck))
end

local function Discard(s, code) s.discard[#s.discard + 1] = code end
local function Log(s, ...) s.ev[#s.ev + 1] = table.concat({ ... }) end

-- Status: a = med i rundan, k = säkrat, z = fryst (också säkrat), x = sprängd.
-- Fas: t = någons tur, p = väljer måltavla, r = rundan slut, d = spelet slut.
function R.New(count, target, random)
	local s = { n = 0, round = 0, turn = 1, phase = "t", pending = "", target = target,
		random = random, seats = {}, deck = {}, discard = {}, ev = {} }
	for i = 1, count do
		s.seats[i] = { total = 0, status = "a", items = "", plus = 0, double = 0, charm = 0 }
	end
	for v = 1, #R.ITEMS do
		for _ = 1, v do s.deck[#s.deck + 1] = ("%x"):format(v) end
	end
	for _, code in ipairs({ "P", "D", "L", "S", "V", "Z" }) do
		for _ = 1, R.SPECIALS[code] do s.deck[#s.deck + 1] = code end
	end
	s.first = random(count) -- det är en liten nackdel att börja, så det lottas
	R.StartRound(s)
	return s
end

function R.StartRound(s)
	for _, seat in ipairs(s.seats) do
		for code in seat.items:gmatch(".") do Discard(s, code) end
		for _ = 1, seat.plus do Discard(s, "P") end
		for _ = 1, seat.double do Discard(s, "D") end
		for _ = 1, seat.charm do Discard(s, "L") end
		seat.status, seat.items, seat.plus, seat.double, seat.charm = "a", "", 0, 0, 0
	end
	s.round = s.round + 1
	s.turn = (s.round + s.first - 2) % #s.seats + 1 -- alla får börja lika ofta
	s.phase, s.pending, s.ev = "t", "", { "r" }
end

local function EndRound(s)
	local best, winner = -1, nil
	for i, seat in ipairs(s.seats) do
		seat.total = seat.total + R.Points(seat)
		if seat.total > best then
			best, winner = seat.total, i
		elseif seat.total == best then
			winner = nil -- oavgjort: spela en runda till
		end
	end
	s.phase, s.pending = "r", ""
	if best >= s.target and winner then
		s.phase, s.turn = "d", winner
		Log(s, "w", winner)
	end
end

local function Playing(s) return s.phase == "t" or s.phase == "p" end

local function Advance(s)
	if not Playing(s) then return end
	s.phase, s.pending = "t", ""
	for step = 1, #s.seats do
		local i = (s.turn + step - 1) % #s.seats + 1
		if s.seats[i].status == "a" then
			s.turn = i
			return
		end
	end
	EndRound(s)
end

local function GiveItem(s, i, code)
	local seat = s.seats[i]
	if not Has(seat, code) then
		seat.items = seat.items .. code
		if #seat.items >= R.JACKPOT then
			Log(s, "j", i)
			EndRound(s)
		end
	elseif seat.charm > 0 then
		seat.charm = 0
		Discard(s, "L")
		Discard(s, code)
		Log(s, "c", i, code)
	else
		seat.status = "x"
		Discard(s, code)
		Log(s, "b", i, code)
	end
end

-- Kort som inte kräver ett val. Returnerar false för sabotagekort.
local function Take(s, i, code)
	local seat = s.seats[i]
	if R.Value(code) then
		if not Has(seat, code) then Log(s, "g", i, code) end
		GiveItem(s, i, code)
	elseif code == "P" then
		seat.plus = seat.plus + 1
		Log(s, "p", i)
	elseif code == "D" then
		seat.double = seat.double + 1
		Log(s, "d", i)
	elseif code == "L" then
		if seat.charm > 0 then Discard(s, code) else seat.charm = 1 end
		Log(s, "l", i)
	else
		return false
	end
	return true
end

-- Det dyraste föremålet som `i` kan stjäla utan att själv få en dubblett.
local function Loot(s, i, target)
	local best
	for code in s.seats[target].items:gmatch(".") do
		if not Has(s.seats[i], code) and (not best or R.Value(code) > R.Value(best)) then best = code end
	end
	return best
end

function R.Targets(s, i, code)
	local list = {}
	for t, seat in ipairs(s.seats) do
		if t ~= i and seat.status == "a" and (code ~= "S" or Loot(s, i, t)) then list[#list + 1] = t end
	end
	return list
end

local function Play(s, i, code, target)
	Discard(s, code)
	Log(s, code, i, target)
	local victim = s.seats[target]
	if code == "S" then
		local item = Loot(s, i, target)
		victim.items = victim.items:gsub(item, "", 1)
		s.ev[#s.ev] = s.ev[#s.ev] .. item
		GiveItem(s, i, item)
	elseif code == "Z" then
		victim.status = "z"
	else
		for _ = 1, 2 do
			if not Playing(s) or victim.status ~= "a" then break end
			local card = Draw(s)
			if not Take(s, target, card) then
				Discard(s, card)
				Log(s, "n", target, card)
			end
		end
	end
	Advance(s)
end

function R.Grab(s, i)
	if s.phase ~= "t" or s.turn ~= i then return false end
	s.ev = {}
	local code = Draw(s)
	if Take(s, i, code) then
		Advance(s)
		return true
	end
	local targets = R.Targets(s, i, code)
	if #targets == 0 then
		Discard(s, code)
		Log(s, "n", i, code)
		Advance(s)
	elseif #targets == 1 then
		Play(s, i, code, targets[1])
	else
		s.phase, s.pending = "p", code
		Log(s, "q", i, code)
	end
	return true
end

function R.Pick(s, i, target)
	if s.phase ~= "p" or s.turn ~= i then return false end
	for _, t in ipairs(R.Targets(s, i, s.pending)) do
		if t == target then
			s.ev = {}
			Play(s, i, s.pending, target)
			return true
		end
	end
	return false
end

function R.CanBank(seat) return R.Points(seat) > 0 end

function R.Bank(s, i)
	if s.phase ~= "t" or s.turn ~= i or not R.CanBank(s.seats[i]) then return false end
	s.seats[i].status = "k"
	s.ev = {}
	Log(s, "k", i)
	Advance(s)
	return true
end

-- Ungefärlig risk (0-1) att nästa kort spränger säcken, utifrån det som syns.
function R.Risk(s, i)
	local seat = s.seats[i]
	if seat.charm > 0 then return 0 end
	local left, bad = 0, 0
	for _, n in pairs(R.SPECIALS) do left = left + n end
	for v = 1, #R.ITEMS do
		local code, n = ("%x"):format(v), v
		for _, other in ipairs(s.seats) do
			if Has(other, code) then n = n - 1 end
		end
		left = left + n
		if Has(seat, code) then bad = bad + n end
	end
	return bad / left
end

function R.BotGrabs(s, i)
	local seat = s.seats[i]
	if not R.CanBank(seat) then return true end
	local risk, points = R.Risk(s, i), R.Points(seat)
	local greed = 6 + s.random(6) -- ojämnt humör, annars blir de förutsägbara
	return risk * points < (1 - risk) * greed
end

function R.BotTarget(s, i)
	local best, bestScore = {}, nil
	for _, t in ipairs(R.Targets(s, i, s.pending)) do
		local score
		if s.pending == "S" then
			score = R.Value(Loot(s, i, t))
		elseif s.pending == "V" then
			score = R.Risk(s, t) * R.Points(s.seats[t])
		else
			score = -R.Points(s.seats[t]) -- frys den som har minst att säkra
		end
		if not bestScore or score > bestScore then best, bestScore = {}, score end
		if score == bestScore then best[#best + 1] = t end
	end
	return best[s.random(#best)] -- lika bra: lotta, så att ingen plats råkar ut för det oftare
end

-- Draget för en bot, eller för den som inte hinner välja.
function R.Auto(s, i, bot)
	if s.turn ~= i then return false end
	if s.phase == "p" then return R.Pick(s, i, R.BotTarget(s, i)) end
	if bot and R.BotGrabs(s, i) or not R.CanBank(s.seats[i]) then return R.Grab(s, i) end
	return R.Bank(s, i)
end

-- Allt som behövs för att spela vidare, även det som inte syns på bordet.
function R.Save(s) return table.concat({ R.Encode(s), s.target, s.first, table.concat(s.deck), table.concat(s.discard) }, "|") end
function R.Load(text)
	local view, target, first, deck, discard = text:match("^([^|]*)|(%d+)|(%d+)|(%w*)|(%w*)$")
	local s = view and R.Decode(view)
	if not s then return nil end
	s.target, s.first, s.deck, s.discard = tonumber(target), tonumber(first), {}, {}
	for code in deck:gmatch(".") do s.deck[#s.deck + 1] = code end
	for code in discard:gmatch(".") do s.discard[#s.discard + 1] = code end
	return s
end

-- Läget som text, kort nog för ett addon-meddelande (max 255 tecken).
function R.Encode(s)
	local seats = {}
	for i, p in ipairs(s.seats) do
		seats[i] = table.concat({ p.total, p.status, p.items, p.plus, p.double, p.charm }, ":")
	end
	return table.concat({ s.n, s.round, s.turn, s.phase, s.pending,
		table.concat(seats, ","), table.concat(s.ev, ".") }, "/")
end

function R.Decode(text)
	local n, round, turn, phase, pending, seats, ev =
		text:match("^(%d+)/(%d+)/(%d+)/([tprd])/([SVZ]?)/([^/]+)/([%w%.]*)$")
	if not n then return nil end
	local s = { n = tonumber(n), round = tonumber(round), turn = tonumber(turn),
		phase = phase, pending = pending, seats = {}, ev = {} }
	for part in seats:gmatch("[^,]+") do
		local total, status, items, plus, double, charm = part:match("^(%d+):([akzx]):([1-9a-c]*):(%d+):(%d+):(%d+)$")
		if not total then return nil end
		s.seats[#s.seats + 1] = { total = tonumber(total), status = status, items = items,
			plus = tonumber(plus), double = tonumber(double), charm = tonumber(charm) }
	end
	if not s.seats[s.turn] or #s.seats > R.MAX_SEATS then return nil end
	for token in ev:gmatch("[^%.]+") do s.ev[#s.ev + 1] = token end
	return s
end
