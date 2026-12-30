-- Candy Slots: spelets gång och spelplan. Reglerna finns i CandyRules.lua, lobbyn och nätverket i Lobby.lua.
-- Partyledaren är värd: hens dator drar symbolerna och skickar läget till partyt.
-- Banken är valfri och utses i lobbyn, där värden också skriver in buy in.
-- Förlorarnas buy in hamnar i skuldboken (Debts.lua). Addonet flyttar aldrig guld självt.
local _, AB = ...
local C, Art, S = AB.Candy, AB.CandyArt, AB.CandySound
local Clamp, Font = AB.Clamp, AB.Font

local TURN, PAY, SPLIT = 25, 15, 1.6 -- sekunder
local BOXES = C.SPINS + 2 -- plats för två skiljesnurr

local hooks = { app = "Candy Slots", icon = "cicon", prefix = "ABCandy6", -- 6: inbjudan med klick, går inte ihop med äldre versioner
	bots = { "Lolly", "Gummi", "Toffee", "Fudge" }, seats = C.MAX_SEATS, fields = { "stake", "bank" } }
local lobby = AB.Lobby(hooks) -- lobby.game är spelet jag är med i
local view -- senaste läget, avkodat
local engine, purse -- reglerna och allas credits, bara hos värden
local message, timer, acted = "", 0, nil
local Refresh, Commit

local win, scene, machine, bar, ribbon, note, clock, introBox, intro, musicButton, soundButton, help, helpButton, setup, potTag
local won = 0 -- poäng hittills i snurret som visas
local started = false -- sant från Start tills spelet stängs
local rows = {}

local Me, IsBot, Hosting, Seat, Name = lobby.Me, lobby.IsBot, lobby.Hosting, lobby.Seat, lobby.Name
local Post, PostRoster, UnitFor = lobby.Post, lobby.PostRoster, AB.UnitFor

local function Sound(name)
	if win and win:IsVisible() and not AB.db.candySilent then S.Play(name) end
end

local function StopSpin()
	S.Stop("tension", 120)
end

-- Melodin spelas från Start tills spelet stängs, så länge fönstret syns.
local function UpdateMusic()
	S.Music(win ~= nil and win:IsVisible() and started and not AB.db.candyMute, "music")
end

---------------------------------------------------------------------------
-- Läget
---------------------------------------------------------------------------
local function Spinning() return machine ~= nil and machine.spinning and not machine.quiet end
local function IsBank() return lobby.game ~= nil and lobby.game.ids[lobby.game.bank] == Me() end

-- Sant när det är jag som ska dra i spaken eller betala ut.
local function MyMove()
	if not (view and lobby.game and lobby.game.playing) or Spinning() or acted == view.n then return false end
	if view.phase == "t" then return lobby.game.ids[view.turn] == Me() end
	return view.phase == "b" and IsBank()
end
local function CanSpin() return MyMove() and view.phase == "t" end

-- Ett litet pling när det blir min tur, efter att vinstljudet hunnit klinga.
local function Chime(delay)
	if not MyMove() then return end
	local n = view.n
	C_Timer.After(delay, function()
		if MyMove() and view.n == n then Sound("turn") end
	end)
end

local function UpdateAppBadge()
	local hidden = not (win and win:IsVisible())
	AB.SetBadge(hooks.app, (lobby.Invited() or MyMove()) and hidden and 1 or 0)
end

local function Stats()
	AB.db.candyStats = AB.db.candyStats or { wins = 0 }
	return AB.db.candyStats
end

local WORDS = { [2] = "Two", [3] = "Three", [4] = "Four", [5] = "Five", [6] = "Six" }

-- Den bästa vinsten i ett snurr, eller nil.
local function Best(last)
	local best
	for _, w in ipairs(last.wins) do
		if not best or w.len > best.len or w.len == best.len and w.points > best.points then best = w end
	end
	return best
end

local function Describe()
	local last = view.last
	if not last then return "The pot is " .. C.Pot(view) .. ". Let's spin!" end
	local who, best = Name(lobby.game.ids[last.seat] or ""), Best(last)
	if not best then return "No match, but " .. (who == "You" and "you get" or who .. " gets") .. " +" .. last.points .. "." end
	local more = #last.wins > 1 and " and " .. #last.wins - 1 .. " more" or ""
	local chains = #last.steps - 1
	more = more .. (chains > 1 and ", " .. chains .. " chains" or chains == 1 and ", 1 chain" or "")
	return WORDS[best.len] .. " " .. C.SYMBOLS[best.symbol][1] .. more .. " for " .. (who == "You" and "you" or who) .. ": +" .. last.points .. "!"
end

local function TurnText()
	local who = Name(lobby.game.ids[view.turn] or "")
	local mine = who == "You"
	if view.phase == "t" then
		local tie = view.limit > C.SPINS and "Tie-breaker! " or ""
		return tie .. (mine and "Your turn, pull the lever!" or who .. "'s turn.")
	end
	return who .. (mine and " win " or " wins ") .. "the pot of " .. C.Pot(view) .. "!"
end

-- När hjulen stannat: visa resultatet.
local function Reveal()
	message = Describe()
	local last = view and view.last
	if last and win and win:IsVisible() then
		local best = Best(last)
		local len = best and best.len or 0
		local cheer = len >= 5 and "CANDY JACKPOT! " or len == 4 and "SUGAR RUSH! " or #last.steps > 3 and "CHAIN FRENZY! " or len == 3 and "YUMMY! " or ""
		scene.Float(machine.frame, cheer .. "+" .. last.points, len >= 4 and { 1, 0.9, 0.3 } or len >= 2 and { 0.5, 1, 0.6 } or { 1, 1, 1 })
		if len >= 3 then
			machine.Flash(len - 1.5)
			scene.Burst(machine.frame, len * 10, best.symbol)
		end
		if len >= 4 then scene.Rain(len - 2.5) end
		if len >= 3 then scene.Party(len - 1) end
		if rows[last.seat] then rows[last.seat].pop = 1 end
		Sound(len >= 4 and "jackpot" or len >= 2 and "pair" or "miss")
	end
	Refresh()
	Chime(0.7)
end

local function Receive(text)
	local new = C.Decode(text)
	if not new or #new.seats ~= #lobby.game.ids then return end
	local old = view
	if old and new.n <= old.n then return end
	view, acted, started = new, nil, true
	view.at = GetTime()
	AB.Debts.Round(hooks.app, lobby.game, new, old, new.ev == "s")
	local visible = win ~= nil and win:IsVisible()
	if machine then machine.Finish() end
	StopSpin()
	if new.ev == "p" and new.last then
		view.at = view.at + Art.Duration(new.last)
		if visible then
			message = Name(lobby.game.ids[new.last.seat]) .. (lobby.game.ids[new.last.seat] == Me() and " spin..." or " spins...")
			machine.Spin(new.last)
			Sound("lever")
			Refresh()
		else
			Reveal()
		end
		return
	end
	message = new.ev == "s" and Describe() or ""
	if new.phase == "d" and (not old or old.phase ~= "d") and lobby.game.ids[new.turn] == Me() and Stats().last ~= lobby.game.id .. ":" .. new.n then
		Stats().wins, Stats().last = Stats().wins + 1, lobby.game.id .. ":" .. new.n -- räkna inte om vid återkoppling
	end
	Refresh()
	if not visible then return end
	local bank = rows[new.bank] and rows[new.bank].ring or potTag
	if new.ev == "s" then
		for i in ipairs(new.seats) do
			if i ~= new.bank then scene.Pay(rows[i].ring, bank, 5) end
		end
		Sound("start")
		Sound("chips")
	elseif new.phase == "d" then
		scene.Pay(bank, rows[new.turn].ring, 12)
		scene.Rain(3)
		scene.Party(5)
		Sound("win")
		Sound("chips")
	end
	Chime(1.4)
end

---------------------------------------------------------------------------
-- Värden
---------------------------------------------------------------------------
local function Later(seconds, func)
	timer = timer + 1
	local mine = timer
	C_Timer.After(seconds, function()
		if mine == timer and engine then func() end
	end)
end

local function HostMove(id, n)
	if not engine or n ~= engine.n then return end
	local i = Seat(id)
	if C.Spin(engine, i) or C.Pay(engine, i) then Commit() end
end

-- Bottar, och spelare som inte hinner, får sitt drag gjort av värden.
local function Schedule(wait)
	if engine.phase == "d" then
		timer = timer + 1
		return
	end
	if engine.phase == "b" and engine.bank == 0 then
		-- Ingen bank: potten betalas ut av sig själv.
		Later(wait + SPLIT, function()
			if C.Pay(engine, 0) then Commit() end
		end)
		return
	end
	local id = lobby.game.ids[engine.phase == "t" and engine.turn or engine.bank]
	local slack = IsBot(id) and SPLIT + math.random() or engine.phase == "t" and TURN or PAY
	Later(wait + slack, function() HostMove(id, engine.n) end)
end

function Commit()
	engine.n = engine.n + 1
	for i, id in ipairs(lobby.game.ids) do purse[id] = engine.seats[i].credits end
	local text = C.Encode(engine)
	Post("ST", lobby.game.id, text)
	Receive(text)
	Schedule(engine.ev == "p" and Art.Duration(engine.last) or 0.8)
end

local function StartGame()
	if #lobby.game.ids < C.Need(lobby.game.bank) then return end
	setup.input:ClearFocus()
	local n, credits = engine and engine.n or 0, {}
	for i, id in ipairs(lobby.game.ids) do credits[i] = purse[id] or 0 end
	lobby.game.playing, view = true, nil
	engine = C.New(credits, lobby.game.bank, lobby.game.stake, math.random)
	engine.n = n
	PostRoster()
	Commit()
end

local function NewGame()
	purse = {}
	lobby.New({ stake = AB.db.candyBuyIn or 100, bank = 0 })
end

---------------------------------------------------------------------------
-- Det lobbyn behöver veta
---------------------------------------------------------------------------
function hooks.Refresh() Refresh() end
function hooks.Visible() return win ~= nil and win:IsVisible() end
function hooks.Open() if not hooks.Visible() then AB.ToggleCandy() end end
function hooks.Message(text) message = text end
function hooks.Over() return view ~= nil and view.phase == "d" end
function hooks.Invited(who, room) return who .. " wants to play Candy Slots!" .. AB.BuyIn(room) end
function hooks.State() return engine and C.Encode(engine) end
function hooks.Act(id, n) HostMove(id, tonumber(n)) end
hooks.Receive = Receive
function hooks.Start()
	purse = {}
	StartGame()
end

function hooks.Reset(closed)
	view, timer = nil, timer + 1
	if not closed then return end
	engine, started = nil, false
	if Spinning() then machine.Finish() end
	StopSpin()
end

-- Den förra värden försvann, och jag kör reglerna vidare från samma läge.
function hooks.Resume(text)
	local e = C.Decode(text)
	if not e or #e.seats ~= #lobby.game.ids then return false end
	if not view or view.n < e.n then Receive(text) end
	engine, acted, e.random = e, nil, math.random
	purse = {}
	for i, id in ipairs(lobby.game.ids) do purse[id] = e.seats[i].credits end
	Schedule(math.max(0, view.at - GetTime())) -- efter det som visas just nu
	return true
end

function hooks.Drop(seat, bot)
	if bot then
		purse[bot] = engine.seats[seat].credits
		Schedule(math.max(0, view.at - GetTime())) -- efter pågående snurr
	elseif lobby.game.bank == seat then
		lobby.game.bank = 0
	elseif lobby.game.bank > seat then
		lobby.game.bank = lobby.game.bank - 1
	end
end

---------------------------------------------------------------------------
-- Spelarens val
---------------------------------------------------------------------------
local function Move()
	if not MyMove() then return end
	if Hosting() then
		HostMove(Me(), view.n)
		return
	end
	local n = view.n
	acted = n
	Post("ACT", lobby.game.id, Me(), n)
	-- Kom det inget svar? Låt spelaren försöka igen.
	C_Timer.After(4, function()
		if acted == n then
			acted = nil
			Refresh()
		end
	end)
	Refresh()
end

---------------------------------------------------------------------------
-- Spelplanen
---------------------------------------------------------------------------
local PINK, GREEN, GOLD = { 1, 0.3, 0.62 }, { 0.4, 0.9, 0.12 }, { 1, 0.62, 0.12 }

local function ButtonList()
	local list = lobby.Buttons(NewGame)
	if list then return list end
	if not lobby.game.playing then
		return {
			{ text = "Start", color = GREEN, off = #lobby.game.ids < C.Need(lobby.game.bank), func = StartGame, pulse = true },
			{ text = "Add bot", off = lobby.Full(), func = lobby.AddBot },
			{ text = "Close", func = lobby.Leave },
		}
	elseif view and view.phase == "d" then
		return lobby.OverButtons(StartGame)
	end
	local leave = lobby.LeaveButton()
	if IsBank() then
		return { { text = "Pay the winner", color = GOLD, off = not MyMove(), func = Move, pulse = true }, leave }
	end
	return { { text = "SPIN!", color = PINK, off = not CanSpin(), func = Move, pulse = true }, leave }
end

local function UpdateRow(i, row)
	local room = lobby.Room()
	local id, status, joined, alpha = lobby.Row(i)
	row:SetShown(id ~= nil)
	if not id then return end
	local bank = room.bank == i
	local unit = UnitFor(id)
	row.name:SetText(Name(id))
	if row.portraitOf ~= id then
		row.portraitOf = id
		if unit then
			row.portrait:SetTexCoord(0, 1, 0, 1)
			SetPortraitTexture(row.portrait, unit)
		else
			Art.Symbol(row.portrait, tonumber(id:sub(2)) == 1 and 6 or tonumber(id:sub(2)) == 2 and 4 or tonumber(id:sub(2)) == 3 and 2 or 5)
		end
	end

	AB.Move(row.button, "RIGHT", -10, 0)
	row.button.Update(i, row:GetHeight() - 12)

	local seat = view and lobby.game and lobby.game.playing and view.seats[i]
	row.active = false
	row:SetAlpha(alpha)
	row.pot:SetShown(bank)
	row.potIcon:SetShown(bank)
	row.total:SetShown(seat ~= nil and not bank)
	for k, box in ipairs(row.boxes) do box:SetShown(seat ~= nil and not bank and k <= math.max(C.SPINS, view.limit)) end
	if bank then row.Paint(0.98, 0.72, 0.2) elseif joined and not room.playing then row.Paint(0.25, 0.75, 0.4) else row.Paint(0.62, 0.3, 0.85) end
	if not seat then
		row.chips:SetText(status)
		row.pot:SetText("BANK")
		return
	end
	row.chips:SetText(seat.credits .. " Gold")
	if bank then
		row.pot:SetText(view.phase == "d" and "PAID" or "POT " .. C.Pot(view))
		row.active = view.phase == "b" and not Spinning()
		return
	end

	-- Det pågående snurret räknas in först när hjulen stannat.
	local hide = Spinning() and view.last and view.last.seat == i
	local count, total = #seat.spins, C.Total(seat)
	if hide then count, total = count - 1, total - seat.spins[#seat.spins] end
	row.target = total
	Font(row.total, row.totalSize * (total >= 10000 and 0.62 or total >= 1000 and 0.78 or 1))
	-- Rutorna ska alltid bli totalen: ryms inte alla snurr slås de första ihop.
	local skip = math.max(0, view.limit - BOXES)
	for k, box in ipairs(row.boxes) do
		local points = k + skip <= count and seat.spins[k + skip]
		if k == 1 and points then
			for early = 1, skip do points = points + seat.spins[early] end
		end
		box.text:SetText(points or "")
		if not points then box.Paint(0.4, 0.17, 0.55)
		elseif points >= 100 then box.Paint(1, 0.78, 0.2)
		elseif points > C.NONE then box.Paint(0.3, 0.8, 0.45)
		else box.Paint(0.95, 0.5, 0.75) end
	end
	row.last = math.max(1, math.min(BOXES, count - skip))
	if Spinning() then
		row.active = view.last.seat == i
	else
		row.active = view.turn == i
		if seat.out then row:SetAlpha(0.6) end
		if view.phase ~= "t" and view.turn == i then row.Paint(0.25, 0.75, 0.4) end
	end
end

-- Byter bara texten i bandet. Billigt nog att göra mitt i en animation.
local function Say(text)
	if note:GetText() == text then return end
	note:SetText(text)
	ribbon.pop = 1
end

function Refresh()
	UpdateAppBadge()
	UpdateMusic()
	if not win or not win:IsVisible() then return end
	win.Apply()
	for i, row in ipairs(rows) do UpdateRow(i, row) end
	bar.Set(ButtonList())

	local text = message
	if lobby.game and lobby.game.playing and view then
		if not Spinning() then
			text = text .. " " .. (view.phase == "b" and IsBank() and "Pay the winner!" or TurnText())
			if view.phase == "d" then text = TurnText() end
		end
	elseif lobby.game then
		text = lobby.Note()
			or #lobby.game.ids < C.Need(lobby.game.bank) and (lobby.game.bank > 0 and "You need 3 players when someone is the bank." or "You need 2 players. Invite a friend or add a bot.")
			or not Hosting() and "Waiting for the host to start."
			or lobby.game.bank > 0 and "Click the bank again to play without one." or "Want a bank? Click a player. Or just start!"
	elseif text == "" then
		text = lobby.Note() or "Got a sweet tooth?"
	end
	Say(text)
	local room = lobby.Room()
	introBox:SetShown(not room)
	local open = room ~= nil and not room.playing
	setup:SetShown(open)
	potTag:SetShown(lobby.game ~= nil and lobby.game.playing and view ~= nil and lobby.game.bank == 0)
	if open then
		setup.pot:SetText("Pot: " .. room.stake * C.Payers(#room.ids, room.bank))
		setup.input:SetEnabled(Hosting())
		if not setup.input:HasFocus() then setup.input:SetText(room.stake) end
	elseif potTag:IsShown() then
		potTag.text:SetText(view.phase == "d" and "PAID" or "POT " .. C.Pot(view))
	end
	intro:SetText(lobby.Intro() or "Everyone pays the same buy in and spins 5 times. "
		.. "Highest score wins, and the others trade the winner their buy in.\nClick ? to see what pays. Wins: " .. Stats().wins)
end

local function Layout(w, h, head, compact, phone)
	local pad = compact and 12 or 20
	local all = w
	w = math.min(w, 1040) -- i helskärm hålls maskinen och raderna samlade på mitten
	win.pad = pad + (all - w) / 2
	win.barW = w - pad - ((phone or all > w) and pad or 36) -- plats för storleksprickarna
	local n = math.max(3, lobby.Lines())
	local titleH = Clamp(h * 0.11, 46, 78)
	local pitch = Clamp((h - titleH - 114) * 0.4 / n, 44, 66)
	scene.Layout(all, h, titleH)
	AB.Move(soundButton, "CENTER", win, "TOPRIGHT", -head / 2, -head / 2)
	AB.Move(musicButton, "CENTER", soundButton, "CENTER", -35, 0)
	AB.Move(helpButton, "CENTER", win, "TOPLEFT", head / 2 + 60, -head / 2)
	help.Layout(w - pad * 2, h - titleH - 72, compact)
	AB.Move(help, "TOP", 0, -titleH)

	ribbon:SetSize(w - pad * 2, 36)
	AB.Move(ribbon, "TOP", 0, -titleH)
	Font(note, compact and 12 or 17)
	note:SetWidth(w - pad * 2 - 20)
	win.clockW = w - pad * 2 - 30

	-- Maskinen tar resten, med plats för spaken till höger.
	local top, bottom = titleH + 46, 72 + n * pitch
	local space = h - top - bottom - 6
	machine.Layout(-top, w - pad * 2, space, Clamp(w * 0.11, 42, 80))

	setup:SetSize(math.min(w - pad * 2 - 60, compact and 230 or 300), Clamp(space * 0.62, 94, 150))
	setup:SetPoint("CENTER", machine.frame)
	potTag:SetPoint("CENTER", machine.frame, "TOP", 0, -Clamp(space * 0.03, 6, 11))
	introBox:SetSize(w - pad * 2, n * pitch - 6)
	AB.Move(introBox, "BOTTOM", 0, 72)
	Font(intro, compact and 13 or 18)
	intro:SetWidth(w - pad * 2 - 30)
	bar.Font(compact and 14 or 19)

	local rowW, rowH = w - pad * 2, pitch - 6
	local face = rowH - 6
	local left, right = face + (compact and 88 or 150), compact and 52 or 90
	local shown = Clamp(view and view.limit or C.SPINS, C.SPINS, BOXES)
	local boxW = (rowW - left - right) / shown - 4
	local boxH = math.min(rowH - 10, 40)
	for i, row in ipairs(rows) do
		row:SetSize(rowW, rowH)
		AB.Move(row, "BOTTOM", 0, 72 + (n - i) * pitch)
		row.ring:SetSize(face, face)
		row.portrait:SetSize(face * 0.8, face * 0.8)
		Font(row.name, Clamp(rowH * 0.36, 14, 20))
		Font(row.chips, Clamp(rowH * 0.28, 11, 15))
		row.totalSize = Clamp(rowH * 0.6, 20, 30)
		Font(row.pot, compact and 18 or 24)
		AB.Move(row.name, "BOTTOMLEFT", row, "LEFT", face + 10, -1)
		AB.Move(row.chips, "TOPLEFT", row, "LEFT", face + 10, -2)
		local room = lobby.game and lobby.game.playing and left - face - 14 or rowW * 0.42 -- i lobbyn är det gott om plats
		row.name:SetWidth(room)
		row.chips:SetWidth(room)
		AB.Move(row.total, "CENTER", row, "RIGHT", -right / 2, 0)
		AB.Move(row.pot, "CENTER", row, "LEFT", left + (rowW - left) / 2, 0)
		row.potIcon:SetSize(rowH * 0.66, rowH * 0.66)
		for k, box in ipairs(row.boxes) do
			box:SetSize(boxW, boxH)
			AB.Move(box, "LEFT", left + (k - 1) * (boxW + 4), 0)
			box.size = Clamp(boxW * 0.42, 10, 17)
			Font(box.text, box.size)
		end
	end
end

local function Shadow(text)
	text:SetShadowColor(0.2, 0, 0.2, 0.9)
	text:SetShadowOffset(1, -1.5)
	return text
end

local function BuildRow(i)
	local row = CreateFrame("Button", nil, win)
	row:SetFrameLevel(win:GetFrameLevel() + 3)
	row.Paint = Art.Panel(row, 14)
	row.portrait = row:CreateTexture(nil, "ARTWORK", nil, 1)
	row.ring = AB.Tex(row, "ARTWORK", "gring", 2)
	row.ring:SetPoint("LEFT", 4, 0)
	row.portrait:SetPoint("CENTER", row.ring)
	row.name, row.chips = Shadow(AB.Text(row, 18)), Shadow(AB.Text(row, 13))
	row.total, row.pot = Shadow(AB.Text(row, 26)), Shadow(AB.Text(row, 24))
	row.potIcon = AB.Tex(row, "ARTWORK", "cchip", 2)
	row.potIcon:SetPoint("RIGHT", row.pot, "LEFT", -8, 0)
	for _, text in ipairs({ row.name, row.chips }) do
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false)
	end
	row.button = lobby.RowButton(row)
	row.boxes = {}
	for k = 1, BOXES do
		local box = CreateFrame("Frame", nil, row)
		box.Paint = Art.Panel(box, 8)
		box.text = Shadow(AB.Text(box, 14))
		box.text:SetPoint("CENTER")
		row.boxes[k] = box
	end
	local shine = CreateFrame("Frame", nil, row)
	shine:SetAllPoints()
	for _, t in ipairs(AB.Nine(shine, "BACKGROUND", "cpanel", 22 / 64, 14)) do t:SetBlendMode("ADD") end
	shine:SetAlpha(0)

	row.value, row.target, row.pop, row.time, row.last = 0, 0, 0, 0, 1
	function row.Tick(dt)
		row.time = row.time + dt
		shine:SetAlpha(row.active and 0.13 + 0.09 * math.sin(row.time * 5) or 0)
		local gap = row.target - row.value
		if gap ~= 0 then
			local step = math.max(40, math.abs(gap) * 5) * dt
			row.value = math.abs(gap) <= step and row.target or row.value + (gap > 0 and step or -step)
		end
		row.total:SetText(math.floor(row.value + 0.5))
		if row.pop > 0 then
			row.pop = math.max(0, row.pop - dt * 3)
			local box = row.boxes[row.last]
			Font(box.text, box.size * (1 + 0.7 * row.pop))
		end
	end

	win.AddDrag(row)
	-- Värden väljer bank i lobbyn. Ett klick till på banken tar bort den.
	row:SetScript("OnClick", function()
		if Hosting() and not lobby.game.playing and lobby.game.ids[i] then
			lobby.game.bank = lobby.game.bank ~= i and i or 0
			PostRoster()
			Refresh()
		end
	end)
	return row
end

-- Lobbyns ruta för buy in, och skylten med potten när ingen är bank.
local function BuildSetup()
	setup = CreateFrame("Frame", nil, win)
	setup:SetFrameLevel(win:GetFrameLevel() + 7)
	Art.Panel(setup, 14)(0.62, 0.3, 0.85)
	local label = Shadow(AB.Text(setup, 15))
	label:SetPoint("TOP", 0, -9)
	label:SetText("Buy in per player")
	setup.pot = Shadow(AB.Text(setup, 17))
	setup.pot:SetPoint("BOTTOM", 0, 8)
	setup.pot:SetTextColor(1, 0.85, 0.35)

	local field = CreateFrame("Frame", nil, setup)
	field:SetFrameLevel(setup:GetFrameLevel())
	field:SetPoint("CENTER", 0, 0)
	field:SetSize(130, 30)
	local Paint = Art.Panel(field, 10)
	Paint(0.3, 0.1, 0.45)
	local input = CreateFrame("EditBox", nil, field)
	setup.input = input
	input:SetFrameLevel(setup:GetFrameLevel())
	input:SetAllPoints()
	input:SetAutoFocus(false)
	input:SetNumeric(true)
	input:SetMaxLetters(6)
	input:SetJustifyH("CENTER")
	input:SetFont(STANDARD_TEXT_FONT, 19, "")
	input:SetTextColor(1, 1, 1)
	input:SetScript("OnTextChanged", function(_, typed)
		if not typed or not Hosting() or lobby.game.playing then return end
		lobby.game.stake = Clamp(tonumber(input:GetText()) or 0, 0, C.MAX_BUYIN)
		AB.db.candyBuyIn = lobby.game.stake
		setup.pot:SetText("Pot: " .. lobby.game.stake * C.Payers(#lobby.game.ids, lobby.game.bank))
	end)
	input:SetScript("OnEditFocusGained", function() Paint(0.5, 0.2, 0.7) end)
	input:SetScript("OnEditFocusLost", function()
		Paint(0.3, 0.1, 0.45)
		if Hosting() and not lobby.game.playing then PostRoster() end
		Refresh()
	end)
	input:SetScript("OnEnterPressed", function() input:ClearFocus() end)
	input:SetScript("OnEscapePressed", function() input:ClearFocus() end)
	setup:Hide()

	potTag = CreateFrame("Frame", nil, win)
	potTag:SetFrameLevel(win:GetFrameLevel() + 6)
	potTag:SetSize(136, 28)
	Art.Panel(potTag, 12)(0.98, 0.72, 0.2)
	potTag.text = Shadow(AB.Text(potTag, 16))
	potTag.text:SetPoint("CENTER", 11, 0)
	potTag.text:SetWordWrap(false)
	local chip = AB.Tex(potTag, "ARTWORK", "cchip", 2)
	chip:SetSize(20, 20)
	chip:SetPoint("RIGHT", potTag.text, "LEFT", -5, 0)
	potTag:Hide()
end

-- Hjälpsidan. Alla siffror räknas ut från reglerna, så att de alltid stämmer.
local function BuildHelp()
	local panel = CreateFrame("Button", nil, win)
	panel:SetFrameLevel(win:GetFrameLevel() + 8)
	Art.Panel(panel, 14)(0.5, 0.2, 0.75)
	panel:Hide()
	win.AddDrag(panel)
	panel:SetScript("OnClick", function() panel:Hide() end)
	local function Line(size, r, g, b)
		local text = Shadow(AB.Text(panel, size))
		text:SetTextColor(r or 1, g or 1, b or 1)
		return text
	end
	local rules, foot = Line(15), Line(15)
	rules:SetPoint("TOP", 0, -10)
	rules:SetText("Everyone pays the buy in and spins " .. C.SPINS .. " times. Highest total wins the pot, a tie means one more spin each. "
		.. "The same candy side by side on a row scores.\nCHAINS: 3 or more burst, new candy falls in and can score again. Pairs score when the chain ends.")
	foot:SetText(("No match at all gives %d points. Average spin: about %d points.\nChance per spin: any match %.1f%%, a chain %.1f%%.\n"
		.. "Everyone who spins has the same odds. A bank is optional: it holds the pot, pays no buy in and does not spin.")
		:format(C.NONE, C.AVERAGE, C.Odds(2) * 100, C.Odds(3) * 100))

	local grid = CreateFrame("Frame", nil, panel)
	grid:SetPoint("TOP", rules, "BOTTOM", 0, -6)
	foot:SetPoint("TOP", grid, "BOTTOM", 0, -6)
	local lines = {}
	local function Row(values, r, g, b)
		local line = {}
		for i, value in ipairs(values) do
			line[i] = Line(15, r, g, b)
			line[i]:SetText(value)
		end
		line[1]:SetWordWrap(false)
		lines[#lines + 1] = line
		return line
	end
	local top = { "In a row" }
	for len = 2, C.REELS do top[len] = len end
	top[#top + 1] = "Odds"
	Row(top, 1, 0.85, 0.35)
	for i = #C.SYMBOLS, 1, -1 do -- bäst först
		local s = C.SYMBOLS[i]
		local values = { s[1]:sub(1, 1):upper() .. s[1]:sub(2) }
		for len = 2, C.REELS do values[len] = s[2] * C.PAY[len] end
		values[#values + 1] = C.Chance(i) .. "%"
		local line = Row(values)
		line.icon = AB.Tex(panel, "ARTWORK", nil, 3)
		Art.Symbol(line.icon, i)
	end

	function panel.Layout(w, h, compact)
		panel:SetSize(w, h)
		local size = h < 360 and 11 or compact and 13 or 16
		local rowH = Clamp((h - size * 16) / #lines, 17, 38)
		Font(rules, size)
		Font(foot, size)
		rules:SetWidth(w - 24)
		foot:SetWidth(w - 24)
		grid:SetSize(w - 24, rowH * #lines)
		for i, line in ipairs(lines) do
			local y = -(i - 0.5) * rowH
			for k, x in ipairs({ 0, 0.42, 0.52, 0.625, 0.735, 0.85, 0.96 }) do
				Font(line[k], size)
				if k == 1 then
					AB.Move(line[k], "LEFT", grid, "TOPLEFT", rowH + 8, y)
				else
					AB.Move(line[k], "CENTER", grid, "TOPLEFT", x * (w - 24), y)
				end
			end
			if line.icon then
				line.icon:SetSize(rowH * 0.95, rowH * 0.95)
				AB.Move(line.icon, "LEFT", grid, "TOPLEFT", 0, y)
			end
		end
	end

	helpButton = CreateFrame("Button", nil, win)
	helpButton:SetSize(30, 30)
	helpButton:SetFrameLevel(win:GetFrameLevel() + 10)
	local ball = AB.Tex(helpButton, "ARTWORK", "dot")
	ball:SetPoint("CENTER")
	ball:SetSize(27, 27)
	ball:SetVertexColor(1, 0.3, 0.62)
	local mark = Shadow(AB.Text(helpButton, 19))
	mark:SetPoint("CENTER")
	mark:SetText("?")
	helpButton:SetScript("OnEnter", function() ball:SetSize(31, 31) end)
	helpButton:SetScript("OnLeave", function() ball:SetSize(27, 27) end)
	helpButton:SetScript("OnClick", function() panel:SetShown(not panel:IsShown()) end)
	return panel
end

local Smooth = AB.Smoother()
local idle = 3
local function Animate(_, dt)
	local even = Smooth(dt)
	dt = math.min(dt, 0.1)
	scene.busy = Spinning()
	scene.dusk = view ~= nil and view.limit > C.SPINS and view.phase ~= "d"
	scene.Tick(dt)
	S.Tick()
	-- Maskinen lockar med ett snurr då och då när ingen spelar.
	if not lobby.game and not machine.spinning then
		idle = idle - dt
		if idle <= 0 then
			idle = 5
			machine.Spin(C.Play(function() return C.Draw(math.random) end), true)
		end
	end
	machine.Tick(even)
	for _, row in ipairs(rows) do if row:IsShown() then row.Tick(dt) end end
	bar.Tick(dt)
	ribbon.pop = math.max(0, ribbon.pop - dt * 4)
	ribbon.Paint(0.95 + 0.05 * ribbon.pop, 0.2 + 0.4 * ribbon.pop, 0.55 + 0.3 * ribbon.pop)

	local limit = view and lobby.game and lobby.game.playing and not Spinning() and (view.phase == "t" and TURN or view.phase == "b" and view.bank > 0 and PAY)
	local left = limit and Clamp(1 - (GetTime() - view.at) / limit, 0, 1) or 0
	clock:SetShown(left > 0)
	if left > 0 then
		clock:SetWidth(math.max(1, win.clockW * left))
		if left < 0.3 and MyMove() then clock:SetVertexColor(1, 0.2, 0.2) else clock:SetVertexColor(1, 0.9, 0.35) end
	end
end

function AB.BuildCandy(d)
	win = AB.Window(d, {
		key = "candy", title = "", bare = true, full = true, -- bokstäverna i scenen är rubriken
		x = 380, y = 60, w = 800, h = 810,
		minW = 360, maxW = 1000, maxH = 820, phoneH = 730,
		MinH = function() return 296 + math.max(3, lobby.Lines()) * 44 end,
		Layout = Layout,
		Refresh = function() Refresh() end,
		OnShow = lobby.Sync,
	})
	local level = win:GetFrameLevel()
	scene = Art.Build(win)
	machine = Art.Machine(win, {
		CanPull = CanSpin,
		Pull = Move,
		Done = Reveal,
		Stop = function(reel, tension)
			S.Stop("tension", 80)
			if reel == C.REELS then StopSpin() end
			Sound("stop" .. reel)
			if tension then Sound("tension") end
		end,
		Line = function(index, w)
			-- Räknar upp vinsten i bandet, en linje i taget.
			won = (index == 1 and 0 or won) + w.points
			message = Name(lobby.game.ids[view.last.seat] or "") .. ": +" .. won
			Say(message)
			Sound("line" .. math.min(index, 6))
		end,
		Pop = function(w, spot)
			scene.Burst(spot, w.len * 7, w.symbol)
			Sound("pop")
		end,
		Chain = function(n)
			scene.Float(machine.frame, n > 1 and "CHAIN x" .. n .. "!" or "CHAIN!", Art.COLORS[(n - 1) % #Art.COLORS + 1])
			scene.Party(1)
			Sound("chain")
		end,
	})
	win.close:SetFrameLevel(level + 10)
	win.grip:SetFrameLevel(level + 10)

	musicButton = AB.GoblinArt.Switch(win, "candyMute", "cnote", "cnoteoff", "Music", UpdateMusic)
	soundButton = AB.GoblinArt.Switch(win, "candySilent", "cspeaker", "cspeakeroff", "Sound", StopSpin)

	ribbon = CreateFrame("Frame", nil, win)
	ribbon:SetFrameLevel(level + 3)
	ribbon.Paint, ribbon.pop = Art.Panel(ribbon, 14), 0
	note = Shadow(AB.Text(ribbon, 17))
	note:SetPoint("CENTER")
	clock = ribbon:CreateTexture(nil, "ARTWORK")
	clock:SetTexture("Interface\\Buttons\\WHITE8X8")
	clock:SetHeight(4)
	clock:SetPoint("TOP", ribbon, "BOTTOM", 0, -2)

	introBox = CreateFrame("Frame", nil, win)
	introBox:SetFrameLevel(level + 3)
	Art.Panel(introBox, 14)(0.62, 0.3, 0.85)
	intro = Shadow(AB.Text(introBox, 17))
	intro:SetPoint("CENTER")
	intro:SetSpacing(3)
	for i = 1, C.MAX_SEATS do rows[i] = BuildRow(i) end
	BuildSetup()
	bar = AB.GoblinArt.Buttons(win, 4)
	help = BuildHelp()
	local ticker = CreateFrame("Frame", nil, win)
	ticker:SetScript("OnUpdate", Animate)
	win:HookScript("OnHide", function()
		local busy = Spinning()
		machine.Finish()
		StopSpin()
		UpdateMusic()
		scene.Reset()
		if busy and view then message = Describe() end
		UpdateAppBadge()
	end)
end

function AB.ToggleCandy() win.Toggle() end

