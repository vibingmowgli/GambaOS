-- Appen Find Players: min annons överst, listan under och ett samtal med en spelare i taget.
-- Listan och nätverket finns i Finder.lua.
local _, AB = ...
local F, Clamp, Font = AB.Finder, AB.Clamp, AB.Font
local Panel = AB.CandyArt.Panel

local MAX_ROWS = 12
local ORDER = { "WARRIOR", "MAGE", "ROGUE", "DRUID", "HUNTER", "SHAMAN", "PRIEST", "WARLOCK", "PALADIN" }
local GREEN, BLUE, DARK, RED = { 0.24, 0.72, 0.36 }, { 0.22, 0.5, 0.95 }, { 0.2, 0.27, 0.52 }, { 0.82, 0.25, 0.32 }

local win, hero, title, sub, post, list, chat, empty, count, online, refresh
local rows, stars = {}, {}
local offset = 0 -- första raden som visas
local reading -- namnet jag pratar med, eller nil
local Refresh

local function Shadow(text)
	text:SetShadowColor(0, 0, 0.1, 0.8)
	text:SetShadowOffset(1, -1.5)
	return text
end

local function Label(parent, size, r, g, b)
	local text = Shadow(AB.Text(parent, size))
	if r then text:SetTextColor(r, g, b) end
	text:SetWordWrap(false)
	return text
end

-- Glansig knapp som ljusnar under musen.
local function Button(parent, label, color)
	local b = CreateFrame("Button", nil, parent)
	b.Fill = Panel(b, 11)
	b.text = Label(b, 14)
	b.text:SetPoint("CENTER", 0, 1)
	b.text:SetText(label)
	b.color = color
	function b.Paint()
		local k = b:IsEnabled() and (b.over and 1.22 or 1) or 0.55
		b.Fill(math.min(1, b.color[1] * k), math.min(1, b.color[2] * k), math.min(1, b.color[3] * k))
		b.text:SetAlpha(b:IsEnabled() and 1 or 0.6)
	end
	function b.Set(text, on)
		b.text:SetText(text)
		b:SetEnabled(on)
		b.Paint()
	end
	b:SetScript("OnEnter", function() b.over = true b.Paint() end)
	b:SetScript("OnLeave", function() b.over = false b.Paint() end)
	b:SetScript("OnHide", function() b.over = false b.Paint() end)
	b.Paint()
	return b
end

-- Skrivfält med ledtext.
local function Input(parent, hint, bytes)
	local box = CreateFrame("Frame", nil, parent)
	local Fill = Panel(box, 11)
	Fill(0.06, 0.09, 0.25)
	local input = CreateFrame("EditBox", nil, box)
	input.box = box
	input:SetPoint("TOPLEFT", 12, 0)
	input:SetPoint("BOTTOMRIGHT", -12, 0)
	input:SetAutoFocus(false)
	input:SetMultiLine(false)
	input:SetMaxBytes(bytes + 1) -- spelet räknar med ett avslutande tecken
	Font(input, 15)
	input:SetTextColor(0.96, 0.97, 1)
	input.hint = AB.Text(box, 15)
	input.hint:SetPoint("LEFT", 12, 0)
	input.hint:SetTextColor(0.55, 0.62, 0.82)
	input.hint:SetText(hint)
	input.hint:SetWordWrap(false)
	local function Hint() input.hint:SetShown(input:GetText() == "" and not input:HasFocus()) end
	input.Hint = Hint
	input:SetScript("OnEditFocusGained", function()
		win.Focus()
		Fill(0.12, 0.18, 0.42)
		Hint()
	end)
	input:SetScript("OnEditFocusLost", function()
		Fill(0.06, 0.09, 0.25)
		Hint()
	end)
	input:SetScript("OnTextChanged", Hint)
	input:SetScript("OnEscapePressed", function() input:ClearFocus() end)
	input:SetScript("OnEnterPressed", function() input:ClearFocus() end)
	return input
end

local function ClassColor(class)
	local c = RAID_CLASS_COLORS[class or ""]
	if c then return c.r, c.g, c.b end
	return 0.85, 0.9, 1
end

---------------------------------------------------------------------------
-- Min annons
---------------------------------------------------------------------------
local function BuildPost()
	post = CreateFrame("Frame", nil, win)
	Panel(post, 18)(0.13, 0.2, 0.5)
	post.head = Label(post, 16)
	post.head:SetPoint("TOPLEFT", 16, -12)
	post.head:SetJustifyH("LEFT")
	win.AddDrag(post)

	post.remove = Button(post, "Remove", RED)
	post.remove:SetPoint("TOPRIGHT", -12, -8)
	post.remove:SetSize(84, 26)
	Font(post.remove.text, 13)
	post.remove:SetScript("OnClick", F.Remove)

	-- Klick väljer vilka spel man vill spela.
	post.chips = {}
	for i, game in ipairs(F.GAMES) do
		local chip = CreateFrame("Button", nil, post)
		chip.Fill = Panel(chip, 12)
		chip.icon = AB.Tex(chip, "ARTWORK", game[2])
		chip.icon:SetPoint("LEFT", 6, 0)
		chip.icon:SetSize(28, 28)
		chip.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		chip.text = Label(chip, 14)
		chip.text:SetJustifyH("LEFT")
		chip.text:SetPoint("LEFT", 39, 0)
		chip.text:SetText(game[1])
		function chip.Paint()
			local on = F.Mine().games[i]
			if on then chip.Fill(0.25, 0.55, 1) else chip.Fill(0.11, 0.15, 0.34) end
			chip.icon:SetDesaturated(not on)
			chip.icon:SetAlpha(on and 1 or 0.5)
			chip.text:SetAlpha(on and 1 or 0.6)
		end
		chip:SetScript("OnClick", function()
			win.Focus()
			F.Mine().games[i] = not F.Mine().games[i]
			chip.Paint()
		end)
		post.chips[i] = chip
	end

	post.note = Input(post, "Add a note: 10g buy in, just for fun...", F.MAX_NOTE)
	post.note:SetText(F.Mine().note)
	post.note:HookScript("OnTextChanged", function() F.Mine().note = post.note:GetText() end)
	post.note.Hint()
	post.send = Button(post, "Post", GREEN)
	post.send:SetScript("OnClick", function()
		post.note:ClearFocus()
		F.Post()
	end)

	function post.Layout(w, compact)
		local gap = 8
		local cols = compact and 2 or w >= 960 and #post.chips or 3
		post.tall = 90 + math.ceil(#post.chips / cols) * 46
		post:SetSize(w, post.tall)
		post.head:SetWidth(w - 124)
		Font(post.head, compact and 14 or 17)
		local chipW = (w - 24 - gap * (cols - 1)) / cols
		for i, chip in ipairs(post.chips) do
			chip:SetSize(chipW, 38)
			AB.Move(chip, "TOPLEFT", 12 + (i - 1) % cols * (chipW + gap), -42 - math.floor((i - 1) / cols) * 46)
			chip.text:SetWidth(chipW - 43)
			Font(chip.text, compact and 12 or 14)
		end
		local sendW = compact and 90 or 130
		post.note.box:SetSize(w - 24 - gap - sendW, 38)
		AB.Move(post.note.box, "BOTTOMLEFT", 12, 12)
		post.note.hint:SetWidth(w - 48 - gap - sendW)
		post.note.hint:SetJustifyH("LEFT")
		Font(post.note, compact and 13 or 15)
		Font(post.note.hint, compact and 12 or 15)
		post.send:SetSize(sendW, 38)
		AB.Move(post.send, "BOTTOMRIGHT", -12, 12)
		Font(post.send.text, compact and 15 or 17)
	end

	function post.Refresh()
		local listed, spots = F.Posted(), F.Spots()
		if F.notice then
			post.head:SetText(F.notice)
			post.head:SetTextColor(1, 0.72, 0.4)
		elseif listed then
			post.head:SetText(spots == 0 and "Your party is full. Nobody sees your post." or "You're on the list! " .. spots .. (spots == 1 and " spot" or " spots") .. " open.")
			post.head:SetTextColor(0.55, 1, 0.62)
		else
			post.head:SetText("Want to play? Pick your games and post.")
			post.head:SetTextColor(1, 0.88, 0.5)
		end
		post.remove:SetShown(listed)
		post.send.Set(listed and "Update" or "Post", spots > 0)
		for _, chip in ipairs(post.chips) do chip.Paint() end
	end
end

---------------------------------------------------------------------------
-- Listan
---------------------------------------------------------------------------
local function Ago(at)
	local minutes = math.floor((GetTime() - at) / 60)
	return minutes < 1 and "just now" or minutes .. " min ago"
end

local function SetInvite(button, name, entry)
	local state = F.InviteState(name)
	-- Den som redan är i ett party går inte att bjuda in: då frågar man om man får vara med.
	button.ask = state == "Invite" and entry ~= nil and entry.spots < 4
	button.Set(button.ask and "Ask to join" or state, state == "Invite")
end

local function OpenChat(name, text)
	reading = name
	F.Talk(name).unread = 0
	chat.Load()
	if text then chat.input:SetText(text) end
	chat.input.Hint()
	Refresh()
	chat.input:SetFocus()
end

local function ClickInvite(name, button)
	win.Focus()
	if button.ask then OpenChat(name, "Hey! Can I join your party?") else F.Invite(name) end
end

local function BuildRow()
	local row = CreateFrame("Frame", nil, list)
	row.Fill = Panel(row, 15)
	-- Klassens ikon i en guldring.
	row.face = row:CreateTexture(nil, "ARTWORK", nil, 1)
	row.ring = AB.Tex(row, "ARTWORK", "gring", 2)
	row.face:SetPoint("CENTER", row.ring)
	local mask = row:CreateMaskTexture()
	mask:SetTexture(AB.TEX .. "dot.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(row.face)
	row.face:AddMaskTexture(mask)
	row.name, row.info, row.note = Label(row, 17), Label(row, 13, 0.72, 0.8, 1), Label(row, 13, 0.95, 0.96, 1)
	for _, text in ipairs({ row.name, row.info, row.note }) do text:SetJustifyH("LEFT") end
	row.games = {}
	for i, game in ipairs(F.GAMES) do
		row.games[i] = AB.Tex(row, "ARTWORK", game[2], 3)
		row.games[i]:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
	row.whisper, row.invite = Button(row, "Whisper", BLUE), Button(row, "Invite", GREEN)
	row.whisper:SetScript("OnClick", function() OpenChat(row.item.name) end)
	row.invite:SetScript("OnClick", function() ClickInvite(row.item.name, row.invite) end)
	row.dot = AB.Tex(row.whisper, "ARTWORK", "dot", 5)
	row.dot:SetSize(20, 20)
	row.dot:SetPoint("CENTER", row.whisper, "TOPRIGHT", -5, -4)
	row.dot:SetVertexColor(0.93, 0.25, 0.24)
	row.unread = AB.Text(row.whisper, 12)
	row.unread:SetPoint("CENTER", row.dot)

	function row.Layout(w, h, compact)
		row:SetSize(w, h)
		row.compact = compact
		local face = compact and 46 or 52
		row.ring:SetSize(face, face)
		AB.Move(row.ring, "LEFT", compact and 8 or 14, 0)
		row.face:SetSize(face * 0.8, face * 0.8)
		row.left = face + (compact and 18 or 28)
		Font(row.name, compact and 16 or 19)
		Font(row.info, compact and 12 or 14)
		Font(row.note, compact and 12 or 14)
		AB.Move(row.name, "TOPLEFT", row.left, -10)
		AB.Move(row.info, "LEFT", row.left, compact and -2 or -3)
		AB.Move(row.note, "BOTTOMLEFT", row.left, 9)
		local bw, bh = compact and 88 or 104, compact and 30 or 38
		row.right = compact and bw + 16 or bw * 2 + 34
		for i, b in ipairs({ row.whisper, row.invite }) do
			b:SetSize(bw, bh)
			Font(b.text, compact and 13 or 15)
			if compact then AB.Move(b, "RIGHT", -8, i == 1 and 17 or -17) else AB.Move(b, "RIGHT", i == 1 and -bw - 22 or -14, 0) end
		end
	end

	function row.Set(item)
		row.item = item
		row:SetShown(item ~= nil)
		if not item then return end
		local e, talk = item.entry, item.talk
		local class = e and e.class or talk and talk.class
		row.name:SetText(item.name)
		row.name:SetTextColor(ClassColor(class))
		local tc = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
		if tc then
			row.face:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
			row.face:SetTexCoord(tc[1] + 0.02, tc[2] - 0.02, tc[3] + 0.02, tc[4] - 0.02)
		else
			row.face:SetTexture(AB.TEX .. "ficon.tga")
			row.face:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		end
		local room = row:GetWidth() - row.left - row.right
		row.info:SetText(e and ("Lv %d  ·  %d %s  ·  %s"):format(e.level, e.spots, e.spots == 1 and "spot" or "spots", Ago(e.since)) or "Sent you a whisper")
		local last = talk and talk.lines[#talk.lines]
		row.note:SetText(talk and talk.unread > 0 and last and "“" .. last[1] .. "”" or e and e.note ~= "" and e.note or "")
		row.info:SetWidth(room)
		row.note:SetWidth(room)
		-- Spelens små ikoner direkt efter namnet.
		local shown = 0
		for i in ipairs(F.GAMES) do if e and e.games[i] then shown = shown + 1 end end
		row.name:SetWidth(0)
		local nameW = math.min(row.name:GetStringWidth() + 2, room - shown * 24 - 8)
		row.name:SetWidth(nameW)
		local x = row.left + nameW + 8
		for i, icon in ipairs(row.games) do
			icon:SetShown(e ~= nil and e.games[i] or false)
			if icon:IsShown() then
				icon:SetSize(20, 20)
				AB.Move(icon, "TOPLEFT", x, -9)
				x = x + 24
			end
		end
		local unread = talk and talk.unread or 0
		if unread > 0 then row.Fill(0.24, 0.38, 0.82) else row.Fill(0.12, 0.18, 0.44) end
		row.dot:SetShown(unread > 0)
		row.unread:SetShown(unread > 0)
		row.unread:SetText(unread > 9 and "9+" or unread)
		SetInvite(row.invite, item.name, e)
	end
	win.AddDrag(row)
	return row
end

local function Entry(name)
	for _, item in ipairs(F.List()) do if item.name == name then return item.entry end end
end

local function RefreshList()
	local items, looking = F.List(), 0
	offset = Clamp(offset, 0, math.max(0, #items - list.fit))
	for i, row in ipairs(rows) do row.Set(i <= list.fit and items[i + offset] or nil) end
	for _, item in ipairs(items) do if item.entry then looking = looking + 1 end end
	empty:SetShown(#items == 0)
	empty:SetText(F.Asking() and "Looking for players..." or "Nobody is looking right now.\nPost first, and others will find you!")
	local more = #items - list.fit
	count:SetText(looking .. (looking == 1 and " player looking" or " players looking") .. (more > 0 and "  ·  scroll for more" or ""))
	local here = F.Online()
	online:SetText(here and here .. " online with GambaOS" or "")
	AB.Move(count, "LEFT", win, "BOTTOMLEFT", count.x, here and 17 or 25)
	refresh.Set(F.Asking() and "Looking..." or "Refresh", not F.Asking())
end

---------------------------------------------------------------------------
-- Samtalet
---------------------------------------------------------------------------
local function BuildChat()
	chat = CreateFrame("Frame", nil, win)
	chat:SetFrameLevel(win:GetFrameLevel() + 8)
	Panel(chat, 18)(0.13, 0.2, 0.5)
	chat:EnableMouse(true)
	win.AddDrag(chat)
	chat:Hide()
	chat.back = Button(chat, "Back", DARK)
	chat.back:SetSize(70, 32)
	chat.back:SetPoint("TOPLEFT", 12, -12)
	chat.back:SetScript("OnClick", function()
		chat.input:ClearFocus()
		reading = nil
		Refresh()
	end)
	chat.invite = Button(chat, "Invite", GREEN)
	chat.invite:SetSize(100, 32)
	chat.invite:SetPoint("TOPRIGHT", -12, -12)
	chat.invite:SetScript("OnClick", function() ClickInvite(reading, chat.invite) end)
	chat.name = Label(chat, 18)
	chat.name:SetPoint("LEFT", chat.back, "RIGHT", 12, 0)
	chat.name:SetJustifyH("LEFT")

	local body = CreateFrame("ScrollingMessageFrame", nil, chat)
	chat.body = body
	Font(body, 16)
	body:SetPoint("TOPLEFT", 18, -56)
	body:SetPoint("BOTTOMRIGHT", -18, 60)
	body:SetJustifyH("LEFT")
	body:SetFading(false)
	body:SetMaxLines(100)
	body:SetSpacing(5)
	body:SetIndentedWordWrap(true)
	body:EnableMouseWheel(true)
	body:SetScript("OnMouseWheel", function(_, delta)
		if delta > 0 then body:ScrollUp() else body:ScrollDown() end
	end)

	chat.input = Input(chat, "Write a whisper", 255)
	chat.input.box:SetHeight(40)
	chat.input.box:SetPoint("BOTTOMLEFT", 12, 12)
	chat.input.box:SetPoint("BOTTOMRIGHT", -106, 12)
	local function Send()
		if not reading then return end
		if F.Whisper(reading, chat.input:GetText()) then chat.input:SetText("") end
		chat.input:ClearFocus() -- så att man kan röra sig direkt igen
	end
	chat.input:SetScript("OnEnterPressed", Send)
	chat.send = Button(chat, "Send", BLUE)
	chat.send:SetSize(86, 40)
	chat.send:SetPoint("BOTTOMRIGHT", -12, 12)
	chat.send:SetScript("OnClick", Send)

	local function Line(text, mine)
		if mine then
			body:AddMessage("You: " .. text, 0.62, 0.85, 1)
		else
			body:AddMessage(reading .. ": " .. text, 1, 0.62, 0.95)
		end
	end
	function F.OnLine(name, text, mine) if name == reading then Line(text, mine) end end
	function chat.Load()
		body:Clear()
		for _, line in ipairs(F.Talk(reading).lines) do Line(line[1], line[2]) end
	end
	function chat.Refresh()
		chat.name:SetText(reading)
		chat.name:SetTextColor(ClassColor(F.Talk(reading).class or Entry(reading) and Entry(reading).class))
		SetInvite(chat.invite, reading, Entry(reading))
	end
end
function F.Visible() return win ~= nil and win:IsVisible() end
function F.Reading(name) return reading == name and win ~= nil and win:IsVisible() end

---------------------------------------------------------------------------
function Refresh()
	AB.SetBadge("Find Players", F.Unread())
	if not win or not win:IsVisible() then return end
	F.Watch()
	if reading then F.Talk(reading).unread = 0 end
	win.Apply()
	post.Refresh()
	RefreshList()
	chat:SetShown(reading ~= nil)
	post:SetShown(reading == nil)
	list:SetShown(reading == nil)
	count:SetShown(reading == nil)
	online:SetShown(reading == nil)
	refresh:SetShown(reading == nil)
	if reading then chat.Refresh() end
end
F.OnChange = function() Refresh() end

local function Layout(w, h, head, compact, phone)
	local pad = compact and 12 or 20
	local inner = w - pad * 2
	local banner = compact and 96 or 128
	-- Hjältarna tittar upp bakom rutan med annonsen.
	local heroH = compact and 84 or 122
	hero:SetSize(heroH * 2, heroH)
	AB.Move(hero, "BOTTOMRIGHT", win, "TOPRIGHT", compact and -6 or -pad - 10, -banner - (compact and 4 or 8))
	Font(title, compact and 22 or 36)
	AB.Move(title, "TOPLEFT", compact and 16 or 26, compact and -46 or -50)
	Font(sub, compact and 11 or 16)
	AB.Move(sub, "TOPLEFT", title, "BOTTOMLEFT", 1, compact and -3 or -4)
	post.Layout(inner, compact)
	AB.Move(post, "TOP", 0, -banner)

	local top, foot = banner + post.tall + 10, 50
	local rowH, gap = compact and 74 or 80, 7
	list:SetSize(inner, h - top - foot)
	AB.Move(list, "TOP", 0, -top)
	list.fit = Clamp(math.floor((h - top - foot + gap) / (rowH + gap)), 1, MAX_ROWS)
	for i, row in ipairs(rows) do
		row.Layout(inner, rowH, compact)
		AB.Move(row, "TOP", 0, -(i - 1) * (rowH + gap))
	end
	Font(empty, compact and 15 or 19)
	empty:SetWidth(inner - 30)
	Font(count, compact and 13 or 16)
	count.x = pad + 6
	AB.Move(count, "LEFT", win, "BOTTOMLEFT", count.x, F.Online() and 17 or 25)
	Font(online, compact and 13 or 15)
	AB.Move(online, "LEFT", win, "BOTTOMLEFT", count.x, 35)
	refresh:SetSize(compact and 92 or 110, 32)
	AB.Move(refresh, "RIGHT", win, "BOTTOMRIGHT", phone and -pad or -40, foot / 2)
	chat:SetSize(inner, h - banner - 16)
	AB.Move(chat, "TOP", 0, -banner)
	chat.name:SetWidth(inner - 220)
	Font(chat.body, compact and 14 or 17)
	for _, star in ipairs(stars) do AB.Move(star.tex, "CENTER", win, "TOPLEFT", w * star.x, -banner * star.y) end
end

function AB.BuildFinder(d)
	win = AB.Window(d, {
		key = "finder", title = "", bare = true, -- egen bakgrund och rubrik
		x = 382, y = 55, w = 800, h = 760,
		minW = 380, maxW = 1100, maxH = 860, phoneH = 740,
		MinH = function() return 420 end,
		Layout = Layout,
		Refresh = function() Refresh() end,
	})
	AB.Nine(win, "BACKGROUND", "shadow", 0.45, 40, 14, -8)
	AB.Nine(win, "BACKGROUND", "fback", 40 / 256, 32, 0, -7)
	-- Stjärnorna glimmar sakta.
	for i = 1, 9 do
		local tex = AB.Tex(win, "BACKGROUND", "glow", -6)
		tex:SetSize(10 + i % 3 * 5, 10 + i % 3 * 5)
		stars[i] = { tex = tex, x = 0.06 + (i * 0.37) % 0.9, y = 0.12 + (i * 0.29) % 0.7, speed = 0.8 + i % 4 * 0.35 }
	end
	hero = AB.Tex(win, "ARTWORK", "fhero", 1)
	title = Label(win, 36, 1, 0.9, 0.5)
	title:SetText("Find Players")
	sub = Label(win, 16, 0.86, 0.93, 1)
	sub:SetText("See who wants to play right now")

	list = CreateFrame("Frame", nil, win)
	list.fit = 1
	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", function(_, delta)
		offset = offset - delta
		RefreshList()
	end)
	BuildPost()
	for i = 1, MAX_ROWS do rows[i] = BuildRow() end
	empty = Label(list, 18, 0.78, 0.86, 1)
	empty:SetWordWrap(true)
	empty:SetPoint("CENTER")
	empty:SetSpacing(4)
	count = Label(win, 16, 0.78, 0.86, 1)
	online = Label(win, 15, 0.45, 0.95, 0.55)
	refresh = Button(win, "Refresh", BLUE)
	refresh:SetScript("OnClick", function()
		win.Focus()
		F.Ask()
	end)
	BuildChat()

	local time, tick = 0, 0
	local ticker = CreateFrame("Frame", nil, win)
	ticker:SetScript("OnUpdate", function(_, dt)
		time, tick = time + dt, tick + dt
		for i, star in ipairs(stars) do star.tex:SetAlpha(0.45 + 0.4 * math.sin(time * star.speed + i * 1.7)) end
		-- "2 min ago" och knapparna hålls färska.
		if tick >= 5 then
			tick = 0
			Refresh()
		end
	end)
end

-- Anropas av klicket i dockan, så här får appen fråga kanalen vilka som söker.
function AB.ToggleFinder()
	win.Toggle()
	if win:IsShown() then F.Ask() end
end
