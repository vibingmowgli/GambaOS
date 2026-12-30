-- Death Roll: spelets gång och spelplan. Reglerna finns i DeathRules.lua, lobbyn i Lobby.lua.
-- Partyledaren är värd: hens dator slår alla tal och skickar läget till partyt.
-- Förlorarnas buy in hamnar i skuldboken (Debts.lua). Addonet flyttar aldrig guld självt.
local _, AB = ...
local D, Art, S = AB.Death, AB.DeathArt, AB.CandySound
local Clamp, Font, Comma = AB.Clamp, AB.Font, Art.Comma

local TURN = 25 -- sekunder på sig att slå
local LINES = 8 -- rader i historiken

local hooks = { app = "Death Roll", icon = "dicon", prefix = "ABDeath2",
	bots = { "Grukk", "Mogra", "Zugg", "Drakka" }, seats = D.MAX_SEATS, fields = { "stake", "start" } }
local lobby = AB.Lobby(hooks) -- lobby.game är spelet jag är med i
local view -- senaste läget, avkodat
local engine -- reglerna, bara hos värden
local message, timer, acted = "", 0, nil
local started = false -- sant från Start tills spelet stängs
local Refresh, Commit

local win, scene, wheel, bar, ribbon, note, clock, introBox, intro, setup, history, trail, musicButton, soundButton
local rows = {}

local Me, IsBot, Hosting, Seat, Name = lobby.Me, lobby.IsBot, lobby.Hosting, lobby.Seat, lobby.Name
local Post, PostRoster, UnitFor = lobby.Post, lobby.PostRoster, AB.UnitFor

local function Sound(name)
	if win and win:IsVisible() and not AB.db.deathSilent then S.Play(name) end
end

-- Trummorna spelas från Start tills spelet stängs, så länge fönstret syns.
local function UpdateMusic()
	S.Music(win ~= nil and win:IsVisible() and started and not AB.db.deathMute, "dmusic")
end

---------------------------------------------------------------------------
-- Läget
---------------------------------------------------------------------------
local function Rolling() return wheel ~= nil and wheel.spinning and not wheel.quiet end
local function Playing() return view ~= nil and lobby.game ~= nil and lobby.game.playing end

local function MyMove()
	return Playing() and not Rolling() and acted ~= view.n and view.phase == "t" and lobby.game.ids[view.turn] == Me()
end

local function UpdateAppBadge()
	local hidden = not (win and win:IsVisible())
	AB.SetBadge(hooks.app, (lobby.Invited() or MyMove()) and hidden and 1 or 0)
end

local function Stats()
	AB.db.deathStats = AB.db.deathStats or { wins = 0 }
	return AB.db.deathStats
end

local function Who(seat) return Name(lobby.game.ids[seat] or "") end

local function Describe()
	local last = view.last
	if not last then return Who(view.turn) .. (Who(view.turn) == "You" and " go" or " goes") .. " first." end
	local who = Who(last.seat)
	if last.value > 1 then return who .. " rolled " .. Comma(last.value) .. "." end
	return who .. " rolled 1 and " .. (who == "You" and "are" or "is") .. " dead!" .. (view.phase == "t" and " New round." or "")
end

local function TurnText()
	local who = Who(view.turn)
	if view.phase == "d" then
		local win = who .. (who == "You" and " win" or " wins")
		return D.Pot(view) > 0 and win .. " the pot of " .. Comma(D.Pot(view)) .. "!" or win .. "!"
	end
	return (who == "You" and "Your turn: " or who .. "'s turn: ") .. "1 to " .. Comma(view.max)
end

local function SetHeat(number) scene.heat = Art.Heat(number, view.start) end

-- Rullen har stannat: visa talet innan yxan faller.
local function Land()
	if not Playing() or not view.last then return end
	local last = view.last
	message = Who(last.seat) .. " rolled " .. Comma(last.value) .. (last.value == 1 and "..." or "!")
	note:SetText(message)
	ribbon.pop = 1
	SetHeat(last.value)
	local row = rows[last.seat]
	row.roll:SetText(Comma(last.value))
	row.pop = 1
end

-- Allt är klart: nästa spelares tur, eller en vinnare.
local function Reveal()
	message = view and lobby.game and Describe() or ""
	Refresh()
	if not Playing() or not win or not win:IsVisible() then return end
	if view.phase == "d" then
		scene.Rain(4)
		Sound("dwin")
	elseif MyMove() then
		Sound("turn")
	end
end

local function Receive(text)
	local new = D.Decode(text)
	if not new or #new.seats ~= #lobby.game.ids then return end
	local old = view
	if old and new.n <= old.n then return end
	view, acted, started = new, nil, true
	view.at = GetTime()
	AB.Debts.Round(hooks.app, lobby.game, new, old, new.ev == "s", new.last and Art.Duration(new.last, new.start))
	if wheel then wheel.Finish() end
	if new.phase == "d" and (not old or old.phase ~= "d") and lobby.game.ids[new.turn] == Me() and Stats().last ~= lobby.game.id .. ":" .. new.n then
		Stats().wins, Stats().last = Stats().wins + 1, lobby.game.id .. ":" .. new.n -- räkna inte om vid återkoppling
	end
	local visible = win ~= nil and win:IsVisible()
	if not new.last then
		message = Describe()
		Refresh()
		if visible then Sound("dstart") end
		return
	end
	view.at = view.at + Art.Duration(new.last, new.start)
	if not visible then
		Reveal()
		return
	end
	local last, who = new.last, Who(new.last.seat)
	message = who .. (who == "You" and " roll" or " rolls") .. " 1 to " .. Comma(last.max) .. "..."
	wheel.Set(last.max)
	wheel.Roll(last, new.start, new.phase == "t" and new.max or nil, false, who:upper())
	SetHeat(last.max)
	Refresh()
end

---------------------------------------------------------------------------
-- Värden
---------------------------------------------------------------------------
local function HostMove(id, n)
	if engine and n == engine.n and D.Roll(engine, Seat(id)) then Commit() end
end

-- Bottar, och spelare som inte hinner, får sitt slag gjort av värden.
local function Schedule(wait)
	timer = timer + 1
	if engine.phase == "d" then return end
	local mine, id = timer, lobby.game.ids[engine.turn]
	C_Timer.After(wait + (IsBot(id) and 0.9 + math.random() or TURN), function()
		if mine == timer and engine then HostMove(id, engine.n) end
	end)
end

function Commit()
	engine.n = engine.n + 1
	local text = D.Encode(engine)
	Post("ST", lobby.game.id, text)
	Receive(text)
	Schedule(engine.ev == "r" and Art.Duration(engine.history[1], engine.start) or 1.6)
end

local function StartGame()
	if #lobby.game.ids < 2 then return end
	setup.input:ClearFocus()
	local n = engine and engine.n or 0
	lobby.game.playing, view = true, nil
	engine = D.New(#lobby.game.ids, lobby.game.start, lobby.game.stake, math.random)
	engine.n = n
	PostRoster()
	Commit()
end

local function NewGame()
	engine = nil
	lobby.New({ stake = AB.db.deathBuyIn or 100, start = AB.db.deathStart or 1000 })
end

---------------------------------------------------------------------------
-- Det lobbyn behöver veta
---------------------------------------------------------------------------
function hooks.Refresh() Refresh() end
function hooks.Visible() return win ~= nil and win:IsVisible() end
function hooks.Open() if not hooks.Visible() then AB.ToggleDeath() end end
function hooks.Message(text) message = text end
function hooks.Over() return view ~= nil and view.phase == "d" end
function hooks.Invited(who, room) return who .. " dares you to a Death Roll!" .. AB.BuyIn(room) end
function hooks.State() return engine and D.Encode(engine) end
function hooks.Act(id, n) HostMove(id, tonumber(n)) end
hooks.Receive = Receive
hooks.Start = StartGame

function hooks.Reset(closed)
	view, timer = nil, timer + 1
	if Rolling() then wheel.Finish() end
	if scene then scene.Calm() end
	if not closed then return end
	engine, started = nil, false
end

-- Den förra värden försvann, och jag kör reglerna vidare från samma läge.
function hooks.Resume(text)
	local e = D.Decode(text)
	if not e or #e.seats ~= #lobby.game.ids then return false end
	if not view or view.n < e.n then Receive(text) end
	engine, acted, e.random = e, nil, math.random
	Schedule(math.max(0, view.at - GetTime())) -- efter det som visas just nu
	return true
end

function hooks.Drop(_, bot)
	if bot then Schedule(math.max(0, view.at - GetTime())) end -- efter pågående slag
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
local function ButtonList()
	local list = lobby.Buttons(NewGame)
	if list then return list end
	if not lobby.game.playing then
		return {
			{ text = "Start", off = #lobby.game.ids < 2, func = StartGame, pulse = true },
			{ text = "Add bot", off = lobby.Full(), func = lobby.AddBot },
			{ text = "Close", func = lobby.Leave },
		}
	elseif view and view.phase == "d" and not Rolling() then
		return lobby.OverButtons(StartGame)
	end
	return { { text = "ROLL", off = not MyMove(), func = Move, pulse = true }, lobby.LeaveButton() }
end

local function UpdateRow(i, row)
	local room = lobby.Room()
	local id, status, joined, alpha = lobby.Row(i)
	row:SetShown(id ~= nil)
	if not id then return end
	local unit = UnitFor(id)
	row.name:SetText(Name(id))
	if row.portraitOf ~= id then
		row.portraitOf = id
		if unit then
			row.portrait:SetTexCoord(0, 1, 0, 1)
			SetPortraitTexture(row.portrait, unit)
		else
			local u = tonumber(id:sub(2)) % 2 / 2
			row.portrait:SetTexture(AB.TEX .. "dface.blp")
			row.portrait:SetTexCoord(u, u + 0.5, 0, 1)
		end
	end
	AB.Move(row.button, "RIGHT", -9, 0)
	row.button.Update(i, row:GetHeight() - 10)
	local seat = Playing() and view.seats[i]
	row.active = false
	row.roll:SetShown(seat ~= nil and seat ~= false)
	row.portrait:SetDesaturated(false)
	if not seat then
		row:SetAlpha(alpha)
		row.panel.Color(0.12, 0.08, 0.08)
		row.panel.Rim(joined and not room.playing and 0.9 or 0.45)
		row.status:SetText(status)
		row.status:SetTextColor(0.8, 0.74, 0.7)
		return
	end

	-- Det pågående slaget räknas in först när det är över.
	local rolling = Rolling() and view.last.seat == i
	local dead = seat.out and not rolling
	local winner = view.phase == "d" and view.turn == i and not Rolling()
	row.active = rolling or not Rolling() and view.phase == "t" and view.turn == i or winner
	row:SetAlpha(dead and 0.55 or 1)
	row.portrait:SetDesaturated(dead)
	row.panel.Color(row.active and 0.36 or 0.12, 0.06, 0.05)
	row.panel.Rim(row.active and 1 or 0.45)
	row.roll:SetText(rolling and "..." or seat.roll > 0 and Comma(seat.roll) or "")
	if dead then row.roll:SetTextColor(1, 0.2, 0.15) else row.roll:SetTextColor(1, 0.8, 0.35) end
	if dead then
		row.status:SetText("Dead")
		row.status:SetTextColor(1, 0.25, 0.2)
	elseif winner then
		row.status:SetText("Winner!")
		row.status:SetTextColor(1, 0.85, 0.3)
	else
		row.status:SetText(rolling and "Rolling..." or row.active and "Rolls next" or "Alive")
		row.status:SetTextColor(0.8, 0.74, 0.7)
	end
end

local function UpdateHistory()
	local list = Playing() and view.history or {}
	local first = Rolling() and 1 or 0 -- avslöja inte slaget som rullar
	for i, line in ipairs(history.lines) do
		local h = list[i + first]
		line.who:SetText(h and Who(h.seat) or "")
		line.what:SetText(h and Comma(h.value) .. " |cff8f8078of " .. Comma(h.max) .. "|r" or "")
		if h and h.value == 1 then line.what:SetTextColor(1, 0.25, 0.2) else line.what:SetTextColor(1, 0.8, 0.35) end
	end
	local parts = {}
	for i = 5, 1, -1 do
		local h = list[i + first]
		if h then parts[#parts + 1] = h.value == 1 and "|cffff4433DEAD|r" or Comma(h.value) end
	end
	trail:SetText(table.concat(parts, "  >  "))
end

local function UpdateSetup(room)
	setup:SetShown(room ~= nil)
	if not room then return end
	local edit = Hosting() and not room.playing
	setup.pot:SetText(Comma(room.stake * #room.ids))
	setup.input:SetEnabled(edit)
	setup.input.back:SetShown(edit)
	setup.start:SetEnabled(edit)
	setup.start.back:SetShown(edit)
	setup.start.text:SetText(Comma(room.start))
	if not setup.input:HasFocus() then setup.input:SetText(room.stake) end
end

function Refresh()
	UpdateAppBadge()
	UpdateMusic()
	if not win or not win:IsVisible() then return end
	win.Apply()
	for i, row in ipairs(rows) do UpdateRow(i, row) end
	bar.Set(ButtonList())
	UpdateHistory()
	local room = lobby.Room()
	UpdateSetup(room)
	introBox:SetShown(not room)
	history:SetShown(win.wide and room ~= nil)
	trail:SetShown(not win.wide and Playing())

	local text = message
	if Playing() then
		if not Rolling() then text = view.phase == "d" and TurnText() or text .. " " .. TurnText() end
	elseif lobby.game then
		text = lobby.Note() or #lobby.game.ids < 2 and "You need 2 players. Invite a friend or add a bot."
			or Hosting() and "Ready when you are." or "Waiting for the host to start."
	elseif text == "" then
		text = lobby.Note() or "Do you dare to roll?"
	end
	if note:GetText() ~= text then
		note:SetText(text)
		ribbon.pop = 1
	end
	intro:SetText(lobby.Intro() or "Roll 1 to the last number. It only gets lower.\nRoll a 1 and you're dead!\n"
		.. "Last one alive wins, and the others trade the winner their buy in.\n\n|cffb8a898Who starts is random, so everyone has the same odds.|r\nWins: " .. Stats().wins)

	if Rolling() then return end
	if Playing() then
		SetHeat(view.phase == "d" and 1 or view.max)
		wheel.Finish()
		wheel.Set(view.phase == "t" and view.max or nil)
		if view.phase == "d" then
			local who = Who(view.turn)
			wheel.Say(who:upper(), who == "You" and "WIN!" or "WINS!", { 1, 0.82, 0.3 })
		else
			wheel.Say()
		end
	else
		scene.heat = 0.1
		wheel.Say()
		if room then
			wheel.Finish()
			wheel.Set(room.start)
		end
	end
end

local function Layout(w, h, head, compact, phone)
	local wide = w >= 760
	win.wide = wide
	local square = wide and w / h < 1.35 -- den breda mobilen: större ring, och knapparna håller sig bredvid spelarna
	local pad = compact and 12 or 18
	local n = math.max(wide and 2 or 3, lobby.Lines())
	local col = wide and Clamp(w * 0.27, 230, 330) or w - pad * 2
	local focus = wide and (w - col - pad) * (square and 0.62 or 0.6) or w / 2
	local title = wide and Clamp(h * 0.15, 80, 128) or Clamp(h * 0.105, 46, 84)
	title = math.min(title, (w - (wide and 0 or 130)) / 4.14)
	local barH, noteH = wide and 66 or 52, compact and 30 or 38
	local setH = compact and 46 or 54
	local pitch = wide and Clamp((h - 390) / 5, 40, 56) or Clamp((h - title - 170) * 0.09, 32, 52)
	local low = barH + 16 -- överkant på knappraden

	AB.Move(soundButton, "CENTER", win, "TOPRIGHT", -head / 2, -head / 2)
	AB.Move(musicButton, "CENTER", soundButton, "CENTER", -35, 0)

	-- Uppifrån: titel, insats, ring, band. I smala fönster också spelarna innan knapparna.
	local list = wide and 0 or n * pitch + 22
	local top, bottom = title + (wide and 4 or setH + 8), low + list + noteH + 10
	local size = math.min(h - top - bottom, wide and (w - col - pad) * (square and 0.7 or 0.6) or w - 14)
	local middle = wide and h - bottom - size / 2 or top + (h - top - bottom) / 2
	-- Orchens ansikte ska synas bredvid ringen: stor till vänster på bredden, annars bakom ringens axel.
	local orcH = wide and h * 0.74 or size * 1.45
	scene.Layout(w, h, focus, orcH, wide and -orcH * 0.09 or focus - size * 0.36 - orcH * 0.72, wide and title * 0.6 or top - 8, title)
	wheel.Layout(focus - w / 2, h / 2 - middle, size)

	setup:SetSize(math.min(420, col), setH)
	if wide then AB.Move(setup, "TOPRIGHT", -pad, -56) else AB.Move(setup, "TOP", 0, -title - 2) end
	setup.Layout(compact)
	local middleX = square and (w - col - pad) / 2 or focus
	local space = wide and (middleX - pad) * 2 or w - pad * 2
	ribbon:SetSize(math.min(space, 620), noteH)
	AB.Move(ribbon, "BOTTOM", win, "BOTTOMLEFT", middleX, low + list + 4)
	Font(note, compact and 13 or 18)
	note:SetWidth(ribbon:GetWidth() - 24)
	win.clockW = ribbon:GetWidth() - 36
	bar.Layout(middleX, wide and math.min(space, 620) or w - pad * 2 - (phone and 0 or 32), barH, wide and 27 or 21)

	local y0 = wide and 62 + setH or h - low - n * pitch
	local rowW, rowH = col, pitch - 5
	local face = rowH - 6
	for i, row in ipairs(rows) do
		row:SetSize(rowW, rowH)
		AB.Move(row, wide and "TOPRIGHT" or "TOP", wide and -pad or 0, -y0 - (i - 1) * pitch)
		row.ring:SetSize(face, face)
		row.portrait:SetSize(face * 0.8, face * 0.8)
		Font(row.name, Clamp(rowH * 0.37, 13, 19))
		Font(row.status, Clamp(rowH * 0.28, 10, 14))
		Font(row.roll, Clamp(rowH * 0.52, 17, 26))
		row.size = row.roll.fontSize
		row.name:SetWidth(rowW - face - 110)
		row.status:SetWidth(rowW - face - 110)
		AB.Move(row.name, "BOTTOMLEFT", row, "LEFT", face + 11, -2)
		AB.Move(row.status, "TOPLEFT", row, "LEFT", face + 11, -2)
	end
	Font(trail, 13)
	trail:SetWidth(w - pad * 2)
	AB.Move(trail, "BOTTOM", 0, low + n * pitch + 1)

	if wide then
		local from = y0 + n * pitch + 8
		history:SetSize(col, h - from - 20)
		AB.Move(history, "TOPRIGHT", -pad, -from)
		history.Layout(h - from - 20)
		introBox:SetSize(col, math.min(300, h - 90))
		AB.Move(introBox, "TOPRIGHT", -pad, -58)
	else
		introBox:SetSize(col, n * pitch + 16)
		AB.Move(introBox, "BOTTOM", 0, low + 4)
	end
	Font(intro, wide and 17 or compact and 12 or 15)
	intro:SetWidth(col - 36)
end

local function Shadow(text)
	text:SetShadowColor(0, 0, 0, 1)
	text:SetShadowOffset(1, -1.5)
	return text
end

local function BuildRow()
	local row = CreateFrame("Frame", nil, win)
	row:SetFrameLevel(win:GetFrameLevel() + 3)
	row.panel = AB.GoblinArt.Panel(row, 12, 0.9)
	row.portrait = row:CreateTexture(nil, "ARTWORK", nil, 1)
	row.ring = AB.Tex(row, "ARTWORK", "gring", 2)
	row.ring:SetVertexColor(0.75, 0.62, 0.58)
	row.ring:SetPoint("LEFT", 4, 0)
	row.portrait:SetPoint("CENTER", row.ring)
	row.name, row.status, row.roll = Shadow(AB.Text(row, 18)), Shadow(AB.Text(row, 13)), Shadow(AB.Text(row, 24))
	row.roll:SetPoint("RIGHT", -14, 0)
	row.button = lobby.RowButton(row)
	for _, text in ipairs({ row.name, row.status }) do
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false)
	end
	local shine = CreateFrame("Frame", nil, row)
	shine:SetAllPoints()
	for _, t in ipairs(AB.Nine(shine, "BACKGROUND", "gpanel", 16 / 64, 12)) do
		t:SetBlendMode("ADD")
		t:SetVertexColor(1, 0.3, 0.1)
	end
	local glow, time = 0, 0
	row.pop = 0
	function row.Tick(dt)
		time = time + dt
		glow = Clamp(glow + (row.active and dt or -dt) * 4, 0, 1)
		shine:SetAlpha(glow * (0.2 + 0.1 * math.sin(time * 5)))
		if row.pop > 0 then
			row.pop = math.max(0, row.pop - dt * 3)
			row.roll:SetTextColor(1, 0.8 + 0.2 * row.pop, 0.35 + 0.65 * row.pop)
		end
	end
	win.AddDrag(row)
	return row
end

-- Rutan med insats, pott och starttal. Värden ändrar i den när lobbyn är öppen.
local function BuildSetup()
	setup = CreateFrame("Frame", nil, win)
	setup:SetFrameLevel(win:GetFrameLevel() + 6)
	Art.Stone(setup, 17)
	local cells = {}
	for i, name in ipairs({ "Buy in", "POT", "Roll from" }) do
		local cell = CreateFrame("Frame", nil, setup)
		cell.label = Shadow(AB.Text(cell, 12))
		cell.label:SetPoint("TOP", 0, -1)
		cell.label:SetText(name)
		cell.label:SetTextColor(0.8, 0.7, 0.62)
		cells[i] = cell
	end
	setup.pot = Shadow(AB.Text(cells[2], 22))
	setup.pot:SetTextColor(1, 0.82, 0.32)

	local function Back(button)
		button.back = CreateFrame("Frame", nil, button)
		button.back:SetAllPoints()
		button.back:SetFrameLevel(cells[1]:GetFrameLevel())
		button.panel = AB.GoblinArt.Panel(button.back, 7, 1)
		button.panel.Color(0.3, 0.08, 0.06)
		button.panel.Rim(0.6)
	end
	local input = CreateFrame("EditBox", nil, cells[1])
	setup.input = input
	input:SetFrameLevel(cells[1]:GetFrameLevel() + 3)
	Back(input)
	input:SetAutoFocus(false)
	input:SetNumeric(true)
	input:SetMaxLetters(6)
	input:SetJustifyH("CENTER")
	input:SetFont(STANDARD_TEXT_FONT, 16, "")
	input:SetTextColor(1, 0.9, 0.7)
	input:SetScript("OnTextChanged", function(_, typed)
		if not typed or not Hosting() or lobby.game.playing then return end
		lobby.game.stake = Clamp(tonumber(input:GetText()) or 0, 0, D.MAX_BUYIN)
		AB.db.deathBuyIn = lobby.game.stake
		setup.pot:SetText(Comma(lobby.game.stake * #lobby.game.ids))
	end)
	input:SetScript("OnEditFocusGained", function() input.panel.Rim(1) end)
	input:SetScript("OnEditFocusLost", function()
		input.panel.Rim(0.6)
		if Hosting() and not lobby.game.playing then PostRoster() end
		Refresh()
	end)
	input:SetScript("OnEnterPressed", function() input:ClearFocus() end)
	input:SetScript("OnEscapePressed", function() input:ClearFocus() end)

	-- Klick byter starttal.
	local start = CreateFrame("Button", nil, cells[3])
	setup.start = start
	start:SetFrameLevel(cells[1]:GetFrameLevel() + 3)
	Back(start)
	start.text = Shadow(AB.Text(start, 16))
	start.text:SetPoint("CENTER")
	start.text:SetTextColor(1, 0.9, 0.7)
	start:SetScript("OnEnter", function() start.panel.Rim(1) end)
	start:SetScript("OnLeave", function() start.panel.Rim(0.6) end)
	start:SetScript("OnClick", function()
		if not Hosting() or lobby.game.playing then return end
		local pick = 1
		for i, number in ipairs(D.STARTS) do
			if number == lobby.game.start then pick = i % #D.STARTS + 1 end
		end
		lobby.game.start = D.STARTS[pick]
		AB.db.deathStart = lobby.game.start
		PostRoster()
		Refresh()
	end)

	function setup.Layout(compact)
		local w, h = setup:GetWidth() / 3 - 8, setup:GetHeight() - 12
		for i, cell in ipairs(cells) do
			cell:SetSize(w, h)
			AB.Move(cell, "CENTER", (i - 2) * (w + 2), 0)
			Font(cell.label, compact and 10 or 12)
		end
		Font(setup.pot, compact and 18 or 23)
		AB.Move(setup.pot, "BOTTOM", 0, 1)
		for i, box in pairs({ [1] = input, [3] = start }) do
			box:SetSize(math.min(94, w - 10), h - (compact and 14 or 17))
			AB.Move(box, "BOTTOM", cells[i], "BOTTOM", 0, 0)
		end
	end
	setup:Hide()
end

local function BuildHistory()
	history = CreateFrame("Frame", nil, win)
	history:SetFrameLevel(win:GetFrameLevel() + 3)
	Art.Stone(history, 24)
	local title = Shadow(AB.Text(history, 17))
	title:SetPoint("TOP", 0, -14)
	title:SetText("HISTORY")
	title:SetTextColor(1, 0.8, 0.45)
	history.lines = {}
	for i = 1, LINES do
		local line = { who = Shadow(AB.Text(history, 15)), what = Shadow(AB.Text(history, 15)) }
		line.who:SetPoint("LEFT", history, "TOPLEFT", 22, -52)
		line.what:SetPoint("RIGHT", history, "TOPRIGHT", -22, -52)
		history.lines[i] = line
	end
	function history.Layout(h)
		local step = Clamp((h - 56) / LINES, 19, 28)
		for i, line in ipairs(history.lines) do
			local y = -34 - (i - 0.5) * step
			line.who:SetPoint("LEFT", history, "TOPLEFT", 22, y)
			line.what:SetPoint("RIGHT", history, "TOPRIGHT", -22, y)
			local fits = -y + step / 2 < h - 12
			line.who:SetShown(fits)
			line.what:SetShown(fits)
			line.who:SetAlpha(1 - (i - 1) * 0.07)
			line.what:SetAlpha(1 - (i - 1) * 0.07)
		end
	end
	trail = Shadow(AB.Text(win, 13))
	trail:SetTextColor(1, 0.8, 0.35)
	trail:SetWordWrap(false)
end

local Even = AB.Smoother()
local idle, idleMax = 2, 1000
local function Animate(_, dt)
	local even = Even(dt)
	S.Tick()
	-- Ingen spelar: ringen lockar med ett tyst slag då och då.
	if not lobby.Room() and not wheel.spinning then
		idle = idle - even
		if idle <= 0 then
			idle = 2.5
			local value = math.random(idleMax)
			local after = value > 3 and value or 1000
			wheel.Roll({ value = math.max(2, value), max = idleMax }, 1000, after, true)
			idleMax = after
		end
	end
	scene.Tick(even)
	wheel.Tick(even)
	for _, row in ipairs(rows) do if row:IsShown() then row.Tick(dt) end end
	bar.Tick(dt)
	ribbon.pop = math.max(0, ribbon.pop - dt * 3)
	ribbon.panel.Color(0.1 + 0.4 * ribbon.pop, 0.05 + 0.07 * ribbon.pop, 0.05)

	local left = Playing() and view.phase == "t" and not Rolling() and Clamp(1 - (GetTime() - view.at) / TURN, 0, 1) or 0
	clock:SetShown(left > 0)
	if left > 0 then
		clock:SetWidth(math.max(1, win.clockW * left))
		if left < 0.3 and MyMove() then clock:SetVertexColor(1, 0.15, 0.1) else clock:SetVertexColor(1, 0.6, 0.2) end
	end
end

function AB.BuildDeath(d)
	win = AB.Window(d, {
		key = "death", title = "", bare = true, full = true, -- titeln finns i scenen
		x = 230, y = 60, w = 1100, h = 780,
		minW = 360, maxW = 1400, maxH = 860, phoneH = 730,
		MinH = function() return 390 + math.max(3, lobby.Lines()) * 32 end,
		Layout = Layout,
		Refresh = function() Refresh() end,
		OnShow = lobby.Sync,
	})
	local level = win:GetFrameLevel()
	scene = Art.Build(win)
	wheel = Art.Wheel(win, scene, { Land = Land, Done = Reveal, Sound = Sound })
	win.close:SetFrameLevel(level + 10)
	win.grip:SetFrameLevel(level + 10)
	musicButton = AB.GoblinArt.Switch(win, "deathMute", "cnote", "cnoteoff", "Music", UpdateMusic)
	soundButton = AB.GoblinArt.Switch(win, "deathSilent", "cspeaker", "cspeakeroff", "Sound", function() end)

	ribbon = CreateFrame("Frame", nil, win)
	ribbon:SetFrameLevel(level + 6)
	ribbon.panel, ribbon.pop = AB.GoblinArt.Panel(ribbon, 12, 0.88), 0
	ribbon.panel.Rim(0.55)
	note = Shadow(AB.Text(ribbon, 17))
	note:SetPoint("CENTER", 0, 1)
	note:SetTextColor(1, 0.92, 0.8)
	clock = ribbon:CreateTexture(nil, "ARTWORK")
	clock:SetTexture("Interface\\Buttons\\WHITE8X8")
	clock:SetHeight(3)
	clock:SetPoint("BOTTOM", 0, 4)

	introBox = CreateFrame("Frame", nil, win)
	introBox:SetFrameLevel(level + 3)
	Art.Stone(introBox, 22)
	intro = Shadow(AB.Text(introBox, 17))
	intro:SetPoint("CENTER")
	intro:SetSpacing(3)
	for i = 1, D.MAX_SEATS do rows[i] = BuildRow() end
	BuildSetup()
	BuildHistory()
	bar = Art.Buttons(win, 4)
	local ticker = CreateFrame("Frame", nil, win)
	ticker:SetScript("OnUpdate", Animate)
	win:HookScript("OnHide", function()
		local busy = Rolling()
		wheel.Finish()
		UpdateMusic()
		scene.Reset()
		if busy and view then message = Describe() end
		UpdateAppBadge()
	end)
end

function AB.ToggleDeath() win.Toggle() end
