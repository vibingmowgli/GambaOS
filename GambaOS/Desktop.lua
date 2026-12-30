-- GambaOS: bakgrund, menyrad och docka. Layout(phone) anpassar allt
-- till datorns eller mobilens skärm.
local _, AB = ...

-- { namn, ikon (spelets namn eller egen fil), funktion, reservikon }. Utan funktion visas "coming soon".
local APPS = {
	{ "Party", AB.TEX .. "picon.tga", function() AB.ToggleParty() end },
	{ "Chat", AB.TEX .. "hicon.tga", function() AB.ToggleChat() end },
	{ "Find Players", AB.TEX .. "ficon.tga", function() AB.ToggleFinder() end },
	{ "Greedy Goblin", AB.TEX .. "gicon.tga", function() AB.ToggleGoblin() end },
	{ "Candy Slots", AB.TEX .. "cicon.tga", function() AB.ToggleCandy() end },
	{ "Death Roll", AB.TEX .. "dicon.tga", function() AB.ToggleDeath() end },
	{ "Gate of Scholomance", AB.TEX .. "sicon.tga", function() AB.ToggleGate() end },
	{ "Wailing Caverns", AB.TEX .. "vicon.tga", function() AB.ToggleCave() end },
	{ "Debts", AB.TEX .. "bicon.tga", function() AB.ToggleDebts() end },
	{ "Stats", AB.TEX .. "ticon.tga", function() AB.ToggleStats() end },
	{ "Settings", AB.TEX .. "oicon.tga", function() AB.ToggleSettings() end },
	{ "Roulette", AB.TEX .. "ricon.tga", function() AB.ToggleRoulette() end },
	{ "Blackjack", AB.TEX .. "jicon.tga", function() AB.ToggleBlackjack() end },
	{ "Tournament", AB.TEX .. "wicon.tga", function() AB.ToggleTournament() end },
	{ "Rock Paper Scissors", "INV_Stone_15" },
	{ "Solo Test", "INV_Misc_Gear_01" },
}
-- Mobilen: de fyra i dockan, och resten i mappar på hemskärmen.
local PHONE_DOCK = { Party = 1, Chat = 2, ["Find Players"] = 3, Debts = 4 }
local FOLDERS = {
	{ "Slots", { "Greedy Goblin", "Candy Slots", "Death Roll", "Gate of Scholomance", "Wailing Caverns" } },
	{ "Games", { "Blackjack", "Roulette", "Rock Paper Scissors", "Solo Test" } },
}
local PARALLAX = { 5, 10, 17, 26 } -- hur mycket varje bergskedja följer musen

local function Money()
	local m = GetMoney()
	return ("%dg %ds %dc"):format(math.floor(m / 10000), math.floor(m / 100) % 100, m % 100)
end

-- Reservikonen används om klienten saknar den första.
local function Icon(app)
	if app[2]:find("\\", 1, true) then return app[2] end
	local path = "Interface\\Icons\\"
	if app[4] and GetFileIDFromPath and (GetFileIDFromPath(path .. app[2]) or 0) <= 0 then
		return path .. app[4]
	end
	return path .. app[2]
end

-- Röd siffra på en ikon, till exempel olästa meddelanden. En mapp visar summan av sina appar.
local badges, counters = {}, {} -- counters: { knapp, { appnamn } }
local function UpdateBadge(counter)
	local b, n = counter[1], 0
	for _, name in ipairs(counter[2]) do n = n + (badges[name] or 0) end
	b.count:SetText(n > 9 and "9+" or n)
	b.count:SetShown(n > 0)
	b.countDot:SetShown(n > 0)
end
function AB.SetBadge(name, n)
	badges[name] = n
	for _, counter in ipairs(counters) do UpdateBadge(counter) end
end
local function AddBadge(b, names, size)
	b.countDot = AB.Tex(b, "ARTWORK", "dot", 5)
	b.countDot:SetSize(size, size)
	b.countDot:SetPoint("CENTER", b, "TOPRIGHT", -5, -5)
	b.countDot:SetVertexColor(0.93, 0.25, 0.24)
	b.count = AB.Text(b, size * 0.56)
	b.count:SetPoint("CENTER", b.countDot)
	counters[#counters + 1] = { b, names }
	UpdateBadge(counters[#counters])
end

-- Appens bild med rundade hörn och guldkant.
local function AddIcon(b, app, edge)
	local tile = AB.Tex(b, "BACKGROUND", "tile")
	tile:SetAllPoints()
	tile:SetVertexColor(0.75, 0.56, 0.2)
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetPoint("TOPLEFT", edge, -edge)
	icon:SetPoint("BOTTOMRIGHT", -edge, edge)
	icon:SetTexture(Icon(app))
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local mask = b:CreateMaskTexture()
	mask:SetTexture(AB.TEX .. "tile.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(icon)
	icon:AddMaskTexture(mask)
	if not app[3] then
		icon:SetDesaturated(true)
		icon:SetAlpha(0.55)
		tile:SetVertexColor(0.4, 0.4, 0.46)
	end
end

local function BuildDock(d)
	local dock = CreateFrame("Frame", nil, d)
	dock:SetFrameLevel(d:GetFrameLevel() + 5) -- framför bergen
	AB.Nine(dock, "BACKGROUND", "dock", 20 / 64, 20)
	local size = 70
	local buttons = {}
	for i, app in ipairs(APPS) do
		local b = CreateFrame("Button", nil, dock)
		AddIcon(b, app, 4)
		AddBadge(b, { app[1] }, 27)
		b.label = AB.Text(b, 18)
		b.label:SetText(app[3] and app[1] or app[1] .. " (coming soon)")
		b.label:Hide()
		b:SetScript("OnEnter", function() b:SetSize(size + 10, size + 10) b.label:Show() end)
		b:SetScript("OnLeave", function() b:SetSize(size, size) b.label:Hide() end)
		b:SetScript("OnClick", function()
			if app[3] then app[3]() end
		end)
		buttons[i] = b
	end

	-- low: lägre docka när en app (mobilen) eller ett spel i helskärm (datorn) är öppet.
	function dock.Layout(phone, low)
		local pitch = phone and 98 or low and 74 or 90
		size = phone and (low and 58 or 82) or low and 58 or 70
		dock:SetSize((phone and 4 or #APPS) * pitch + 12, size + (phone and (low and 14 or 26) or low and 18 or 30))
		AB.Move(dock, "BOTTOM", 0, phone and 26 or low and 6 or 18)
		for i, b in ipairs(buttons) do
			local place = i
			if phone then place = PHONE_DOCK[APPS[i][1]] end
			b:SetShown(place ~= nil)
			b:SetSize(size, size)
			AB.Move(b, "CENTER", dock, "LEFT", 6 + ((place or i) - 0.5) * pitch, 0)
			-- Mobilen är för smal för texten ovanför varje ikon.
			if phone then
				AB.Move(b.label, "BOTTOM", dock, "TOP", 0, 14)
			else
				AB.Move(b.label, "BOTTOM", b, "TOP", 0, 26)
			end
		end
	end
	return dock
end

-- Mobilens hemskärm: mappar som öppnas och stängs, och strecket längst ned som går hem.
local TILE, PANEL, BIG = 186, 400, 148 -- mappens ruta, den öppna mappens bredd och ikonerna i den
local function BuildHome(d, screen)
	local home = CreateFrame("Frame", nil, d)
	home:SetAllPoints()
	home:SetFrameLevel(d:GetFrameLevel() + 1)
	local grid = CreateFrame("Frame", nil, home)
	grid:SetAllPoints()

	-- Mörkret bakom en öppen mapp. Klick bredvid mappen stänger den, drag flyttar mobilen.
	local dim = CreateFrame("Button", nil, home)
	dim:SetAllPoints()
	dim:SetFrameLevel(home:GetFrameLevel() + 2)
	local shade = dim:CreateTexture(nil, "BACKGROUND")
	shade:SetAllPoints()
	shade:SetColorTexture(0.02, 0.02, 0.06, 0.6)
	local round = dim:CreateMaskTexture()
	round:SetTexture(AB.TEX .. "phonemask.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	round:SetAllPoints()
	shade:AddMaskTexture(round)
	dim:RegisterForDrag("LeftButton")
	dim:SetScript("OnDragStart", function() screen:GetScript("OnDragStart")(screen) end)
	dim:SetScript("OnDragStop", function() screen:GetScript("OnDragStop")(screen) end)
	dim:Hide()

	local mid = 222 -- skärmens mitt i sidled
	local folders, singles = {}, {}
	local open, moving, at = nil, false, 0 -- öppen mapp, om den rör sig, och hur öppen den är (0-1)
	local function Place()
		local e = 1 - (1 - at) ^ 3
		local s = TILE / PANEL + (1 - TILE / PANEL) * e
		local x, y = open.x + (mid - open.x) * e, open.y + (470 - open.y) * e
		open.panel:SetScale(s)
		AB.Move(open.panel, "CENTER", home, "TOPLEFT", x / s, -y / s)
		dim:SetAlpha(e)
		grid:SetAlpha(1 - e)
	end
	local function Open(folder)
		if open then return end
		open, moving, at = folder, true, 0
		folder.closing = false
		folder.panel:Show()
		dim:Show()
		Place()
	end
	local function Close()
		if open then open.closing, moving = true, true end
	end
	dim:SetScript("OnClick", Close)

	function home.Tick(dt)
		if not moving then return end
		at = math.max(0, math.min(1, at + (open.closing and -dt or dt) / 0.2))
		Place()
		if at == 1 and not open.closing then
			moving = false
		elseif at == 0 and open.closing then
			open.panel:Hide()
			dim:Hide()
			open, moving = nil, false
		end
	end

	for i, spec in ipairs(FOLDERS) do
		local title, names = spec[1], spec[2]
		local folder = {}
		local b = CreateFrame("Button", nil, grid)
		folder.button, folders[i] = b, folder
		b:SetSize(TILE, TILE)
		local back = AB.Nine(b, "BACKGROUND", "tile", 40 / 128, 38)
		local function Shade(alpha)
			for _, t in ipairs(back) do t:SetVertexColor(0.62, 0.62, 0.8, alpha) end
		end
		Shade(0.32)
		b:SetScript("OnEnter", function() Shade(0.45) end)
		b:SetScript("OnLeave", function() Shade(0.32) end)
		b:SetScript("OnClick", function() Open(folder) end)
		AddBadge(b, names, 34)
		b.name = AB.Text(b, 20)
		b.name:SetPoint("TOP", b, "BOTTOM", 0, -9)
		b.name:SetText(title)

		-- Öppen mapp: två spel i bredd, tre om det är fler än sex. Alla ska synas på en gång.
		local cols = #names > 6 and 3 or 2
		local rows, wide = math.ceil(#names / cols), 376 / cols
		local full = cols == 2 and BIG or 104
		local tall = full + 52
		-- Stängd mapp: två små bilder i bredd, tre om det är fler än fyra, så att de ryms i rutan.
		local across = #names > 4 and 3 or 2
		local down, step = math.ceil(#names / across), across == 2 and 80 or 57
		local tiny = across == 2 and 70 or 50
		local panel = CreateFrame("Frame", nil, dim)
		panel:SetSize(PANEL, rows * tall + 24)
		panel:EnableMouse(true) -- klick mellan ikonerna stänger inte mappen
		panel:RegisterForDrag("LeftButton")
		panel:SetScript("OnDragStart", dim:GetScript("OnDragStart"))
		panel:SetScript("OnDragStop", dim:GetScript("OnDragStop"))
		panel:Hide()
		for _, t in ipairs(AB.Nine(panel, "BACKGROUND", "tile", 40 / 128, 44)) do t:SetVertexColor(0.3, 0.29, 0.46, 0.92) end
		local head = AB.Text(panel, 38)
		head:SetPoint("BOTTOM", panel, "TOP", 0, 18)
		head:SetText(title)
		folder.panel = panel

		for n, name in ipairs(names) do
			local app
			for _, a in ipairs(APPS) do if a[1] == name then app = a end end
			local col, row = (n - 1) % cols, math.floor((n - 1) / cols)
			local x, y = (n - 1) % across, math.floor((n - 1) / across)
			-- Den lilla bilden på mappen
			local mini = CreateFrame("Frame", nil, b)
			mini:SetSize(tiny, tiny)
			mini:SetPoint("CENTER", b, "CENTER", (x - (across - 1) / 2) * step, ((down - 1) / 2 - y) * step)
			b.minis = b.minis or {}
			b.minis[n] = mini
			AddIcon(mini, app, 3)
			-- Den stora i den öppna mappen
			local big = CreateFrame("Button", nil, panel)
			big:SetSize(full, full)
			big:SetPoint("CENTER", panel, "TOP", (col - (cols - 1) / 2) * wide, -22 - full / 2 - row * tall)
			AddIcon(big, app, 6)
			AddBadge(big, { name }, 38)
			big.name = AB.Text(big, cols == 2 and 18 or 13)
			big.name:SetPoint("TOP", big, "BOTTOM", 0, -7)
			big.name:SetText(app[3] and name or "Coming soon")
			if app[3] then
				big:SetScript("OnEnter", function() big:SetSize(full + 8, full + 8) end)
				big:SetScript("OnLeave", function() big:SetSize(full, full) end)
				big:SetScript("OnClick", function() app[3]() end)
			end
		end
	end

	-- De här ligger för sig själva under mapparna.
	for _, app in ipairs(APPS) do
		if app[1] == "Tournament" or app[1] == "Stats" or app[1] == "Settings" then
			local b = CreateFrame("Button", nil, grid)
			b:SetSize(124, 124)
			singles[#singles + 1] = b
			AddIcon(b, app, 5)
			AddBadge(b, { app[1] }, 34)
			b.name = AB.Text(b, 20)
			b.name:SetPoint("TOP", b, "BOTTOM", 0, -9)
			b.name:SetText(app[1])
			b:SetScript("OnEnter", function() b:SetSize(130, 130) end)
			b:SetScript("OnLeave", function() b:SetSize(124, 124) end)
			b:SetScript("OnClick", function() app[3]() end)
		end
	end

	-- Strecket ligger framför apparna, och tar ett steg tillbaka: app, mapp, hemskärm.
	local line = CreateFrame("Button", nil, d)
	line:SetSize(220, 24)
	line:SetPoint("BOTTOM", 0, 1)
	line:SetFrameLevel(d:GetFrameLevel() + 195)
	local bar = CreateFrame("Frame", nil, line)
	bar:SetSize(150, 6)
	bar:SetPoint("CENTER", 0, 1)
	AB.Nine(bar, "ARTWORK", "dot", 0.5, 3)
	bar:SetAlpha(0.75)
	line:SetScript("OnEnter", function() bar:SetAlpha(1) end)
	line:SetScript("OnLeave", function() bar:SetAlpha(0.75) end)
	line:SetScript("OnClick", function()
		if not AB.CloseTopApp() then Close() end
	end)

	-- Ikonerna göms medan en app är öppen, precis som på en telefon. Mappen är kvar när man kommer tillbaka.
	function home.Layout(phone, app)
		home:SetShown(phone and not app)
		line:SetShown(phone)
	end

	-- Smal mobil: mapparna överst och apparna under. Bred: allt på en rad.
	function home.Place(w, wide)
		mid = w / 2
		round:SetTexture(AB.TEX .. (wide and "widemask" or "phonemask") .. ".tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		for i, folder in ipairs(folders) do
			folder.x, folder.y = mid + (i * 2 - 3) * 104, 262
			if wide then folder.x, folder.y = mid - 325 + (i - 1) * 198, 340 end
			AB.Move(folder.button, "CENTER", home, "TOPLEFT", folder.x, -folder.y)
		end
		for i, b in ipairs(singles) do
			if wide then
				AB.Move(b, "CENTER", home, "TOPLEFT", mid + 48 + (i - 1) * 144, -371) -- nederkanten i linje med mapparna
			else
				AB.Move(b, "CENTER", home, "TOPLEFT", mid + (i - 2) * 138, -478)
			end
		end
		if open then Place() end
	end
	home.Place(444, false)
	return home
end

function AB.BuildDesktop(screen)
	local d = CreateFrame("Frame", nil, screen)
	d:SetFrameLevel(screen:GetFrameLevel() + 3) -- framför datorns ram
	d:SetClipsChildren(true)
	local w, h, isPhone = 1, 1, false -- sätts i Layout

	local wall = CreateFrame("Frame", nil, d)
	wall:SetAllPoints()
	local sky = AB.Tex(wall, "BACKGROUND", "sky", -8)
	sky:SetAllPoints()

	-- Rundar bakgrundens hörn i mobilen.
	local round = wall:CreateMaskTexture()
	round:SetTexture(AB.TEX .. "phonemask.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	round:SetAllPoints(wall)

	local stars = {}
	for i = 1, 45 do
		local s = AB.Tex(wall, "BACKGROUND", "glow", -7)
		local size = math.random(6, 13)
		s:SetSize(size, size)
		stars[i] = { s, math.random() * 6.3, 0.6 + math.random() * 1.6, math.random(), math.random() }
	end

	local function Moon(file, x, y, r, g, b, glowAlpha)
		local moon = {}
		moon.glow = AB.Tex(wall, "BACKGROUND", "glow", -6)
		moon.glow:SetVertexColor(r, g, b)
		moon.glow:SetAlpha(glowAlpha)
		local m = AB.Tex(wall, "BACKGROUND", file, -5)
		moon.glow:SetPoint("CENTER", m)
		function moon.Resize(size)
			m:SetSize(size, size)
			moon.glow:SetSize(size * 2.9, size * 2.9)
		end
		function moon.Bob(dy) m:SetPoint("CENTER", wall, "TOPLEFT", w * x, -h * y + dy) end
		return moon
	end
	local white = Moon("moon", 0.71, 0.212, 0.92, 0.9, 1, 0.55)
	local blue = Moon("moonblue", 0.8, 0.305, 0.4, 0.62, 1, 0.5)

	local streak = AB.Tex(wall, "BACKGROUND", "streak", -4)
	streak:SetSize(170, 14)
	streak:SetRotation(math.rad(-22))
	streak:SetAlpha(0)

	local hills = {}
	for i = 1, 4 do hills[i] = AB.Tex(wall, "BORDER", "hills" .. i, i) end

	local bar = CreateFrame("Frame", nil, d)
	bar:SetPoint("TOPLEFT")
	bar:SetPoint("TOPRIGHT")
	bar:SetFrameLevel(d:GetFrameLevel() + 5)
	local bg = bar:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.04, 0.04, 0.08, 0.72)

	local close = CreateFrame("Button", nil, bar)
	close:SetSize(36, 36)
	local red = AB.Tex(close, "ARTWORK", "dot")
	red:SetSize(18, 18)
	red:SetPoint("CENTER")
	red:SetVertexColor(1, 0.37, 0.34)
	close:SetScript("OnEnter", function() red:SetSize(22, 22) end)
	close:SetScript("OnLeave", function() red:SetSize(18, 18) end)
	close:SetScript("OnClick", function() AB.Close() end)

	local coin = AB.Tex(bar, "ARTWORK", "icon")
	coin:SetSize(27, 27)
	coin:SetPoint("LEFT", close, "RIGHT", 6, 0)
	local name = AB.Text(bar, 18)
	name:SetPoint("LEFT", coin, "RIGHT", 9, 0)
	name:SetText((AB.NAME:gsub("^Gamba", "|cffffc93c%0|r")))

	local function Tip(b, text)
		GameTooltip:SetOwner(b, "ANCHOR_BOTTOMRIGHT")
		GameTooltip:SetText(text)
		GameTooltip:Show()
	end

	-- Byter mellan mobilen och datorn.
	local switch = CreateFrame("Button", nil, bar)
	switch:SetSize(36, 36)
	local device = AB.Tex(switch, "ARTWORK")
	device:SetSize(25, 25)
	device:SetPoint("CENTER")
	device:SetAlpha(0.8)
	switch:SetScript("OnEnter", function()
		device:SetAlpha(1)
		Tip(switch, isPhone and "Open laptop view" or "Back to phone view")
	end)
	local function Leave()
		device:SetAlpha(0.8)
		if GameTooltip:IsOwned(switch) then GameTooltip:Hide() end
	end
	switch:SetScript("OnLeave", Leave)
	switch:SetScript("OnHide", Leave)
	switch:SetScript("OnClick", function()
		Leave()
		AB.SwitchDevice()
	end)

	-- Mobilen dubbelt så bred, och tillbaka.
	local isWide = false
	local widen = CreateFrame("Button", nil, bar)
	widen:SetSize(60, 40)
	local pill = AB.Nine(widen, "BACKGROUND", "tile", 40 / 128, 11)
	AB.Paint(pill, 0.13, 0.12, 0.24)
	local arrow = AB.Tex(widen, "ARTWORK", "iconwide")
	arrow:SetSize(19, 19)
	arrow:SetPoint("TOP", 0, -3)
	local wideText = AB.Text(widen, 13)
	wideText:SetPoint("BOTTOM", 0, 3)
	local function WideLeave()
		AB.Paint(pill, 0.13, 0.12, 0.24)
		if GameTooltip:IsOwned(widen) then GameTooltip:Hide() end
	end
	widen:SetScript("OnEnter", function()
		AB.Paint(pill, 0.25, 0.23, 0.42)
		Tip(widen, isWide and "Make the phone narrow again" or "Make the phone twice as wide")
	end)
	widen:SetScript("OnLeave", WideLeave)
	widen:SetScript("OnHide", WideLeave)
	widen:SetScript("OnClick", function()
		WideLeave()
		AB.ToggleWide()
	end)

	local clock = AB.Text(bar, 17)
	local zone = AB.Text(bar, 17)
	for i = 1, 4 do
		local s = bar:CreateTexture(nil, "ARTWORK")
		s:SetColorTexture(0.94, 0.94, 0.97)
		s:SetSize(3, 3 + i * 2)
		s:SetPoint("BOTTOMRIGHT", zone, "BOTTOMLEFT", -8 - (4 - i) * 6, 3)
	end
	local money = AB.Text(bar, 17)

	local dock = BuildDock(d)
	local home = BuildHome(d, screen)
	AB.BuildParty(d)
	AB.BuildChat(d)
	AB.BuildGoblin(d)
	AB.BuildCandy(d)
	AB.BuildDeath(d)
	AB.BuildGate(d)
	AB.BuildCave(d)
	AB.BuildRoulette(d)
	AB.BuildBlackjack(d)
	AB.BuildDebts(d)
	AB.BuildTournament(d)
	AB.BuildFinder(d)
	AB.BuildSettings(d)
	AB.BuildStats(d)
	local notice = AB.BuildNotice(d)

	-- Ett spel i helskärm slutar ovanför dockan, som är lite lägre och ligger framför allt annat.
	-- I mobilen gäller det alla appar.
	function AB.OnFull(full)
		local app = AB.TopApp() ~= nil
		if isPhone then dock.Layout(true, app) else dock.Layout(false, full) end
		dock:SetFrameLevel(d:GetFrameLevel() + (full and 190 or 5))
		home.Layout(isPhone, app)
	end

	local function UpdateBar()
		-- Följer spelets inställning för lokal tid och 24-timmarsklocka.
		clock:SetText(GameTime_GetTime and GameTime_GetTime(false) or date("%H:%M"))
		zone:SetText(isPhone and "5G" or (GetRealZoneText() or "") .. " 5G")
		money:SetText(isPhone and not isWide and math.floor(GetMoney() / 10000) .. "g" or Money()) -- smal mobil: bara guldet får plats
	end

	local time, px, py, nextStreak = 0, 0, 0, 4
	local barTimer = 0

	function d.Layout(phone, wide)
		if phone ~= isPhone then
			for _, t in ipairs({ sky, hills[1], hills[2], hills[3], hills[4] }) do
				if phone then t:AddMaskTexture(round) else t:RemoveMaskTexture(round) end
			end
		end
		isPhone, isWide = phone, wide
		round:SetTexture(AB.TEX .. (wide and "widemask" or "phonemask") .. ".tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		local spec = AB.DEVICES[phone and "phone" or "laptop"]
		local side, top, bottom = 18, 24, 18
		if phone then side, top, bottom = 12, 12, 12 end
		w, h = spec.w - side * 2, spec.h - top - bottom
		d:ClearAllPoints()
		d:SetPoint("TOPLEFT", side, -top)
		d:SetPoint("BOTTOMRIGHT", -side, bottom)

		-- Mobilen visar en smal bit av bilderna så att de inte trycks ihop.
		if wide then sky:SetTexCoord(0.5, 0.96, 0, 1) elseif phone then sky:SetTexCoord(0.61, 0.84, 0, 1) else sky:SetTexCoord(0, 1, 0, 1) end
		for _, t in ipairs(hills) do
			t:SetSize(w + 64, h * 0.45 + 2)
			if wide then t:SetTexCoord(0.42, 1, 0, 1) elseif phone then t:SetTexCoord(0.5, 0.79, 0, 1) else t:SetTexCoord(0, 1, 0, 1) end
		end
		for _, s in ipairs(stars) do
			AB.Move(s[1], "CENTER", wall, "TOPLEFT", 10 + s[4] * (w - 20), -45 - s[5] * (h * 0.5 - 45))
		end
		white.Resize(phone and 84 or 120)
		blue.Resize(phone and 34 or 48)
		streak.x = nil
		streak:SetAlpha(0)
		nextStreak = time + 4

		-- I mobilen: klocka och nät bredvid Dynamic Island, resten på raden under.
		bar:SetHeight(phone and 104 or 39)
		bg:SetShown(not phone)
		local row = phone and -80 or -19.5
		AB.Move(close, "LEFT", bar, "TOPLEFT", phone and 18 or 7, row)
		device:SetTexture(AB.TEX .. (phone and "iconlaptop.tga" or "iconphone.tga"))
		widen:SetShown(phone)
		wideText:SetText(wide and "Slim" or "Wide")
		if wide then arrow:SetTexCoord(1, 0, 0, 1) else arrow:SetTexCoord(0, 1, 0, 1) end
		if phone then home.Place(w, wide) end
		if phone then
			AB.Move(clock, "CENTER", bar, "TOPLEFT", 86, -32)
			AB.Move(zone, "CENTER", bar, "TOPRIGHT", -72, -32)
			AB.Move(widen, "RIGHT", bar, "TOPRIGHT", -18, row)
			AB.Move(switch, "RIGHT", widen, "LEFT", -5, 0)
			AB.Move(money, "RIGHT", switch, "LEFT", -8, 0)
		else
			AB.Move(clock, "RIGHT", bar, "TOPRIGHT", -20, row)
			AB.Move(zone, "RIGHT", clock, "LEFT", -20, 0)
			AB.Move(money, "RIGHT", zone, "LEFT", -50, 0)
			AB.Move(switch, "LEFT", name, "RIGHT", 6, 0)
		end
		AB.LayoutWindows(phone, wide) -- lägger även ut dockan och hemskärmen (AB.OnFull)
		notice.Layout(phone, w)
		barTimer = 0
	end

	function d.Tick(dt)
		time, barTimer = time + dt, barTimer - dt
		notice.Tick(dt)
		home.Tick(dt)
		if barTimer <= 0 then
			barTimer = 1
			UpdateBar()
		end
		for _, s in ipairs(stars) do
			s[1]:SetAlpha(0.35 + 0.35 * math.sin(time * s[3] + s[2]))
		end
		white.Bob(4 * math.sin(time * 0.5))
		blue.Bob(6 * math.sin(time * 0.7 + 1))
		white.glow:SetAlpha(0.5 + 0.08 * math.sin(time * 0.9))

		-- Bergen följer musen mjukt, de närmaste mest.
		local cx, cy = GetCursorPosition()
		local es = UIParent:GetEffectiveScale()
		local tx = math.max(-1, math.min(1, cx / es / UIParent:GetWidth() * 2 - 1))
		local ty = math.max(-1, math.min(1, cy / es / UIParent:GetHeight() * 2 - 1))
		local k = math.min(1, dt * 4)
		px, py = px + (tx - px) * k, py + (ty - py) * k
		for i, t in ipairs(hills) do
			t:SetPoint("BOTTOM", wall, "BOTTOM", -px * PARALLAX[i], -1 - (py + 1) * i * 0.6)
		end

		local p = (time - nextStreak) / 0.8
		if p >= 1 then
			nextStreak = time + math.random(6, 14)
			streak.x, streak.y = w * (0.1 + math.random() * 0.4), math.random(80, 230)
			streak:SetAlpha(0)
		elseif p > 0 and streak.x then
			streak:SetPoint("CENTER", wall, "TOPLEFT", streak.x + 420 * p, -streak.y - 170 * p)
			streak:SetAlpha(math.sin(p * math.pi) * 0.9)
		end
	end
	return d
end
