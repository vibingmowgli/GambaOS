-- Scholomance Roulette: spelets gång och spelplan. Reglerna finns i RouletteRules.lua, lobbyn i Lobby.lua.
-- Alla satsar samtidigt. Satsningen skickas till värden, som visar den för de andra först när kulan rullar.
-- Förlorarnas buy in hamnar i skuldboken (Debts.lua). Addonet flyttar aldrig guld självt.
local _, AB = ...
local C, Art, S = AB.Roulette, AB.RouletteArt, AB.CandySound
local Clamp, Font, Comma, Panel = AB.Clamp, AB.Font, AB.GateArt.Comma, AB.GateArt.Panel

local TURN = 45 -- sekunder på sig att satsa
local VALUES = { 5, 10, 25, 50 } -- markerna man kan välja

local hooks = { app = "Roulette", icon = "ricon", prefix = "ABRoul1",
	bots = { "Rattlegore", "Kirtonos", "Jandice", "Vectus" }, seats = C.MAX_SEATS, fields = { "stake" } }
local lobby = AB.Lobby(hooks) -- lobby.game är spelet jag är med i
local view -- senaste läget, avkodat
local engine -- reglerna, bara hos värden
local bets, before, sent = {}, nil, nil -- det jag lagt ut, förra satsningen, och { spin, text } som jag låst
local chip = 25
local message, timer = "", 0
local started = false -- sant från Start tills spelet stängs
local Refresh, Commit, Resend

local win, scene, wheel, board, bar, note, clock, side, head, pot, setup, intro, help, helpButton, musicButton, soundButton, tray, history
local rows = {}

local Me, IsBot, Hosting, Seat, Name = lobby.Me, lobby.IsBot, lobby.Hosting, lobby.Seat, lobby.Name
local Post, PostRoster, UnitFor = lobby.Post, lobby.PostRoster, AB.UnitFor

local function Sound(name)
	if win and win:IsVisible() and not AB.db.rouletteSilent then S.Play(name) end
end

-- Melodin spelas från Start tills spelet stängs, så länge fönstret syns.
local function UpdateMusic()
	S.Music(win ~= nil and win:IsVisible() and started and not AB.db.rouletteMute, "rmusic")
end

---------------------------------------------------------------------------
-- Läget
---------------------------------------------------------------------------
local function Spinning() return wheel ~= nil and wheel.spinning end
local function Playing() return view ~= nil and lobby.game ~= nil and lobby.game.playing end
local function MySeat() return Playing() and Seat(Me()) or nil end

local function Betting()
	local seat = MySeat()
	seat = seat and view.seats[seat]
	return seat ~= nil and view.phase == "b" and not Spinning() and not seat.out and not seat.locked and not (sent and sent.spin == C.Spin(view))
end

local function UpdateAppBadge()
	local hidden = not (win and win:IsVisible())
	AB.SetBadge(hooks.app, (lobby.Invited() or Betting()) and hidden and 1 or 0)
end

local function Stats()
	AB.db.rouletteStats = AB.db.rouletteStats or { wins = 0 }
	return AB.db.rouletteStats
end

local function Who(seat) return Name(lobby.game.ids[seat] or "") end
local function Tell(i) return C.Color(i):gsub("^%l", string.upper) .. (i > 0 and " " .. i or " zero") end

-- Vad som hände i det senaste snurret.
local function Describe()
	if not view.last then return "" end
	local best, who = 0, nil
	for i in ipairs(view.seats) do
		local gain = C.Gain(view, i)
		if gain > best then best, who = gain, i end
	end
	return Tell(view.hist[#view.hist]) .. "! " .. (who and Who(who) .. (Who(who) == "You" and " win " or " wins ") .. Comma(best) .. "." or "Nobody hit it.")
end

local function TurnText()
	if view.phase == "d" then
		local who = Who(view.turn)
		return who .. (who == "You" and " win " or " wins ") .. "the pot of " .. Comma(C.Pot(view)) .. "g!"
	end
	local spin = C.Spin(view)
	local extra = spin == C.SPINS and " Last spin counts double!" or spin > C.SPINS and " Tie-breaker!" or ""
	if Betting() then
		local left = C.CHIPS - C.Sum(bets)
		if left == 0 then return "All chips are down. Lock your bets!" .. extra end
		return left == C.CHIPS and "Place your " .. C.CHIPS .. " chips. Your bets are secret until all have locked." .. extra or left .. " chips left to place." .. extra
	end
	local waiting = 0
	for _, seat in ipairs(view.seats) do if not seat.out and not seat.locked then waiting = waiting + 1 end end
	local mine = MySeat()
	if mine and view.seats[mine].out then return "You're out. The leaders are breaking the tie." end
	return "Locked! Waiting for " .. waiting .. (waiting == 1 and " player..." or " players...")
end

-- Kulan ligger i fickan: visa vem som fick vad.
local function RowSpot(seat) return scene.Where(rows[seat].face) end
local function Landed(n)
	message = view and lobby.game and Describe() or ""
	Refresh()
	if not Playing() or not win or not win:IsVisible() then return end
	board.Result(n, RowSpot)
	local color = Art.TINT[C.Color(n)]
	scene.Burst(wheel.x, wheel.y, 26, 210, { color[1] * 0.7 + 0.3, color[2] * 0.7 + 0.3, color[3] * 0.7 + 0.3 }, 26)
	for i in ipairs(view.seats) do if C.Gain(view, i) > 0 then rows[i].pop = 1 end end
	local mine = MySeat()
	local gain = mine and C.Gain(view, mine) or 0
	Sound(gain >= 100 and "rwin" or "rland")
	if gain >= 600 then scene.Rain(2.5) end
end

-- Resultatet har visats klart: dags att satsa igen, eller så är spelet slut.
local function Done()
	board.Clear()
	bets = {}
	message = view and lobby.game and Describe() or ""
	Refresh()
	if not Playing() or not win or not win:IsVisible() then return end
	if view.phase == "d" then
		scene.Cast(1.6)
		scene.Shake(9)
		scene.Flash(0.35)
		scene.Rain(5)
		if rows[view.turn] then rows[view.turn].pop = 1 end
		Sound("rlaugh")
	elseif Betting() then
		Sound("rbell")
	end
end

local function Receive(text)
	local new = C.Decode(text)
	if not new or #new.seats ~= #lobby.game.ids then return end
	local old = view
	if old and new.n <= old.n then return end
	view, started = new, true
	view.at = GetTime()
	local wait = new.ev == "r" and Art.DURATION or 0 -- skulden får inte avslöja vinnaren i förväg
	AB.Debts.Round(hooks.app, lobby.game, new, old, new.ev == "s", wait)
	if new.phase == "d" and (not old or old.phase ~= "d") and lobby.game.ids[new.turn] == Me() and Stats().last ~= lobby.game.id .. ":" .. new.n then
		Stats().wins, Stats().last = Stats().wins + 1, lobby.game.id .. ":" .. new.n -- räkna inte om vid återkoppling
	end
	local visible = win ~= nil and win:IsVisible()
	if new.ev == "s" then
		bets, before, sent, message = {}, nil, nil, "The wheel awaits."
		if wheel then
			wheel.Put(nil)
			board.Clear()
		end
		Refresh()
		if visible then
			scene.Cast(1)
			Sound("rstart")
		end
	elseif new.ev == "l" then
		if old and old.at and #old.hist == #new.hist then view.at = old.at end -- klockan går vidare
		if visible and old and not Spinning() then
			for i, seat in ipairs(new.seats) do
				if seat.locked and not old.seats[i].locked then
					rows[i].pop = 1
					if i ~= MySeat() then Sound("rlock") end
				end
			end
		end
		if wheel and not Spinning() and #new.hist > 0 and not old then wheel.Put(new.hist[#new.hist]) end
		Resend()
		Refresh()
	else
		view.at = view.at + Art.DURATION
		sent = nil
		local mine = MySeat()
		if mine and new.last[mine] then before = new.last[mine] end
		if wheel then wheel.Finish() end
		-- Den som inte ser spelet, eller kommer tillbaka mitt i, får läget direkt.
		if not visible or not old then
			if wheel then
				wheel.Put(new.hist[#new.hist])
				board.Clear()
			end
			bets, view.at = {}, view.at - (visible and Art.DURATION or 0)
			message = Describe()
			Refresh()
			return
		end
		message = "No more bets!"
		board.Reveal(new.last, RowSpot, mine)
		wheel.Spin(new.hist[#new.hist])
		Refresh()
	end
end

---------------------------------------------------------------------------
-- Värden
---------------------------------------------------------------------------
local function HostLock(id, spin, list)
	if engine and C.Lock(engine, Seat(id), spin, list) then Commit() end
end

-- Bottarna satsar efter en stund. Spelare som inte hinner får sina marker på rött eller svart.
local function Schedule(wait)
	timer = timer + 1
	if engine.phase == "d" then return end
	local mine, spin = timer, C.Spin(engine)
	for i, seat in ipairs(engine.seats) do
		if not seat.out and not seat.locked then
			local bot = IsBot(lobby.game.ids[i])
			C_Timer.After(wait + (bot and 1.5 + math.random() * 5 or TURN + 2), function()
				if mine ~= timer or not engine or not lobby.game then return end
				HostLock(lobby.game.ids[i], spin, bot and C.BotBets(math.random) or C.Complete({}, math.random))
			end)
		end
	end
end

function Commit()
	engine.n = engine.n + 1
	local text = C.Encode(engine)
	Post("ST", lobby.game.id, text)
	Receive(text)
	if engine.ev == "s" then Schedule(1) elseif engine.ev == "r" then Schedule(Art.DURATION) end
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
	lobby.New({ stake = AB.db.rouletteBuyIn or 100 })
end

---------------------------------------------------------------------------
-- Det lobbyn behöver veta
---------------------------------------------------------------------------
function hooks.Refresh() Refresh() end
function hooks.Visible() return win ~= nil and win:IsVisible() end
function hooks.Open() if not hooks.Visible() then AB.ToggleRoulette() end end
function hooks.Message(text) message = text end
function hooks.Over() return view ~= nil and view.phase == "d" end
function hooks.Invited(who, room) return who .. " dares you to spin the wheel of Scholomance!" .. AB.BuyIn(room) end
function hooks.State() return engine and C.Encode(engine) end
function hooks.Act(id, spin, text) HostLock(id, tonumber(spin), C.Unpack(text)) end
hooks.Receive = Receive
hooks.Start = StartGame

function hooks.Reset(closed)
	view, timer, bets, before, sent = nil, timer + 1, {}, nil, nil
	if wheel then
		wheel.Finish()
		wheel.Put(nil)
		board.Clear()
	end
	if not closed then return end
	engine, started = nil, false
end

-- Den förra värden försvann, och jag kör reglerna vidare. Bara hen visste vad de andra satsat,
-- så alla låses upp, och var och ens spel skickar sin satsning igen (Resend).
function hooks.Resume(text)
	local e = C.Decode(text)
	if not e or #e.seats ~= #lobby.game.ids then return false end
	if not view or view.n < e.n then Receive(text) end
	engine, e.random = e, math.random
	if e.phase == "b" then
		C.Unlock(e)
		e.n = e.n + 1
		local at = view.at
		Receive(C.Encode(e))
		if view then view.at = math.max(at, GetTime() - TURN + 15) end
	end
	Schedule(math.max(0, view.at - GetTime())) -- efter det som visas just nu
	return true
end

function hooks.Drop(_, bot)
	if bot then Schedule(math.max(0, view.at - GetTime())) end -- efter pågående snurr
end

---------------------------------------------------------------------------
-- Spelarens val
---------------------------------------------------------------------------
-- Skickar min låsta satsning tills värden har den.
function Resend()
	local seat = MySeat()
	if not sent or not seat or view.phase ~= "b" or sent.spin ~= C.Spin(view) or view.seats[seat].locked then return end
	if Hosting() then
		HostLock(Me(), sent.spin, C.Unpack(sent.text))
		return
	end
	if sent.at and GetTime() - sent.at < 3.5 then return end
	sent.at = GetTime()
	Post("ACT", lobby.game.id, Me(), sent.spin, sent.text)
	C_Timer.After(4, function() if Playing() then Resend() end end)
end

local function Lock()
	if not Betting() or C.Sum(bets) ~= C.CHIPS then return end
	sent = { spin = C.Spin(view), text = C.Pack(bets) }
	Sound("rlock")
	Resend()
	Refresh()
end

local function ShowBets()
	local x, y = 0, 0
	if tray[1] then x, y = scene.Where(tray[1]) end
	for _, b in ipairs(tray) do if b.value == chip then x, y = scene.Where(b) end end
	board.Mine(MySeat() or 1, bets, x, y)
	Refresh()
end

local function Bet(spot)
	if not Betting() then return end
	local amount = math.min(chip, C.CHIPS - C.Sum(bets))
	if amount <= 0 then
		message = "All " .. C.CHIPS .. " chips are down. Right-click a bet to take it back."
		Refresh()
		return
	end
	local count = 0
	for _ in pairs(bets) do count = count + 1 end
	if not bets[spot] and count >= C.MAX_SPOTS then
		message = "You can bet on " .. C.MAX_SPOTS .. " spots at most."
		Refresh()
		return
	end
	message = ""
	bets[spot] = (bets[spot] or 0) + amount
	Sound("rchip")
	ShowBets()
end
local function Unbet(spot)
	if not Betting() or not bets[spot] then return end
	bets[spot], message = nil, ""
	Sound("rchip")
	ShowBets()
end
local function Clear()
	if not Betting() then return end
	if next(bets) then
		bets = {}
	elseif before then -- samma som förra snurret
		bets = {}
		for spot, amount in pairs(before) do bets[spot] = amount end
	end
	message = ""
	Sound("rchip")
	ShowBets()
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
	elseif view and view.phase == "d" and not Spinning() then
		return lobby.OverButtons(StartGame)
	end
	local can, full = Betting(), C.Sum(bets) == C.CHIPS
	local again = can and not next(bets) and before ~= nil
	local leave = lobby.LeaveButton()
	leave.weight = 0.85
	return {
		{ text = can and "Lock bets and spin" or Spinning() and "No more bets" or "Bets locked", off = not (can and full), func = Lock, pulse = true, lock = true },
		{ text = again and "Same bets" or "Clear bets", off = not can or not again and not next(bets), func = Clear },
		leave,
	}
end

local function UpdateFace(row, id, unit)
	local key = IsBot(id) and id or unit and "unit" .. id or "none"
	if row.key == key and not unit then return end
	row.key = key
	if IsBot(id) then
		local i = tonumber(id:sub(2)) or 1
		row.face:SetTexture(AB.TEX .. "rface.blp")
		row.face:SetTexCoord((i - 1) / 4, i / 4, 0, 1)
	elseif unit then
		SetPortraitTexture(row.face, unit)
		row.face:SetTexCoord(0, 1, 0, 1)
	end
end

local function UpdateRow(i, row)
	local room = lobby.Room()
	local id, status, joined, alpha = lobby.Row(i)
	row:SetShown(id ~= nil)
	if not id then return end
	local unit = UnitFor(id)
	local mine = id == Me()
	row.name:SetText(Name(id))
	UpdateFace(row, id, mine and "player" or unit)
	local h, wide = row:GetHeight(), win.wide
	local taken = row.button.Update(i, wide and h - 10 or h * 0.36, row:GetWidth() - 8)
	if wide then
		AB.Move(row.button, "RIGHT", -8, 0)
		AB.Move(row.status, "RIGHT", row, "RIGHT", Playing() and -h * 0.4 - row:GetWidth() * 0.14 or -14 - (taken > 0 and taken + 6 or 0), 0)
	else
		AB.Move(row.button, "BOTTOM", 0, 3)
	end
	local seat = Playing() and view.seats[i] or nil
	local color = Art.COLORS[i] or Art.COLORS[1]
	row.dot:SetVertexColor(color[1], color[2], color[3])
	row.total:SetShown(seat ~= nil)
	row.lock:Hide()
	row.crown:Hide()
	row.dot:SetShown(joined or seat ~= nil)
	row.mine, row.winner, row.gainText = mine, false, nil
	if not seat then
		row:SetAlpha(alpha)
		row.status:SetText(status)
		row.status:SetShown(wide or taken == 0)
		return
	end
	-- Snurret som pågår räknas in först när kulan ligger still.
	local busy = Spinning() and not wheel.landed
	local total, gain = seat.total, C.Gain(view, i)
	if busy then total = total - gain end
	row.target = total
	local ended = view.phase == "d" and not busy
	row.winner = ended and view.turn == i
	local best = 0
	for k, other in ipairs(view.seats) do best = math.max(best, other.total - (busy and C.Gain(view, k) or 0)) end
	local leads = best > 0 and total == best
	row.crown:SetShown(leads)
	row.dot:SetShown(not leads)
	local locked = view.phase == "b" and not Spinning() and (seat.locked or mine and sent ~= nil and sent.spin == C.Spin(view))
	row.lock:SetShown(locked and not seat.out)
	local text = ""
	if row.winner then text = "Winner!"
	elseif Spinning() and wheel.landed and view.last[i] then text = gain > 0 and "|cff8cff5a+" .. Comma(gain) .. "|r" or "|cffb09ac0+0|r"
	elseif seat.out and not busy then text = "out"
	elseif view.phase == "b" and not Spinning() and not locked then text = wide and "betting..." or "" end
	row.status:SetText(text)
	row.status:SetShown(true)
	row:SetAlpha(seat.out and not busy and not row.winner and 0.5 or 1)
end

local function HeadText()
	if not Playing() then
		local room = lobby.Room()
		return room and "Players " .. #room.ids .. " of " .. C.MAX_SEATS or "Place your bets"
	end
	if view.phase == "d" and not Spinning() then return "Game over" end
	local spin = Spinning() and #view.hist or C.Spin(view)
	return spin > C.SPINS and "Tie-breaker" or "Spin " .. spin .. " of " .. C.SPINS .. (spin == C.SPINS and "  |cffffc83cx2|r" or "")
end

local function UpdateHistory()
	local list = Playing() and view.hist or {}
	local count = #list - (Spinning() and not wheel.landed and 1 or 0)
	for i, b in ipairs(history) do
		local n = list[count - i + 1]
		b:SetShown(count - i >= 0 and n ~= nil)
		if b:IsShown() then
			local tint = Art.TINT[C.Color(n)]
			b.disc:SetVertexColor(tint[1], tint[2], tint[3])
			b.text:SetText(n)
			b:SetAlpha(1 - (i - 1) * 0.13)
		end
	end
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
	intro:SetShown(room == nil)
	side:SetShown(win.wide or room == nil)
	setup:SetShown(open)
	pot:SetShown(Playing())
	head:SetText(HeadText())
	head:SetShown(win.wide or room ~= nil)
	local can = Betting()
	local left = C.CHIPS - C.Sum(bets)
	for _, b in ipairs(tray) do
		b:SetShown(Playing() and not hooks.Over())
		b.picked = b.value == chip
		b:SetAlpha(can and left > 0 and 1 or 0.45)
	end
	tray.plate:SetShown(Playing() and not hooks.Over())
	UpdateHistory()
	if open then
		setup.pot:SetText("Pot: " .. Comma(room.stake * #room.ids) .. "g")
		setup.input:SetEnabled(Hosting())
		if not setup.input:HasFocus() then setup.input:SetText(room.stake) end
	elseif Playing() then
		pot.text:SetText("Pot |cffffd24a" .. Comma(C.Pot(view)) .. "g|r")
	end
	intro:SetText(lobby.Intro() or "Everyone pays the same buy in and gets 100 new chips every spin. Bet in secret, then watch the wheel together.\n"
		.. "What you win back is your score. Best score after 5 spins takes the pot, and the others trade the winner.\n|cffffc83cThe last spin counts double!|r"
		.. "\n|cffb79ad0Click ? to see what pays.  Wins: " .. Stats().wins .. "|r")

	local text = message
	if Playing() then
		if not Spinning() then
			local turn = TurnText()
			text = view.phase == "d" and turn or text == "" and turn or text:find("^The wheel") and turn or (can and next(bets)) and text or text .. " " .. turn
		end
	elseif lobby.game then
		text = lobby.Note() or #lobby.game.ids < 2 and "You need 2 players. Invite a friend or add a bot."
			or Hosting() and "Ready when you are." or "Waiting for the host to start."
	elseif text == "" then
		text = lobby.Note() or "The wheel of Scholomance is waiting..."
	end
	note:SetText(text)
end

local function Layout(w, h, headH, compact, phone)
	local wide = w >= 760
	win.wide = wide
	local n = math.max(1, lobby.Lines())
	AB.Move(soundButton, "CENTER", win, "TOPRIGHT", -headH / 2, -headH / 2)
	AB.Move(musicButton, "CENTER", soundButton, "CENTER", -35, 0)
	AB.Move(helpButton, "CENTER", musicButton, "CENTER", -35, 0)
	local o, t, box = { wide = wide }, {}, {}
	local chipSize, noteW
	if wide then
		-- Allt följer bilden: hjulet till vänster, spelarna till höger, bordet under och knapparna längst ned.
		local s = math.min(h / 930, w / 1400)
		local k = h / 930
		local barH = Clamp(70 * s, 38, 66)
		local barY = math.max(14, math.min(62 * k, 62 * s + 4))
		local under = barY + barH + 18 * s
		local v = Clamp((h - 470 * s - under) / 296, s * 0.8, s * 1.7)
		local spare = math.max(0, h - 470 * s - under - v * 290)
		local top = spare * 0.45
		o.unit = s
		o.x, o.y = math.max(300 * s, w / 2 - 282 * s), 306 * s + top
		o.lip = 468 * s + top
		o.titleW, o.titleX, o.titleY = 576 * s, w / 2, 84 * s + top * 0.3 - 2
		o.lichS = Clamp((o.x - 228 * s) / 316, s * 0.9, s * 1.3)
		o.lichX, o.lichY = 0, 14 * s + top
		t = { x = w / 2 + 4 * s, y = o.lip + 5 * v, w = math.min(w - 26, 1130 * math.max(s, math.min(v, s * 1.25))), row = 47 * v, dozen = 50 * v, outer = 54 * v, gap = 7 * v, lean = 0.075 }
		t.inset, t.lip, t.lipX, t.lipW = t.w * 0.055, o.lip, w / 2, math.min(w, t.w * 1.1)
		local pw = 622 * s
		local px, py, ph = math.min(w / 2 + 62 * s, w - pw - 12), math.max(102 * s + top * 0.7, 48), 314 * s
		local headLine = 50 * s
		side:SetSize(pw, ph)
		AB.Move(side, "TOPLEFT", px, -py)
		Font(head, Clamp(25 * s, 12, 25))
		AB.Move(head, "LEFT", side, "TOPLEFT", 26 * s, -headLine * 0.56)
		pot:SetSize(200 * s, headLine)
		AB.Move(pot, "RIGHT", side, "TOPRIGHT", -26 * s, -headLine * 0.56)
		Font(pot.text, Clamp(25 * s, 12, 25))
		pot.coin:SetSize(28 * s, 28 * s)
		for i, b in ipairs(history) do
			local size = Clamp(30 * s, 17, 30)
			b:SetSize(size, size)
			Font(b.text, size * 0.44)
			AB.Move(b, "LEFT", side, "TOPLEFT", 205 * s + (i - 1) * size * 1.12, -headLine * 0.56)
		end
		local lines = math.max(4, math.min(5, n))
		local pitch = (ph - headLine - 48 * s) / lines
		for i, row in ipairs(rows) do
			row:SetSize(pw - 44 * s, pitch - 5 * s)
			AB.Move(row, "TOPLEFT", px + 22 * s, -py - headLine - 2 - (i - 1) * pitch)
			row.Layout(true, pw - 44 * s, pitch - 5 * s)
		end
		noteW = pw - 40 * s
		Font(note, Clamp(17 * s, 10, 17))
		AB.Move(note, "CENTER", side, "BOTTOM", 0, 26 * s)
		AB.Move(clock, "BOTTOM", side, "BOTTOM", 0, 8 * s)
		Font(intro, Clamp(20 * s, 11, 20))
		intro:SetWidth(pw - 60 * s)
		AB.Move(intro, "CENTER", side, "CENTER", 0, -4 * s)
		-- Markerna till vänster om knapparna
		chipSize = barH * 0.86
		local roomW = math.min(w - 28, 1060 * s)
		if w / h < 1.4 then roomW = w - 28 end
		local x0 = (w - roomW) / 2 + 4 * s
		local chipsW = #VALUES * chipSize * 1.12
		for i, b in ipairs(tray) do AB.Move(b, "LEFT", win, "BOTTOMLEFT", x0 + (i - 1) * chipSize * 1.12, barY + barH / 2) end
		local shift = lobby.game and lobby.game.playing and view and (view.phase ~= "d" or Spinning()) and chipsW + 20 * s or 0
		box = { x = x0 + shift, w = roomW - shift, y = barY, h = barH, font = Clamp(28 * s, 14, 28), gap = 16 * s }
		setup:SetSize(250, 116)
		AB.Move(setup, "CENTER", win, "TOPLEFT", t.x, -(t.y + (h - under - t.y) / 2))
	else
		-- Mobilen: namnet, hjulet, texten, spelarna, bordet, markerna och knapparna.
		local pad = 9
		local titleW = math.min(w - 66 - 118, 290)
		local topH = math.max(headH, titleW * 168 / 576) + 6
		local barH, barY = phone and 48 or 38, phone and 16 or 13
		chipSize = phone and 42 or 32
		local rowH = phone and 62 or 48
		local noteH = 24
		local cellH = Clamp((h - 480) * 0.055 + 23, 22, 38)
		local tableH = cellH * 5 + 24
		o.lip = h - barY - barH - 10 - chipSize - 10 - tableH - 6 - rowH - 5 - noteH
		local space = o.lip - topH
		o.unit = math.max(30, math.min(space / 0.835 / 1.66, w * 0.455)) / 296
		o.x, o.y = w / 2 + 14, topH + 247 * o.unit + math.max(0, space - 296 * 0.835 * 1.66 * o.unit) * 0.5
		o.titleW, o.titleX, o.titleY = titleW, 62 + (w - 62 - 118) / 2, titleW * 168 / 576 / 2 + 3
		o.lichS = Clamp(o.unit * 0.95, 0.2, 0.62)
		o.lichS = math.max(o.lichS, math.min(0.8, space / 390, (o.x - 262 * o.unit) / 300)) -- når alltid ut till kanten
		o.lichX, o.lichY = Clamp(o.x - 262 * o.unit - 300 * o.lichS, -95 * o.lichS, 0), topH + 2
		local y = o.lip + 3
		noteW = w - pad * 2 - 8
		Font(note, phone and 13 or 11)
		AB.Move(note, "CENTER", win, "TOP", 0, -y - noteH / 2)
		AB.Move(clock, "TOP", win, "TOP", 0, -y - noteH + 1)
		y = y + noteH + 2
		local each = math.min((w - pad * 2 - 4 * (n - 1)) / n, 150)
		local x = (w - each * n - 4 * (n - 1)) / 2
		for i, row in ipairs(rows) do
			row:SetSize(each, rowH)
			AB.Move(row, "TOPLEFT", x + (i - 1) * (each + 4), -y)
			row.Layout(false, each, rowH)
		end
		side:SetSize(w - pad * 2, rowH + tableH + 6)
		AB.Move(side, "TOP", 0, -y)
		Font(intro, phone and 14 or 11)
		intro:SetWidth(w - pad * 2 - 24)
		AB.Move(intro, "CENTER", side, "CENTER", 0, 0)
		y = y + rowH + 6
		t = { x = w / 2, y = y, w = w - pad * 2 + 4, row = cellH, dozen = cellH, outer = cellH, gap = 4, lean = 0, inset = 2, lip = o.lip, lipX = w / 2, lipW = w * 1.14 }
		local mid = barY + barH + 9 + chipSize / 2 -- raden med snurr, marker och pott
		local chipsW = #VALUES * chipSize * 1.12
		for i, b in ipairs(tray) do AB.Move(b, "CENTER", win, "BOTTOM", (i - (#VALUES + 1) / 2) * chipSize * 1.12, mid) end
		Font(head, phone and 14 or 12)
		AB.Move(head, "LEFT", win, "BOTTOMLEFT", pad + 6, mid + (phone and 11 or 0))
		pot:SetSize((w - chipsW) / 2 - pad, 20)
		AB.Move(pot, "RIGHT", win, "BOTTOMRIGHT", -pad - 6, mid + (phone and 11 or 0))
		Font(pot.text, phone and 15 or 12)
		pot.coin:SetSize(1, 1)
		for i, b in ipairs(history) do
			b:SetSize(21, 21)
			Font(b.text, 10)
			AB.Move(b, "LEFT", win, "BOTTOMLEFT", phone and pad + 4 + (i - 1) * 22 or -400, mid - 11)
		end
		box = { x = pad + 6, w = w - pad * 2 - 12 - (phone and 0 or 22), y = barY, h = barH, font = phone and 21 or 16, gap = 10 }
		setup:SetSize(math.min(230, w - 40), 112)
		AB.Move(setup, "CENTER", win, "TOPLEFT", w / 2, -(y + tableH / 2))
	end
	tray.plate:SetSize(#VALUES * chipSize * 1.12 + 6, chipSize * 1.24)
	AB.Move(tray.plate, "LEFT", tray[1], "LEFT", -chipSize * 0.06 - 3, 0)
	for _, b in ipairs(tray) do
		b:SetSize(chipSize, chipSize)
		Font(b.text, chipSize * 0.38)
	end
	note:SetWidth(noteW)
	win.clockW = noteW
	scene.Layout(w, h, o)
	wheel.Layout(o, w)
	wheel.x, wheel.y = o.x, -o.y
	board.Layout(t)
	-- I det smala fönstret ligger texten där bordet är, tills någon öppnat ett bord.
	board.frame:SetShown(wide or lobby.Room() ~= nil)
	bar.Layout(box)
	help.Layout(math.min(w - 24, 720), h - headH - 24, headH, compact)
end

local function Shadow(text)
	text:SetShadowColor(0, 0, 0, 1)
	text:SetShadowOffset(1, -1.5)
	return text
end

local function BuildRow()
	local row = CreateFrame("Frame", nil, win)
	row:SetFrameLevel(win:GetFrameLevel() + 7)
	local Fill, Rim = Panel(row, 10)
	local light = CreateFrame("Frame", nil, row)
	light:SetAllPoints()
	for _, t in ipairs(AB.Nine(light, "BACKGROUND", "spanel", 22 / 64, 10, 0, 3)) do
		t:SetBlendMode("ADD")
		t:SetVertexColor(1, 0.75, 0.3)
	end
	light:SetAlpha(0)
	row.dot, row.crown = AB.Tex(row, "ARTWORK", "dot", 1), AB.Tex(row, "ARTWORK", "gcrown", 2)
	row.ring, row.face = AB.Tex(row, "ARTWORK", "dot", 1), AB.Tex(row, "ARTWORK", nil, 2)
	row.ring:SetVertexColor(0.72, 0.48, 0.24)
	row.lock = Art.Bit(row, "OVERLAY", 3)
	row.name, row.total, row.status = Shadow(AB.Text(row, 17)), Shadow(AB.Text(row, 19)), Shadow(AB.Text(row, 12))
	row.name:SetWordWrap(false)
	row.status:SetWordWrap(false)
	row.name:SetTextColor(1, 0.95, 0.85)
	row.total:SetTextColor(1, 0.95, 0.85)
	row.status:SetTextColor(0.78, 0.7, 0.86)
	row.button = lobby.RowButton(row)
	row.value, row.target, row.pop = 0, 0, 0
	local lit, time = 0, 0
	function row.Layout(wide, w, h)
		local face = wide and h * 1.02 or h * 0.42
		row.ring:SetSize(face, face)
		row.face:SetSize(face * 0.88, face * 0.88)
		AB.Move(row.face, "CENTER", row.ring, "CENTER", 0, 0)
		row.name:SetJustifyH("LEFT")
		if wide then
			row.dot:SetSize(h * 0.36, h * 0.36)
			AB.Move(row.dot, "CENTER", row, "LEFT", h * 0.72, 0)
			row.crown:SetSize(h * 0.78, h * 0.78)
			AB.Move(row.crown, "CENTER", row, "LEFT", h * 0.72, 0)
			AB.Move(row.ring, "CENTER", row, "LEFT", h * 2, 0)
			AB.Move(row.name, "LEFT", row, "LEFT", h * 2.9, 0)
			row.name:SetWidth(w * 0.34)
			AB.Move(row.total, "RIGHT", row, "RIGHT", -h * 0.4, 0)
			AB.Move(row.status, "RIGHT", row, "RIGHT", -h * 0.4 - w * 0.14, 0)
			row.status:SetWidth(w * 0.27)
			row.status:SetJustifyH("RIGHT")
			row.lock:SetSize(h * 0.85, h * 0.85)
			AB.Move(row.lock, "RIGHT", row, "RIGHT", -h * 0.3 - w * 0.13, 0)
			Font(row.name, Clamp(h * 0.42, 11, 19))
			Font(row.total, Clamp(h * 0.44, 11, 20))
			Font(row.status, Clamp(h * 0.38, 10, 17))
		else
			local size = Clamp(math.min(h * 0.24, w * 0.15), 10, 14)
			row.dot:SetSize(size, size)
			row.crown:SetSize(size * 1.7, size * 1.7)
			AB.Move(row.ring, "CENTER", row, "TOPLEFT", face * 0.5 + 4, -face * 0.5 - 4)
			AB.Move(row.dot, "CENTER", row.ring, "BOTTOMRIGHT", -size * 0.2, size * 0.3)
			AB.Move(row.crown, "CENTER", row.ring, "TOPLEFT", size * 0.35, -size * 0.2)
			AB.Move(row.name, "LEFT", row, "TOPLEFT", face + 9, -face * 0.5 - 4)
			row.name:SetWidth(w - face - 13)
			AB.Move(row.total, "CENTER", row, "BOTTOM", 0, h * 0.34)
			AB.Move(row.status, "CENTER", row, "BOTTOM", 0, h * 0.13)
			row.status:SetWidth(w - 6)
			row.status:SetJustifyH("CENTER")
			row.lock:SetSize(h * 0.36, h * 0.36)
			AB.Move(row.lock, "RIGHT", row, "BOTTOMRIGHT", -3, h * 0.33)
			Font(row.name, Clamp(size * 0.95, 9, 13))
			Font(row.total, Clamp(h * 0.26, 11, 17))
			Font(row.status, Clamp(h * 0.18, 9, 12))
		end
	end
	function row.Tick(dt)
		time = time + dt
		lit = Clamp(lit + ((row.mine or row.winner) and dt or -dt) * 4, 0, 1)
		if row.winner then
			local beat = 0.5 + 0.5 * math.sin(time * 5)
			Fill(0.2 + 0.1 * beat, 0.3 + 0.12 * beat, 0.04, 0.97)
			Rim(0.6, 1, 0.3)
		else
			Fill(0.055 + 0.24 * lit, 0.045 + 0.125 * lit, 0.075 - 0.045 * lit, 0.96)
			Rim(0.3 + 0.7 * lit, 0.26 + 0.48 * lit, 0.36 - 0.12 * lit)
		end
		local gap = row.target - row.value
		if gap ~= 0 then
			local step = math.max(80, math.abs(gap) * 5) * dt
			row.value = math.abs(gap) <= step and row.target or row.value + (gap > 0 and step or -step)
		end
		row.total:SetText(Comma(math.floor(row.value + 0.5)))
		if row.pop > 0 then row.pop = math.max(0, row.pop - dt * 1.8) end
		light:SetAlpha(row.pop * 0.5)
	end
	win.AddDrag(row)
	return row
end

-- Markerna man väljer mellan. En vald marker lyfts och lyser.
local function BuildTray()
	tray = {}
	for i, value in ipairs(VALUES) do
		local b = CreateFrame("Button", nil, win)
		b:SetFrameLevel(win:GetFrameLevel() + 10)
		b.value = value
		local glow = AB.Tex(b, "BACKGROUND", "glow")
		glow:SetBlendMode("ADD")
		glow:SetVertexColor(1, 0.8, 0.3)
		local lift = CreateFrame("Frame", nil, b)
		lift:SetFrameLevel(win:GetFrameLevel() + 10)
		local body, mark = Art.Bit(lift, "ARTWORK", 0, 1), Art.Bit(lift, "ARTWORK", 1, 2)
		body:SetAllPoints()
		mark:SetAllPoints()
		local color = ({ { 0.35, 0.5, 0.95 }, { 0.2, 0.72, 0.25 }, { 0.85, 0.12, 0.14 }, { 0.62, 0.25, 0.95 } })[i]
		body:SetVertexColor(unpack(color))
		b.text = Shadow(AB.Text(lift, 16))
		b.text:SetPoint("CENTER", 0, 0)
		b.text:SetText(value)
		b.text:SetTextColor(1, 1, 1)
		local up = 0
		function b.Tick(dt)
			up = up + ((b.picked and 1 or b.over and 0.5 or 0) - up) * (1 - math.exp(-dt * 14))
			local size = b:GetWidth() * (0.86 + 0.16 * up)
			lift:SetSize(size, size)
			lift:SetPoint("CENTER", 0, up * 4)
			glow:SetSize(size * 1.9, size * 1.9)
			glow:SetPoint("CENTER", 0, up * 4)
			glow:SetAlpha(up * 0.6)
		end
		b:SetScript("OnEnter", function() b.over = true end)
		b:SetScript("OnLeave", function() b.over = false end)
		b:SetScript("OnHide", function() b.over = false end)
		b:SetScript("OnClick", function()
			win.Focus()
			chip = value
			Sound("rchip")
			Refresh()
		end)
		tray[i] = b
	end
	tray.plate = CreateFrame("Frame", nil, win) -- mörk botten, så att markerna syns mot böckerna
	tray.plate:SetFrameLevel(win:GetFrameLevel() + 6)
	local Fill, Rim = Panel(tray.plate, 14)
	Fill(0.04, 0.03, 0.06, 0.85)
	Rim(0.42, 0.24, 0.6)
	history = {}
	for i = 1, 5 do
		local b = CreateFrame("Frame", nil, win)
		b:SetFrameLevel(win:GetFrameLevel() + 7)
		b.disc = Art.Bit(b, "ARTWORK", 0, 1)
		b.disc:SetAllPoints()
		b.text = Shadow(AB.Text(b, 11))
		b.text:SetPoint("CENTER", 0, 0)
		history[i] = b
	end
end

-- Buy in medan lobbyn är öppen, och potten under spelet.
local function BuildSetup()
	setup = CreateFrame("Frame", nil, win)
	setup:SetFrameLevel(win:GetFrameLevel() + 10)
	local Fill, Rim = Panel(setup, 14)
	Fill(0.05, 0.035, 0.08, 0.98)
	Rim(0.62, 0.35, 0.9)
	local label = Shadow(AB.Text(setup, 14))
	label:SetPoint("TOP", 0, -10)
	label:SetText("Buy in per player")
	label:SetTextColor(0.9, 0.82, 1)
	setup.pot = Shadow(AB.Text(setup, 17))
	setup.pot:SetPoint("BOTTOM", 0, 10)
	setup.pot:SetTextColor(1, 0.85, 0.38)
	local input = CreateFrame("EditBox", nil, setup)
	setup.input = input
	input:SetSize(130, 30)
	input:SetPoint("CENTER", 0, 1)
	local FieldFill, FieldRim = Panel(input, 8)
	FieldFill(0.02, 0.015, 0.03)
	FieldRim(0.45, 0.36, 0.55)
	input:SetAutoFocus(false)
	input:SetNumeric(true)
	input:SetMaxLetters(6)
	input:SetJustifyH("CENTER")
	input:SetFont(STANDARD_TEXT_FONT, 18, "")
	input:SetTextColor(1, 1, 1)
	input:SetScript("OnTextChanged", function(_, typed)
		if not typed or not Hosting() or lobby.game.playing then return end
		lobby.game.stake = Clamp(tonumber(input:GetText()) or 0, 0, C.MAX_BUYIN)
		AB.db.rouletteBuyIn = lobby.game.stake
		setup.pot:SetText("Pot: " .. Comma(lobby.game.stake * #lobby.game.ids) .. "g")
	end)
	input:SetScript("OnEditFocusGained", function() FieldRim(0.7, 0.4, 1) end)
	input:SetScript("OnEditFocusLost", function()
		FieldRim(0.45, 0.36, 0.55)
		if Hosting() and not lobby.game.playing then PostRoster() end
		Refresh()
	end)
	input:SetScript("OnEnterPressed", function() input:ClearFocus() end)
	input:SetScript("OnEscapePressed", function() input:ClearFocus() end)
	setup:Hide()

	pot = CreateFrame("Frame", nil, win)
	pot:SetFrameLevel(win:GetFrameLevel() + 7)
	pot.text = Shadow(AB.Text(pot, 20))
	pot.text:SetPoint("RIGHT")
	pot.text:SetTextColor(1, 0.95, 0.85)
	pot.coin = AB.Tex(pot, "ARTWORK", "gcoin")
	pot.coin:SetPoint("RIGHT", pot.text, "LEFT", -4, 0)
	pot:Hide()
end

-- Hjälpsidan. Utbetalningarna tas från reglerna, så att de alltid stämmer.
local function BuildHelp()
	local panel = CreateFrame("Button", nil, win)
	panel:SetFrameLevel(win:GetFrameLevel() + 14)
	local Fill, Rim = Panel(panel, 16)
	Fill(0.045, 0.03, 0.07, 0.98)
	Rim(0.62, 0.35, 0.9)
	panel:Hide()
	win.AddDrag(panel)
	panel:SetScript("OnClick", function() panel:Hide() end)
	local function Line(r, g, b, side)
		local text = Shadow(AB.Text(panel, 14))
		text:SetTextColor(r, g, b)
		text:SetJustifyH(side or "LEFT")
		return text
	end
	local title, rules, foot = Line(1, 0.84, 0.4, "CENTER"), Line(1, 0.95, 0.85), Line(0.76, 0.66, 0.86, "CENTER")
	title:SetText("How to play")
	rules:SetSpacing(4)
	rules:SetText("1.  Everyone pays the same buy in. All of it goes in the pot.\n"
		.. "2.  Every spin you get " .. C.CHIPS .. " new chips, and you must place them all. Click a spot to bet, right-click to take a bet back.\n"
		.. "3.  Lock your bets. Nobody sees them until everyone has locked. You have " .. TURN .. " seconds.\n"
		.. "4.  The chips you win back are your points. Unused chips don't carry over.\n"
		.. "5.  Spin " .. C.SPINS .. " counts double. Then the best score wins the pot, and the others trade the winner their buy in.\n"
		.. "6.  A tie at the top means one more spin for the leaders.")
	local lines = {}
	for i, l in ipairs({ { "One number, 0 to 36", 17 }, { "A dozen, or a column (2:1)", 40 }, { "Red, Black, Even, Odd, 1-18, 19-36", 45 } }) do
		lines[i] = { name = Line(1, 0.95, 0.85), pays = Line(0.6, 1, 0.35, "RIGHT") }
		lines[i].name:SetText(l[1])
		lines[i].pays:SetText("25 chips give " .. 25 * C.Pays(l[2]))
	end
	foot:SetText("Real European wheel with one zero, and every number is just as likely. On zero, all the lower bets lose. In the long run every bet gives the same, so it's all about how brave you are.")
	function panel.Layout(w, h, top, compact)
		local size = compact and 12 or Clamp(h * 0.026, 12, 17)
		h = math.min(h, size * (compact and 40 or 27))
		panel:SetSize(w, h)
		AB.Move(panel, "TOP", 0, -top)
		for _, text in ipairs({ rules, foot }) do
			Font(text, size)
			text:SetWidth(w - 36)
		end
		Font(title, size * 1.5)
		AB.Move(title, "TOP", 0, -14)
		AB.Move(rules, "TOP", 0, -22 - size * 1.8)
		AB.Move(foot, "BOTTOM", 0, 16)
		for i, l in ipairs(lines) do
			local y = 24 + size * (compact and 5.6 or 3.6) + (3 - i) * size * 1.9
			Font(l.name, size)
			Font(l.pays, size)
			AB.Move(l.name, "BOTTOMLEFT", 24, y)
			AB.Move(l.pays, "BOTTOMRIGHT", -24, y)
		end
	end

	helpButton = CreateFrame("Button", nil, win)
	helpButton:SetSize(30, 30)
	helpButton:SetFrameLevel(win:GetFrameLevel() + 15)
	local ball = AB.Tex(helpButton, "ARTWORK", "dot")
	ball:SetPoint("CENTER")
	ball:SetSize(27, 27)
	ball:SetVertexColor(0.5, 0.2, 0.75)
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
	wheel.Tick(even)
	board.Tick(even)
	for _, row in ipairs(rows) do if row:IsShown() then row.Tick(dt) end end
	for _, b in ipairs(tray) do if b:IsShown() then b.Tick(dt) end end
	bar.Tick(dt)

	local open = Playing() and view.phase == "b" and not Spinning()
	local left = open and Clamp(1 - (GetTime() - view.at) / TURN, 0, 1) or 0
	clock:SetShown(left > 0)
	if left > 0 then
		clock:SetWidth(math.max(1, win.clockW * left))
		if left < 0.25 and Betting() then clock:SetVertexColor(1, 0.25, 0.15) else clock:SetVertexColor(0.5, 1, 0.25) end
	end
	-- Tiden är ute: det jag lagt ut gäller, och resten av markerna hamnar på rött eller svart.
	if open and left == 0 and next(bets) and Betting() then
		C.Complete(bets, math.random)
		ShowBets()
		Lock()
	end
end

function AB.BuildRoulette(d)
	win = AB.Window(d, {
		key = "roulette", title = "", bare = true, full = true, -- titeln finns i scenen
		x = 200, y = 50, w = 1180, h = 660,
		minW = 360, maxW = 1564, maxH = 860, phoneH = 730,
		MinH = function() return 500 end,
		Layout = Layout,
		Refresh = function() Refresh() end,
		OnShow = lobby.Sync,
	})
	local level = win:GetFrameLevel()
	scene = Art.Build(win)
	wheel = Art.Wheel(win, scene, { Sound = Sound, Land = Landed, Done = Done })
	board = Art.Table(win, scene, { Bet = Bet, Unbet = Unbet, CanBet = Betting })
	win.close:SetFrameLevel(level + 15)
	win.grip:SetFrameLevel(level + 15)
	musicButton = AB.GoblinArt.Switch(win, "rouletteMute", "cnote", "cnoteoff", "Music", UpdateMusic)
	soundButton = AB.GoblinArt.Switch(win, "rouletteSilent", "cspeaker", "cspeakeroff", "Sound", function() end)
	musicButton:SetFrameLevel(level + 15)
	soundButton:SetFrameLevel(level + 15)

	side = CreateFrame("Frame", nil, win)
	side:SetFrameLevel(level + 6)
	local SideFill, SideRim = Panel(side, 18)
	SideFill(0.04, 0.03, 0.06, 0.93)
	SideRim(0.42, 0.24, 0.6)
	local texts = CreateFrame("Frame", nil, win)
	texts:SetAllPoints()
	texts:SetFrameLevel(level + 8)
	head = Shadow(AB.Text(texts, 16))
	head:SetTextColor(1, 0.95, 0.85)
	intro = Shadow(AB.Text(texts, 14))
	intro:SetSpacing(4)
	intro:SetTextColor(1, 0.95, 0.85)
	note = Shadow(AB.Text(texts, 15))
	note:SetTextColor(1, 0.93, 0.72)
	clock = texts:CreateTexture(nil, "ARTWORK")
	clock:SetTexture("Interface\\Buttons\\WHITE8X8")
	clock:SetHeight(2.5)

	for i = 1, C.MAX_SEATS do rows[i] = BuildRow() end
	BuildTray()
	BuildSetup()
	bar = Art.Buttons(win, 4)
	help = BuildHelp()
	local ticker = CreateFrame("Frame", nil, win)
	ticker:SetScript("OnUpdate", Animate)
	win:HookScript("OnHide", function()
		local busy = Spinning()
		wheel.Finish()
		UpdateMusic()
		scene.Reset()
		if busy then
			board.Clear()
			bets = {}
			if view then message = Describe() end
		end
		UpdateAppBadge()
	end)
end

function AB.ToggleRoulette() win.Toggle() end
