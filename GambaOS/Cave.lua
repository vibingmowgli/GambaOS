-- Wailing Caverns: spelets gång och spelplan. Reglerna finns i CaveRules.lua, lobbyn i Lobby.lua.
-- Förlorarnas buy in hamnar i skuldboken (Debts.lua). Addonet flyttar aldrig guld självt.
local _, AB = ...
local C, Art, S = AB.Cave, AB.CaveArt, AB.CandySound
local Clamp, Font, Comma = AB.Clamp, AB.Font, Art.Comma

local TURN = 25 -- sekunder på sig att snurra
local DOTS = C.SPINS + 3 -- plats för tre skiljesnurr

local hooks = { app = "Wailing Caverns", icon = "vicon", prefix = "ABCave1",
	bots = { "Naralex", "Pythas", "Cobrahn", "Skum" }, seats = C.MAX_SEATS, fields = { "stake" } }
local lobby = AB.Lobby(hooks) -- lobby.game är spelet jag är med i
local view -- senaste läget, avkodat
local message, timer, acted = "", 0, nil
local started = false -- sant från Start tills spelet stängs
local wild = false -- sant under gratissnurren, som har egen melodi
local Refresh

local win, scene, machine, bar, ribbon, note, clock, side, head, panel, setup, intro, help, counter
local rows, squares = {}, {}

local Me, IsBot, Hosting, Seat, Name = lobby.Me, lobby.IsBot, lobby.Hosting, lobby.Seat, lobby.Name
local Post, PostRoster, UnitFor = lobby.Post, lobby.PostRoster, AB.UnitFor

local function Sound(name)
	if win and win:IsVisible() and not AB.db.caveSilent then S.Play(name) end
end

-- Melodin spelas från Start tills spelet stängs, så länge fönstret syns.
local function UpdateMusic()
	local on = win ~= nil and win:IsVisible() and started and not AB.db.caveMute
	S.Music(on, "vmusic")
	S.Music(on and wild, "vrush")
end

---------------------------------------------------------------------------
-- Läget
---------------------------------------------------------------------------
local function Spinning() return machine ~= nil and machine.spinning and not machine.quiet end
local function Playing() return view ~= nil and lobby.game ~= nil and lobby.game.playing end

local function MyMove(phase)
	return Playing() and not Spinning() and acted ~= view.n and view.phase == phase and lobby.game.ids[view.turn] == Me()
end
local function CanSpin() return MyMove("t") end

local function UpdateAppBadge()
	local hidden = not (win and win:IsVisible())
	AB.SetBadge(hooks.app, (lobby.Invited() or CanSpin()) and hidden and 1 or 0)
end

local function Stats()
	AB.db.caveStats = AB.db.caveStats or { wins = 0 }
	return AB.db.caveStats
end

local function Who(seat) return Name(lobby.game.ids[seat] or "") end

-- Vad som hände i det senaste snurret.
local function Describe()
	local last = view.last
	if not last then return "The cavern is awake. Good luck!" end
	local who, points = Who(last.seat), Comma(C.Worth(last))
	local get = who == "You" and "You get " or who .. " gets "
	if last.points == 0 then return "Nothing this time. " .. get .. "+" .. points .. "." end
	if last.free > 0 then return get .. "+" .. points .. " with " .. last.free .. " free spins!" end
	return get .. "+" .. points .. (last.mult > 1 and " with x" .. last.mult .. "." or ".")
end

local function TurnText()
	local who = Who(view.turn)
	local mine = who == "You"
	if view.phase == "d" then return who .. (mine and " win " or " wins ") .. "the pot of " .. Comma(C.Pot(view)) .. "g!" end
	local count = #view.seats[view.turn].spins
	local tail = count == C.SPINS - 1 and " Final spin starts at x2!" or count >= C.SPINS and " Tie-breaker!" or ""
	return (mine and "Your turn, spin!" or who .. "'s turn.") .. tail
end

-- Snurret är över på skärmen: visa ställningen och vems tur det är.
local function Reveal()
	message = view and lobby.game and Describe() or ""
	Refresh()
	if not Playing() or not win or not win:IsVisible() then return end
	local row = view.last and rows[view.last.seat]
	if row then row.pop = 1 end
	if view.phase == "d" then
		if lobby.game.ids[view.turn] == Me() then scene.Say("win", 4, C.Pot(view)) end
		scene.Rain(4)
		scene.Strike(1.2)
		scene.Pay(panel, rows[view.turn], 12)
		Sound("vfinish")
	elseif CanSpin() then
		Sound("vturn")
	end
end

local function Receive(text)
	local new = C.Decode(text)
	if not new or #new.seats ~= #lobby.game.ids then return end
	local old = view
	if old and new.n <= old.n then return end
	view, acted, started, wild = new, nil, true, false
	view.at = GetTime()
	local wait = new.ev ~= "s" and Art.Duration(new.last) or 0
	AB.Debts.Round(hooks.app, lobby.game, new, old, new.ev == "s", wait)
	if machine then machine.Finish() end
	if new.phase == "d" and (not old or old.phase ~= "d") and lobby.game.ids[new.turn] == Me() and Stats().last ~= lobby.game.id .. ":" .. new.n then
		Stats().wins, Stats().last = Stats().wins + 1, lobby.game.id .. ":" .. new.n -- räkna inte om vid återkoppling
	end
	local visible = win ~= nil and win:IsVisible()
	if new.ev == "s" then
		message = Describe()
		if machine then machine.Clear() end
		Refresh()
		if visible then
			for i in ipairs(new.seats) do scene.Pay(rows[i], panel, 4) end
			Sound("vstart")
		end
		return
	end
	view.at = view.at + wait
	-- Den som inte ser spelet, eller kommer tillbaka mitt i, får läget direkt.
	if not visible or not old and new.n > 2 then
		if machine then machine.Put(new.last) end
		Reveal()
		return
	end
	local who = Who(new.last.seat)
	message = who .. (who == "You" and " spin..." or " spins...")
	machine.Spin(new.last)
	Refresh()
end

---------------------------------------------------------------------------
-- Värden
---------------------------------------------------------------------------
-- Bottar, och spelare som inte hinner, får sitt drag gjort. e: läget, after: direkt efter ett drag.
function hooks.Plan(e, after)
	timer = timer + 1
	if e.phase == "d" then return end
	local wait = not after and math.max(0, view.at - GetTime()) -- efter det som visas just nu
		or (e.ev == "s" or not e.last) and 1.6 or Art.Duration(e.last)
	local mine, seat = timer, e.turn
	C_Timer.After(wait + (IsBot(lobby.game.ids[seat]) and 0.9 + math.random() or TURN), function()
		if mine == timer then lobby.Auto(seat) end
	end)
end

local function StartGame()
	if #lobby.game.ids < 2 then return end
	setup.input:ClearFocus()
	lobby.Begin()
end

---------------------------------------------------------------------------
-- Reglerna, som alla räknar ut själva (se Fair.lua)
---------------------------------------------------------------------------
function hooks.Fresh(p, count, random) return C.New(count, p[1], random) end
-- P: snurra
function hooks.Step(e, seat, act)
	if e.turn ~= seat then return false end
	return (act == "A" or act == "P") and C.Spin(e, seat)
end
-- Gratissnurren tar tid att visa, och den tiden räknas inte som betänketid.
function hooks.Duty(e, seat)
	if e.phase == "d" or e.turn ~= seat then return end
	return "t" .. e.limit .. #e.seats[seat].spins, TURN + (e.last and Art.Duration(e.last) or 0)
end
hooks.Encode, hooks.Save, hooks.Load = C.Encode, C.Encode, C.Decode

local function NewGame()
	lobby.New({ stake = AB.db.caveBuyIn or 100 })
end

---------------------------------------------------------------------------
-- Det lobbyn behöver veta
---------------------------------------------------------------------------
function hooks.Refresh() Refresh() end
function hooks.Visible() return win ~= nil and win:IsVisible() end
function hooks.Open() if not hooks.Visible() then AB.ToggleCave() end end
function hooks.Message(text) message = text end
function hooks.Over() return view ~= nil and view.phase == "d" end
function hooks.Invited(who, room) return who .. " dares you to enter the Wailing Caverns!" .. AB.BuyIn(room) end
hooks.Receive = Receive
hooks.Start = StartGame

function hooks.Reset(closed)
	view, timer, wild = nil, timer + 1, false
	if machine then machine.Clear() end
	if not closed then return end
	started = false
end

function hooks.Drop() end

---------------------------------------------------------------------------
-- Spelarens val
---------------------------------------------------------------------------
local function Act()
	local n = view.n
	acted = n
	lobby.Play("P", nil, nil, lobby.Now())
	-- Kom det inget svar? Låt spelaren försöka igen.
	C_Timer.After(4, function()
		if acted == n then
			acted = nil
			Refresh()
		end
	end)
	Refresh()
end
local function Spin() if CanSpin() then Act() end end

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
	elseif view and view.phase == "d" and not Spinning() then
		return lobby.OverButtons(StartGame)
	end
	return { { text = "SPIN", off = not CanSpin(), func = Spin, pulse = true }, lobby.LeaveButton() }
end

local function UpdateRow(i, row)
	local room = lobby.Room()
	local id, status, joined, alpha = lobby.Row(i)
	row:SetShown(id ~= nil)
	if not id then return end
	local unit = UnitFor(id)
	row.name:SetText(Name(id))
	local class = unit and select(2, UnitClass(unit))
	local color = class and RAID_CLASS_COLORS[class]
	if color then row.name:SetTextColor(color.r, color.g, color.b) else row.name:SetTextColor(0.8, 0.88, 0.78) end
	row.back:SetAlpha(1)
	-- Bred rad: knappen till höger, och läget flyttar undan. Smal: knappen längst ned.
	local h, wide = row:GetHeight(), win.wide
	local taken = row.button.Update(i, wide and h - 14 or h * 0.34, row:GetWidth() - 8)
	if wide then
		AB.Move(row.button, "RIGHT", -8, 0)
		AB.Move(row.status, "RIGHT", row, "BOTTOMRIGHT", -13 - (taken > 0 and taken + 4 or 0), h * 0.27)
	else
		AB.Move(row.button, "BOTTOM", 0, 4)
		AB.Move(row.status, "CENTER", row, "CENTER", 0, h * (taken > 0 and 0.05 or -0.14))
	end
	local seat = Playing() and view.seats[i] or nil
	row.active, row.winner = false, false
	row.total:SetShown(seat ~= nil)
	row.status:SetShown(seat == nil or win.wide)
	for k, dot in ipairs(row.dots) do dot:SetShown(seat ~= nil and k <= math.max(C.SPINS, view.limit)) end
	if not seat then
		row:SetAlpha(alpha)
		row.status:SetText(status)
		row.Rim(joined and not room.playing and 0.5 or 0.3, joined and not room.playing and 0.95 or 0.36, 0.32)
		return
	end

	-- Det pågående snurret räknas in först när det är klart.
	local busy = Spinning() and view.last.seat == i
	local count, total = #seat.spins, C.Total(seat)
	if busy then
		total = total - seat.spins[count]
		count = count - 1
	end
	row.target, row.count = total, count
	for k, dot in ipairs(row.dots) do
		if k <= count then dot.fill:SetVertexColor(0.55, 1, 0.25) else dot.fill:SetVertexColor(0.1, 0.13, 0.11) end
	end
	local ended = view.phase == "d" and not Spinning()
	row.winner = ended and view.turn == i
	row.active = busy or not Spinning() and not ended and view.turn == i
	row:SetAlpha(seat.out and not busy and not row.winner and 0.55 or 1)
	row.status:SetText(row.winner and "Winner!" or busy and "spinning" or row.active and "up next" or "")
	if row.winner then row.Rim(1, 0.82, 0.3) elseif row.active then row.Rim(0.6, 1, 0.3) else row.Rim(0.2, 0.2, 0.17) end
end

local function Say(text)
	if note:GetText() == text then return end
	note:SetText(text)
	ribbon.pop = 1
end

local function HeadText()
	if not Playing() then
		local room = lobby.Room()
		return room and "PLAYERS " .. #room.ids .. " OF " .. C.MAX_SEATS or "ENTER THE CAVERN"
	end
	if view.phase == "d" and not Spinning() then return "THE CAVERN SLEEPS" end
	local seat = view.seats[Spinning() and view.last.seat or view.turn]
	local spin = #seat.spins + ((view.phase == "t" and not Spinning()) and 1 or 0)
	return spin > C.SPINS and "TIE-BREAKER" or spin == C.SPINS and "FINAL SPIN: x2" or "SPIN " .. math.max(1, spin) .. " OF " .. C.SPINS
end

local STEPS = { 0, 5, 10, 25, 50, 100, 250, 500, 1000, 2500, 5000, 10000 }
local function Stake(value)
	lobby.game.stake = Clamp(value, 0, C.MAX_BUYIN)
	AB.db.caveBuyIn = lobby.game.stake
end
local function StepStake(way)
	if not Hosting() or lobby.game.playing then return end
	local now, pick = lobby.game.stake, nil
	for i = way > 0 and 1 or #STEPS, way > 0 and #STEPS or 1, way do
		if (STEPS[i] - now) * way > 0 then pick = STEPS[i] break end
	end
	if not pick then return end
	setup.input:ClearFocus()
	Stake(pick)
	PostRoster()
	Refresh()
end

function Refresh()
	UpdateAppBadge()
	UpdateMusic()
	if not win or not win:IsVisible() then return end
	win.Apply()
	for i, row in ipairs(rows) do UpdateRow(i, row) end
	local list = ButtonList()
	bar.Set(list)
	local room = lobby.Room()
	local open = room ~= nil and not room.playing
	side:SetShown(room == nil)
	intro:SetShown(room == nil)
	setup:SetShown(open)
	panel:SetShown(room ~= nil or win.wide)
	head:SetText(HeadText())
	counter:SetShown(Playing() and #list < 3 or not win.wide and room ~= nil) -- i Wide ligger tre knappar över räknaren
	local mid, right = panel[2], panel[3]
	mid.label:SetText(open and "BUY IN" or "POT")
	mid.value:SetShown(not open)
	right.label:SetText(open and "POT" or "WIN")
	if open then
		local pot = Comma(room.stake * #room.ids) .. "g"
		right.value:SetText(pot)
		panel[1].label:SetText("PLAYERS")
		panel[1].value:SetText(#room.ids .. " of " .. C.MAX_SEATS)
		setup.input:SetEnabled(Hosting())
		setup.less:SetShown(Hosting())
		setup.more:SetShown(Hosting())
		if not setup.input:HasFocus() then setup.input:SetText(room.stake) end
	elseif Playing() then
		mid.value:SetText(Comma(C.Pot(view)) .. "g")
		panel[1].label:SetText("YOUR TOTAL")
	else
		mid.value:SetText("-")
		panel[1].label:SetText("WINS")
		panel[1].value:SetText(Stats().wins)
		right.value:SetText("-")
	end
	intro:SetText(lobby.Intro() or "Everyone pays the same buy in and spins 5 times.\nHighest total wins the pot, and the others trade the winner their buy in."
		.. "\n\nEggs hatch into wilds and raise the multiplier. 3 banners give free spins!\n|cffc8b890Click ? to see what pays.|r")

	local text = message
	if Playing() then
		if not Spinning() then text = view.phase == "d" and TurnText() or text .. " " .. TurnText() end
	elseif lobby.game then
		text = lobby.Note() or #lobby.game.ids < 2 and "You need 2 players. Invite a friend or add a bot."
			or Hosting() and "Ready when you are." or "Waiting for the host to start."
	elseif text == "" then
		text = lobby.Note() or "Something is hissing in the dark..."
	end
	Say(text)
end

-- Panelen med tre rutor: min summa, potten eller buy in, och vinsten.
local function LayoutPanel(x, y, w, h)
	Art.Size(panel, w, h)
	AB.Move(panel, "TOPLEFT", x, -y)
	for i, cell in ipairs(panel) do
		local cx = w * (i == 1 and 0.17 or i == 2 and 0.5 or 0.83)
		Font(cell.label, Clamp(h * 0.2, 10, 19))
		Font(cell.value, Clamp(math.min(h * 0.33, w * 0.05), 13, 32))
		AB.Move(cell.label, "CENTER", panel, "TOPLEFT", cx, -h * 0.3)
		AB.Move(cell.value, "CENTER", panel, "TOPLEFT", cx, -h * 0.63)
		if cell.line then
			cell.line:SetSize(3, h * 0.72)
			AB.Move(cell.line, "CENTER", panel, "TOPLEFT", w * (i == 1 and 0.335 or 0.665), -h / 2)
		end
	end
	setup:SetSize(w * 0.32, h * 0.5)
	AB.Move(setup, "CENTER", panel, "TOPLEFT", w * 0.5, -h * 0.63)
	local button = Clamp(h * 0.4, 20, 40)
	Art.Size(setup.less, button, button)
	Art.Size(setup.more, button, button)
	setup.input:SetSize(math.max(46, w * 0.31 - button * 2 - 14), button)
	setup.input:SetFont(STANDARD_TEXT_FONT, Clamp(button * 0.62, 13, 22), "")
end

local function Layout(w, h, headH, compact, phone)
	local wide = w >= 760 and w / h >= 1.45
	win.wide = wide
	local n = math.max(1, lobby.Lines())
	local o = { wide = wide }
	if wide then
		-- Som användarens bild (1674 x 898 under menyraden). Bakgrunden följer fönstret, allt annat behåller formen.
		local sx, sy = w / 1674, h / 898
		local s = math.min(sx, sy)
		o.s, o.medal = s, 1
		o.gx, o.gy = 839 * sx, 449.5 * sy
		o.title = { x = o.gx, y = o.gy - 357 * s, w = 690 * s }
		o.free = { x = o.gx - 721 * s, y = 0, s = s, rope = true }
		o.ways = { x = o.gx + 473 * s, y = 0, s = s, rope = true }
		o.snake = { x = 18 * sx, y = 418 * sy, h = 162 * sy }
		o.torch = { x = 250 * sx, y = 545 * sy, s = s }
		-- Raden längst ned
		local top, high = o.gy + 320 * s, 106 * s
		top = top + math.max(0, h - top - high - 14 * s) * 0.6
		local ribbonH = Clamp(24 * s, 20, 30)
		ribbon:SetSize(1000 * s, ribbonH)
		AB.Move(ribbon, "CENTER", win, "TOPLEFT", o.gx, -(o.gy + 287 * s + (top - o.gy - 287 * s) / 2))
		Font(note, Clamp(17 * s, 11, 19))
		note:SetWidth(980 * s)
		win.clockW = 960 * s
		local q, left = 78 * s, 34 * sx
		for i, b in ipairs(squares) do
			Art.Size(b.frame, q, q)
			AB.Move(b.frame, "TOPLEFT", left + (i - 1) * (q + 5 * s), -top - (high - q) / 2)
		end
		local x = left + 3 * (q + 5 * s) + 8 * s
		local spinW = 352 * s
		local spinX = w - 30 * sx - spinW
		local countW = 214 * s
		LayoutPanel(x, top, spinX - countW - 20 * s - x, high)
		Art.Size(counter, countW, high * 0.5)
		AB.Move(counter, "TOPLEFT", spinX - countW - 8 * s, -top)
		Font(head, Clamp(20 * s, 11, 20))
		bar.Layout({ x = spinX, y = top - 12 * s, w = spinW, h = 130 * s, font = Clamp(46 * s, 20, 44) },
			{ x = spinX - countW - 8 * s, y = top, w = countW, h = high, single = high * 0.46, font = Clamp(20 * s, 11, 20) })
		-- Spelarna till höger, framför vattnet
		local sideX = o.gx + 566 * s
		local sideW = w - 10 - sideX
		local y, rowGap = 212 * s, 6 * s
		local rowH = math.min(92 * s, (top - 16 * s - y - rowGap * 4) / 5)
		for i, row in ipairs(rows) do
			row:SetSize(sideW, rowH)
			AB.Move(row, "TOPLEFT", sideX, -y - (i - 1) * (rowH + rowGap))
			row.Layout(true, sideW, rowH)
		end
		Art.Size(side, sideW, top - 16 * s - y)
		AB.Move(side, "TOPLEFT", sideX, -y)
		Font(intro, Clamp(sideW * 0.062, 11, 18))
		intro:SetWidth(sideW - 34 * s)
	else
		-- Mobilen och smala fönster: titeln, skyltarna, spelplanen, text, panelen, spelarna och knapparna.
		local pad = 8
		local titleW = math.min(w * 0.7, h * 0.52, 560)
		local titleH = titleW * 218 / 782
		local signS = Clamp(math.min(w * 0.31 / 262, h * 0.105 / 128), 0.3, 0.8)
		local signH = 130 * signS
		local rowH, barH, panelH = phone and 66 or 54, phone and 64 or 48, phone and 58 or 46
		local ribbonH = 26
		local rest = ribbonH + panelH + rowH + barH + 6 * 4 + (phone and 14 or 10)
		local s = math.min((w - 10) / Art.FRAME_W, (h - 6 - titleH - signH - rest) / (Art.FRAME_H + 6))
		local spare = math.max(0, h - 6 - titleH - signH - rest - s * (Art.FRAME_H + 6))
		o.s, o.medal = s, 1.25
		o.title = { x = w / 2 + (compact and 14 or 0), y = 6 + titleH / 2 + spare * 0.12, w = titleW }
		local signY = 6 + titleH + spare * 0.25
		o.free = { x = pad, y = signY, s = signS }
		o.ways = { x = w - pad - 200 * signS, y = signY, s = signS }
		o.gx, o.gy = w / 2, signY + signH + spare * 0.1 + s * Art.FRAME_H / 2
		local q = Clamp(signH * 0.66, 32, 48)
		local from, to = pad + 262 * signS, w - pad - 200 * signS
		for i, b in ipairs(squares) do
			Art.Size(b.frame, q, q)
			AB.Move(b.frame, "CENTER", win, "TOPLEFT", (from + to) / 2 + (i - 2) * (q + 4), -signY - signH / 2)
		end
		local y = o.gy + s * Art.FRAME_H / 2 + 6 + spare * 0.15
		local full = math.min(w - pad * 2, 900)
		ribbon:SetSize(full, ribbonH)
		AB.Move(ribbon, "TOP", 0, -y)
		Font(note, compact and 12 or 14)
		note:SetWidth(full - 14)
		win.clockW = full - 24
		y = y + ribbonH + 6
		Art.Size(side, full, math.max(20, h - y - barH - 18))
		AB.Move(side, "TOP", 0, -y)
		Font(intro, compact and h < 640 and 11 or 13)
		intro:SetWidth(full - 34)
		local countW = math.min(full * 0.28, 170)
		Art.Size(counter, countW, panelH)
		AB.Move(counter, "TOPLEFT", (w + full) / 2 - countW, -y)
		Font(head, compact and 11 or 14)
		LayoutPanel((w - full) / 2, y, full - countW - 4, panelH)
		y = y + panelH + 6 + spare * 0.2
		local each = math.min((full - 4 * (n - 1)) / n, 190)
		local x = (w - each * n - 4 * (n - 1)) / 2
		for i, row in ipairs(rows) do
			row:SetSize(each, rowH)
			AB.Move(row, "TOPLEFT", x + (i - 1) * (each + 4), -y)
			row.Layout(false, each, rowH)
		end
		bar.Layout({ x = (w - full) / 2, y = h - barH - (phone and 12 or 8), w = full - (phone and 0 or 22), h = barH, font = phone and 27 or 20 })
	end
	head:SetWidth(counter:GetWidth() - 12)
	scene.Layout(w, h, o)
	machine.Layout(o.s)
	help.Layout(math.min(w - 24, 820), h - (compact and 60 or 24), compact and 50 or 12, compact)
end

local function Shadow(text)
	text:SetShadowColor(0, 0, 0, 1)
	text:SetShadowOffset(1, -1.5)
	return text
end

local function BuildRow()
	local row = CreateFrame("Frame", nil, win)
	row:SetFrameLevel(win:GetFrameLevel() + 7)
	row.back = CreateFrame("Frame", nil, row)
	row.back:SetAllPoints()
	row.back:SetFrameLevel(win:GetFrameLevel() + 6)
	Art.Wood(row.back, 20)
	row.Fill, row.Rim = Art.Panel(row, 8)
	row.name, row.total, row.status = Shadow(AB.Text(row, 17)), Shadow(AB.Text(row, 19)), Shadow(AB.Text(row, 12))
	row.name:SetWordWrap(false)
	row.status:SetWordWrap(false)
	row.total:SetTextColor(1, 0.85, 0.42)
	row.status:SetTextColor(0.8, 0.86, 0.78)
	row.button = lobby.RowButton(row)
	row.dots = {}
	for k = 1, DOTS do
		local dot = CreateFrame("Frame", nil, row)
		dot.ring, dot.fill = AB.Tex(dot, "ARTWORK", "dot", 1), AB.Tex(dot, "ARTWORK", "dot", 2)
		dot.ring:SetAllPoints()
		dot.fill:SetPoint("CENTER")
		if k == C.SPINS then dot.ring:SetVertexColor(1, 0.82, 0.24) else dot.ring:SetVertexColor(0.42, 0.36, 0.28) end -- det sista snurret har guldring
		row.dots[k] = dot
	end
	row.value, row.target, row.pop, row.count = 0, 0, 0, 0
	local lit, time = 0, 0
	function row.Layout(wide, w, h)
		local size = wide and Clamp(math.min(h * 0.24, w * 0.055), 9, 14) or math.min(12, w / 8)
		for k, dot in ipairs(row.dots) do
			dot:SetSize(size, size)
			dot.fill:SetSize(size * 0.72, size * 0.72)
			if wide then AB.Move(dot, "LEFT", row, "BOTTOMLEFT", 14 + (k - 1) * size * 1.45, h * 0.27)
			else AB.Move(dot, "CENTER", row, "BOTTOM", (k - (math.max(C.SPINS, view and view.limit or 0) + 1) / 2) * size * 1.25, h * 0.17) end
		end
		row.size = wide and Clamp(h * 0.38, 15, 24) or Clamp(h * 0.29, 13, 19)
		Font(row.name, wide and Clamp(h * 0.33, 13, 21) or Clamp(w * 0.12, 10, 15))
		Font(row.status, wide and Clamp(math.min(h * 0.25, w * 0.06), 10, 16) or 12)
		Font(row.total, row.size)
		if wide then
			row.name:SetJustifyH("LEFT")
			row.name:SetWidth(w * 0.6)
			row.status:SetWidth(w * 0.42)
			AB.Move(row.name, "LEFT", row, "TOPLEFT", 13, -h * 0.32)
			AB.Move(row.total, "RIGHT", row, "TOPRIGHT", -13, -h * 0.32)
			row.status:SetJustifyH("RIGHT")
			AB.Move(row.status, "RIGHT", row, "BOTTOMRIGHT", -13, h * 0.27)
		else
			row.name:SetJustifyH("CENTER")
			row.name:SetWidth(w - 8)
			row.status:SetWidth(w - 6)
			AB.Move(row.name, "CENTER", row, "TOP", 0, -h * 0.2)
			AB.Move(row.total, "CENTER", row, "CENTER", 0, -h * 0.01)
			row.status:SetJustifyH("CENTER")
			AB.Move(row.status, "CENTER", row, "CENTER", 0, -h * 0.14)
		end
	end
	function row.Tick(dt)
		time = time + dt
		lit = Clamp(lit + ((row.active or row.winner) and dt or -dt) * 4, 0, 1)
		local beat = lit * (0.85 + 0.15 * math.sin(time * 5))
		row.Fill(0.06 + (row.winner and 0.3 or 0.06) * beat, 0.055 + (row.winner and 0.2 or 0.24) * beat, 0.04 + 0.03 * beat, 0.55 + 0.35 * beat)
		local gap = row.target - row.value
		if gap ~= 0 then
			local step = math.max(60, math.abs(gap) * 5) * dt
			row.value = math.abs(gap) <= step and row.target or row.value + (gap > 0 and step or -step)
		end
		row.total:SetText(Comma(math.floor(row.value + 0.5)))
		if row.pop > 0 then
			row.pop = math.max(0, row.pop - dt * 2.5)
			row.total:SetTextColor(1, 0.85 + 0.15 * row.pop, 0.42 + 0.58 * row.pop)
		end
	end
	win.AddDrag(row)
	return row
end

-- Panelen: min summa, potten och vinsten. I lobbyn ställer värden in buy in i mitten.
local function BuildPanel()
	local level = win:GetFrameLevel()
	panel = CreateFrame("Frame", nil, win)
	panel:SetFrameLevel(level + 6)
	Art.Wood(panel, 26)
	for i = 1, 3 do
		local cell = { label = Shadow(AB.Text(panel, 14)), value = Shadow(AB.Text(panel, 22)), at = 0, to = 0 }
		cell.label:SetWordWrap(false)
		cell.value:SetWordWrap(false)
		cell.label:SetTextColor(0.93, 0.82, 0.58)
		cell.value:SetTextColor(i == 3 and 1 or 0.96, i == 3 and 0.86 or 0.93, i == 3 and 0.15 or 0.84)
		if i < 3 then
			cell.line = panel:CreateTexture(nil, "ARTWORK")
			cell.line:SetColorTexture(0.32, 0.22, 0.14)
		end
		panel[i] = cell
	end
	-- Siffrorna räknar upp mot sitt mål.
	local function Count(cell, to, dt)
		local gap = to - cell.at
		if gap < 0 then cell.at = to elseif gap > 0 then cell.at = math.min(to, cell.at + math.max(40, gap * 6) * dt) end
		local shown = math.floor(cell.at + 0.5)
		if cell.shown ~= shown then
			cell.shown = shown
			cell.value:SetText(Comma(shown))
		end
	end
	function panel.Tick(dt)
		if not Playing() then
			panel[1].shown, panel[3].shown = nil, nil -- lobbyn skriver annat i samma rutor
			return
		end
		local mine
		for i, id in ipairs(lobby.game.ids) do if id == Me() then mine = rows[i] end end
		Count(panel[1], mine and mine.target or 0, dt)
		Count(panel[3], machine.won, dt)
	end

	setup = CreateFrame("Frame", nil, panel)
	setup:SetFrameLevel(level + 8)
	local function Round(text, way)
		local b = CreateFrame("Button", nil, setup)
		b:SetFrameLevel(level + 9)
		Art.Wood(b, 11)
		local mark = Shadow(AB.Text(b, 20))
		mark:SetPoint("CENTER", 0, 1)
		mark:SetText(text)
		mark:SetTextColor(1, 0.86, 0.45)
		b:SetScript("OnClick", function() StepStake(way) end)
		b:SetScript("OnEnter", function() mark:SetTextColor(1, 1, 0.85) end)
		b:SetScript("OnLeave", function() mark:SetTextColor(1, 0.86, 0.45) end)
		return b
	end
	setup.less, setup.more = Round("-", -1), Round("+", 1)
	setup.less:SetPoint("LEFT", 2, 0)
	setup.more:SetPoint("RIGHT", -2, 0)
	local input = CreateFrame("EditBox", nil, setup)
	setup.input = input
	input:SetPoint("CENTER")
	local FieldFill, FieldRim = Art.Panel(input, 8)
	FieldFill(0.03, 0.025, 0.02)
	FieldRim(0.45, 0.36, 0.22)
	input:SetAutoFocus(false)
	input:SetNumeric(true)
	input:SetMaxLetters(6)
	input:SetJustifyH("CENTER")
	input:SetFont(STANDARD_TEXT_FONT, 18, "")
	input:SetTextColor(1, 1, 1)
	input:SetScript("OnTextChanged", function(_, typed)
		if not typed or not Hosting() or lobby.game.playing then return end
		Stake(tonumber(input:GetText()) or 0)
		panel[3].value:SetText(Comma(lobby.game.stake * #lobby.game.ids) .. "g")
	end)
	input:SetScript("OnEditFocusGained", function() FieldRim(0.6, 1, 0.4) end)
	input:SetScript("OnEditFocusLost", function()
		FieldRim(0.45, 0.36, 0.22)
		if Hosting() and not lobby.game.playing then PostRoster() end
		Refresh()
	end)
	input:SetScript("OnEnterPressed", function() input:ClearFocus() end)
	input:SetScript("OnEscapePressed", function() input:ClearFocus() end)
	setup:Hide()

	counter = CreateFrame("Frame", nil, win)
	counter:SetFrameLevel(level + 6)
	Art.Wood(counter, 18)
	head = Shadow(AB.Text(counter, 16))
	head:SetPoint("CENTER", 0, 1)
	head:SetTextColor(0.96, 0.9, 0.74)
end

-- Hjälpsidan. Alla siffror tas från reglerna, så att de alltid stämmer.
local function BuildHelp()
	local sheet = CreateFrame("Button", nil, win)
	sheet:SetFrameLevel(win:GetFrameLevel() + 13)
	local Fill, Rim = Art.Panel(sheet, 16)
	Fill(0.05, 0.045, 0.035, 0.98)
	Rim(0.6, 0.46, 0.26)
	sheet:Hide()
	win.AddDrag(sheet)
	sheet:SetScript("OnClick", function() sheet:Hide() end)
	local function Line(r, g, b)
		local text = Shadow(AB.Text(sheet, 14))
		text:SetTextColor(r or 1, g or 1, b or 1)
		return text
	end
	local rules, foot = Line(), Line(0.86, 0.8, 0.68)
	rules:SetPoint("TOP", 0, -14)
	rules:SetText("The same symbol on 3 or more reels in a row, from the left, pays. Points are multiplied by the number of ways and by the multiplier. "
		.. "Winners disappear and new symbols fall down, until nothing more wins.")
	local header, lines, extras = {}, {}, {}
	for k = 1, 4 do
		header[k] = Line(1, 0.85, 0.4)
		header[k]:SetText(k + 2 .. " reels")
	end
	for i = C.EGG - 1, 1, -1 do -- bäst först
		local symbol = C.SYMBOLS[i]
		local line = { icon = AB.Tex(sheet, "ARTWORK", "vsym", 3), name = Line() }
		Art.Symbol(line.icon, i)
		line.name:SetText(symbol[1])
		line.name:SetWordWrap(false)
		for k = 1, 4 do
			line[k] = Line()
			line[k]:SetText(symbol[3][k])
		end
		lines[#lines + 1] = line
	end
	for _, e in ipairs({
		{ C.EGG, "|cff90ff60Deviate Egg:|r hatches when nothing more wins. Blasts all around it, turns wild, adds +1 to the multiplier and opens a 4th row." },
		{ C.WILD, "|cffffd040Hatchling:|r wild, counts as any paying symbol. Only comes from eggs." },
		{ 7, ("|cff60d8ffMutanus feasts:|r 1 spin in %d. He eats all letters, and only better symbols take their place."):format(C.MUTANUS_ODDS) },
		{ C.SCATTER, ("|cffff7050Scatter:|r 3 or more, about 1 spin in %d. %d free spins, +1 for each extra. The first has an egg for sure, and the multiplier never goes down."):format(C.FREE_ODDS, C.FREE) },
		{ 9, "|cffffd890Final spin:|r everyone's 5th spin starts at x2. A tie means one more spin each." },
	}) do
		local extra = { icon = AB.Tex(sheet, "ARTWORK", "vsym", 3), text = Line() }
		Art.Symbol(extra.icon, e[1])
		extra.text:SetText(e[2])
		extra.text:SetJustifyH("LEFT")
		extras[#extras + 1] = extra
	end
	foot:SetText(("Any win: %.0f%% of all spins. No win gives %d points. Average spin: about %d points, most possible: %s. Everyone has exactly the same odds.")
		:format(C.HIT, C.NONE, C.AVERAGE, Comma(C.MAX)))

	function sheet.Layout(w, h, top, compact)
		sheet:SetSize(w, h)
		AB.Move(sheet, "TOP", 0, -top)
		local size = h < 460 and 10 or h < 560 and 11 or compact and 12 or Clamp(h * 0.023, 12, 16)
		local headH, footH = size * (compact and 5.6 or 3), size * (compact and 4.6 or 2.8)
		local tall = compact and 2.4 or 1.15
		local unit = (h - headH - footH - 36) / (1 + #lines + #extras * tall)
		Font(rules, size)
		Font(foot, size)
		rules:SetWidth(w - 30)
		foot:SetWidth(w - 30)
		AB.Move(foot, "BOTTOM", 0, 12)
		local y = 14 + headH
		local X = { 0.55, 0.67, 0.79, 0.91 }
		for k, text in ipairs(header) do
			Font(text, size)
			AB.Move(text, "CENTER", sheet, "TOPLEFT", w * X[k], -y - unit / 2)
		end
		y = y + unit
		for _, line in ipairs(lines) do
			local icon = math.min(unit * 1.12, 50)
			line.icon:SetSize(icon, icon)
			AB.Move(line.icon, "CENTER", sheet, "TOPLEFT", 36, -y - unit / 2)
			Font(line.name, size)
			line.name:SetJustifyH("LEFT")
			AB.Move(line.name, "LEFT", sheet, "TOPLEFT", 64, -y - unit / 2)
			for k = 1, 4 do
				Font(line[k], size)
				AB.Move(line[k], "CENTER", sheet, "TOPLEFT", w * X[k], -y - unit / 2)
			end
			y = y + unit
		end
		for _, extra in ipairs(extras) do
			local icon = math.min(unit * tall, 50)
			extra.icon:SetSize(icon, icon)
			AB.Move(extra.icon, "CENTER", sheet, "TOPLEFT", 36, -y - unit * tall / 2)
			Font(extra.text, size)
			extra.text:SetWidth(w - 80)
			AB.Move(extra.text, "LEFT", sheet, "TOPLEFT", 64, -y - unit * tall / 2)
			y = y + unit * tall
		end
	end
	return sheet
end

-- Tre knappar i träram: hjälp, musik och ljud.
local function BuildSquares()
	local level = win:GetFrameLevel()
	for i = 1, 3 do
		local frame = CreateFrame("Frame", nil, win)
		frame:SetFrameLevel(level + 9)
		Art.Wood(frame, 18)
		local b
		if i == 1 then
			b = CreateFrame("Button", nil, frame)
			local mark = Shadow(AB.Text(b, 26))
			mark:SetPoint("CENTER")
			mark:SetText("?")
			mark:SetTextColor(1, 0.86, 0.5)
			b:SetScript("OnEnter", function() mark:SetTextColor(1, 1, 0.9) end)
			b:SetScript("OnLeave", function() mark:SetTextColor(1, 0.86, 0.5) end)
			b:SetScript("OnClick", function() help:SetShown(not help:IsShown()) end)
		elseif i == 2 then
			b = AB.GoblinArt.Switch(win, "caveMute", "cnote", "cnoteoff", "Music", UpdateMusic)
		else
			b = AB.GoblinArt.Switch(win, "caveSilent", "cspeaker", "cspeakeroff", "Sound", function() end)
		end
		b:SetFrameLevel(level + 14)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", frame, 2, -2)
		b:SetPoint("BOTTOMRIGHT", frame, -2, 2)
		b.frame = frame
		squares[i] = b
	end
end

local Even = AB.Smoother()
local idle = 2.5
local function Animate(_, dt)
	local even = Even(dt)
	S.Tick()
	-- Ingen spelar: hjulen lockar med ett tyst snurr då och då, med spelets riktiga odds.
	if not lobby.Room() and not machine.spinning then
		idle = idle - even
		if idle <= 0 then
			idle = 4
			local show
			repeat show = C.Play(math.random(2 ^ 30), math.random(2 ^ 30), false) until show.free == 0
			machine.Spin(show, true)
		end
	end
	scene.Tick(even)
	machine.Tick(even)
	for _, row in ipairs(rows) do if row:IsShown() then row.Tick(dt) end end
	bar.Tick(dt)
	panel.Tick(dt)
	ribbon.pop = math.max(0, ribbon.pop - dt * 3)
	ribbon.Fill(0.05 + 0.12 * ribbon.pop, 0.045 + 0.2 * ribbon.pop, 0.03 + 0.04 * ribbon.pop, 0.85)

	local limit = Playing() and not Spinning() and view.phase == "t" and TURN
	local left = limit and Clamp(1 - (GetTime() - view.at) / limit, 0, 1) or 0
	clock:SetShown(left > 0)
	if left > 0 then
		clock:SetWidth(math.max(1, win.clockW * left))
		if left < 0.3 and CanSpin() then clock:SetVertexColor(1, 0.25, 0.15) else clock:SetVertexColor(0.6, 1, 0.3) end
	end
end

function AB.BuildCave(d)
	win = AB.Window(d, {
		key = "cave", title = "", bare = true, full = true, -- titeln finns i scenen
		x = 180, y = 60, w = 1180, h = 640,
		minW = 360, maxW = 1564, maxH = 860, phoneH = 730,
		MinH = function() return 500 end,
		Layout = Layout,
		Refresh = function() Refresh() end,
		OnShow = lobby.Sync,
	})
	local level = win:GetFrameLevel()
	scene = Art.Build(win)
	local function SpinName() return Who(view.last.seat) end
	machine = Art.Machine(win, scene, {
		Sound = Sound,
		Win = function(step, sofar)
			local best = step.wins[#step.wins]
			local text = #step.wins > 1 and #step.wins .. " wins" or C.SYMBOLS[best.symbol][1] .. ", " .. best.len .. " reels, " .. best.ways .. (best.ways == 1 and " way" or " ways")
			Say(text .. (step.mult > 1 and " x" .. step.mult or "") .. ": +" .. Comma(step.points) .. (sofar > step.points and "  (" .. Comma(sofar) .. " so far)" or ""))
		end,
		Hatch = function(eggs, mult) Say((eggs == 1 and "The egg hatches!" or eggs .. " eggs hatch!") .. " Everything now pays x" .. mult .. ".") end,
		Mutanus = function() Say("Mutanus is hungry! He eats every letter.") end,
		Free = function(on, count)
			if wild == on then return end
			wild = on
			UpdateMusic()
			if on then Say("Three banners! " .. SpinName() .. (SpinName() == "You" and " get " or " gets ") .. count .. " free spins.") end
		end,
		Total = function(points) Say(SpinName() .. ": +" .. Comma(points)) end,
		Done = Reveal,
	})
	win.close:SetFrameLevel(level + 14)
	win.grip:SetFrameLevel(level + 14)

	side = CreateFrame("Frame", nil, win)
	side:SetFrameLevel(level + 6)
	Art.Wood(side, 26)
	intro = Shadow(AB.Text(side, 14))
	intro:SetPoint("CENTER")
	intro:SetSpacing(3)
	intro:SetTextColor(0.95, 0.9, 0.78)

	ribbon = CreateFrame("Frame", nil, win)
	ribbon:SetFrameLevel(level + 7)
	local RibbonRim
	ribbon.Fill, RibbonRim = Art.Panel(ribbon, 10)
	ribbon.pop = 0
	RibbonRim(0.5, 0.38, 0.22, 0.8)
	note = Shadow(AB.Text(ribbon, 16))
	note:SetPoint("CENTER", 0, 1)
	note:SetTextColor(1, 0.95, 0.8)
	note:SetWordWrap(false)
	clock = ribbon:CreateTexture(nil, "ARTWORK")
	clock:SetTexture("Interface\\Buttons\\WHITE8X8")
	clock:SetHeight(2.5)
	clock:SetPoint("BOTTOM", 0, 2)

	for i = 1, C.MAX_SEATS do rows[i] = BuildRow() end
	BuildPanel()
	bar = Art.Buttons(win, 4)
	help = BuildHelp()
	BuildSquares()
	local ticker = CreateFrame("Frame", nil, win)
	ticker:SetScript("OnUpdate", Animate)
	win:HookScript("OnHide", function()
		local busy = Spinning()
		machine.Finish()
		UpdateMusic()
		scene.Reset()
		if busy and view then message = Describe() end
		UpdateAppBadge()
	end)
end

function AB.ToggleCave() win.Toggle() end
