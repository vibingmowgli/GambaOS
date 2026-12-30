-- Booty Bay Blackjack: spelets gång och spelplan. Reglerna finns i BlackjackRules.lua, lobbyn i Lobby.lua.
-- Den som öppnar bordet är huset (plats 1) och spelar med sin egen bank. Spelarna väljer, och huset klickar på det
-- de valt. Räkningen mellan huset och varje spelare förs i skuldboken (Debts.lua). Addonet flyttar aldrig guld självt.
local _, AB = ...
local C, Art, S = AB.Blackjack, AB.BlackjackArt, AB.CandySound
local Clamp, Font, Comma, Panel, Shadow = AB.Clamp, AB.Font, AB.GateArt.Comma, AB.GateArt.Panel, AB.BlackjackArt.Shadow

-- Sekunder på sig: satsa, försäkra, spela, och för huset att dela ut
local BET, INSURE, TURN, HOUSE = 30, 15, 30, 12
local CHIPS = { 1, 5, 10, 25, 50, 100, 250, 500, 1000, 2500, 5000, 10000, 25000, 50000 }
local TRAY = 4 -- marker att välja mellan
local MOVES = { { "H", "Hit" }, { "S", "Stand" }, { "D", "Double" }, { "P", "Split" } }
local DOES = { H = { "hit", "hits" }, S = { "stand", "stands" }, D = { "double", "doubles" }, P = { "split", "splits" } }
local WHITE, GOLD, GREEN, RED, GRAY = { 1, 0.95, 0.85 }, { 1, 0.84, 0.35 }, { 0.55, 1, 0.35 }, { 1, 0.42, 0.34 }, { 0.75, 0.72, 0.66 }

local hooks = { app = "Blackjack", icon = "jicon", prefix = "ABJack1",
	bots = { "Rattlegore", "Kirtonos", "Jandice", "Grokk" }, seats = C.MAX_SEATS, fields = { "bank", "min", "max" } }
local lobby = AB.Lobby(hooks) -- lobby.game är spelet jag är med i
local view -- senaste läget, avkodat
local engine -- reglerna, bara hos värden
local amount, lastBet -- det jag tänker satsa, och min förra satsning
local pending -- { valid, args, at } mitt val, tills värden har det
local message, timer = "", 0
local started = false -- sant från Start tills spelet stängs
local Refresh, Commit

local win, scene, board, bar, note, clock, info, setup, intro, help, helpButton, musicButton, soundButton, leaveButton, tradeButton, tray, dealer
local seats = {} -- skyltarna för plats 2 till 5

local Me, IsBot, Hosting, Seat, Name = lobby.Me, lobby.IsBot, lobby.Hosting, lobby.Seat, lobby.Name
local Post, PostRoster, UnitFor = lobby.Post, lobby.PostRoster, AB.UnitFor

local function Sound(name)
	if win and win:IsVisible() and not AB.db.blackjackSilent then S.Play(name) end
end
local function Squawk()
	scene.Squawk()
	Sound("jsquawk")
end
local function Laugh()
	scene.Laugh()
	Sound("jlaugh")
end
local function Slam() -- ljudet kommer när handen träffar bordet
	scene.Slam(function() Sound("jslam") end)
end
-- Melodin spelas från Start tills spelet stängs, så länge fönstret syns.
local function UpdateMusic()
	S.Music(win ~= nil and win:IsVisible() and started and not AB.db.blackjackMute, "jmusic")
end

-- Summor i halva guld.
local function Gold(half) return Comma(math.floor(half / 2)) .. (half % 2 == 1 and ".5g" or "g") end
local function Signed(half)
	if half == 0 then return "+0g" end
	return (half > 0 and "+" or "-") .. Gold(math.abs(half))
end

---------------------------------------------------------------------------
-- Läget
---------------------------------------------------------------------------
local function Playing() return view ~= nil and lobby.game ~= nil and lobby.game.playing end
local function MySeat() return Playing() and Seat(Me()) or nil end
local function Busy() return board ~= nil and win:IsVisible() and board.Busy() end
local function Over() return view ~= nil and view.phase == "d" end
local function Who(seat) return Name(lobby.game.ids[seat] or "") end
local function Sent() return pending ~= nil and pending.valid() end

-- Vad jag ska göra nu: "bet", "insure", "play" eller "house". Annars nil.
local function Duty()
	local mine = MySeat()
	if not mine or Busy() or Sent() then return nil end
	local seat, phase = view.seats[mine], view.phase
	if mine == 1 then return (phase == "c" or phase == "h" or phase == "r") and "house" or nil end
	if phase == "b" and not seat.out and not seat.bet then return "bet" end
	if phase == "i" and #seat.hands > 0 and not seat.ins then return "insure" end
	if phase == "t" and view.turn == mine then return "play" end
end

local function UpdateAppBadge()
	local hidden = not (win and win:IsVisible())
	AB.SetBadge(hooks.app, (lobby.Invited() or Duty()) and hidden and 1 or 0)
end

local function TurnText()
	local mine, phase = MySeat(), view.phase
	local house = Who(1)
	if phase == "d" then
		local why = view.ev == "o" and "The bank is empty!" or view.ev == "g" and "The house left." or "The table is closed."
		return why .. " " .. (mine == 1 and "You ended " or mine and "You ended " or "The house ended ") .. Signed(view.seats[mine or 1].net) .. "."
	end
	if Busy() then return "" end
	local duty = Duty()
	if duty == "bet" then return "Place your bet, " .. Comma(view.min) .. "g to " .. Comma(C.Cap(view)) .. "g." end
	if duty == "insure" then return "The house shows an ace. Insurance pays 2:1 if it's a blackjack." end
	if duty == "play" then
		local value, soft = C.Value(view.seats[mine].hands[view.hand].cards)
		return "You have " .. (soft and "soft " or "") .. value .. ". What do you do?"
	end
	if phase == "b" then
		if mine == 1 or Sent() or mine and view.seats[mine].bet then return "Waiting for bets..." end
		return "The players are betting..."
	elseif phase == "c" then return duty and "All bets are in. Deal the cards!" or "Waiting for " .. house .. " to deal..."
	elseif phase == "i" then return "The house shows an ace. Insurance?"
	elseif phase == "t" then return "Waiting for " .. Who(view.turn) .. "..."
	elseif phase == "h" then
		local who = Who(view.turn)
		return who .. " " .. DOES[view.act][who == "You" and 1 or 2] .. "!" .. (duty and " Click the glowing button." or "")
	elseif phase == "r" then
		if duty then return view.hidden and "Turn over your card." or "You have " .. C.Value(view.dealer) .. ". The house hits until 17." end
		return view.hidden and house .. " turns the card..." or house .. " draws a card..."
	elseif phase == "e" then
		if mine and mine > 1 and #view.seats[mine].hands == 0 then return "You sat this hand out." end
		local gain = view.seats[mine or 1].gain
		if mine == 1 then return gain > 0 and "The house wins " .. Gold(gain) .. "!" or gain < 0 and "The house pays " .. Gold(-gain) .. "." or "The house breaks even." end
		return gain > 0 and "You win " .. Gold(gain) .. "!" or gain < 0 and "You lose " .. Gold(-gain) .. "." or "Push. You keep your bet."
	end
	return ""
end

---------------------------------------------------------------------------
-- Det som händer på bordet
---------------------------------------------------------------------------
-- Texten över en plats när handen är avgjord.
local function Verdict(i)
	local seat = view.seats[i]
	if #seat.hands == 0 then return nil end
	local gain, first = seat.gain, seat.hands[1]
	if gain == 0 then return "Push", GRAY end
	local sum = "  " .. Signed(gain)
	if #seat.hands == 1 then
		if gain > 0 and C.IsBlackjack(seat, first) then return "Blackjack!" .. sum, GOLD end
		if C.Value(first.cards) > 21 then return "Bust" .. sum, RED end
	end
	return (gain > 0 and "Win" or "Lose") .. sum, gain > 0 and GREEN or RED
end

-- Handen är avgjord och alla kort ligger: marker byter ägare.
local function ShowResult()
	local mine = MySeat()
	local dx, dy = dealer.x, dealer.y - 40 * dealer.k
	local jackpot = false
	for i = 2, #view.seats do
		local seat, plate = view.seats[i], seats[i - 1]
		if #seat.hands > 0 and seat.gain ~= 0 then
			if seat.gain > 0 then
				board.Chips(dx, dy, plate.chipX, plate.chipY, 4, 0.1)
				scene.Burst(plate.x, plate.cardY, 14, 170, { 1, 0.8, 0.3 }, 18)
			else
				board.Chips(plate.chipX, plate.chipY, dx, dy, 3, 0.1)
			end
			jackpot = jackpot or #seat.hands == 1 and seat.gain > 0 and C.IsBlackjack(seat, seat.hands[1])
		end
	end
	local gain = view.seats[mine or 1].gain
	if jackpot then
		Squawk()
		scene.Flash(0.22)
	end
	-- Piraten ser på min egen hand. Huset, åskådare och den som fick lika ser hur det gick för huset.
	local mood = mine and mine > 1 and gain ~= 0 and -gain or view.seats[1].gain
	if mood > 0 then Laugh() elseif mood < 0 then Slam() end
	if gain > 0 then
		Sound(jackpot and mine ~= 1 and "jblack" or "jwin")
		if gain >= view.max * 3 then scene.Rain(2) end
	elseif gain < 0 then
		Sound("jlose")
	else
		Sound("jchip")
	end
end

local function Done()
	Refresh()
	if not Playing() or not win:IsVisible() then return end
	if view.phase == "e" then ShowResult() elseif Duty() then Sound("jturn") end
end
local function Landed() if Playing() then Refresh() end end

-- Fasen med allt som skiljer den från nästa. Är den lika går klockan vidare.
local function Mark(e)
	local seat = e.seats[e.turn]
	local hand = seat.hands[e.hand]
	return table.concat({ e.start, e.count, e.phase, e.turn, e.hand, hand and #hand.cards or 0, #e.dealer, e.hidden and 1 or 0 }, ":")
end

local function Receive(text)
	local new = C.Decode(text)
	if not new or #new.seats ~= #lobby.game.ids then return end
	local old = view
	if old and new.n <= old.n then return end
	view, started = new, true
	local fresh = not old or old.start ~= new.start
	local wait = Art.Wait(not fresh and old or nil, new)
	local same = not fresh and Mark(old) == Mark(new)
	view.at = same and old.at or GetTime() + wait
	AB.Debts.Table(hooks.app, lobby.game, new, wait)
	if pending and not pending.valid() then pending = nil end
	local visible = win ~= nil and win:IsVisible()
	message = ""
	if fresh then amount, lastBet = nil, nil end
	if new.phase == "b" and (fresh or old.count ~= new.count) then amount = nil end
	if board then
		if fresh then board.Clear() end
		-- Den som inte ser spelet, eller kommer tillbaka mitt i, får läget direkt.
		board.Set(new, not visible or not old)
	end
	Refresh()
	if not visible then return end
	if fresh and new.ev == "s" then
		Sound("jstart")
		Squawk()
	elseif old and new.phase == "b" and not same then
		Sound("jshuffle")
	elseif old and new.ev == "b" then
		for i = 2, #new.seats do
			if (new.seats[i].bet or 0) > 0 and not old.seats[i].bet and i ~= MySeat() then Sound("jchip") end
		end
	elseif new.ev == "a" then
		Sound("jpick")
	elseif new.phase == "d" and (not old or old.phase ~= "d") then
		local mine = MySeat()
		if view.seats[mine or 1].net > 0 then scene.Rain(4) end
		scene.Laugh()
		Sound("jend")
	end
end

---------------------------------------------------------------------------
-- Värden kör reglerna
---------------------------------------------------------------------------
-- Vad som ska hända härnäst om ingen hinner, och när bottarna spelar.
local function Schedule()
	timer = timer + 1
	local e, mine = engine, timer
	if e.phase == "d" then return end
	local ready = math.max(0, view.at - GetTime()) -- när det som visas nu är klart
	local function After(wait, func)
		C_Timer.After(wait, function()
			if mine == timer and engine and lobby.game and func() ~= false then Commit() end
		end)
	end
	local function Bot(i) return IsBot(lobby.game.ids[i]) end
	-- Har huset loggat ut? Då börjar ingen ny hand: ingen ska spela mot en tom stol.
	local function Away()
		local id = lobby.game.ids[1]
		local unit = not IsBot(id) and id ~= Me() and UnitFor(id)
		if e.gone or IsBot(id) or id == Me() or unit and UnitIsConnected(unit) then return false end
		C.Drop(e, 1)
		return true
	end
	local spent = math.max(0, GetTime() - view.at)
	local function Left(time) return ready + math.max(0.1, time + 1.5 - spent) end -- lite extra för nätet
	local phase = e.phase
	if phase == "b" then
		for i = 2, #e.seats do
			if Bot(i) and not e.seats[i].out and not e.seats[i].bet then
				After(ready + 0.8 + math.random() * 2.2, function() return C.Bet(e, i, e.count, C.BotBet(e)) end)
			end
		end
		After(Left(BET), function() return Away() or C.CallBets(e) end)
	elseif phase == "i" then
		for i = 2, #e.seats do
			if Bot(i) and #e.seats[i].hands > 0 and not e.seats[i].ins then
				After(ready + 0.6 + math.random(), function() return C.Insure(e, i, e.count, false) end)
			end
		end
		After(Left(INSURE), function() return C.CallInsurance(e) end)
	elseif phase == "t" then
		local bot = Bot(e.turn)
		After(bot and ready + 0.8 + math.random() * 0.9 or Left(TURN), function() return C.Act(e, e.turn, bot and C.Best(e, e.turn) or "S") end)
	elseif phase == "e" then
		After(ready, function()
			Away()
			return C.Next(e)
		end)
	else -- huset. Har det lämnat bordet går det av sig självt
		After(e.gone and ready + 0.5 or Left(HOUSE), function() return phase == "c" and Away() or C.Go(e) end)
	end
end

function Commit()
	engine.n = engine.n + 1
	local text = C.Encode(engine)
	Post("ST", lobby.game.id, text)
	Receive(text)
	Schedule()
end

local function Needs(room) return room.min * C.WORST * math.max(1, #room.ids - 1) end -- minsta banken för de som är med
local function StartGame()
	local game = lobby.game
	setup.Blur()
	if #game.ids < 2 or game.bank < Needs(game) then return end
	local n = engine and engine.n or 0
	game.playing, view = true, nil
	engine = C.New(#game.ids, game.bank, game.min, game.max, math.random)
	engine.n, engine.start = n, n
	PostRoster()
	Commit()
end

local function NewGame()
	engine = nil
	local db = AB.db.blackjackTable or {}
	-- 1000g var förvalet förut. Den som aldrig ändrat det får det nya.
	if db.bank == 1000 and (db.min == 5 and db.max == 50 or db.min == 2 and db.max == 15) then db = {} end
	lobby.New({ bank = db.bank or 100, min = db.min or 1, max = db.max or 5 })
end

---------------------------------------------------------------------------
-- Det lobbyn behöver veta
---------------------------------------------------------------------------
function hooks.Refresh() Refresh() end
function hooks.Visible() return win ~= nil and win:IsVisible() end
function hooks.Open() if not hooks.Visible() then AB.ToggleBlackjack() end end
function hooks.Message(text) message = text end
hooks.Over = Over
function hooks.Invited(who, room) return who .. " is the house and opens a blackjack table! Bets " .. Comma(room.min) .. "g to " .. Comma(room.max) .. "g." end
function hooks.State() return engine and C.Encode(engine) end
hooks.Receive = Receive

function hooks.Act(id, kind, a, b)
	local e, seat = engine, Seat(id)
	if not e or not seat then return end
	a = tonumber(a)
	local ok = kind == "bet" and C.Bet(e, seat, a, tonumber(b)) or kind == "ins" and C.Insure(e, seat, a, b == "1")
		or kind == "act" and a == e.n and C.Act(e, seat, b)
		or seat == 1 and a == e.n and (kind == "go" and C.Go(e) or kind == "end" and C.Close(e))
	if ok then Commit() end
end

function hooks.Reset(closed)
	if closed and lobby.game then AB.Debts.CloseTable(lobby.game.id) end
	view, timer, pending, amount = nil, timer + 1, nil, nil
	if board then board.Clear() end
	if not closed then return end
	engine, started = nil, false
end

-- Värden försvann, och jag kör reglerna vidare. Försvann huset för gott spelas handen klart och bordet stänger.
function hooks.Resume(text)
	local e = C.Decode(text)
	if not e or #e.seats ~= #lobby.game.ids then return false end
	if not view or view.n < e.n then Receive(text) end
	engine = e
	C.Resume(e, math.random)
	Schedule()
	return true
end

function hooks.Drop(seat, bot)
	if not bot or not engine then return end
	C.Drop(engine, seat)
	Commit()
end

---------------------------------------------------------------------------
-- Spelarens val
---------------------------------------------------------------------------
-- Skickar mitt val tills värden har det. valid: sant så länge läget väntar på valet.
local function Push()
	local p = pending
	if not p or not p.valid() then return end
	if Hosting() then
		pending = nil
		hooks.Act(Me(), unpack(p.args()))
		return
	end
	Post("ACT", lobby.game.id, Me(), unpack(p.args()))
	C_Timer.After(3.5, function() if pending == p then Push() end end)
end
local function Choose(valid, args)
	pending = { valid = valid, args = args }
	Push()
	Refresh()
end

local function Bet(sum)
	if Duty() ~= "bet" then return end
	local mine, count = MySeat(), view.count
	if sum > 0 then lastBet = sum end
	Sound("jchip")
	Choose(function() return Playing() and view.phase == "b" and view.count == count and view.seats[mine] and not view.seats[mine].bet end,
		function() return { "bet", count, sum } end)
end
local function Insure(yes)
	if Duty() ~= "insure" then return end
	local mine, count = MySeat(), view.count
	Sound("jchip")
	Choose(function() return Playing() and view.phase == "i" and view.count == count and view.seats[mine] and not view.seats[mine].ins end,
		function() return { "ins", count, yes and 1 or 0 } end)
end
local function Now(kind, value)
	local mark = Mark(view)
	Choose(function() return Playing() and Mark(view) == mark end, function() return { kind, view.n, value or 0 } end)
end
local function Play(act) if Duty() == "play" and C.Can(view, view.turn, act) then Now("act", act) end end
local function House() if Duty() == "house" then Now("go") end end

-- Det jag tänker satsa: förra handens summa, annars den lägsta.
local function Amount()
	amount = Clamp(amount or lastBet or view.min, view.min, math.max(view.min, C.Cap(view)))
	return amount
end
-- Markerna att satsa med: jämnt fördelade mellan den lägsta och den högsta satsningen.
local function Values(cap)
	local list, picked = {}, {}
	for _, v in ipairs(CHIPS) do if v <= cap then list[#list + 1] = v end end
	while #list > TRAY and list[2] <= view.min do table.remove(list, 1) end
	local n = math.min(TRAY, #list)
	for i = 1, n do picked[i] = list[n == 1 and 1 or math.floor(1.5 + (i - 1) * (#list - 1) / (n - 1))] end
	return picked
end

---------------------------------------------------------------------------
-- Knapparna
---------------------------------------------------------------------------
local function ButtonList()
	local list = lobby.Buttons(NewGame)
	if list then
		for i, b in ipairs(list) do b.look = i end
		if not lobby.invite and not lobby.game and lobby.CanHost() then list[1].text = "Open a table" end
		return list
	end
	if not lobby.game.playing then
		return {
			{ text = "Start", look = 1, off = #lobby.game.ids < 2 or lobby.game.bank < Needs(lobby.game), func = StartGame, pulse = true },
			{ text = "Add bot", look = 3, off = lobby.Full(), func = lobby.AddBot },
			{ text = "Close", look = 2, func = lobby.Leave },
		}
	elseif Over() then
		list = lobby.OverButtons(StartGame)
		for i, b in ipairs(list) do
			b.look = b.func == lobby.Leave and 2 or i == 1 and 1 or 3
			if b.text == "Rematch" then b.text = "New table" elseif b.text == "Lobby" then b.text = "Bank & bets" elseif b.text:find("^Waiting") then b.text = "Waiting for the house" end
		end
		return list
	end
	local duty, mine = Duty(), MySeat()
	if duty == "bet" then
		local sum, cap = Amount(), C.Cap(view)
		return {
			{ text = "Bet " .. Comma(sum) .. "g", look = 1, func = function() Bet(Amount()) end, pulse = true },
			{ text = "Sit out", look = 2, func = function() Bet(0) end },
			{ text = "Min", look = 3, off = sum == view.min, func = function() amount = view.min Sound("jchip") Refresh() end },
			{ text = "Max", look = 4, off = sum == cap, func = function() amount = cap Sound("jchip") Refresh() end },
		}
	elseif duty == "insure" then
		return { { text = "Insurance " .. Gold(view.seats[mine].bet), look = 1, func = function() Insure(true) end, weight = 1.35 }, { text = "No thanks", look = 2, func = function() Insure(false) end } }
	elseif mine == 1 and (view.phase == "b" or view.phase == "c") then
		return { { text = "Deal the cards", look = 1, off = duty ~= "house", func = House, pulse = true, weight = 1.35 },
			{ text = "Close table", look = 2, func = function() if C.CanClose(view) then Now("end") end end } }
	elseif mine == 1 and view.phase == "r" then
		return { { text = view.hidden and "Turn your card" or "Draw a card", look = 3, off = duty ~= "house", func = House, pulse = true, weight = 1.35 } }
	end
	-- De fyra valen. Huset kan bara klicka på det spelaren valde.
	list = {}
	for i, move in ipairs(MOVES) do
		local act = move[1]
		if mine == 1 then
			local chosen = duty == "house" and view.phase == "h" and view.act == act
			list[i] = { text = move[2], look = i, off = not chosen, pulse = true, func = House }
		else
			list[i] = { text = move[2], look = i, off = duty ~= "play" or not C.Can(view, mine, act), func = function() Play(act) end }
		end
	end
	return list
end

---------------------------------------------------------------------------
-- Det som syns
---------------------------------------------------------------------------
local function UpdateFace(plate, id, unit)
	local key = IsBot(id) and id or unit and "unit" .. id or "none"
	if plate.key == key and not unit then return end
	plate.key = key
	if IsBot(id) then
		local i = tonumber(id:sub(2)) or 1
		plate.face:SetTexture(AB.TEX .. "bface.tga")
		plate.face:SetTexCoord((i - 1) / 4, i / 4, 0, 1)
	elseif unit then
		SetPortraitTexture(plate.face, unit)
		plate.face:SetTexCoord(0, 1, 0, 1)
	end
end

-- Summan under en hand, när korten landat.
local function UpdateTotal(plate, i, k)
	local seat = view.seats[i]
	local hand = seat.hands[k]
	local value, soft, all, count = nil, nil, nil, 0
	if hand then value, soft, all, count = board.Total(i, k) end
	local turn = view.turn == i and view.hand == k and (view.phase == "t" or view.phase == "h")
	if not value then return plate.Totals(k, nil) end
	local text, color = tostring(value), WHITE
	if value > 21 then text, color = "Bust " .. value, RED
	elseif count == 2 and all and C.IsBlackjack(seat, hand) then text, color = "Blackjack", GOLD
	elseif soft and value < 21 and turn then text = value - 10 .. "/" .. value end
	plate.Totals(k, text, #seat.hands, turn and #seat.hands == 2 and not Busy(), color)
end

local function UpdateSeat(slot, plate)
	local i = slot + 1
	local id, status, joined, alpha = lobby.Row(i)
	plate:SetShown(id ~= nil)
	if not id then return end
	local seat = Playing() and view.seats[i] or nil
	local mine = id == Me()
	local unit = UnitFor(id)
	UpdateFace(plate, id, mine and "player" or unit)
	plate.name:SetText(Name(id))
	local color = Art.COLORS[slot + 1]
	plate.dot:SetVertexColor(color[1], color[2], color[3])
	plate.dot:SetShown(joined or seat ~= nil)
	plate.button.Update(i, 24, 84)
	AB.Move(plate.button, "TOP", plate, "BOTTOM", 14 * plate.k, 0)
	plate.active = false
	plate.spot:SetShown(seat ~= nil and not seat.out)
	local stack = 0
	if not seat then
		plate:SetAlpha(alpha)
		plate.bet:SetText(status)
		plate.Totals(1, nil)
		plate.Totals(2, nil)
		plate.Tag(nil)
	else
		local settled = view.phase == "e" and not Busy()
		local net = seat.net - (view.phase == "e" and not settled and seat.gain or 0)
		local bet = seat.bet
		if mine and Duty() == "bet" then bet = Amount() end
		local text
		if seat.left then text = "left"
		elseif Over() then text = ""
		elseif bet == 0 then text = "sits out"
		elseif bet then
			local times = 0
			for _, hand in ipairs(seat.hands) do times = times + hand.times end
			text = Comma(bet * math.max(1, times)) .. "g"
			stack = Clamp(math.ceil(bet / math.max(1, view.max) * 4), 1, 4) + (times > 1 and 1 or 0)
			if settled then stack = 0 end
		else text = mine and Sent() and "..." or "betting..." end
		if net ~= 0 or Over() then
			text = text .. (text ~= "" and "  " or "") .. (net >= 0 and "|cff8cff5a" or "|cffff6b57") .. Signed(net) .. "|r"
		end
		plate.bet:SetText(text)
		plate:SetAlpha(seat.left and 0.4 or seat.bet == 0 and 0.65 or 1)
		plate.active = not Busy() and ((view.phase == "t" or view.phase == "h") and view.turn == i or mine and Duty() ~= nil)
		UpdateTotal(plate, i, 1)
		UpdateTotal(plate, i, 2)
		if settled then
			local verdict, tint = Verdict(i)
			if verdict then plate.Tag(verdict, unpack(tint)) else plate.Tag(nil) end
		else
			plate.Tag(nil)
		end
	end
	for k, c in ipairs(plate.chips) do c:SetShown(k <= stack) end
end

local function UpdateDealer()
	local room = lobby.Room()
	dealer:SetShown(room ~= nil)
	if not room then
		dealer.total:Hide()
		return
	end
	local name = Name(room.host)
	if Playing() then name = view.gone and "The house left" or Who(1) end
	dealer.name:SetText(name == "You" and "You are the house" or view and view.gone and name or "House: " .. name)
	local value
	if Playing() then value = board.Total(1, 1) end
	dealer.total:SetShown(value ~= nil)
	if value then
		local natural = #view.dealer == 2 and not view.hidden and value == 21
		dealer.total.text:SetText(value > 21 and "Bust" or natural and "BJ" or value)
		local color = value > 21 and RED or natural and GOLD or WHITE
		dealer.total.text:SetTextColor(color[1], color[2], color[3])
	end
	dealer.lit = Duty() == "house"
end

function Refresh()
	UpdateAppBadge()
	UpdateMusic()
	AB.Debts.Hold(win ~= nil and win:IsVisible() and Playing() and not Over())
	if not win or not win:IsVisible() then return end
	win.Apply()
	for slot, plate in ipairs(seats) do UpdateSeat(slot, plate) end
	UpdateDealer()
	bar.Set(ButtonList())
	local room = lobby.Room()
	local open = room ~= nil and not room.playing
	intro:SetShown(room == nil)
	setup:SetShown(open)
	leaveButton:SetShown(Playing() and not Over())
	leaveButton.text:SetText(lobby.LeaveButton().text)
	tradeButton:SetShown(leaveButton:IsShown() and #AB.Debts.List() > 0)
	local duty = Duty()
	local values = duty == "bet" and Values(C.Cap(view)) or {}
	for i, b in ipairs(tray) do
		b:SetShown(values[i] ~= nil)
		if values[i] and b.value ~= values[i] then
			b.value = values[i]
			b.text:SetText(values[i] >= 1000 and values[i] / 1000 .. "k" or values[i])
		end
	end
	info:SetShown(Playing())
	if Playing() then
		local net = view.seats[1].net - (view.phase == "e" and Busy() and view.seats[1].gain or 0)
		info:SetText("Bank  |cffffd24a" .. Gold(view.bank * 2 + net) .. "|r\nBets  " .. Comma(view.min) .. "-" .. Comma(math.max(view.min, C.Cap(view))) .. "g")
	end
	if open then setup.Update(room) end
	intro.text:SetText(lobby.Intro() or "One player is the house, just like in a real casino. Open a table, choose your bank and your bets, and deal the cards.\n"
		.. "The others play against you: hit, stand, double or split.\n|cffffc83cYou win what they lose, and pay what they win.|r\n|cffb8a88aClick ? for the rules.|r")

	local text = message
	if Playing() then
		text = message ~= "" and message or TurnText()
	elseif lobby.game then
		text = lobby.Note() or #room.ids < 2 and "You need at least one player. Invite a friend or add a bot."
			or Hosting() and (room.bank < Needs(room) and "Your bank must be at least " .. Comma(Needs(room)) .. "g to cover every bet." or "Ready when you are.") or "Waiting for the house to start."
	elseif text == "" then
		text = lobby.Note() or "Welcome to Booty Bay, matey!"
	end
	note:SetText(text)
end

local function Layout(w, h, headH, compact, phone)
	local tall = w < 560 or w / h < 0.95
	local lines = lobby.Lines()
	local count = Playing() and #view.seats - 1 or math.max(1, lines - 1)
	local inLobby = not Playing()
	local o = { tall = tall, ox = 0, oy = 0 }
	local s, barH, barY
	if tall then
		s = math.max(w / 760, math.min(h * 0.28 / 316, w / 590))
		o.sx, o.sy, o.ox, o.oy = s, s, w / 2 - 812 * s, 2
		barH, barY = phone and 50 or 40, phone and 16 or 13
		o.wood = h - barY - barH - 12
	else
		local sx, sy = w / 1672, h / 907
		o.sx, o.sy = math.max(sx, sy * 0.87), math.max(sy, sx / 1.15)
		o.ox, o.oy = (w - 1672 * o.sx) / 2, (h - 907 * o.sy) * 0.2
		s = math.min(o.sx, o.sy)
		barH = Clamp(84 * s, 36, 84)
		barY = math.max(10, 20 * s)
	end
	scene.Layout(w, h, o)
	local size = Clamp(21 * s, phone and 13 or 11, 20)
	local noteY = tall and o.wood - size or h - barY - barH - size * 0.95
	Font(note, size)
	AB.Move(note, "CENTER", win, "TOP", 0, -noteY)
	note:SetWidth(w - 24)
	win.clockW = math.min(w * 0.5, 420 * s)
	AB.Move(clock, "TOP", note, "BOTTOM", 0, 1)
	bar.Layout({ x = w / 2, w = math.min(w - (tall and 18 or 40), 1010 * s), y = barY, h = barH, font = Clamp(30 * s, 14, 30), gap = tall and 6 or 14 * s })

	-- Huset: skylten på piratens bröst och korten på duken
	local k = s
	dealer.k = k
	local dx, py = scene.At(786, 326)
	local cx, cy = scene.At(816, 406)
	dealer.x, dealer.y = cx, cy
	dealer:SetSize(208 * k, 42 * k)
	AB.Move(dealer, "CENTER", win, "TOPLEFT", Playing() and dx or cx, py)
	Font(dealer.name, Clamp(20 * k, 9, 22))
	dealer.name:SetWidth(196 * k)
	dealer.total:SetSize(82 * k, 48 * k)
	AB.Move(dealer.total, "LEFT", dealer, "RIGHT", -4 * k, 0)
	Font(dealer.total.text, Clamp(28 * k, 11, 30))
	board.places[1] = { x = cx, y = cy, k = k }
	Font(info, Clamp(18 * s, 10, 19))
	local ix = scene.At(tall and 1050 or 1090, 400)
	AB.Move(info, "CENTER", win, "TOPLEFT", tall and math.min(ix, w - 52) or ix, cy)

	-- Lobbyns ruta ovanför texten
	local setupH = tall and 142 or Clamp(160 * s, 132, 146)
	setup:SetSize(math.min(w - 24, 400), setupH)
	AB.Move(setup, "BOTTOM", win, "TOP", 0, -(noteY - size))

	-- Platserna i en båge
	local top = -select(2, scene.At(836, inLobby and 380 or 466))
	local bottom = noteY - size * 0.8 - (inLobby and setupH + 6 or 0)
	local block, avail = inLobby and 100 or 214, bottom - top
	local cols, rows = count, 1
	local function Fit(c, r) return math.min((w - 14) / c / 262, avail / r / (block + (r == 1 and not tall and 30 or 0))) end
	if count > 2 and Fit(2, 2) > Fit(count, 1) then cols, rows = 2, 2 end
	k = math.min(Fit(cols, rows), tall and 1.05 or s * 1.04)
	local pitch = math.min((w - 14) / cols, (tall and 300 or 322) * math.max(k, tall and 0 or s))
	local slack = math.max(0, avail - rows * block * k)
	for slot, plate in ipairs(seats) do
		local row, col = math.floor((slot - 1) / cols), (slot - 1) % cols + 1
		local here = row == rows - 1 and rows > 1 and count - cols * (rows - 1) or cols
		local off = col - (here + 1) / 2
		local arc = rows == 1 and not tall and (1 - (off / 2) ^ 2) * 30 * k or 0
		local y = rows == 1 and top + math.min(slack * 0.5, 44 * s) + arc or top + (row + 0.5) * (avail / rows) - block * k / 2
		plate.Layout(w / 2 + off * pitch, -y, k, false)
		board.places[slot + 1] = { x = plate.x, y = plate.cardY, k = k }
	end
	board.chip = k
	board.Arrange()

	-- Markerna man satsar med ligger där korten ska hamna.
	local mine = MySeat()
	local plate = seats[(mine or 2) - 1] or seats[1]
	local chipSize = Clamp(54 * k, 26, 56)
	local n = 0
	for _, b in ipairs(tray) do if b:IsShown() then n = n + 1 end end
	n = n > 0 and n or TRAY
	for i, b in ipairs(tray) do
		b:SetSize(chipSize, chipSize)
		AB.Move(b, "CENTER", win, "TOPLEFT", plate.x + (i - (n + 1) / 2) * chipSize * 1.06, plate.cardY + 6 * k)
		Font(b.text, chipSize * 0.34)
	end

	intro:SetSize(math.min(w - 24, tall and 400 or 640 * math.max(s, 0.7)), tall and 190 or Clamp(230 * s, 120, 210))
	AB.Move(intro, "CENTER", win, "TOP", 0, -(-select(2, scene.At(836, 366)) + noteY) / 2)
	Font(intro.text, tall and (phone and 14 or 12) or Clamp(21 * s, 11, 20))
	intro.text:SetWidth(intro:GetWidth() - 32)

	AB.Move(soundButton, "CENTER", win, "TOPRIGHT", -headH / 2, -headH / 2 + (tall and 0 or 7))
	AB.Move(musicButton, "CENTER", soundButton, "CENTER", -35, 0)
	AB.Move(helpButton, "CENTER", musicButton, "CENTER", -35, 0)
	AB.Move(tradeButton, tall and "TOP" or "RIGHT", leaveButton, tall and "BOTTOM" or "LEFT", tall and 0 or -8, tall and -6 or 0)
	if tall then AB.Move(leaveButton, "TOP", soundButton, "BOTTOM", -12, -2) else AB.Move(leaveButton, "RIGHT", helpButton, "LEFT", -8, 0) end
	help.Layout(math.min(w - 24, 740), h - headH - 20, headH, compact)
end

---------------------------------------------------------------------------
-- Fönstret byggs en gång
---------------------------------------------------------------------------
local function BuildTray()
	tray = {}
	local tints = { { 0.35, 0.5, 0.95 }, { 0.2, 0.68, 0.25 }, { 0.82, 0.12, 0.14 }, { 0.2, 0.18, 0.22 } }
	for i = 1, TRAY do
		local b = CreateFrame("Button", nil, win)
		b:SetFrameLevel(win:GetFrameLevel() + 9)
		local lift = CreateFrame("Frame", nil, b)
		local body, mark = AB.RouletteArt.Bit(lift, "ARTWORK", 0, 1), AB.RouletteArt.Bit(lift, "ARTWORK", 1, 2)
		body:SetAllPoints()
		mark:SetAllPoints()
		body:SetVertexColor(unpack(tints[i]))
		b.text = Shadow(AB.Text(lift, 14))
		b.text:SetPoint("CENTER")
		b.text:SetTextColor(1, 1, 1)
		local up = 0
		function b.Tick(dt)
			up = up + ((b.over and 1 or 0) - up) * (1 - math.exp(-dt * 14))
			local size = b:GetWidth() * (0.92 + 0.12 * up)
			lift:SetSize(size, size)
			lift:SetPoint("CENTER", 0, up * 4)
		end
		b:SetScript("OnEnter", function() b.over = true end)
		b:SetScript("OnLeave", function() b.over = false end)
		b:SetScript("OnHide", function() b.over = false end)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b:SetScript("OnClick", function(_, button)
			win.Focus()
			if Duty() ~= "bet" then return end
			local sum = Amount()
			-- Den första markern byter ut den lägsta satsningen, resten läggs till. Högerklick tar bort.
			if button == "RightButton" then amount = sum - b.value elseif sum == view.min and b.value >= view.min then amount = b.value + (b.value == sum and sum or 0) else amount = sum + b.value end
			Sound("jchip")
			Refresh()
		end)
		b:Hide()
		tray[i] = b
	end
end

-- Husets val medan lobbyn är öppen: banken, lägsta och högsta satsning.
local function BuildSetup()
	setup = CreateFrame("Frame", nil, win)
	setup:SetFrameLevel(win:GetFrameLevel() + 10)
	local Fill, Rim = Panel(setup, 14)
	Fill(0.075, 0.045, 0.03, 0.97)
	Rim(0.72, 0.5, 0.26)
	local inputs = {}
	setup.foot = Shadow(AB.Text(setup, 12))
	setup.foot:SetPoint("BOTTOM", 0, 9)
	setup.foot:SetTextColor(0.86, 0.78, 0.64)
	local LIMIT = { bank = C.MAX_BANK, min = C.MAX_BET, max = C.MAX_BET }
	local function Save()
		local game = lobby.game
		game.min = Clamp(game.min, 1, C.MAX_BET)
		game.max = Clamp(game.max, game.min, C.MAX_BET)
		game.bank = Clamp(game.bank, 1, C.MAX_BANK)
		AB.db.blackjackTable = { bank = game.bank, min = game.min, max = game.max }
	end
	for i, f in ipairs({ { "bank", "Your bank" }, { "min", "Lowest bet" }, { "max", "Highest bet" } }) do
		local input = CreateFrame("EditBox", nil, setup)
		inputs[i] = input
		input.field = f[1]
		input.label = Shadow(AB.Text(setup, 13))
		input.label:SetText(f[2])
		input.label:SetTextColor(1, 0.88, 0.62)
		input.label:SetPoint("BOTTOM", input, "TOP", 0, 4)
		local FieldFill, FieldRim = Panel(input, 8)
		FieldFill(0.02, 0.015, 0.01)
		FieldRim(0.5, 0.38, 0.24)
		input:SetAutoFocus(false)
		input:SetNumeric(true)
		input:SetMaxLetters(i == 1 and 7 or 5)
		input:SetJustifyH("CENTER")
		input:SetFont(STANDARD_TEXT_FONT, 17, "")
		input:SetTextColor(1, 1, 1)
		input:SetScript("OnTextChanged", function(_, typed)
			if not typed or not Hosting() or lobby.game.playing then return end
			lobby.game[input.field] = Clamp(tonumber(input:GetText()) or 0, 0, LIMIT[input.field])
		end)
		input:SetScript("OnEditFocusGained", function() FieldRim(1, 0.75, 0.3) end)
		input:SetScript("OnEditFocusLost", function()
			FieldRim(0.5, 0.38, 0.24)
			if Hosting() and not lobby.game.playing then
				Save()
				PostRoster()
			end
			Refresh()
		end)
		input:SetScript("OnEnterPressed", function() input:ClearFocus() end)
		input:SetScript("OnEscapePressed", function() input:ClearFocus() end)
	end
	function setup.Blur() for _, input in ipairs(inputs) do input:ClearFocus() end end
	function setup.Update(room)
		local w, h = setup:GetWidth(), setup:GetHeight()
		local each = (w - 28) / 3
		for i, input in ipairs(inputs) do
			input:SetSize(each - 14, 28)
			AB.Move(input, "CENTER", setup, "CENTER", (i - 2) * each, h / 2 - 48)
			input:SetEnabled(Hosting())
			if not input:HasFocus() then input:SetText(room[input.field]) end
		end
		local players = math.max(1, #room.ids - 1)
		local cap = C.CapFor(room.bank, room.max, players)
		local who = players == 1 and "1 player" or players .. " players"
		local text = "The bank covers every bet, even splits and doubles."
		if cap < room.min then text = "|cffff6b57The bank can't cover " .. who .. " at " .. Comma(room.min) .. "g.|r"
		elseif cap < room.max then text = "With " .. who .. " the bank covers bets up to |cffffd24a" .. Comma(cap) .. "g|r." end
		-- En liten bank svänger mycket: visa vad som räcker för en hel kväll.
		local steady = C.Steady(room.min, room.max, players)
		if cap >= room.min and room.bank < steady then
			local low, high = C.Calm(room.bank, room.min, room.max, players)
			text = text .. "\n|cffffb347Risky: bad luck can empty it within 20 hands.|r\nSteady: a bank of |cffffd24a" .. Comma(steady) .. "g|r"
				.. (low and ", or bets of |cffffd24a" .. (low < high and Comma(low) .. "-" or "") .. Comma(high) .. "g|r." or ".")
		end
		setup.foot:SetText(text)
		setup.foot:SetWidth(w - 20)
	end
	setup:Hide()
end

-- Hjälpsidan. Siffrorna tas från reglerna, så att de alltid stämmer.
local function BuildHelp()
	local panel = CreateFrame("Button", nil, win)
	panel:SetFrameLevel(win:GetFrameLevel() + 14)
	local Fill, Rim = Panel(panel, 16)
	Fill(0.07, 0.042, 0.028, 0.985)
	Rim(0.72, 0.5, 0.26)
	panel:Hide()
	win.AddDrag(panel)
	panel:SetScript("OnClick", function() panel:Hide() end)
	local title, rules, foot = Shadow(AB.Text(panel, 20)), Shadow(AB.Text(panel, 14)), Shadow(AB.Text(panel, 14))
	title:SetText("How to play")
	title:SetTextColor(1, 0.84, 0.4)
	rules:SetJustifyH("LEFT")
	rules:SetSpacing(4)
	rules:SetTextColor(1, 0.95, 0.85)
	rules:SetText("Get closer to 21 than the house without going over. Face cards are 10, an ace is 1 or 11.\n\n"
		.. "|cffffd24aPlayers|r\nHit: take a card.  Stand: stop.  Double: double your bet and take exactly one card.  Split: two cards of the same value become two hands, once per round. Split aces get one card each.\n"
		.. "Blackjack (an ace and a 10 on the first two cards) pays 3:2. A win pays 1:1. A tie is a push, and you keep your bet.\n"
		.. "Insurance costs half your bet when the house shows an ace, and pays 2:1 if the house has blackjack.\n\n"
		.. "|cffffd24aThe house|r\nThe player who opens the table. You deal, and you do what the players choose. Your own cards have no choices: hit until 17, and hit on soft 17 (an ace as 11). You win what they lose and pay what they win.\n"
		.. "If a player goes over 21 you win at once, even if you go over later. That is your edge.")
	foot:SetTextColor(0.86, 0.78, 0.64)
	foot:SetText(C.DECKS .. " decks, shuffled before every hand. Against perfect play the house wins about " .. C.EDGE .. "% of every bet in the long run, as in a real casino, and more against most players. In the short run anyone can win.\n"
		.. "Debts keeps count. You trade the gold yourselves, and bots never pay.")
	function panel.Layout(w, h, top, compact)
		local size = compact and 12 or Clamp(h * 0.027, 11, 17)
		h = math.min(h, size * (compact and 48 or 31))
		panel:SetSize(w, h)
		AB.Move(panel, "TOP", 0, -top)
		for _, text in ipairs({ rules, foot }) do
			Font(text, size)
			text:SetWidth(w - 40)
		end
		Font(title, size * 1.5)
		AB.Move(title, "TOP", 0, -14)
		AB.Move(rules, "TOP", 0, -30 - size * 1.9)
		AB.Move(foot, "BOTTOM", 0, 14)
	end

	helpButton = CreateFrame("Button", nil, win)
	helpButton:SetSize(30, 30)
	helpButton:SetFrameLevel(win:GetFrameLevel() + 15)
	local ball = AB.Tex(helpButton, "ARTWORK", "dot")
	ball:SetPoint("CENTER")
	ball:SetSize(27, 27)
	ball:SetVertexColor(0.72, 0.42, 0.14)
	local mark = Shadow(AB.Text(helpButton, 19))
	mark:SetPoint("CENTER")
	mark:SetText("?")
	helpButton:SetScript("OnEnter", function() ball:SetSize(31, 31) end)
	helpButton:SetScript("OnLeave", function() ball:SetSize(27, 27) end)
	helpButton:SetScript("OnClick", function() panel:SetShown(not panel:IsShown()) end)
	return panel
end

local Even = AB.Smoother()
local function Animate(_, dt)
	local even = Even(dt)
	S.Tick()
	scene.Tick(even)
	board.Tick(even)
	for _, plate in ipairs(seats) do if plate:IsShown() then plate.Tick(dt) end end
	for _, b in ipairs(tray) do if b:IsShown() then b.Tick(dt) end end
	bar.Tick(dt)
	dealer.Tick(dt)

	-- Klockan för den som ska göra något.
	local phase = Playing() and view.phase
	local time = phase == "b" and BET or phase == "i" and INSURE or phase == "t" and TURN or (phase == "c" or phase == "h" or phase == "r") and HOUSE
	local left = time and not Busy() and Clamp(1 - (GetTime() - view.at) / time, 0, 1) or 0
	clock:SetShown(left > 0)
	if left > 0 then
		clock:SetWidth(math.max(1, win.clockW * left))
		if left < 0.25 and Duty() then clock:SetVertexColor(1, 0.25, 0.15) else clock:SetVertexColor(1, 0.72, 0.25) end
	end
end

function AB.BuildBlackjack(d)
	win = AB.Window(d, {
		key = "blackjack", title = "", bare = true, full = true, -- titeln finns i scenen
		x = 190, y = 46, w = 1200, h = 666,
		minW = 360, maxW = 1564, maxH = 860, phoneH = 730,
		MinH = function() return 500 end,
		Layout = Layout,
		Refresh = function() Refresh() end,
		OnShow = lobby.Sync,
	})
	local level = win:GetFrameLevel()
	scene = Art.Build(win)
	board = Art.Table(win, scene, { Sound = Sound, Landed = Landed, Done = Done })
	win.close:SetFrameLevel(level + 15)
	win.grip:SetFrameLevel(level + 15)
	musicButton = AB.GoblinArt.Switch(win, "blackjackMute", "cnote", "cnoteoff", "Music", UpdateMusic)
	soundButton = AB.GoblinArt.Switch(win, "blackjackSilent", "cspeaker", "cspeakeroff", "Sound", function() end)
	musicButton:SetFrameLevel(level + 15)
	soundButton:SetFrameLevel(level + 15)

	local function TopButton(func)
		local b = CreateFrame("Button", nil, win)
		b:SetSize(62, 26)
		b:SetFrameLevel(level + 15)
		local BackFill, BackRim = Panel(b, 9)
		BackFill(0.1, 0.06, 0.04, 0.92)
		BackRim(0.72, 0.5, 0.26)
		b.text = Shadow(AB.Text(b, 13))
		b.text:SetPoint("CENTER")
		b:SetScript("OnEnter", function() BackFill(0.4, 0.1, 0.06, 0.95) end)
		b:SetScript("OnLeave", function() BackFill(0.1, 0.06, 0.04, 0.92) end)
		b:SetScript("OnClick", func)
		b:Hide()
		return b
	end
	leaveButton = TopButton(function() lobby.LeaveButton().func() end)
	tradeButton = TopButton(function() AB.Debts.ToggleCard() end) -- vem som är skyldig, med en Trade-knapp för var och en
	tradeButton.text:SetText("Debts")

	local texts = CreateFrame("Frame", nil, win)
	texts:SetAllPoints()
	texts:SetFrameLevel(level + 9)
	note = Shadow(AB.Text(texts, 15))
	note:SetTextColor(1, 0.93, 0.76)
	clock = texts:CreateTexture(nil, "ARTWORK")
	clock:SetTexture("Interface\\Buttons\\WHITE8X8")
	clock:SetHeight(2.5)
	info = Shadow(AB.Text(texts, 14))
	info:SetSpacing(3)
	info:SetTextColor(0.9, 0.84, 0.7)

	dealer = Art.Box(win, level + 5)
	dealer.name = dealer.text
	dealer.name:SetWordWrap(false)
	dealer.total = Art.Box(win, level + 7)
	local lit, time = 0, 0
	function dealer.Tick(dt)
		time = time + dt
		lit = Clamp(lit + (dealer.lit and dealer:IsShown() and dt or -dt) * 5, 0, 1)
		local beat = lit * (0.8 + 0.2 * math.sin(time * 4))
		AB.Paint(dealer.back, 1 + 0.9 * beat, 1 + 0.55 * beat, 1 - 0.3 * beat)
	end

	for i = 1, C.MAX_SEATS - 1 do
		seats[i] = Art.Seat(win, scene)
		seats[i].button = lobby.RowButton(seats[i])
	end
	BuildTray()
	BuildSetup()
	intro = CreateFrame("Frame", nil, win)
	intro:SetFrameLevel(level + 8)
	local IntroFill, IntroRim = Panel(intro, 16)
	IntroFill(0.06, 0.038, 0.026, 0.9)
	IntroRim(0.72, 0.5, 0.26)
	intro.text = Shadow(AB.Text(intro, 14))
	intro.text:SetPoint("CENTER")
	intro.text:SetSpacing(4)
	intro.text:SetTextColor(1, 0.95, 0.85)
	bar = Art.Buttons(win, 4)
	help = BuildHelp()
	local ticker = CreateFrame("Frame", nil, win)
	ticker:SetScript("OnUpdate", Animate)
	win:HookScript("OnShow", function()
		if Playing() then board.Set(view, true) end -- det som hände medan fönstret var stängt
		Refresh()
	end)
	win:HookScript("OnHide", function()
		AB.Debts.Hold(false)
		UpdateMusic()
		scene.Reset()
		if Playing() then board.Set(view, true) end
		UpdateAppBadge()
	end)
end

function AB.ToggleBlackjack() win.Toggle() end
