-- Greedy Goblin: spelets gång och spelplan. Reglerna finns i GoblinRules.lua, lobbyn och nätverket i Lobby.lua.
-- Partyledaren är värd: hens dator drar korten och skickar läget till partyt.
-- De andra skickar bara sina val. Bottar styrs av värden.
local _, AB = ...
local R, Art = AB.Goblin, AB.GoblinArt
local Clamp, Font, Paint = AB.Clamp, AB.Font, AB.Paint

local TURN, PICK, PAUSE = 25, 15, 7 -- sekunder
local ACTIONS = { S = "Steal", V = "Shove", Z = "Freeze" }
local SLOTS = R.JACKPOT

local hooks = { app = "Greedy Goblin", icon = "gicon", prefix = "ABGoblin4", -- 4: inbjudan med klick, går inte ihop med äldre versioner
	bots = { "Grizzle", "Snikk", "Boomba", "Fizzle" }, seats = R.MAX_SEATS, fields = { "target", "stake" } }
local lobby = AB.Lobby(hooks) -- lobby.game är spelet jag är med i
local view -- senaste läget, avkodat
local engine -- reglerna, bara hos värden
local message, timer, acted = "", 0, nil
local Refresh, Commit, PlayEvents

local MAX_BUYIN = 999999
local win, scene, ribbon, note, clock, introBox, intro, setup
local bar
local rows = {}

local Me, IsBot, Hosting, Seat, Name = lobby.Me, lobby.IsBot, lobby.Hosting, lobby.Seat, lobby.Name
local Post, PostRoster, UnitFor = lobby.Post, lobby.PostRoster, AB.UnitFor

local function Sound(name)
	if win and win:IsVisible() and not AB.db.goblinSilent and SOUNDKIT and SOUNDKIT[name] then PlaySound(SOUNDKIT[name]) end
end

---------------------------------------------------------------------------
-- Händelser i klartext
---------------------------------------------------------------------------
local function Item(code) return R.ITEMS[R.Value(code)][1] end

local function Describe(token)
	local kind, a, rest = token:match("^(%a)(%d?)(.*)$")
	if kind == "r" then return "New round. Grab or bank!" end
	local who = Name(lobby.game.ids[tonumber(a)] or "")
	local other = rest:match("^%d") and Name(lobby.game.ids[tonumber(rest:sub(1, 1))] or "")
	if other == "You" then other = "you" end
	if kind == "g" then return who .. " grabbed " .. Item(rest) .. "." end
	if kind == "b" then return "BOOM! " .. who .. " found a second " .. Item(rest) .. "!" end
	if kind == "c" then return "A second " .. Item(rest) .. ", but the charm saved " .. (who == "You" and "you" or who) .. "!" end
	if kind == "p" then return who .. " found 5 bonus points." end
	if kind == "d" then return who .. " found a doubler!" end
	if kind == "l" then return who .. " found a Lucky Charm." end
	if kind == "k" then return who .. " banked " .. R.Points(view.seats[tonumber(a)]) .. "." end
	if kind == "j" then return "JACKPOT! " .. who .. " got 7 different items!" end
	if kind == "S" then return who .. " stole " .. Item(rest:sub(2)) .. " from " .. other .. "!" end
	if kind == "V" then return who .. " shoved " .. other .. " into the chest!" end
	if kind == "Z" then return who .. " froze " .. other .. "!" end
	if kind == "q" then return who .. " drew " .. ACTIONS[rest] .. "!" end
	if kind == "n" then return who .. " drew " .. ACTIONS[rest] .. ", but it did nothing." end
	if kind == "w" then return who .. (who == "You" and " win the game!" or " wins the game!") end
	return ""
end

local function MyTurn()
	return view and lobby.game and lobby.game.playing and (view.phase == "t" or view.phase == "p")
		and lobby.game.ids[view.turn] == Me()
end

local function UpdateAppBadge()
	local hidden = not (win and win:IsVisible())
	AB.SetBadge(hooks.app, (lobby.Invited() or MyTurn()) and hidden and 1 or 0)
end

local function Stats()
	AB.db.goblinStats = AB.db.goblinStats or { wins = 0, streak = 0 }
	return AB.db.goblinStats
end

local function CountWin()
	local s, this = Stats(), lobby.game.id .. ":" .. view.n
	if s.last == this then return end -- räkna inte om vid återkoppling
	s.last = this
	if lobby.game.ids[view.turn] == Me() then
		s.wins, s.streak = s.wins + 1, s.streak + 1
		if s.streak > 1 then message = message .. " " .. s.streak .. " in a row!" end
		Sound("UI_EPICLOOT_TOAST")
	else
		s.streak = 0
	end
end

local function Receive(text)
	local new = R.Decode(text)
	if not new or #new.seats ~= #lobby.game.ids then return end
	local old = view
	if old and new.n <= old.n then return end
	view, acted = new, nil
	view.at = GetTime()
	AB.Debts.Round(hooks.app, lobby.game, new, old)
	local parts = {}
	for _, token in ipairs(new.ev) do
		parts[#parts + 1] = Describe(token)
	end
	message = table.concat(parts, " ")
	if new.phase == "d" and (not old or old.phase ~= "d") then CountWin() end
	if MyTurn() and win and win:IsVisible() then AB.CandySound.Play("turn") end -- samma pling som i Candy Slots
	Refresh()
	PlayEvents(new.ev)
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

-- Bottar, och spelare som inte hinner välja.
local function AutoPlay(bot)
	local i = engine.turn
	if engine.phase == "p" then
		R.Pick(engine, i, R.BotTarget(engine, i))
	elseif bot and R.BotGrabs(engine, i) or not R.Bank(engine, i) then
		R.Grab(engine, i)
	end
	Commit()
end

-- Vad som händer om ingen gör något.
local function Schedule()
	if engine.phase == "r" then
		Later(PAUSE, function()
			R.StartRound(engine)
			Commit()
		end)
	elseif engine.phase == "d" then
		timer = timer + 1
	elseif IsBot(lobby.game.ids[engine.turn]) then
		Later(1.6 + math.random(), function() AutoPlay(true) end)
	else
		Later(engine.phase == "p" and PICK or TURN, function() AutoPlay(false) end)
	end
end

function Commit()
	engine.n = engine.n + 1
	local text = R.Encode(engine)
	Post("ST", lobby.game.id, text)
	Receive(text)
	Schedule()
end

local function HostAct(id, n, action, arg)
	if not engine or n ~= engine.n or Seat(id) ~= engine.turn then return end
	local i, ok = engine.turn, false
	if action == "G" then
		ok = R.Grab(engine, i)
	elseif action == "B" then
		ok = R.Bank(engine, i)
	elseif action == "T" then
		ok = R.Pick(engine, i, arg)
	end
	if ok then Commit() end
end

local function StartGame()
	if #lobby.game.ids < 2 then return end
	setup.input:ClearFocus()
	-- Lotta platserna, eftersom det är en liten nackdel att börja.
	for i = #lobby.game.ids, 2, -1 do
		local j = math.random(i)
		lobby.game.ids[i], lobby.game.ids[j] = lobby.game.ids[j], lobby.game.ids[i]
	end
	lobby.game.playing, view = true, nil
	local n = engine and engine.n or 0 -- fortsätt räkna vid revansch
	engine = R.New(#lobby.game.ids, lobby.game.target, math.random)
	engine.n = n
	PostRoster()
	Commit()
end

local function NewGame() lobby.New({ target = 100, stake = AB.db.goblinBuyIn or 0 }) end

---------------------------------------------------------------------------
-- Det lobbyn behöver veta
---------------------------------------------------------------------------
function hooks.Refresh() Refresh() end
function hooks.Visible() return win ~= nil and win:IsVisible() end
function hooks.Open() if not hooks.Visible() then AB.ToggleGoblin() end end
function hooks.Message(text) message = text end
function hooks.Over() return view ~= nil and view.phase == "d" end
function hooks.Invited(who, room) return who .. " wants to play! First to " .. room.target .. "." .. AB.BuyIn(room) end
function hooks.State() return engine and R.Encode(engine) end
function hooks.Act(id, n, action, arg) HostAct(id, tonumber(n), action, tonumber(arg)) end
hooks.Receive = Receive
hooks.Start = StartGame

function hooks.Reset(closed)
	view, timer = nil, timer + 1
	if closed then engine = nil end
end

-- Den förra värden försvann, och jag kör reglerna vidare från samma läge.
function hooks.Resume(text)
	local e = R.Decode(text)
	if not e or #e.seats ~= #lobby.game.ids then return false end
	if not view or view.n < e.n then Receive(text) end
	engine, acted, e.random = e, nil, math.random
	R.Resume(e, lobby.game.target)
	Schedule()
	return true
end

function hooks.Drop(seat, bot)
	if bot and engine.turn == seat and (engine.phase == "t" or engine.phase == "p") then
		Later(1.6, function() AutoPlay(true) end)
	end
end

---------------------------------------------------------------------------
-- Spelarens val
---------------------------------------------------------------------------
local function Act(action, arg)
	if not MyTurn() or acted == view.n then return end
	if Hosting() then
		HostAct(Me(), view.n, action, arg)
		return
	end
	local n = view.n
	acted = n
	Post("ACT", lobby.game.id, Me(), n, action, arg or 0)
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
local STATUS = {
	x = { "BUST", 1, 0.35, 0.3 },
	k = { "BANKED", 0.55, 0.95, 0.25 },
	z = { "FROZEN", 0.5, 0.8, 1 },
}
local GREEN, GOLD = { 0.4, 0.9, 0.12 }, { 1, 0.62, 0.12 }

local function ButtonList()
	local list = lobby.Buttons(NewGame)
	if list then return list end
	if not lobby.game.playing then
		return {
			{ text = "Start", color = GREEN, off = #lobby.game.ids < 2, func = StartGame, pulse = true },
			{ text = "Add bot", off = lobby.Full(), func = lobby.AddBot },
			{ text = "First to " .. lobby.game.target, func = function()
				lobby.game.target = lobby.game.target == 100 and 200 or 100
				PostRoster()
				Refresh()
			end },
			{ text = "Close", func = lobby.Leave },
		}
	elseif view and view.phase == "d" then
		return lobby.OverButtons(StartGame)
	end
	local seat = view and view.seats[Seat(Me()) or 0]
	local off = not MyTurn() or view.phase ~= "t" or acted == view.n
	local grab, bank = "Grab", "Bank"
	if seat and seat.status == "a" then
		local risk = R.Risk(view, Seat(Me()))
		grab = seat.charm > 0 and "Grab (safe)" or ("Grab (%d%% risk)"):format(math.floor(risk * 100 + 0.5))
		bank = "Bank " .. R.Points(seat)
	end
	return {
		{ text = grab, color = GREEN, off = off, func = function() Act("G") end, pulse = true },
		{ text = bank, color = GOLD, off = off or not R.CanBank(seat), func = function() Act("B") end },
		lobby.LeaveButton(),
	}
end

-- Den som leder (eller har vunnit) får kronan.
local function Leader()
	if not view or not lobby.game.playing then return nil end
	if view.phase == "d" then return view.turn end
	local best, leader = 0, nil
	for i, seat in ipairs(view.seats) do
		if seat.total > best then
			best, leader = seat.total, i
		elseif seat.total == best then
			leader = nil
		end
	end
	return leader
end

local function IconPath(code) return "Interface\\Icons\\" .. R.ITEMS[R.Value(code)][2] end

local function UpdateRow(i, row)
	local id, status, joined, alpha = lobby.Row(i)
	row:SetShown(id ~= nil)
	if not id then return end
	local r, g, b = 1, 0.95, 0.85
	local unit = UnitFor(id)
	local class = unit and select(2, UnitClass(unit))
	local color = class and RAID_CLASS_COLORS[class]
	if color then r, g, b = color.r, color.g, color.b end
	row.name:SetText(Name(id))
	row.name:SetTextColor(r, g, b)
	if row.portraitOf ~= id then
		row.portraitOf = id
		if unit then
			SetPortraitTexture(row.portrait, unit)
		else
			row.portrait:SetTexture(AB.TEX .. "gface.blp")
		end
	end

	AB.Move(row.button, "RIGHT", -12, 0)
	row.button.Update(i, row:GetHeight() - 14)

	local seat = view and view.seats[i]
	local playing = lobby.game ~= nil and lobby.game.playing and seat ~= nil
	row.points:SetShown(playing)
	row.status:SetShown(playing)
	row.crown:SetShown(Leader() == i)
	row.charm:SetShown(playing and seat.charm > 0)
	for n = 1, SLOTS do row.slots[n]:SetShown(playing) end
	row.canTarget, row.active = false, false
	if joined and not playing then row.panel.Color(0.08, 0.3, 0.1) else row.panel.Color(0.13, 0.05, 0.19) end
	row.panel.Rim(0.6)
	row:SetAlpha(alpha)
	if not playing then
		row.total:SetText(status)
		return
	end

	row.total:SetText(seat.total .. " / " .. lobby.game.target)
	row.target = R.Points(seat)
	local extra = {}
	if seat.double > 0 then extra[#extra + 1] = "x" .. seat.double + 1 end
	if seat.plus > 0 then extra[#extra + 1] = "+" .. seat.plus * 5 end
	local mark = STATUS[seat.status]
	row.status:SetText(mark and mark[1] or table.concat(extra, " "))
	if mark then
		row.status:SetTextColor(mark[2], mark[3], mark[4])
	else
		row.status:SetTextColor(1, 0.8, 0.3)
	end
	for n, slot in ipairs(row.slots) do
		local value = R.Value(seat.items:sub(n, n))
		slot.icon:SetShown(value ~= nil)
		slot.text:SetText(value or "")
		if value then slot.icon:SetTexture(IconPath(seat.items:sub(n, n))) end
	end

	if seat.status == "x" then
		row:SetAlpha(0.7)
		row.panel.Color(0.3, 0.04, 0.05)
	elseif seat.status == "z" then
		row.panel.Color(0.07, 0.16, 0.32)
	end
	if view.phase == "p" and MyTurn() and acted ~= view.n then
		for _, t in ipairs(R.Targets(view, view.turn, view.pending)) do
			if t == i then
				row.canTarget, row.active = true, true
				row.panel.Color(0.45, 0.12, 0.6)
			end
		end
	elseif (view.phase == "t" or view.phase == "p") and view.turn == i then
		row.active = true
		row.panel.Color(0.3, 0.13, 0.42)
	elseif view.phase == "d" and view.turn == i then
		row.active = true
		row.panel.Color(0.62, 0.34, 0.05)
	end
end

function Refresh()
	UpdateAppBadge()
	if not win or not win:IsVisible() then return end
	win.Apply()
	for i, row in ipairs(rows) do UpdateRow(i, row) end
	bar.Set(ButtonList())

	local text = message
	if lobby.game and lobby.game.playing and view then
		if MyTurn() and view.phase == "p" then
			text = ACTIONS[view.pending] .. "! Click a player to target."
		elseif view.phase == "t" and MyTurn() then
			text = text .. " Your turn!"
		end
	elseif lobby.game then
		text = lobby.Note() or #lobby.game.ids < 2 and "Invite a friend, or add a bot to practice."
			or Hosting() and "Start when everyone is in." or "Waiting for the host to start."
	elseif text == "" then
		text = lobby.Note() or "How greedy are you?"
	end
	if note:GetText() ~= text then
		note:SetText(text)
		ribbon.pop = 1
	end
	local room = lobby.Room()
	introBox:SetShown(not room)
	setup:SetShown(room ~= nil)
	if room then
		local edit = Hosting() and not room.playing
		setup.input:SetEnabled(edit)
		for _, t in ipairs(setup.input.back) do t:SetShown(edit) end
		if not setup.input:HasFocus() then setup.input:SetText(room.stake) end
		setup.ShowPot(room)
	end
	intro:SetText(lobby.Intro() or "Grab loot from the sack, one item at a time. "
		.. "Bank before you find the same item twice, or your bag blows up!\n\n"
		.. "Steal, shove and freeze your friends. Seven different items is a jackpot.\n\n"
		.. "2-5 players. With a buy in, the losers trade the winner. Wins: " .. Stats().wins)
end

-- Spelar upp händelserna när det nya läget redan är utlagt.
function PlayEvents(tokens)
	if not win or not win:IsVisible() then return end
	for _, token in ipairs(tokens) do
		local kind, row = token:sub(1, 1), rows[tonumber(token:sub(2, 2))]
		local victim = rows[tonumber(token:sub(3, 3))]
		if (kind == "g" or kind == "S") and row then
			local code = token:sub(-1)
			local at = view.seats[tonumber(token:sub(2, 2))].items:find(code, 1, true)
			local slot = at and row.slots[at]
			if slot and not slot.flying then
				slot.flying = true
				slot.icon:SetAlpha(0)
				slot.text:SetAlpha(0)
				scene.Fly(IconPath(code), kind == "S" and victim and victim.portrait or nil, slot, slot:GetWidth(), function()
					slot.flying = false
					slot.icon:SetAlpha(1)
					slot.text:SetAlpha(1)
					slot.pop = 1
				end)
			end
			if kind == "S" and victim then
				victim.Flash(0.7, 0.3, 1)
				scene.Laugh(0.6)
			end
			Sound("LOOT_WINDOW_COIN_SOUND")
		elseif kind == "b" and row then
			row.Flash(1, 0.2, 0.1)
			row.shake = 0.6
			scene.Burst(row.portrait, false, 14)
			scene.Burst(row.portrait, true, 8)
			scene.Laugh(1.6)
			Sound("IG_QUEST_FAILED")
		elseif kind == "k" and row then
			row.Flash(0.4, 0.95, 0.2)
			scene.Burst(row.points, true, 7)
			Sound("LOOT_WINDOW_COIN_SOUND")
		elseif (kind == "V" or kind == "Z") and victim then
			victim.Flash(kind == "Z" and 0.35 or 0.8, 0.6, 1)
			victim.shake = 0.35
			scene.Laugh(0.8)
		elseif (kind == "c" or kind == "l" or kind == "d" or kind == "p") and row then
			row.Flash(1, 0.85, 0.3)
		elseif kind == "j" and row then
			row.Flash(1, 0.8, 0.2)
			scene.Burst(row.portrait, true, 20)
			scene.Rain(1)
			scene.Laugh(1.2)
		elseif kind == "w" and row then
			row.Flash(1, 0.8, 0.2)
			scene.Rain(3)
			scene.Laugh(2.5)
		end
	end
end

local function Layout(w, h, _, compact, phone)
	local pad = compact and 12 or 20
	local all = w
	w = math.min(w, 1040) -- i helskärm hålls raderna samlade på mitten
	win.pad = pad + (all - w) / 2
	win.barW = w - pad - ((phone or all > w) and pad or 36) -- plats för storleksprickarna
	local n = math.max(2, lobby.Lines())
	local extra = lobby.Room() and 34 or 0 -- raden med buy in
	-- Säcken får så mycket plats som raderna lämnar över.
	local scale = Clamp(scene.ScaleFor(h - 122 - extra - n * (all > w and 72 or 50)), 0.2, math.max(h / 948, all / 1200))
	local hero = scene.HeroHeight(scale)
	scene.Layout(all, h, scale)

	ribbon.hex.Size(w - pad * 2, 40)
	AB.Move(ribbon, "TOP", 0, -hero - 2)
	Font(note, compact and 14 or 18)
	note:SetWidth(w - pad * 2 - 56)
	win.clockW = w - pad * 2 - 40
	AB.Move(clock, "TOP", ribbon, "BOTTOM", 0, -2)
	introBox:SetSize(w - pad * 2, math.max(60, h - hero - 124))
	AB.Move(introBox, "TOP", 0, -hero - 50)
	Font(intro, h - hero < 330 and 13 or compact and 15 or 18)
	intro:SetWidth(w - pad * 2 - 40)
	bar.Font(compact and 14 or 19)
	setup:SetSize(math.min(w - pad * 2, 420), 30)
	AB.Move(setup, "BOTTOM", 0, 70)

	local pitch = math.min(92, (h - hero - 122 - extra) / n)
	local rowH, rowW = pitch - 6, w - pad * 2
	local face = math.min(rowH - 8, compact and 40 or 62)
	local left, right = face + (compact and 84 or 140), compact and 60 or 108
	local size = math.min(rowH - 10, (rowW - left - right) / SLOTS - 4)
	for i, row in ipairs(rows) do
		row:SetSize(rowW, rowH)
		row.y = -hero - 52 - (i - 1) * pitch
		AB.Move(row, "TOP", 0, row.y)
		row.ring:SetSize(face, face)
		AB.Move(row.ring, "LEFT", 8, 0)
		row.portrait:SetSize(face * 0.8, face * 0.8)
		row.crown:SetSize(face * 0.5, face * 0.5)
		row.charm:SetSize(face * 0.42, face * 0.42)
		Font(row.name, Clamp(rowH * 0.32, 14, compact and 16 or 22))
		Font(row.total, Clamp(rowH * 0.24, 11, compact and 13 or 16))
		Font(row.points, Clamp(rowH * 0.46, 18, compact and 24 or 32))
		Font(row.status, compact and 11 or 14)
		AB.Move(row.name, "BOTTOMLEFT", row, "LEFT", face + 14, 0)
		AB.Move(row.total, "TOPLEFT", row, "LEFT", face + 14, -3)
		local room = lobby.game and lobby.game.playing and left - face - 18 or rowW * 0.6 -- i lobbyn är det gott om plats
		row.name:SetWidth(room)
		row.total:SetWidth(room)
		AB.Move(row.points, "BOTTOM", row, "RIGHT", -right / 2, -4)
		AB.Move(row.status, "TOP", row, "RIGHT", -right / 2, -5)
		for k, slot in ipairs(row.slots) do
			slot:SetSize(size, size)
			AB.Move(slot, "LEFT", left + (k - 1) * (size + 4), 0)
			Font(slot.text, Clamp(size * 0.38, 10, 18))
		end
	end
end

local function Shadow(text)
	text:SetShadowColor(0, 0, 0, 0.9)
	text:SetShadowOffset(1, -1.5)
	return text
end

local function BuildRow()
	local row = CreateFrame("Button", nil, win)
	row:SetFrameLevel(win:GetFrameLevel() + 3)
	row.panel = Art.Panel(row, 13, 0.9)
	row.portrait = row:CreateTexture(nil, "ARTWORK", nil, 1)
	row.ring = AB.Tex(row, "ARTWORK", "gring", 2)
	row.portrait:SetPoint("CENTER", row.ring)
	row.crown = AB.Tex(row, "OVERLAY", "gcrown", 3)
	row.crown:SetPoint("CENTER", row.ring, "TOP", 0, 1)
	row.charm = row:CreateTexture(nil, "OVERLAY", nil, 4)
	row.charm:SetTexture("Interface\\Icons\\INV_Misc_Rune_01")
	row.charm:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	row.charm:SetPoint("BOTTOMLEFT", row.ring, -4, -2)
	row.name, row.total = Shadow(AB.Text(row, 20)), Shadow(AB.Text(row, 15))
	row.points, row.status = Shadow(AB.Text(row, 26)), Shadow(AB.Text(row, 13))
	row.total:SetTextColor(0.82, 0.76, 0.88)
	for _, text in ipairs({ row.name, row.total }) do
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false)
	end
	row.button = lobby.RowButton(row)
	row.slots = {}
	for i = 1, SLOTS do
		local slot = CreateFrame("Frame", nil, row)
		local back = AB.Tex(slot, "BACKGROUND", "gpanel")
		back:SetAllPoints()
		back:SetVertexColor(0.03, 0.01, 0.05, 0.75)
		slot.icon = slot:CreateTexture(nil, "ARTWORK")
		slot.icon:SetPoint("CENTER")
		slot.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		-- Samma snedskurna hörn som ramen.
		local mask = slot:CreateMaskTexture()
		mask:SetTexture(AB.TEX .. "gpanel.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetAllPoints(slot.icon)
		slot.icon:AddMaskTexture(mask)
		local rim = AB.Tex(slot, "ARTWORK", "gpanelrim", 2)
		rim:SetAllPoints()
		rim:SetVertexColor(0.75, 0.62, 0.7)
		slot.text = Shadow(AB.Text(slot, 14))
		slot.text:SetPoint("BOTTOMRIGHT", -3, 2)
		slot.pop = 0
		row.slots[i] = slot
	end

	-- Färgblixt när något händer på raden. Tonas ned i row.Tick.
	local flash = CreateFrame("Frame", nil, row)
	flash:SetAllPoints()
	flash.bg = AB.Nine(flash, "BACKGROUND", "gpanel", 16 / 64, 13)
	flash:SetAlpha(0)
	row.glow, row.shake, row.value, row.target, row.time = 0, 0, 0, 0, 0
	function row.Flash(r, g, b)
		Paint(flash.bg, r, g, b)
		row.glow = 0.75
	end
	function row.Tick(dt)
		row.time = row.time + dt
		if row.glow > 0 then
			row.glow = math.max(0, row.glow - dt)
			flash:SetAlpha(row.glow)
		end
		if row.shake > 0 then
			row.shake = math.max(0, row.shake - dt)
			AB.Move(row, "TOP", math.sin(row.time * 55) * 16 * row.shake, row.y)
		end
		if row.active then row.panel.Rim(1 - 0.22 * (1 + math.sin(row.time * 5)) / 2) end
		-- Poängen räknas upp i stället för att hoppa.
		local gap = row.target - row.value
		if gap ~= 0 then
			local step = math.max(20, math.abs(gap) * 5) * dt
			row.value = math.abs(gap) <= step and row.target or row.value + (gap > 0 and step or -step)
		end
		row.points:SetText(math.floor(row.value + 0.5))
		for _, slot in ipairs(row.slots) do
			slot.pop = math.max(0, slot.pop - dt * 4)
			local size = math.max(4, slot:GetWidth() - 2) * (1 + 0.45 * slot.pop)
			slot.icon:SetSize(size, size)
		end
	end

	win.AddDrag(row)
	row:SetScript("OnClick", function()
		if not row.canTarget then return end
		for i, other in ipairs(rows) do
			if other == row then Act("T", i) end
		end
	end)
	return row
end

-- Raden med buy in och pott. Värden skriver in beloppet i lobbyn, 0 är bara på skoj.
local function BuildSetup()
	setup = CreateFrame("Frame", nil, win)
	setup:SetFrameLevel(win:GetFrameLevel() + 3)
	Art.Panel(setup, 10, 0.9).Color(0.13, 0.05, 0.19)
	local label = Shadow(AB.Text(setup, 15))
	label:SetPoint("LEFT", 16, 0)
	label:SetText("Buy in")
	setup.pot = Shadow(AB.Text(setup, 15))
	setup.pot:SetPoint("RIGHT", -16, 0)
	setup.pot:SetTextColor(1, 0.85, 0.35)
	function setup.ShowPot(room)
		setup.pot:SetText(room.stake > 0 and "Pot: " .. AB.DeathArt.Comma(room.stake * #room.ids) .. "g" or "Just for fun")
	end

	local input = CreateFrame("EditBox", nil, setup)
	setup.input = input
	input:SetPoint("LEFT", 72, 0)
	input:SetSize(96, 22)
	input.back = AB.Nine(input, "BACKGROUND", "gpanel", 16 / 64, 7, 0, 3)
	Paint(input.back, 0.36, 0.14, 0.5)
	input:SetAutoFocus(false)
	input:SetNumeric(true)
	input:SetMaxLetters(6)
	input:SetJustifyH("CENTER")
	input:SetFont(STANDARD_TEXT_FONT, 15, "")
	input:SetTextColor(1, 1, 1)
	input:SetScript("OnTextChanged", function(_, typed)
		if not typed or not Hosting() or lobby.game.playing then return end
		lobby.game.stake = Clamp(tonumber(input:GetText()) or 0, 0, MAX_BUYIN)
		AB.db.goblinBuyIn = lobby.game.stake
		setup.ShowPot(lobby.game)
	end)
	input:SetScript("OnEditFocusGained", function() Paint(input.back, 0.52, 0.22, 0.7) end)
	input:SetScript("OnEditFocusLost", function()
		Paint(input.back, 0.36, 0.14, 0.5)
		if Hosting() and not lobby.game.playing then PostRoster() end
		Refresh()
	end)
	input:SetScript("OnEnterPressed", function() input:ClearFocus() end)
	input:SetScript("OnEscapePressed", function() input:ClearFocus() end)
	setup:Hide()
end

local function Animate(_, dt)
	dt = math.min(dt, 0.1)
	scene.Tick(dt)
	for _, row in ipairs(rows) do if row:IsShown() then row.Tick(dt) end end
	bar.Tick(dt)
	ribbon.pop = math.max(0, ribbon.pop - dt * 5)
	ribbon.hex.Rim(1 - 0.3 * (1 - ribbon.pop))
	ribbon.hex.Color(0.42 + 0.4 * ribbon.pop, 0.13 + 0.25 * ribbon.pop, 0.6 + 0.2 * ribbon.pop)

	local limit = view and lobby.game and lobby.game.playing and (view.phase == "t" and TURN or view.phase == "p" and PICK or view.phase == "r" and PAUSE)
	local left = limit and 1 - (GetTime() - view.at) / limit or 0
	clock:SetShown(left > 0)
	if left > 0 then
		clock:SetWidth(math.max(1, win.clockW * left))
		if left < 0.3 and MyTurn() then
			clock:SetVertexColor(1, 0.3, 0.25)
		else
			clock:SetVertexColor(1, 0.75, 0.25)
		end
	end
end

function AB.BuildGoblin(d)
	win = AB.Window(d, {
		key = "goblin", title = "", bare = true, full = true, -- skylten på säcken är rubriken
		x = 402, y = 80, w = 760, h = 700,
		minW = 360, maxW = 1000, maxH = 800, phoneH = 720,
		MinH = function() return 246 + math.max(2, lobby.Lines()) * 50 end,
		Layout = Layout,
		Refresh = function() Refresh() end,
		OnShow = lobby.Sync,
	})
	local level = win:GetFrameLevel()
	scene = Art.Build(win)
	win.close:SetFrameLevel(level + 10)
	win.grip:SetFrameLevel(level + 10)

	ribbon = CreateFrame("Frame", nil, win)
	ribbon:SetFrameLevel(level + 3)
	ribbon.hex, ribbon.pop = Art.Hex(ribbon), 0
	note = Shadow(AB.Text(ribbon, 18))
	note:SetPoint("CENTER", 0, 1)
	note:SetTextColor(1, 0.86, 0.45)
	clock = ribbon:CreateTexture(nil, "ARTWORK")
	clock:SetTexture("Interface\\Buttons\\WHITE8X8")
	clock:SetHeight(4)

	introBox = CreateFrame("Frame", nil, win)
	introBox:SetFrameLevel(level + 3)
	Art.Panel(introBox, 13, 0.86).Color(0.13, 0.05, 0.19)
	intro = Shadow(AB.Text(introBox, 18))
	intro:SetPoint("CENTER")
	intro:SetSpacing(4)
	for i = 1, R.MAX_SEATS do rows[i] = BuildRow() end
	BuildSetup()
	bar = Art.Buttons(win, 4)
	local ticker = CreateFrame("Frame", nil, win)
	ticker:SetScript("OnUpdate", Animate)
	win:HookScript("OnHide", function()
		scene.Reset()
		UpdateAppBadge()
	end)
end

function AB.ToggleGoblin() win.Toggle() end

