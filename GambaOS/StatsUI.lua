-- Appen Stats: My Stats och Leaderboard. Siffrorna kommer från Stats.lua.
local _, AB = ...

local S = AB.Stats
local win, tabs, filters, mine, board, heads
local tab, filter, offset = "mine", "week", 0
local clock = 1 -- 0-1: staplarna växer fram när sidan visas

local GAMES = {
	{ "Greedy Goblin", "gicon" }, { "Candy Slots", "cicon" }, { "Death Roll", "dicon" }, { "Gate of Scholomance", "sicon" }, { "Wailing Caverns", "vicon" }, { "Roulette", "ricon" }, { "Blackjack", "jicon" },
}
local ART = 398 / 512 -- så mycket av huvudbilden som är ritad
local GOLD, GREEN, RED, DIM = { 1, 0.8, 0.34 }, { 0.52, 0.95, 0.3 }, { 1, 0.4, 0.38 }, { 0.72, 0.68, 0.84 }
-- Rutorna i tui.tga (4 x 2)
local ICON = { swords = { 0, 0 }, trophy = { 1, 0 }, target = { 2, 0 }, flame = { 3, 0 }, coins = { 0, 1 }, laurel = { 1, 1 }, crown = { 2, 1 }, person = { 3, 1 } }
local PLACE = { { 0.5, 0.58, 0.925, 54 }, { 0.197, 0.68, 0.945, 46 }, { 0.803, 0.704, 0.955, 46 } } -- x, blockets topp, guldet, porträttet
local MEDAL = { { 1, 0.85, 0.4 }, { 0.8, 0.85, 1 }, { 1, 0.65, 0.4 } }

local function Color(text, c) text:SetTextColor(c[1], c[2], c[3]) end
local function Label(parent, size, c, left)
	local t = AB.Text(parent, size)
	if c then Color(t, c) end
	t:SetWordWrap(false)
	if left then t:SetJustifyH("LEFT") end
	return t
end
local function Icon(parent, name, size)
	local t, at = AB.Tex(parent, "ARTWORK", "tui", 2), ICON[name]
	t:SetTexCoord(at[1] / 4, (at[1] + 1) / 4, at[2] / 2, (at[2] + 1) / 2)
	t:SetSize(size, size)
	return t
end

local function Gold(net)
	return (net > 0 and "+" or net < 0 and "-" or "") .. AB.DeathArt.Comma(math.abs(net)) .. "g"
end
local function SetGold(text, net)
	text:SetText(Gold(net))
	Color(text, net > 0 and GREEN or net < 0 and RED or DIM)
end

local function Ago(at)
	local min = math.floor((time() - at) / 60)
	if min < 1 then return "Just now" end
	if min < 60 then return min .. " min ago" end
	local hours = math.floor(min / 60)
	if hours < 24 then return hours .. (hours == 1 and " hour ago" or " hours ago") end
	local days = math.floor(hours / 24)
	return days == 1 and "Yesterday" or days .. " days ago"
end

-- Porträtt: spelarens ansikte när hen är i gruppen, annars klassens bild.
local function Face(parent)
	local f = CreateFrame("Frame", nil, parent)
	local face = f:CreateTexture(nil, "ARTWORK")
	face:SetPoint("CENTER")
	local mask = f:CreateMaskTexture()
	mask:SetTexture(AB.TEX .. "dot.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(face)
	face:AddMaskTexture(mask)
	local ring = AB.Tex(f, "OVERLAY", "gring")
	ring:SetAllPoints()
	function f.Size(size)
		f:SetSize(size, size)
		face:SetSize(size * 0.82, size * 0.82)
	end
	function f.Tint(c) ring:SetVertexColor(c[1], c[2], c[3]) end
	function f.Set(p)
		local unit = p.me and "player" or AB.UnitFor(p.guid)
		local key = p.guid .. (unit or "")
		if f.key == key then return end
		f.key = key
		local tc = p.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[p.class]
		if unit then
			face:SetTexCoord(0, 1, 0, 1)
			SetPortraitTexture(face, unit)
		elseif tc then
			face:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
			face:SetTexCoord(tc[1] + 0.02, tc[2] - 0.02, tc[3] + 0.02, tc[4] - 0.02)
		else
			face:SetTexture(AB.TEX .. "picon.tga")
			face:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		end
	end
	return f
end

local function NameColor(text, class)
	local c = RAID_CLASS_COLORS[class or ""]
	if c then text:SetTextColor(c.r, c.g, c.b) else text:SetTextColor(0.94, 0.94, 0.97) end
end

---------------------------------------------------------------------------
-- Flikar
---------------------------------------------------------------------------
-- list: { { nyckel, text, ikon }, ... }
local function BuildTabs(parent, size, list, pick)
	local bar = CreateFrame("Frame", nil, parent)
	AB.Nine(bar, "BACKGROUND", "tcard", 40 / 128, 14)
	bar.buttons = {}
	for i, spec in ipairs(list) do
		local b = CreateFrame("Button", nil, bar)
		b.on = CreateFrame("Frame", nil, b)
		b.on:SetAllPoints()
		b.on:SetFrameLevel(b:GetFrameLevel())
		AB.Nine(b.on, "BACKGROUND", "tpill", 42 / 128, 13, 0, 1)
		b.text = Label(b, size)
		b.text:SetText(spec[2])
		b.text:SetPoint("CENTER", spec[3] and 11 or 0, 0)
		if spec[3] then
			b.icon = Icon(b, spec[3], 20)
			b.icon:SetPoint("RIGHT", b.text, "LEFT", -6, 0)
		end
		b:SetScript("OnEnter", function() b.text:SetTextColor(1, 1, 1) end)
		b:SetScript("OnLeave", function() bar.Update() end)
		b:SetScript("OnClick", function() pick(spec[1]) end)
		bar.buttons[i] = b
	end
	function bar.Update()
		for i, spec in ipairs(list) do
			local b, on = bar.buttons[i], spec[1] == bar.current
			b.on:SetShown(on)
			if on then b.text:SetTextColor(1, 1, 1) else Color(b.text, DIM) end
			if b.icon then b.icon:SetAlpha(on and 1 or 0.6) end
		end
	end
	function bar.Layout(w, h)
		bar:SetSize(w, h)
		for i, b in ipairs(bar.buttons) do
			b:SetSize((w - 6) / #list, h - 6)
			AB.Move(b, "LEFT", 3 + (i - 1) * (w - 6) / #list, 0)
		end
	end
	return bar
end

AB.StatsKit = { Label = Label, Icon = Icon, Face = Face, Tabs = BuildTabs, Color = Color } -- används också av Tournament

---------------------------------------------------------------------------
-- My Stats
---------------------------------------------------------------------------
local function Heading(parent, text)
	local f = CreateFrame("Frame", nil, parent)
	f.text = Label(f, 16, GOLD)
	f.text:SetPoint("LEFT", 4, 0)
	f.text:SetText(text)
	local line = f:CreateTexture(nil, "ARTWORK")
	line:SetColorTexture(0.85, 0.58, 0.2, 0.45)
	line:SetHeight(1.5)
	line:SetPoint("LEFT", f.text, "RIGHT", 10, 0)
	line:SetPoint("RIGHT", -4, 0)
	return f
end

local function BuildRow(parent)
	local row = CreateFrame("Frame", nil, parent)
	AB.Nine(row, "BACKGROUND", "tcard", 40 / 128, 12)
	local edge = AB.Tex(row, "BORDER", "tile")
	edge:SetSize(34, 34)
	edge:SetPoint("LEFT", 4, 0)
	edge:SetVertexColor(0.85, 0.62, 0.22)
	row.edge = edge
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetPoint("TOPLEFT", edge, 2, -2)
	row.icon:SetPoint("BOTTOMRIGHT", edge, -2, 2)
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local mask = row:CreateMaskTexture()
	mask:SetTexture(AB.TEX .. "tile.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(row.icon)
	row.icon:AddMaskTexture(mask)
	row.name = Label(row, 14, nil, true)
	row.value = Label(row, 15)
	row.value:SetPoint("RIGHT", -12, 0)
	return row
end

local function BuildMine()
	local f = CreateFrame("Frame", nil, win)
	f.hero = CreateFrame("Frame", nil, f)
	AB.Nine(f.hero, "BACKGROUND", "tframe", 36 / 128, 24)
	f.coins = Icon(f.hero, "coins", 52)
	f.coins:SetPoint("LEFT", 16, 0)
	local total = Label(f.hero, 14)
	total:SetPoint("TOPLEFT", 78, -12)
	total:SetText("Total Result")
	f.total = Label(f.hero, 31, GREEN)
	f.total:SetPoint("BOTTOMLEFT", 77, 10)
	local week = Label(f.hero, 14)
	week:SetPoint("TOPRIGHT", -20, -14)
	week:SetText("This Week")
	f.week = Label(f.hero, 20, GREEN)
	f.week:SetPoint("BOTTOMRIGHT", -20, 14)

	f.cards = {}
	for i, spec in ipairs({ { "swords", "Games" }, { "trophy", "Wins" }, { "target", "Win Rate" }, { "flame", "Best Streak" } }) do
		local card = CreateFrame("Frame", nil, f)
		AB.Nine(card, "BACKGROUND", "tcard", 40 / 128, 14)
		Icon(card, spec[1], 24):SetPoint("TOP", 0, -5)
		card.value = Label(card, 18)
		card.value:SetPoint("CENTER", 0, -7)
		local text = Label(card, 12, DIM)
		text:SetPoint("BOTTOM", 0, 5)
		text:SetText(spec[2])
		f.cards[i] = card
	end

	f.byGame = Heading(f, "By Game")
	f.games = {}
	for i, game in ipairs(GAMES) do
		local row = BuildRow(f)
		row.icon:SetTexture(AB.TEX .. game[2] .. ".tga")
		row.name:SetText(game[1])
		row.name:SetPoint("TOPLEFT", 48, -1)
		row.back = row:CreateTexture(nil, "ARTWORK", nil, 1)
		row.back:SetColorTexture(0.05, 0.03, 0.1, 0.9)
		row.back:SetPoint("BOTTOMLEFT", 48, 2)
		row.bar = row:CreateTexture(nil, "ARTWORK", nil, 2)
		row.bar:SetColorTexture(0.62, 0.32, 0.95)
		row.bar:SetPoint("LEFT", row.back)
		f.games[i] = row
	end
	f.last = Heading(f, "Last Games")
	f.logs = {}
	for i = 1, 8 do
		local row = BuildRow(f)
		row.name:SetPoint("TOPLEFT", 48, -5)
		row.ago = Label(row, 12, DIM)
		row.ago:SetPoint("BOTTOMLEFT", 48, 5)
		f.logs[i] = row
	end
	f.empty = AB.Text(f, 14)
	Color(f.empty, DIM)
	f.empty:SetText("Play against other players\nand your games show up here.")

	function f.Layout(w, h, y)
		f:SetAllPoints(win)
		local inner = w - 24
		f.hero:SetSize(inner, 74)
		AB.Move(f.hero, "TOP", 0, -y)
		local cw = (inner - 18) / 4
		for i, card in ipairs(f.cards) do
			card:SetSize(cw, 66)
			AB.Move(card, "TOPLEFT", 12 + (i - 1) * (cw + 6), -y - 81)
		end
		y = y + 153
		f.byGame:SetSize(inner, 20)
		AB.Move(f.byGame, "TOP", 0, -y)
		y = y + 23
		for _, row in ipairs(f.games) do
			row:SetSize(inner, 25)
			row.edge:SetSize(23, 23)
			row.barW = inner - 118
			row.back:SetSize(row.barW, 6)
			AB.Move(row, "TOP", 0, -y)
			y = y + 25.5
		end
		y = y + 5
		f.last:SetSize(inner, 20)
		AB.Move(f.last, "TOP", 0, -y)
		y = y + 23
		f.fit = AB.Clamp(math.floor((h - y - 5) / 42), 1, #f.logs)
		for i, row in ipairs(f.logs) do
			row:SetSize(inner, 39)
			row.name:SetWidth(inner - 150)
			AB.Move(row, "TOP", 0, -y - (i - 1) * 42)
		end
		AB.Move(f.empty, "TOP", f, "TOP", 0, -y - 22)
	end

	-- e: hur långt siffran och staplarna har vuxit (0-1)
	function f.Grow(e)
		local me = S.Mine()
		SetGold(f.total, math.floor(math.abs(me.net) * e + 0.5) * (me.net < 0 and -1 or 1))
		for _, row in ipairs(f.games) do
			row.bar:SetShown(row.part * e > 0)
			row.bar:SetSize(math.max(1, row.barW * row.part * e), 6)
		end
	end

	function f.Refresh()
		local me, weekNet, best, apps, log = S.Mine()
		SetGold(f.week, weekNet)
		local rate = me.games > 0 and math.floor(me.wins / me.games * 100 + 0.5) .. "%" or "-"
		for i, value in ipairs({ me.games, me.wins, rate, best }) do f.cards[i].value:SetText(value) end
		for i, row in ipairs(f.games) do
			local app = apps[GAMES[i][1]]
			row.part = app and app.wins / app.games or 0
			row.value:SetText(app and app.wins .. " / " .. app.games or "0 / 0")
		end
		for i, row in ipairs(f.logs) do
			local g = i <= f.fit and log[i] or nil
			row:SetShown(g ~= nil)
			if g then
				for _, game in ipairs(GAMES) do
					if game[1] == g.app then row.icon:SetTexture(AB.TEX .. game[2] .. ".tga") end
				end
				row.name:SetText(g.won and (g.others == 1 and "Won against " .. g.name or "Won against " .. g.others .. " players") or "Lost to " .. g.name)
				row.ago:SetText(Ago(g.at))
				if g.stake > 0 then
					SetGold(row.value, g.net)
				else
					row.value:SetText("Just for fun")
					Color(row.value, DIM)
				end
			end
		end
		f.empty:SetShown(#log == 0)
		f.Grow(1 - (1 - clock) ^ 3)
	end
	return f
end

---------------------------------------------------------------------------
-- Leaderboard
---------------------------------------------------------------------------
local function BuildBoard()
	local f = CreateFrame("Frame", nil, win)
	local stage = CreateFrame("Frame", nil, f)
	local art = AB.Tex(stage, "BACKGROUND", "tpod")
	art:SetTexCoord(0, 1, 0, 500 / 512)
	art:SetAllPoints()
	f.places = {}
	for i, at in ipairs(PLACE) do
		local p = CreateFrame("Frame", nil, stage)
		p:SetSize(120, 100)
		p.face = Face(p)
		p.face.Size(at[4])
		p.face:SetPoint("BOTTOM", 0, 34)
		p.face.Tint(MEDAL[i])
		p.name, p.wins = Label(p, i == 1 and 15 or 14), Label(p, 12, DIM)
		p.name:SetPoint("BOTTOM", 0, 17)
		p.name:SetWidth(116)
		p.wins:SetPoint("BOTTOM", 0, 4)
		p.net = Label(p, i == 1 and 15 or 13)
		if i == 1 then
			local crown = Icon(p, "crown", 34)
			crown:SetPoint("BOTTOM", p.face, "TOP", 0, -14)
		end
		f.places[i] = p
	end

	f.rows = {}
	for i = 1, 10 do
		local row = CreateFrame("Frame", nil, f)
		AB.Nine(row, "BACKGROUND", "tcard", 40 / 128, 13)
		row.glow = CreateFrame("Frame", nil, row)
		row.glow:SetAllPoints()
		row.glow:SetFrameLevel(row:GetFrameLevel())
		AB.Nine(row.glow, "BACKGROUND", "tpill", 42 / 128, 13, 0, 1)
		row.medal = Icon(row, "laurel", 32)
		row.medal:SetPoint("CENTER", row, "LEFT", 23, 0)
		row.place = Label(row, 16)
		row.place:SetPoint("CENTER", row, "LEFT", 23, 0)
		row.face = Face(row)
		row.face.Size(36)
		row.face:SetPoint("LEFT", 44, 0)
		row.name = Label(row, 15, nil, true)
		row.name:SetPoint("TOPLEFT", 90, -6)
		row.info = Label(row, 12, DIM)
		row.info:SetPoint("BOTTOMLEFT", 90, 6)
		row.net = Label(row, 16)
		row.net:SetPoint("RIGHT", -14, 0)
		f.rows[i] = row
	end
	f.empty = AB.Text(f, 15)
	Color(f.empty, DIM)
	f.foot = Label(f, 12, DIM)
	f.foot:SetPoint("BOTTOM", 0, 9)
	f:EnableMouseWheel(true)
	f:SetScript("OnMouseWheel", function(_, delta)
		offset = offset - delta
		f.Refresh()
	end)

	function f.Layout(w, h, y)
		f:SetAllPoints(win)
		filters.Layout(w - 24, 32)
		AB.Move(filters, "TOP", 0, -y)
		y = y + 38
		local sw = w - 24
		local sh = sw * 500 / 1024
		stage:SetSize(sw, sh)
		AB.Move(stage, "TOP", 0, -y)
		for i, at in ipairs(PLACE) do
			AB.Move(f.places[i], "BOTTOM", stage, "TOPLEFT", sw * at[1], -sh * at[2])
			AB.Move(f.places[i].net, "CENTER", stage, "TOPLEFT", sw * at[1], -sh * at[3])
		end
		y = y + sh + 7
		f.fit = AB.Clamp(math.floor((h - y - 24) / 47), 1, #f.rows)
		for i, row in ipairs(f.rows) do
			row:SetSize(sw, 44)
			row.name:SetWidth(sw - 180)
			AB.Move(row, "TOP", 0, -y - (i - 1) * 47)
		end
		AB.Move(f.empty, "TOP", f, "TOP", 0, -y - 40)
	end

	function f.Refresh()
		local list = S.Board(filter)
		offset = AB.Clamp(offset, 0, math.max(0, #list - f.fit))
		for i, p in ipairs(f.places) do
			local who = list[i]
			p:SetShown(who ~= nil)
			if who then
				p.face.Set(who)
				p.name:SetText(who.name)
				p.wins:SetText(who.wins .. (who.wins == 1 and " win" or " wins"))
				SetGold(p.net, who.net)
			end
		end
		for i, row in ipairs(f.rows) do
			local place = i + offset
			local who = i <= f.fit and list[place] or nil
			row:SetShown(who ~= nil)
			if who then
				row.glow:SetShown(who.me)
				row.medal:SetShown(place <= 3)
				local c = MEDAL[place] or DIM
				row.medal:SetVertexColor(c[1], c[2], c[3])
				row.place:SetText(place)
				Color(row.place, c)
				row.face.Set(who)
				row.name:SetText(who.name .. (who.me and " (you)" or ""))
				if who.me then row.name:SetTextColor(1, 1, 1) else NameColor(row.name, who.class) end
				row.info:SetText(who.wins .. (who.wins == 1 and " win of " or " wins of ") .. who.games)
				SetGold(row.net, who.net)
			end
		end
		f.empty:SetShown(#list == 0)
		f.empty:SetText(filter == "friends" and "No friends here yet." or filter == "week" and "No games this week.\nPlay with others to get on the board!" or "Play with others to get on the board!")
		f.foot:SetText(#list > f.fit and "Scroll for more" or filter == "friends" and "Your friends list" or #list > 0 and "Everyone you have played with" or "")
	end
	return f
end

---------------------------------------------------------------------------
-- Fönstret
---------------------------------------------------------------------------
local function Refresh()
	if not win or not win:IsVisible() then return end
	win.Apply()
	local own = tab == "mine"
	tabs.current, filters.current = tab, filter
	tabs.Update()
	filters.Update()
	heads[1]:SetShown(own)
	heads[2]:SetShown(not own)
	mine:SetShown(own)
	board:SetShown(not own)
	filters:SetShown(not own)
	if own then mine.Refresh() else board.Refresh() end
end
S.OnChange = function() Refresh() end

local function Layout(w, h)
	for _, art in ipairs(heads) do art:SetSize(w, w * 398 / 1024) end
	local y = w * 398 / 1024 * 0.845
	tabs.Layout(w - 60, 38)
	AB.Move(tabs, "TOP", 0, -y)
	mine.Layout(w, h, y + 45)
	board.Layout(w, h, y + 45)
end

function AB.BuildStats(d)
	win = AB.Window(d, {
		key = "stats", title = "", bare = true, -- egen bakgrund och rubrik
		x = 570, y = 60, w = 430, h = 780,
		minW = 400, maxW = 520, maxH = 880, phoneH = 756,
		MinH = function() return 660 end,
		Layout = Layout,
		Refresh = function() Refresh() end,
		OnShow = function()
			clock = 0
			-- Porträtten kan ha ändrats sedan sist.
			for _, list in ipairs({ board.places, board.rows }) do
				for _, row in ipairs(list) do row.face.key = nil end
			end
		end,
	})
	AB.Nine(win, "BACKGROUND", "shadow", 0.45, 40, 14, -8)
	AB.Paint(AB.Nine(win, "BACKGROUND", "tile", 40 / 128, 24, 0, -7), 0.085, 0.05, 0.16)
	heads = {}
	for i, file in ipairs({ "tgob", "tcrown" }) do
		heads[i] = AB.Tex(win, "BACKGROUND", file, -5)
		heads[i]:SetTexCoord(0, 1, 0, ART)
		heads[i]:SetPoint("TOP")
	end
	tabs = BuildTabs(win, 15, { { "mine", "My Stats", "person" }, { "board", "Leaderboard", "trophy" } }, function(key)
		if key == tab then return end
		tab, clock, offset = key, 0, 0
		Refresh()
	end)
	filters = BuildTabs(win, 14, { { "week", "This Week" }, { "all", "All Time" }, { "friends", "Friends" } }, function(key)
		filter, offset = key, 0
		Refresh()
	end)
	mine, board = BuildMine(), BuildBoard()
	-- Listan fångar mushjulet och ligger därför bakom flikarna.
	filters:SetFrameLevel(board:GetFrameLevel() + 3)
	tabs:SetFrameLevel(board:GetFrameLevel() + 3)
	local ticker = CreateFrame("Frame", nil, win)
	ticker:SetScript("OnUpdate", function(_, dt)
		if clock >= 1 then return end
		clock = math.min(1, clock + math.min(dt, 0.05) / 0.6)
		if tab == "mine" then mine.Grow(1 - (1 - clock) ^ 3) end
	end)
end

function AB.ToggleStats() win.Toggle() end
