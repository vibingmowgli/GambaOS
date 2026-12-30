-- Booty Bay Blackjack: reglerna. Ingen WoW-kod här, så att de går att testa för sig.
-- Plats 1 är huset, plats 2-5 spelar mot det. Huset väljer inget: det delar ut det spelarna valt och
-- drar egna kort till 17. Vanliga kasinoregler, så husets fördel är den riktiga (C.EDGE).
-- Alla summor (net, gain) är i halva guld, för att blackjack 3:2 alltid ska gå jämnt ut.
local _, AB = ...

local C = { MAX_SEATS = 5, MAX_BET = 99999, MAX_BANK = 9999999, DECKS = 6, WORST = 4, EDGE = 0.65 }
AB.Blackjack = C

-- Kort: 0-51. Valören är 0 (ess) till 12 (kung), färgen 0-3.
function C.Rank(card) return card % 13 end
function C.Points(card) return math.min(10, card % 13 + 1) end -- ess räknas som 1 här

-- Handens summa, och om ett ess räknas som 11.
function C.Value(cards)
	local sum, ace = 0, false
	for _, card in ipairs(cards) do
		if card >= 0 then
			sum = sum + C.Points(card)
			ace = ace or C.Rank(card) == 0
		end
	end
	if ace and sum <= 11 then return sum + 10, true end
	return sum, false
end
local function Natural(cards) return #cards == 2 and C.Value(cards) == 21 end
-- 21 på två kort efter en split är ingen blackjack.
function C.IsBlackjack(seat, hand) return #seat.hands == 1 and Natural(hand.cards) end

function C.New(count, bank, min, max, random)
	local e = { n = 0, ev = "s", phase = "b", turn = 1, hand = 1, count = 1, start = 0, bank = bank, min = min, max = max, dealer = {}, seats = {}, random = random }
	for i = 1, count do e.seats[i] = { net = 0, gain = 0, hands = {} } end
	return e
end

-- Vad som är kvar i banken, i halva guld. Vinster dras och förluster läggs till efter varje hand.
function C.Bank(e) return e.bank * 2 + e.seats[1].net end
local function Active(e)
	local count = 0
	for i = 2, #e.seats do if not e.seats[i].out and not e.seats[i].left then count = count + 1 end end
	return count
end
-- Högsta satsningen just nu. Banken ska alltid räcka, även om alla splittar, dubblar båda och vinner.
function C.CapFor(bank, max, players) return math.min(max, math.floor(bank / (C.WORST * math.max(1, players)))) end
-- Vad som räcker för en vanlig kväll, omkring 20 rundor. Mätt med spelets egen kod: en hand svänger 1,15 satsningar, och
-- händerna vid samma bord följs delvis åt. Räcker minst 9 gånger av 10 om alla satsar högst, oftare annars.
-- 100g räcker mot fyra spelare med 1-5g.
local function Swing(players) return 5.2 * math.sqrt(1.32 * players + 0.41 * players * (players - 1)) end
function C.Steady(min, max, players) return math.ceil(C.WORST * players * min + max * Swing(players)) end
-- Satsningarna som banken räcker till: lägsta och högsta. nil om den är för liten för alla satsningar.
function C.Calm(bank, min, max, players)
	min = math.min(min, math.max(1, math.floor(bank / 100)))
	max = math.min(max, math.floor((bank - C.WORST * players * min) / Swing(players)))
	if max >= min then return min, max end
end
function C.Cap(e) return C.CapFor(C.Bank(e) / 2, e.max, Active(e)) end

-- Husets dolda kort finns inte på riktigt förrän det vänds, för då skulle någon kunna räkna ut det.
-- Alla kort dras ändå med exakt de odds de hade haft om det legat där från början:
-- har huset tittat och inte har blackjack är det dolda kortet lika troligt vilket som helst av de som inte ger
-- blackjack, och varje annat kort dras ur det som blir över.
-- Svarar med hur många som är kvar av varje kort.
local function Left(e)
	local left = {}
	for card = 0, 51 do left[card] = C.DECKS end
	local function Use(cards)
		for _, card in ipairs(cards) do if card >= 0 then left[card] = left[card] - 1 end end
	end
	Use(e.dealer)
	for i = 2, #e.seats do for _, hand in ipairs(e.seats[i].hands) do Use(hand.cards) end end
	return left
end
-- Ger kortet huset blackjack tillsammans med det som syns?
local function Blocks(e, card) return e.dealer[1] ~= nil and Natural({ e.dealer[1], card }) end
-- Ett kort på måfå, där weight(card) säger hur troligt ett sådant kort är.
local function Pick(e, left, weight)
	local sum = 0
	for card = 0, 51 do sum = sum + left[card] * weight(card) end
	local roll = e.random(sum)
	for card = 0, 51 do
		roll = roll - left[card] * weight(card)
		if roll <= 0 then return card end
	end
end
function C.Draw(e)
	local left = Left(e)
	if not e.hidden then return Pick(e, left, function() return 1 end) end
	local free = 0 -- de kort som kan vara det dolda
	for card = 0, 51 do if not Blocks(e, card) then free = free + left[card] end end
	return Pick(e, left, function(card) return Blocks(e, card) and free or free - 1 end)
end
-- Det dolda kortet, när det vänds.
function C.Hole(e, natural)
	return Pick(e, Left(e), function(card) return Blocks(e, card) == natural and 1 or 0 end)
end

---------------------------------------------------------------------------
-- Handens gång. Faser: b satsa, c huset delar ut, i försäkring, t en spelares tur, h huset utför valet,
-- r huset vänder och drar egna kort, e resultatet, d bordet är stängt
---------------------------------------------------------------------------
local function Finish(e, why)
	e.phase, e.ev, e.act, e.dealer = "d", why, nil, {}
	for _, seat in ipairs(e.seats) do seat.hands, seat.bet, seat.ins, seat.gain = {}, nil, nil, 0 end
end

-- Räknar ut vad varje spelare vunnit eller förlorat.
local function Settle(e)
	e.phase, e.ev, e.act = "e", "e", nil
	local total, natural = C.Value(e.dealer), Natural(e.dealer)
	local house = 0
	for i = 2, #e.seats do
		local seat, gain = e.seats[i], 0
		for _, hand in ipairs(seat.hands) do
			local value, stake = C.Value(hand.cards), seat.bet * hand.times * 2
			local mine = C.IsBlackjack(seat, hand)
			if value > 21 then gain = gain - stake
			elseif natural then gain = gain - (mine and 0 or stake)
			elseif mine then gain = gain + seat.bet * 3
			elseif total > 21 or value > total then gain = gain + stake
			elseif value < total then gain = gain - stake end
		end
		if seat.ins == "y" then gain = gain + (natural and seat.bet * 2 or -seat.bet) end -- halva insatsen, betalar 2:1
		seat.gain, seat.net, house = gain, seat.net + gain, house - gain
	end
	e.seats[1].gain, e.seats[1].net = house, e.seats[1].net + house
end

local function DealerDone(e)
	local total, soft = C.Value(e.dealer)
	return total > 17 or total == 17 and not soft
end

-- Alla spelare är klara. Har alla spruckit är det slut direkt.
local function House(e)
	e.turn, e.hand = 1, 1
	for i = 2, #e.seats do
		for _, hand in ipairs(e.seats[i].hands) do
			if C.Value(hand.cards) <= 21 then
				e.phase, e.act = "r", "F"
				return
			end
		end
	end
	e.dealer[2], e.hidden = C.Hole(e, false), nil
	Settle(e)
end

-- Nästa hand som behöver ett val.
local function Advance(e)
	for i = 2, #e.seats do
		local seat = e.seats[i]
		for k, hand in ipairs(seat.hands) do
			if not hand.done and (C.Value(hand.cards) >= 21 or seat.left) then hand.done = true end
			if not hand.done then
				e.phase, e.turn, e.hand, e.act = "t", i, k, nil
				return
			end
		end
	end
	House(e)
end

-- Huset tittar efter blackjack innan någon spelar.
local function Peek(e)
	local left, all, good = Left(e), 0, 0
	for card = 0, 51 do
		all = all + left[card]
		if Blocks(e, card) then good = good + left[card] end
	end
	if good > 0 and e.random(all) <= good then
		e.phase, e.turn, e.hand, e.act = "r", 1, 1, "B"
	else
		Advance(e)
	end
end

local function Betting(e)
	e.phase, e.turn, e.hand, e.act, e.dealer, e.hidden = "b", 1, 1, nil, {}, nil
	for i, seat in ipairs(e.seats) do
		seat.bet, seat.ins, seat.hands, seat.gain = nil, nil, {}, 0
		seat.out = seat.out or i > 1 and seat.left or nil
	end
end

local function BetsIn(e)
	local bets = 0
	for i = 2, #e.seats do
		local seat = e.seats[i]
		if not seat.out then
			if not seat.bet then return end
			if seat.bet > 0 then bets = bets + 1 end
		end
	end
	if bets > 0 then e.phase = "c" else Betting(e) end
end

-- amount 0: står över den här handen.
function C.Bet(e, i, count, amount)
	local seat = e.seats[i]
	if e.phase ~= "b" or i == 1 or not seat or seat.out or seat.bet or count ~= e.count or not amount or amount ~= math.floor(amount) then return false end
	if amount ~= 0 and (amount < e.min or amount > C.Cap(e)) then return false end
	seat.bet, e.ev = amount, "b"
	BetsIn(e)
	return true
end
-- Tiden är ute: de som inte satsat står över.
function C.CallBets(e)
	if e.phase ~= "b" then return false end
	e.ev = "b"
	for i = 2, #e.seats do if not e.seats[i].out and not e.seats[i].bet then e.seats[i].bet = 0 end end
	BetsIn(e)
	return true
end

function C.Insure(e, i, count, yes)
	local seat = e.seats[i]
	if e.phase ~= "i" or not seat or #seat.hands == 0 or seat.ins or count ~= e.count then return false end
	seat.ins, e.ev = yes and "y" or "n", "i"
	for k = 2, #e.seats do if #e.seats[k].hands > 0 and not e.seats[k].ins then return true end end
	Peek(e)
	return true
end
function C.CallInsurance(e)
	if e.phase ~= "i" then return false end
	for k = 2, #e.seats do if #e.seats[k].hands > 0 and not e.seats[k].ins then C.Insure(e, k, e.count, false) end end
	return true
end

-- Vilka val handen har.
function C.Can(e, i, act)
	if e.phase ~= "t" or e.turn ~= i then return false end
	local seat = e.seats[i]
	local cards = seat.hands[e.hand].cards
	if act == "H" or act == "S" then return true end
	if act == "D" then return #cards == 2 end
	return act == "P" and #cards == 2 and #seat.hands == 1 and C.Points(cards[1]) == C.Points(cards[2])
end
-- Spelaren väljer. Sedan ska huset göra det.
function C.Act(e, i, act)
	if not C.Can(e, i, act) then return false end
	e.phase, e.act, e.ev = "h", act, "a"
	return true
end

-- Huset klickar: delar ut, gör det spelaren valde, eller vänder och drar egna kort.
function C.Go(e)
	if e.phase == "c" then
		for _ = 1, 2 do
			for i = 2, #e.seats do
				local seat = e.seats[i]
				if (seat.bet or 0) > 0 then
					seat.hands[1] = seat.hands[1] or { cards = {}, times = 1 }
					table.insert(seat.hands[1].cards, C.Draw(e))
				end
			end
			e.dealer[#e.dealer + 1] = #e.dealer == 0 and C.Draw(e) or -1
		end
		e.hidden, e.ev = true, "d"
		if C.Rank(e.dealer[1]) == 0 then e.phase = "i" else Peek(e) end
		return true
	elseif e.phase == "h" then
		local seat = e.seats[e.turn]
		local hand, act = seat.hands[e.hand], e.act
		e.ev = "c"
		if act == "S" then
			hand.done = true
		elseif act == "P" then
			local second = { cards = { table.remove(hand.cards) }, times = 1 }
			seat.hands[2] = second
			table.insert(hand.cards, C.Draw(e))
			table.insert(second.cards, C.Draw(e))
			if C.Rank(hand.cards[1]) == 0 then hand.done, second.done = true, true end -- äss får ett kort var
		else
			table.insert(hand.cards, C.Draw(e))
			if act == "D" then hand.times, hand.done = 2, true end
		end
		Advance(e)
		return true
	elseif e.phase == "r" then
		if e.hidden then
			e.dealer[2], e.hidden = C.Hole(e, e.act == "B"), nil
			e.ev = "f"
			-- Mot bara blackjack behöver huset inga fler kort.
			local needs = false
			for i = 2, #e.seats do
				for _, hand in ipairs(e.seats[i].hands) do
					needs = needs or C.Value(hand.cards) <= 21 and not C.IsBlackjack(e.seats[i], hand)
				end
			end
			if e.act == "B" or not needs or DealerDone(e) then Settle(e) else e.act = "K" end
		else
			table.insert(e.dealer, C.Draw(e))
			e.ev = "k"
			if DealerDone(e) then Settle(e) end
		end
		return true
	end
	return false
end

-- Tiden är ute, eller en bot ska spela. Plats 0: det som väntar just nu går vidare.
function C.Auto(e, i, bot)
	if e.phase == "b" then
		if i == 0 then return C.CallBets(e) end
		return bot and C.Bet(e, i, e.count, C.BotBet(e))
	elseif e.phase == "i" then
		if i == 0 then return C.CallInsurance(e) end
		return bot and C.Insure(e, i, e.count, false)
	elseif e.phase == "t" then
		return i == e.turn and C.Act(e, i, bot and C.Best(e, i) or "S")
	elseif e.phase == "e" then
		return i == 0 and C.Next(e)
	end
	return i == 0 and C.Go(e)
end

-- Resultatet har visats: ny hand, eller så stänger bordet.
function C.Next(e)
	if e.phase ~= "e" then return false end
	e.count = e.count + 1
	Betting(e)
	e.ev = "n"
	if e.gone then Finish(e, "g") elseif Active(e) == 0 then Finish(e, "x") elseif C.Cap(e) < e.min then Finish(e, "o") end
	return true
end

-- Huset stänger bordet. Går bara när inga kort ligger ute.
function C.CanClose(e) return e.phase == "b" or e.phase == "c" or e.phase == "e" end
function C.Close(e)
	if not C.CanClose(e) then return false end
	Finish(e, "x")
	return true
end

-- Någon försvann. Handen spelas klart, och sedan är platsen tom. Försvann huset stänger bordet efter handen.
function C.Drop(e, i)
	if e.phase == "d" then return end
	if i == 1 then
		e.gone = true
		if e.phase == "b" or e.phase == "c" then Finish(e, "g") end
		return
	end
	local seat = e.seats[i]
	seat.left = true
	if e.phase == "b" then
		seat.out, seat.bet, e.ev = true, nil, "b"
		if Active(e) == 0 then Finish(e, "x") else BetsIn(e) end
	elseif e.phase == "i" and #seat.hands > 0 and not seat.ins then
		C.Insure(e, i, e.count, false)
	elseif e.phase == "t" and e.turn == i then
		e.ev = "c"
		Advance(e)
	end
end

---------------------------------------------------------------------------
-- Grundstrategin: det bästa valet i varje läge. Bottarna spelar så.
---------------------------------------------------------------------------
function C.Best(e, i)
	local seat = e.seats[i]
	local cards = seat.hands[e.hand].cards
	local up = C.Points(e.dealer[1])
	if up == 1 then up = 11 end
	local total, soft = C.Value(cards)
	local two = #cards == 2
	if C.Can(e, i, "P") then
		local p = C.Points(cards[1])
		if p == 1 or p == 8 or (p == 2 or p == 3 or p == 7) and up <= 7 or p == 6 and up <= 6 or p == 4 and (up == 5 or up == 6)
			or p == 9 and up <= 9 and up ~= 7 then return "P" end
	end
	if soft then
		if total >= 20 then return "S" end
		if total == 19 then return two and up == 6 and "D" or "S" end
		if total == 18 then return two and up <= 6 and "D" or up >= 9 and "H" or "S" end
		return two and up <= 6 and up >= (total == 17 and 3 or total >= 15 and 4 or 5) and "D" or "H"
	end
	if total >= 17 then return "S" end
	if total >= 13 then return up <= 6 and "S" or "H" end
	if total == 12 then return up >= 4 and up <= 6 and "S" or "H" end
	if two and (total == 11 or total == 10 and up < 10 or total == 9 and up >= 3 and up <= 6) then return "D" end
	return "H"
end
function C.BotBet(e)
	local cap = C.Cap(e)
	return math.floor(math.max(e.min, math.min(cap, e.min * e.random(1, 4))))
end

---------------------------------------------------------------------------
-- Läget som text. Husets dolda kort skickas aldrig, bara att det finns.
---------------------------------------------------------------------------
local CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
local function Pack(cards, hidden)
	local parts = {}
	for i, card in ipairs(cards) do parts[i] = hidden and i == 2 and "?" or CHARS:sub(card + 1, card + 1) end
	return table.concat(parts)
end
local function Unpack(text)
	local cards = {}
	for char in text:gmatch(".") do cards[#cards + 1] = char == "?" and -1 or CHARS:find(char, 1, true) - 1 end
	return cards
end

function C.Encode(e)
	local seats = {}
	for i, seat in ipairs(e.seats) do
		local hands = {}
		for k, hand in ipairs(seat.hands) do hands[k] = "/" .. Pack(hand.cards) .. hand.times .. (hand.done and "!" or "") end
		seats[i] = (seat.out and "x" or seat.left and "l" or "o") .. seat.net .. "b" .. (seat.bet or "") .. (seat.ins or "-") .. seat.gain .. table.concat(hands)
	end
	return table.concat({ e.n, e.ev, e.phase, e.turn, e.hand, e.act or "-", e.count, e.start, e.bank, e.min, e.max, e.gone and "g" or "-",
		Pack(e.dealer, e.hidden), table.concat(seats, ",") }, ":")
end

-- Ger läget, eller nil om texten inte går att lita på.
function C.Decode(text)
	local n, ev, phase, turn, hand, act, count, start, bank, min, max, gone, dealer, seats =
		text:match("^(%d+):([sbdiacfkengxo]):([bcithred]):(%d):(%d):([HSDPFBK%-]):(%d+):(%d+):(%d+):(%d+):(%d+):([g%-]):([%a?]*):([%w,/!%-]+)$")
	if not n then return nil end
	local e = { n = tonumber(n), ev = ev, phase = phase, turn = tonumber(turn), hand = tonumber(hand), act = act ~= "-" and act or nil, count = tonumber(count),
		start = tonumber(start), bank = tonumber(bank), min = tonumber(min), max = tonumber(max), gone = gone == "g" or nil, dealer = Unpack(dealer), seats = {} }
	e.hidden = e.dealer[2] == -1 or nil
	for part in seats:gmatch("[^,]+") do
		local state, net, bet, ins, gain, rest = part:match("^([oxl])(%-?%d+)b(%d*)([yn%-])(%-?%d+)(.*)$")
		if not state then return nil end
		local seat = { out = state == "x" or nil, left = state ~= "o" or nil, net = tonumber(net), bet = tonumber(bet), ins = ins ~= "-" and ins or nil, gain = tonumber(gain), hands = {} }
		for cards, times, done in rest:gmatch("/(%a+)([12])(!?)") do
			seat.hands[#seat.hands + 1] = { cards = Unpack(cards), times = tonumber(times), done = done == "!" or nil }
		end
		e.seats[#e.seats + 1] = seat
	end
	local seat = e.seats[e.turn]
	if not seat or #e.seats < 2 or #e.seats > C.MAX_SEATS then return nil end
	if (phase == "t" or phase == "h") and not seat.hands[e.hand] or phase == "h" and not e.act then return nil end
	if (phase == "t" or phase == "h" or phase == "i" or phase == "r") and #e.dealer < 2 then return nil end
	return e
end
