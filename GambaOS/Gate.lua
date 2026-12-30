-- Gate of Scholomance: spelets gång och spelplan. Reglerna finns i GateRules.lua, lobbyn i Lobby.lua.
-- Partyledaren är värd: hens dator drar alla symboler och dörrar och skickar läget till partyt.
-- Förlorarnas buy in hamnar i skuldboken (Debts.lua). Addonet flyttar aldrig guld självt.
local _, AB = ...
local C, Art, S = AB.Gate, AB.GateArt, AB.CandySound
local Clamp, Font, Comma = AB.Clamp, AB.Font, Art.Comma

local TURN, CHOOSE = 25, 15 -- sekunder på sig att snurra och att välja en dörr
local DOTS = C.SPINS + 3 -- plats för tre skiljesnurr

local hooks = { app = "Gate of Scholomance", icon = "sicon", prefix = "ABGate2",
	bots = { "Rattlegore", "Kirtonos", "Jandice", "Vectus" }, seats = C.MAX_SEATS, fields = { "stake" } }
local lobby = AB.Lobby(hooks) -- lobby.game är spelet jag är med i
local view -- senaste läget, avkodat
local engine -- reglerna, bara hos värden
local message, timer, acted = "", 0, nil
local started = false -- sant från Start tills spelet stängs
local won = 0 -- poäng hittills i snurret som visas
local Refresh, Commit

local win, scene, machine, bar, ribbon, note, clock, side, head, pot, setup, intro, help, helpButton, musicButton, soundButton
local rows = {}

local Me, IsBot, Hosting, Seat, Name = lobby.Me, lobby.IsBot, lobby.Hosting, lobby.Seat, lobby.Name
local Post, PostRoster, UnitFor = lobby.Post, lobby.PostRoster, AB.UnitFor

local function Sound(name)
	if win and win:IsVisible() and not AB.db.gateSilent then S.Play(name) end
end

-- Melodin spelas från Start tills spelet stängs, så länge fönstret syns.
local function UpdateMusic()
	S.Music(win ~= nil and win:IsVisible() and started and not AB.db.gateMute, "smusic")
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
local function CanPick() return MyMove("g") end

local function UpdateAppBadge()
	local hidden = not (win and win:IsVisible())
	AB.SetBadge(hooks.app, (lobby.Invited() or CanSpin() or CanPick()) and hidden and 1 or 0)
end

local function Stats()
	AB.db.gateStats = AB.db.gateStats or { wins = 0 }
	return AB.db.gateStats
end

local function Who(seat) return Name(lobby.game.ids[seat] or "") end

-- Vad som hände i det senaste snurret.
local function Describe()
	local last = view.last
	if not last then return "The gate is open. Good luck!" end
	local who, points = Who(last.seat), Comma(C.Worth(last))
	local get = who == "You" and "You get " or who .. " gets "
	if view.phase == "g" then return "Three gates! " end
	if C.HasBonus(last) then return get .. "+" .. points .. " with the chambers." end
	if #last.wins == 0 then return "Nothing this time. " .. get .. "+" .. points .. "." end
	local best = last.wins[#last.wins]
	local more = #last.wins > 1 and " and " .. #last.wins - 1 .. " more" or ""
	return (last.kind == "f" and "HELLFIRE! " or "") .. C.SYMBOLS[best.symbol][1] .. " on " .. best.len .. " reels" .. more .. ": +" .. points .. "."
end

local function TurnText()
	local who = Who(view.turn)
	local mine = who == "You"
	if view.phase == "d" then return who .. (mine and " win " or " wins ") .. "the pot of " .. Comma(C.Pot(view)) .. "g!" end
	if view.phase == "g" then
		local left = C.PicksLeft(view.last)
		return (mine and "Pick a chamber. " or who .. (mine and " pick" or " picks") .. " a chamber. ") .. left .. (left == 1 and " pick left." or " picks left.")
	end
	local count = #view.seats[view.turn].spins
	local tail = count == C.SPINS - 1 and " Final Exam: double points!" or count >= C.SPINS and " Tie-breaker!" or ""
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
		if lobby.game.ids[view.turn] == Me() then scene.Say("win", 4, 0, C.Pot(view), "") end
		scene.Rain(4)
		scene.Cast(1)
		scene.Pay(pot, rows[view.turn], 12)
		Sound("sfinish")
	elseif CanSpin() or CanPick() then
		Sound("sturn")
	end
end

local function Receive(text)
	local new = C.Decode(text)
	if not new or #new.seats ~= #lobby.game.ids then return end
	local old = view
	if old and new.n <= old.n then return end
	view, acted, started, won = new, nil, true, 0
	view.at = GetTime()
	local wait = new.ev ~= "s" and Art.Duration(new.last, new.ev == "k") or 0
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
			for i in ipairs(new.seats) do scene.Pay(rows[i], pot, 4) end
			Sound("sstart")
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
	if new.ev == "p" then
		message = who .. (who == "You" and " spin..." or " spins...")
		machine.Spin(new.last)
	else
		message = who .. (who == "You" and " open the " or " opens the ") .. C.CHAMBERS[new.last.picks[#new.last.picks]] .. "..."
		machine.Open(new.last)
	end
	Refresh()
end

---------------------------------------------------------------------------
-- Värden
---------------------------------------------------------------------------
-- door: dörren vid bonusen, annars nil.
local function HostMove(id, n, door)
	if not engine or n ~= engine.n then return end
	local i = Seat(id)
	if engine.phase == "g" then
		if door and C.Pick(engine, i, door) then Commit() end
	elseif C.Spin(engine, i) then
		Commit()
	end
end

-- Bottar, och spelare som inte hinner, får sitt drag gjort av värden.
local function Schedule(wait)
	timer = timer + 1
	if engine.phase == "d" then return end
	local mine, id = timer, lobby.game.ids[engine.turn]
	C_Timer.After(wait + (IsBot(id) and 0.9 + math.random() or engine.phase == "g" and CHOOSE or TURN), function()
		if mine == timer and engine then HostMove(id, engine.n, engine.phase == "g" and C.AnyDoor(engine) or nil) end
	end)
end

function Commit()
	engine.n = engine.n + 1
	local text = C.Encode(engine)
	Post("ST", lobby.game.id, text)
	Receive(text)
	Schedule(engine.ev == "s" and 1.6 or Art.Duration(engine.last, engine.ev == "k"))
end

local function StartGame()
	if #lobby.game.ids < 2 then return end
	setup.input:ClearFocus()
	local n = engine and engine.n or 0
	lobby.game.playing, view = true, nil
	engine = C.New(#lobby.game.ids, lobby.game.stake, math.random)
	engine.n = n
	PostRoster()
	Commit()
end

local function NewGame()
	engine = nil
	lobby.New({ stake = AB.db.gateBuyIn or 100 })
end

---------------------------------------------------------------------------
-- Det lobbyn behöver veta
---------------------------------------------------------------------------
function hooks.Refresh() Refresh() end
function hooks.Visible() return win ~= nil and win:IsVisible() end
function hooks.Open() if not hooks.Visible() then AB.ToggleGate() end end
function hooks.Message(text) message = text end
function hooks.Over() return view ~= nil and view.phase == "d" end
function hooks.Invited(who, room) return who .. " dares you to enter Scholomance!" .. AB.BuyIn(room) end
function hooks.State() return engine and C.Encode(engine) end
function hooks.Act(id, n, door) HostMove(id, tonumber(n), tonumber(door)) end
hooks.Receive = Receive
hooks.Start = StartGame

function hooks.Reset(closed)
	view, timer = nil, timer + 1
	if machine then machine.Clear() end
	if not closed then return end
	engine, started = nil, false
end

-- Den förra värden försvann, och jag kör reglerna vidare från samma läge.
function hooks.Resume(text)
	local e = C.Decode(text)
	if not e or #e.seats ~= #lobby.game.ids then return false end
	if not view or view.n < e.n then Receive(text) end
	engine, acted, e.random = e, nil, math.random
	Schedule(math.max(0, view.at - GetTime())) -- efter det som visas just nu
	return true
end

function hooks.Drop(_, bot)
	if bot then Schedule(math.max(0, view.at - GetTime())) end -- efter pågående snurr
end

---------------------------------------------------------------------------
-- Spelarens val
---------------------------------------------------------------------------
local function Act(door)
	if Hosting() then
		HostMove(Me(), view.n, door)
		return
	end
	local n = view.n
	acted = n
	Post("ACT", lobby.game.id, Me(), n, door or 0)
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
local function Pick(door) if CanPick() then Act(door) end end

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
		if view.ev == "p" then
			count = count - 1
		else -- en ny dörr: visa det snurret var värt innan
			total = total + row.before
		end
	else
		row.before = count > 0 and seat.spins[count] or 0
	end
	row.target, row.count = total, count
	for k, dot in ipairs(row.dots) do
		if k <= count then dot.fill:SetVertexColor(0.55, 1, 0.25) else dot.fill:SetVertexColor(0.1, 0.13, 0.11) end
	end
	local ended = view.phase == "d" and not Spinning()
	row.winner = ended and view.turn == i
	row.active = busy or not Spinning() and not ended and view.turn == i
	row:SetAlpha(seat.out and not busy and not row.winner and 0.55 or 1)
	row.status:SetText(row.winner and "Winner!" or busy and (view.ev == "p" and "spinning" or "exploring") or row.active and (view.phase == "g" and "choosing" or "up next") or "")
	if row.winner then row.Rim(1, 0.82, 0.3) elseif row.active then row.Rim(0.8, 0.5, 1) else row.Rim(0.3, 0.38, 0.32) end
end

local function Say(text)
	if note:GetText() == text then return end
	note:SetText(text)
	ribbon.pop = 1
end

local function HeadText()
	if not Playing() then
		local room = lobby.Room()
		return room and "PLAYERS " .. #room.ids .. " OF " .. C.MAX_SEATS or "ENTER IF YOU DARE"
	end
	if view.phase == "d" and not Spinning() then return "CLASS DISMISSED" end
	local seat = view.seats[Spinning() and view.last.seat or view.turn]
	local spin = #seat.spins + ((view.phase == "t" and not Spinning()) and 1 or 0)
	return spin > C.SPINS and "TIE-BREAKER" or spin == C.SPINS and "FINAL EXAM: x2" or "SPIN " .. math.max(1, spin) .. " OF " .. C.SPINS
end

function Refresh()
	UpdateAppBadge()
	UpdateMusic()
	if not win or not win:IsVisible() then return end
	win.Apply()
	for i, row in ipairs(rows) do UpdateRow(i, row) end
	bar.Set(ButtonList())
	local room = lobby.Room()
	local open = room ~= nil and not room.playing
	side:SetShown(win.wide or room == nil)
	intro:SetShown(room == nil)
	setup:SetShown(open)
	pot:SetShown(Playing())
	head:SetText(HeadText())
	head:SetShown(win.wide or room ~= nil)
	if open then
		setup.pot:SetText("Pot: " .. Comma(room.stake * #room.ids) .. "g")
		setup.input:SetEnabled(Hosting())
		if not setup.input:HasFocus() then setup.input:SetText(room.stake) end
	elseif Playing() then
		pot.text:SetText(Comma(C.Pot(view)) .. "g")
	end
	intro:SetText(lobby.Intro() or "Everyone pays the same buy in and spins 5 times.\nHighest total wins the pot, and the others trade the winner their buy in."
		.. "\nThe last spin counts double!\n|cffa8c8a0Click ? to see what pays.  Wins: " .. Stats().wins .. "|r")

	local text = message
	if Playing() then
		if not Spinning() then text = view.phase == "d" and TurnText() or text .. " " .. TurnText() end
	elseif lobby.game then
		text = lobby.Note() or #lobby.game.ids < 2 and "You need 2 players. Invite a friend or add a bot."
			or Hosting() and "Ready when you are." or "Waiting for the host to start."
	elseif text == "" then
		text = lobby.Note() or "Darkmaster Gandling is waiting..."
	end
	Say(text)
end

local function Layout(w, h, headH, compact, phone)
	local wide = w >= 760
	local square = wide and w / h < 1.35 -- den breda mobilen: spelarna på rad under spelplanen i stället för bredvid
	win.wide = wide and not square
	local n = math.max(1, lobby.Lines())
	AB.Move(soundButton, "CENTER", win, "TOPRIGHT", -headH / 2, -headH / 2)
	AB.Move(musicButton, "CENTER", soundButton, "CENTER", -35, 0)
	AB.Move(helpButton, "CENTER", musicButton, "CENTER", -35, 0)

	local o, box = { wide = wide }, {}
	local gridW, gridH, textW
	if square then
		local pad, rowH, barH = 14, 74, 58
		local free = h - pad - barH - 8 - rowH - 8 -- höjden som är kvar till namnet, porten och bandet
		o.cell = math.min((free - 8) / 6.1, (w - 170) / 7.1)
		local s = o.cell
		gridW, gridH = s * 5.23, s * 4.17
		local left = w - 12 - s * 7.1
		o.x, o.y = left + s * 0.98 + gridW / 2, 4 + (free - s * 5.87) * 0.7 + s * 3.24
		o.bossH = math.min(h * 0.86, left / 0.37)
		o.bossX, o.bossY = left - o.bossH * 0.62, -h
		o.logoW = s * 4.75
		o.logoX, o.logoY = o.x, o.y - gridH / 2 - s * 0.66
		ribbon:SetSize(gridW * 0.98, Clamp(s * 0.31, 22, 38))
		AB.Move(ribbon, "TOP", win, "TOPLEFT", o.x, -o.y - gridH / 2 - s * 0.09)
		Font(note, Clamp(s * 0.18, 12, 22))
		textW = gridW * 0.95
		local each = math.min((w - pad * 2 - 6 * (n - 1)) / n, 230)
		local x, y = (w - each * n - 6 * (n - 1)) / 2, h - pad - barH - 8 - rowH
		for i, row in ipairs(rows) do
			row:SetSize(each, rowH)
			AB.Move(row, "TOPLEFT", x + (i - 1) * (each + 6), -y)
			row.Layout(false, each, rowH)
		end
		side:SetSize(w - pad * 2, rowH + 6)
		AB.Move(side, "TOP", 0, -y + 3)
		Font(intro, 13)
		intro:SetWidth(w - pad * 2 - 20)
		AB.Move(intro, "CENTER", side, "CENTER", 0, 0)
		-- Knapparna i mitten, snurret till vänster och potten till höger om dem.
		box = { x = pad + 166, w = w - (pad + 166) * 2, y = pad, h = barH, font = 26 }
		Font(head, 16)
		AB.Move(head, "CENTER", win, "BOTTOMLEFT", pad + 80, pad + barH / 2)
		pot:SetSize(150, barH)
		AB.Move(pot, "CENTER", win, "BOTTOMRIGHT", -pad - 80, pad + barH / 2)
		Font(pot.label, 14)
		Font(pot.text, 32)
		AB.Move(pot.label, "TOP", 0, -3)
		AB.Move(pot.text, "TOP", 0, -19)
		setup:SetSize(240, 112)
		AB.Move(setup, "CENTER", win, "TOPLEFT", o.x, -o.y)
	elseif wide then
		-- Gandling till vänster, porten i mitten och spelarna till höger. Allt följer samma skala.
		local sideW = Clamp(w * 0.19, 196, 294)
		o.cell = math.min((h - 8) / 6.44, (w - sideW - 20) / 9.35)
		local s = o.cell
		gridW, gridH = s * 5.23, s * 4.17
		local left = w - sideW - 14 - s * 7.1
		left = left - math.max(0, left - s * 3.75) * 0.4 -- blir det plats över hamnar allt närmare mitten
		o.x, o.y = left + s * 0.98 + gridW / 2, h / 2 + s * 0.12
		o.bossH = s * 6.5
		o.bossX, o.bossY = left - o.bossH * 0.62, -h
		o.logoW = s * 4.75
		o.logoX, o.logoY = o.x, o.y - gridH / 2 - s * 0.66
		local sideX, top = w - sideW - 14, math.max(headH + 8, h * 0.075)
		local lineH = Clamp((h - top - 250) / 5, 38, 62)
		local rowsH = 40 + (lobby.Room() and n or 3) * (lineH + 6)
		side:SetSize(sideW, rowsH + 6)
		AB.Move(side, "TOPLEFT", sideX, -top)
		AB.Move(head, "TOP", side, "TOP", 0, -12)
		Font(head, 20)
		for i, row in ipairs(rows) do
			row:SetSize(sideW - 20, lineH)
			AB.Move(row, "TOPLEFT", sideX + 10, -top - 38 - (i - 1) * (lineH + 6))
			row.Layout(true, sideW - 20, lineH)
		end
		intro:SetWidth(sideW - 28)
		Font(intro, Clamp(sideW * 0.062, 12, 18))
		AB.Move(intro, "TOP", side, "TOP", 0, -40)
		local barH = Clamp(h * 0.09, 44, 72)
		box = { x = sideX, w = sideW, y = h > 680 and 108 or 14, h = barH, font = Clamp(barH * 0.48, 20, 34), stack = true }
		o.candleX = h > 680 and sideX + sideW / 2 or nil
		local barTop = box.y + barH * 1.58 + 8
		local under = top + rowsH + 6 -- det som är kvar mellan spelarna och knapparna
		local middle = -(under + (h - barTop - under) / 2)
		pot:SetSize(sideW, 64)
		AB.Move(pot, "CENTER", win, "TOPLEFT", sideX + sideW / 2, middle)
		setup:SetSize(math.min(sideW, 230), math.min(104, math.max(80, h - barTop - under - 6)))
		AB.Move(setup, "CENTER", win, "TOPLEFT", sideX + sideW / 2, middle)
		Font(pot.label, 18)
		Font(pot.text, 38)
		pot.label:SetPoint("TOP", 0, 0)
		pot.text:SetPoint("TOP", 0, -21)
		ribbon:SetSize(gridW * 0.98, Clamp(s * 0.31, 22, 38))
		AB.Move(ribbon, "TOP", win, "TOPLEFT", o.x, -o.y - gridH / 2 - s * 0.09)
		Font(note, Clamp(s * 0.18, 12, 22))
		textW = gridW * 0.95
	else
		-- Mobilen: Gandling och namnet överst, sedan spelplan, text, spelare, pott och knappar.
		local pad = 10
		local titleH = Clamp(h * 0.155, 66, 126)
		local rowH = phone and 66 or 54
		local barH = phone and 62 or 48
		local rest = 30 + 6 + rowH + 6 + 24 + barH + 22
		o.cell = math.min((w - pad * 2 - 10) / 5.23, (h - titleH - rest - 16) / 4.17)
		local s = o.cell
		gridW, gridH = s * 5.23, s * 4.17
		local spare = math.max(0, h - titleH - rest - gridH - 16)
		titleH, spare = titleH + spare * 0.55, spare * 0.45
		o.x, o.y = w / 2, titleH + 8 + gridH / 2 + spare * 0.25
		local top = o.y - gridH / 2 - 8
		o.bossH = titleH * 1.55
		o.bossX, o.bossY = -o.bossH * 0.03, -top - o.bossH * 0.4
		o.logoW = math.min(w * 0.66, titleH * 2.6, (top - headH / 2 - 15) * 640 / 132)
		o.logoX, o.logoY = w - o.logoW / 2 - 10, math.min(headH + (top - headH) / 2 + 2, top - o.logoW * 132 / 1280 - 2)
		ribbon:SetSize(w - pad * 2, 30)
		AB.Move(ribbon, "TOP", 0, -(o.y + gridH / 2 + 14))
		Font(note, compact and 12 or 14)
		textW = w - pad * 2 - 14
		local y = o.y + gridH / 2 + 50
		local each = (w - pad * 2 - 4 * (n - 1)) / n
		each = math.min(each, 170)
		local x = (w - each * n - 4 * (n - 1)) / 2
		for i, row in ipairs(rows) do
			row:SetSize(each, rowH)
			AB.Move(row, "TOPLEFT", x + (i - 1) * (each + 4), -y)
			row.Layout(false, each, rowH)
		end
		box = { x = pad, w = w - pad * 2 - (phone and 0 or 26), y = phone and 16 or 12, h = barH, font = phone and 27 or 21 }
		local line = box.y + barH + 15 -- raden med snurr och pott
		Font(head, 14)
		AB.Move(head, "LEFT", win, "BOTTOMLEFT", pad + 6, line)
		pot:SetSize(120, 20)
		AB.Move(pot, "RIGHT", win, "BOTTOMRIGHT", -pad - 6, line)
		Font(pot.label, 13)
		Font(pot.text, 17)
		AB.Move(pot.text, "RIGHT", 0, 0)
		AB.Move(pot.label, "RIGHT", pot.text, "LEFT", -7, 0)
		setup:SetSize(math.min(220, gridW - 20), math.min(108, gridH - 10))
		AB.Move(setup, "CENTER", win, "TOPLEFT", o.x, -o.y)
		side:SetSize(w - pad * 2, h - y - line + 12)
		AB.Move(side, "TOP", 0, -y)
		Font(intro, compact and h < 640 and 11 or 13)
		intro:SetWidth(w - pad * 2 - 20)
		AB.Move(intro, "CENTER", side, "CENTER", 0, 0)
	end
	if win.wide then AB.Move(pot.text, "TOP", 0, -21) AB.Move(pot.label, "TOP", 0, 0) end
	note:SetWidth(textW)
	win.clockW = textW - 10
	scene.Layout(w, h, o)
	machine.Layout(o.cell)
	bar.Layout(box)
	help.Layout(math.min(w - 24, 780), h - headH - 24, headH, compact)
end

local function Shadow(text)
	text:SetShadowColor(0, 0, 0, 1)
	text:SetShadowOffset(1, -1.5)
	return text
end

local function BuildRow()
	local row = CreateFrame("Frame", nil, win)
	row:SetFrameLevel(win:GetFrameLevel() + 6)
	row.Fill, row.Rim = Art.Panel(row, 10)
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
		if k == C.SPINS then dot.ring:SetVertexColor(1, 0.82, 0.24) else dot.ring:SetVertexColor(0.36, 0.42, 0.37) end -- Final Exam har guldring
		row.dots[k] = dot
	end
	row.value, row.target, row.pop, row.count, row.before = 0, 0, 0, 0, 0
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
		row.Fill(0.045 + 0.15 * beat, 0.07 + (row.winner and 0.11 or 0.03) * beat, 0.06 + (row.winner and 0 or 0.26) * beat, 0.93)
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

-- Buy in medan lobbyn är öppen, och potten under spelet.
local function BuildSetup()
	setup = CreateFrame("Frame", nil, win)
	setup:SetFrameLevel(win:GetFrameLevel() + 7)
	local Fill, Rim = Art.Panel(setup, 14)
	Fill(0.05, 0.08, 0.065, 0.95)
	Rim(0.45, 0.85, 0.32)
	local label = Shadow(AB.Text(setup, 14))
	label:SetPoint("TOP", 0, -9)
	label:SetText("Buy in per player")
	label:SetTextColor(0.85, 1, 0.75)
	setup.pot = Shadow(AB.Text(setup, 17))
	setup.pot:SetPoint("BOTTOM", 0, 8)
	setup.pot:SetTextColor(1, 0.85, 0.38)
	local input = CreateFrame("EditBox", nil, setup)
	setup.input = input
	input:SetSize(130, 30)
	input:SetPoint("CENTER", 0, 1)
	local FieldFill, FieldRim = Art.Panel(input, 8)
	FieldFill(0.02, 0.03, 0.03)
	FieldRim(0.4, 0.5, 0.42)
	input:SetAutoFocus(false)
	input:SetNumeric(true)
	input:SetMaxLetters(6)
	input:SetJustifyH("CENTER")
	input:SetFont(STANDARD_TEXT_FONT, 18, "")
	input:SetTextColor(1, 1, 1)
	input:SetScript("OnTextChanged", function(_, typed)
		if not typed or not Hosting() or lobby.game.playing then return end
		lobby.game.stake = Clamp(tonumber(input:GetText()) or 0, 0, C.MAX_BUYIN)
		AB.db.gateBuyIn = lobby.game.stake
		setup.pot:SetText("Pot: " .. Comma(lobby.game.stake * #lobby.game.ids) .. "g")
	end)
	input:SetScript("OnEditFocusGained", function() FieldRim(0.6, 1, 0.4) end)
	input:SetScript("OnEditFocusLost", function()
		FieldRim(0.4, 0.5, 0.42)
		if Hosting() and not lobby.game.playing then PostRoster() end
		Refresh()
	end)
	input:SetScript("OnEnterPressed", function() input:ClearFocus() end)
	input:SetScript("OnEscapePressed", function() input:ClearFocus() end)
	setup:Hide()

	pot = CreateFrame("Frame", nil, win)
	pot:SetFrameLevel(win:GetFrameLevel() + 6)
	pot.label, pot.text = Shadow(AB.Text(pot, 14)), Shadow(AB.Text(pot, 30))
	pot.label:SetText("POT")
	pot.label:SetTextColor(0.78, 0.88, 0.74)
	pot.text:SetTextColor(1, 0.82, 0.25)
	pot:Hide()
end

-- Hjälpsidan. Alla siffror tas från reglerna, så att de alltid stämmer.
local function BuildHelp()
	local panel = CreateFrame("Button", nil, win)
	panel:SetFrameLevel(win:GetFrameLevel() + 13)
	local Fill, Rim = Art.Panel(panel, 16)
	Fill(0.035, 0.055, 0.045, 0.98)
	Rim(0.45, 0.85, 0.32)
	panel:Hide()
	win.AddDrag(panel)
	panel:SetScript("OnClick", function() panel:Hide() end)
	local function Line(r, g, b)
		local text = Shadow(AB.Text(panel, 14))
		text:SetTextColor(r or 1, g or 1, b or 1)
		return text
	end
	local rules, foot = Line(), Line(0.78, 0.86, 0.75)
	rules:SetPoint("TOP", 0, -14)
	rules:SetText("The same symbol on 3 or more reels in a row, from the left, pays. Points are multiplied by the number of ways: "
		.. "how many of it there are on each reel, multiplied together.")
	local header, lines, extras = {}, {}, {}
	for k, text in ipairs({ "3 reels", "4 reels", "5 reels" }) do
		header[k] = Line(1, 0.85, 0.4)
		header[k]:SetText(text)
	end
	for i = C.WILD - 1, 1, -1 do -- bäst först
		local s = C.SYMBOLS[i]
		local line = { icon = AB.Tex(panel, "ARTWORK", "ssym", 3), name = Line() }
		Art.Symbol(line.icon, i)
		line.name:SetText(s[1])
		line.name:SetWordWrap(false)
		for k = 1, 3 do
			line[k] = Line()
			line[k]:SetText(s[3][k])
		end
		lines[#lines + 1] = line
	end
	for _, e in ipairs({
		{ "ssym", C.WILD, ("|cffffc040Skeleton Key:|r wild, counts as any symbol except The Gate. Never on the first reel."), },
		{ "sportal", nil, ("|cffd9a0ffShadow Portal:|r 1 spin in %d. A whole reel comes back full of wilds."):format(C.PORTAL_ODDS) },
		{ "sfire", nil, ("|cffff9040Hellfire:|r 1 spin in %d. All runes and gates burn and turn into the best symbols."):format(C.FIRE_ODDS) },
		{ "ssym", C.GATE, ("|cffa0ff60The Gate:|r 3 or more, about 1 spin in %d. Pick %d of 6 chambers. They hide 50, 100, 100, 150, 250 and 500."):format(C.GATE_ODDS, C.PICKS) },
		{ "spanel", nil, "|cffa8dcffFinal Exam:|r everyone's 5th spin counts double. A tie means one more spin each." },
	}) do
		local extra = { icon = AB.Tex(panel, "ARTWORK", e[1], 3), text = Line() }
		if e[2] then Art.Symbol(extra.icon, e[2])
		elseif e[1] == "sfire" then extra.icon:SetTexCoord(0.25, 0.5, 0.75, 1)
		elseif e[1] == "spanel" then
			extra.icon:SetVertexColor(0.2, 0.45, 0.8)
			extra.mark = Line()
			extra.mark:SetText("x2")
			extra.mark:SetPoint("CENTER", extra.icon)
		end
		extra.text:SetText(e[3])
		extra.text:SetJustifyH("LEFT")
		extras[#extras + 1] = extra
	end
	foot:SetText(("Any win: %.0f%% of all spins. No win gives %d points. Average spin: about %d points, most possible: %s. Everyone has exactly the same odds.")
		:format(C.HIT, C.NONE, C.AVERAGE, Comma(C.MAX)))

	function panel.Layout(w, h, top, compact)
		panel:SetSize(w, h)
		AB.Move(panel, "TOP", 0, -top)
		local size = h < 420 and 10 or h < 490 and 11 or compact and 12 or Clamp(h * 0.023, 12, 16)
		local headH, footH = size * (compact and 4.6 or 3), size * (compact and 4.4 or 2.8)
		local space = h - headH - footH - 36
		local unit = space / (1 + #lines + #extras * (compact and 1.6 or 1.15))
		Font(rules, size)
		Font(foot, size)
		rules:SetWidth(w - 30)
		foot:SetWidth(w - 30)
		AB.Move(foot, "BOTTOM", 0, 12)
		local y = 14 + headH
		local X = { 0.6, 0.75, 0.9 }
		for k, text in ipairs(header) do
			Font(text, size)
			AB.Move(text, "CENTER", panel, "TOPLEFT", w * X[k], -y - unit / 2)
		end
		y = y + unit
		for _, line in ipairs(lines) do
			local icon = math.min(unit * 0.96, 44)
			line.icon:SetSize(icon, icon)
			AB.Move(line.icon, "LEFT", panel, "TOPLEFT", 16, -y - unit / 2)
			Font(line.name, size)
			line.name:SetJustifyH("LEFT")
			AB.Move(line.name, "LEFT", panel, "TOPLEFT", 26 + icon, -y - unit / 2)
			for k = 1, 3 do
				Font(line[k], size)
				AB.Move(line[k], "CENTER", panel, "TOPLEFT", w * X[k], -y - unit / 2)
			end
			y = y + unit
		end
		for _, extra in ipairs(extras) do
			local tall = unit * (compact and 1.6 or 1.15)
			local icon = math.min(tall * 0.9, 44)
			extra.icon:SetSize(icon, icon)
			AB.Move(extra.icon, "LEFT", panel, "TOPLEFT", 16, -y - tall / 2)
			if extra.mark then Font(extra.mark, icon * 0.5) end
			Font(extra.text, size)
			extra.text:SetWidth(w - 46 - icon)
			AB.Move(extra.text, "LEFT", panel, "TOPLEFT", 26 + icon, -y - tall / 2)
			y = y + tall
		end
	end

	helpButton = CreateFrame("Button", nil, win)
	helpButton:SetSize(30, 30)
	helpButton:SetFrameLevel(win:GetFrameLevel() + 14)
	local ball = AB.Tex(helpButton, "ARTWORK", "dot")
	ball:SetPoint("CENTER")
	ball:SetSize(27, 27)
	ball:SetVertexColor(0.3, 0.62, 0.22)
	local mark = Shadow(AB.Text(helpButton, 19))
	mark:SetPoint("CENTER")
	mark:SetText("?")
	helpButton:SetScript("OnEnter", function() ball:SetSize(31, 31) end)
	helpButton:SetScript("OnLeave", function() ball:SetSize(27, 27) end)
	helpButton:SetScript("OnClick", function() panel:SetShown(not panel:IsShown()) end)
	return panel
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
			local show = C.New(1, 0, math.random)
			C.Spin(show, 1)
			machine.Spin(show.last, true)
		end
	end
	scene.Tick(even)
	machine.Tick(even)
	for _, row in ipairs(rows) do if row:IsShown() then row.Tick(dt) end end
	bar.Tick(dt, scene.heat)
	ribbon.pop = math.max(0, ribbon.pop - dt * 3)
	ribbon.Fill(0.03 + 0.12 * ribbon.pop, 0.05 + 0.2 * ribbon.pop, 0.04 + 0.06 * ribbon.pop, 0.88)

	local limit = Playing() and not Spinning() and (view.phase == "t" and TURN or view.phase == "g" and CHOOSE)
	local left = limit and Clamp(1 - (GetTime() - view.at) / limit, 0, 1) or 0
	clock:SetShown(left > 0)
	if left > 0 then
		clock:SetWidth(math.max(1, win.clockW * left))
		if left < 0.3 and (CanSpin() or CanPick()) then clock:SetVertexColor(1, 0.25, 0.15) else clock:SetVertexColor(0.6, 1, 0.3) end
	end
end

function AB.BuildGate(d)
	win = AB.Window(d, {
		key = "gate", title = "", bare = true, full = true, -- titeln finns i scenen
		x = 180, y = 60, w = 1180, h = 640,
		minW = 360, maxW = 1564, maxH = 860, phoneH = 730,
		MinH = function() return 500 end,
		Layout = Layout,
		Refresh = function() Refresh() end,
		OnShow = lobby.Sync,
	})
	local level = win:GetFrameLevel()
	scene = Art.Build(win)
	machine = Art.Machine(win, scene, {
		Sound = Sound,
		Pick = Pick,
		CanPick = CanPick,
		Win = function(index, w)
			-- Räknar upp vinsten i bandet, en symbol i taget.
			won = (index == 1 and 0 or won) + w.points
			Say(C.SYMBOLS[w.symbol][1] .. ", " .. w.len .. " reels x " .. w.ways .. (w.ways == 1 and " way" or " ways") .. ": +" .. Comma(w.points))
		end,
		Total = function()
			local last = view and view.last
			if last then Say(Who(last.seat) .. ": +" .. Comma(math.min(C.MAX, last.points + C.Bonus(last)))) end
		end,
		Doubled = function()
			local last = view and view.last
			if last then Say("Final Exam! Double points for " .. (Who(last.seat) == "You" and "you" or Who(last.seat)) .. ": +" .. Comma(C.Worth(last))) end
		end,
		Doors = function() Say("Three gates! The chambers of Scholomance are open.") end,
		Done = Reveal,
	})
	win.close:SetFrameLevel(level + 14)
	win.grip:SetFrameLevel(level + 14)
	musicButton = AB.GoblinArt.Switch(win, "gateMute", "cnote", "cnoteoff", "Music", UpdateMusic)
	soundButton = AB.GoblinArt.Switch(win, "gateSilent", "cspeaker", "cspeakeroff", "Sound", function() end)
	musicButton:SetFrameLevel(level + 14)
	soundButton:SetFrameLevel(level + 14)

	side = CreateFrame("Frame", nil, win)
	side:SetFrameLevel(level + 5)
	local SideFill, SideRim = Art.Panel(side, 16)
	SideFill(0.02, 0.035, 0.028, 0.8)
	SideRim(0.35, 0.65, 0.28, 0.7)
	local texts = CreateFrame("Frame", nil, win)
	texts:SetAllPoints()
	texts:SetFrameLevel(level + 6)
	head = Shadow(AB.Text(texts, 16))
	head:SetTextColor(0.85, 1, 0.75)
	intro = Shadow(AB.Text(texts, 14))
	intro:SetSpacing(3)

	ribbon = CreateFrame("Frame", nil, win)
	ribbon:SetFrameLevel(level + 6)
	local RibbonRim
	ribbon.Fill, RibbonRim = Art.Panel(ribbon, 10)
	ribbon.pop = 0
	RibbonRim(0.4, 0.7, 0.32, 0.8)
	note = Shadow(AB.Text(ribbon, 16))
	note:SetPoint("CENTER", 0, 1)
	note:SetTextColor(0.92, 1, 0.86)
	note:SetWordWrap(false)
	clock = ribbon:CreateTexture(nil, "ARTWORK")
	clock:SetTexture("Interface\\Buttons\\WHITE8X8")
	clock:SetHeight(2.5)
	clock:SetPoint("BOTTOM", 0, 3)

	for i = 1, C.MAX_SEATS do rows[i] = BuildRow() end
	BuildSetup()
	bar = Art.Buttons(win, 4)
	help = BuildHelp()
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

function AB.ToggleGate() win.Toggle() end
