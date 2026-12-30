-- Appfönster: ram, rubrik, stängknapp, flytt, storlek och ordning.
-- På datorn kan flera vara öppna samtidigt. I mobilen visas ett i taget.
local _, AB = ...

-- Datorns skrivbord i ritmått.
local DESK_W, DESK_H, MENU_H = 1564, 928, 39

local windows = {} -- bakerst först, det aktiva sist
local isPhone = false
local shownFull -- spelet som visas i helskärm just nu, eller nil

-- Helskärm: från menyraden ned till dockan.
local FULL_H = 799
local PHONE_H, PHONE_BAR = 754, 104
local phoneW = 440 -- 884 när mobilen är bred

local function IsFull(win) return win.opts.full and AB.db[win.opts.key].full or false end
local function FullWindow()
	for i = #windows, 1, -1 do
		if windows[i]:IsShown() and IsFull(windows[i]) then return windows[i] end
	end
end

-- Den främsta öppna appen, eller nil.
function AB.TopApp()
	for i = #windows, 1, -1 do
		if windows[i]:IsShown() then return windows[i] end
	end
end
function AB.CloseTopApp()
	local win = AB.TopApp()
	if win then win:Hide() end
	return win ~= nil
end

function AB.Clamp(v, low, high) return math.max(low, math.min(high, v)) end
local Clamp = AB.Clamp

-- Sätter bara typsnittet när storleken ändrats: det är dyrt och ger annars hack i animationer.
function AB.Font(text, size)
	size = math.floor(size + 0.5)
	if text.fontSize == size then return end
	text.fontSize = size
	text:SetFont(STANDARD_TEXT_FONT, size, "")
end

function AB.Paint(textures, r, g, b)
	for _, t in ipairs(textures) do t:SetVertexColor(r, g, b) end
end

local function Cursor(win)
	local x, y = GetCursorPosition()
	local scale = win:GetEffectiveScale()
	return x / scale, y / scale
end

local function StopMouse(win) win:SetScript("OnUpdate", nil) end

-- Lägger fönstret överst. I mobilen stängs de andra.
local function Focus(win)
	if windows[#windows] ~= win then
		for i, other in ipairs(windows) do
			if other == win then table.remove(windows, i) break end
		end
		windows[#windows + 1] = win
	end
	-- Ett spel i helskärm ligger alltid underst, så att de andra apparna öppnas ovanpå.
	local bottom = IsFull(win) and win or FullWindow()
	local level = 1
	for _, other in ipairs(windows) do
		-- Stängda fönster räknas inte, annars når de öppna upp till dockan.
		if other == win or other:IsShown() then
			if other ~= bottom then level = level + 1 end
			other:SetFrameLevel(other.baseLevel + (other == bottom and 1 or level) * 20)
		end
		if isPhone and other ~= win and other ~= bottom then other:Hide() end
	end
end

-- Säger till skrivbordet när ett spel går till eller från helskärm.
local function CheckFull()
	local now = FullWindow()
	if now == shownFull then
		if isPhone and AB.OnFull then AB.OnFull(now ~= nil) end -- hemskärmen göms och visas med apparna
		return
	end
	shownFull = now
	for _, win in ipairs(windows) do
		if win:IsVisible() then win.opts.Refresh() end
	end
	if AB.OnFull then AB.OnFull(now ~= nil) end
end

-- Ett spel som går till helskärm byter av det förra spelet. Andra appar får ligga kvar ovanpå.
local function Clear(win)
	for _, other in ipairs(windows) do
		if other ~= win and (isPhone or other.opts.full) then other:Hide() end
	end
end

local function StartMouse(win, resize)
	if isPhone then return end
	Focus(win)
	if IsFull(win) then return end
	local o, s = win.opts, AB.db[win.opts.key]
	-- Utgå från det som syns: fönstret kan ha vuxit eller flyttats in från kanten.
	s.w, s.h = win:GetWidth(), win:GetHeight()
	s.x, s.y = Clamp(s.x, 0, DESK_W - s.w), Clamp(s.y, MENU_H, DESK_H - s.h)
	local x0, y0, w0, h0 = s.x, s.y, s.w, s.h
	local cx, cy = Cursor(win)
	win:SetScript("OnUpdate", function()
		local x, y = Cursor(win)
		if resize then
			s.w = Clamp(w0 + x - cx, o.minW, math.min(o.maxW, DESK_W - s.x))
			s.h = Clamp(h0 + cy - y, o.MinH(), math.min(o.maxH, DESK_H - s.y))
		else
			s.x = Clamp(x0 + x - cx, 0, DESK_W - s.w)
			s.y = Clamp(y0 + cy - y, MENU_H, DESK_H - s.h)
		end
		o.Refresh()
	end)
end

-- Sätter storlek och plats och låter appen lägga ut sitt innehåll.
local function Apply(win)
	local o = win.opts
	local w, h = phoneW > 440 and math.min(o.maxW, phoneW - 28) or 412, o.phoneH
	local full = IsFull(win)
	if full then
		w, h = isPhone and phoneW or DESK_W, isPhone and PHONE_H or FULL_H
		AB.Move(win, "TOP", 0, -(isPhone and PHONE_BAR or MENU_H))
	elseif isPhone and shownFull then
		h = math.min(h, 560) -- spelets knappar ska synas under
		AB.Move(win, "TOP", 0, -PHONE_BAR - 8)
	elseif isPhone then
		AB.Move(win, "TOP", 0, -math.max(PHONE_BAR + 1, 474 - h / 2)) -- mitt på skärmen, men aldrig över knapparna
	else
		local s = AB.db[o.key]
		w = Clamp(s.w, o.minW, o.maxW)
		h = Clamp(s.h, o.MinH(), o.maxH)
		AB.Move(win, "TOPLEFT", Clamp(s.x, 0, DESK_W - w), -Clamp(s.y, MENU_H, DESK_H - h))
	end
	win:SetSize(w, h)
	local compact = w < 520
	local head = Clamp(h * 0.13, 52, 74)
	AB.Font(win.title, head * 0.32)
	AB.Move(win.title, "CENTER", win, "TOP", 0, -head / 2)
	if o.full then
		win.close.Resize(Clamp(head * 0.95, 56, 68))
		AB.Move(win.close, "TOPLEFT", 2, -2)
	else
		AB.Move(win.close, "CENTER", win, "TOPLEFT", head / 2, -head / 2)
	end
	win.grip:SetShown(not isPhone and not full)
	if win.expand then
		AB.Move(win.expand, "CENTER", win, "TOPLEFT", head / 2 + 28, -head / 2)
		win.expand.icon:SetTexture(AB.TEX .. (full and "wshrink" or "wfull") .. ".tga")
	end
	o.Layout(w, h, head, compact, isPhone)
end

-- Prickar i nedre högra hörnet: dra för att ändra storlek.
local function BuildGrip(win)
	local grip = CreateFrame("Button", nil, win)
	grip:SetSize(30, 30)
	grip:SetPoint("BOTTOMRIGHT", -2, 2)
	grip:SetFrameLevel(win:GetFrameLevel() + 5)
	for _, at in ipairs({ { 0, 0 }, { 1, 0 }, { 2, 0 }, { 0, 1 }, { 1, 1 }, { 0, 2 } }) do
		local dot = AB.Tex(grip, "ARTWORK", "dot")
		dot:SetSize(4, 4)
		dot:SetPoint("BOTTOMRIGHT", -8 - at[1] * 6, 8 + at[2] * 6)
	end
	grip:SetAlpha(0.45)
	grip:SetScript("OnEnter", function() grip:SetAlpha(1) end)
	grip:SetScript("OnLeave", function() grip:SetAlpha(0.45) end)
	grip:SetScript("OnMouseDown", function(_, button)
		if button == "LeftButton" then StartMouse(win, true) end
	end)
	grip:SetScript("OnMouseUp", function() StopMouse(win) end)
	return grip
end

local function BuildClose(win)
	local close = CreateFrame("Button", nil, win)
	close:SetSize(40, 40)
	local red = AB.Tex(close, "ARTWORK", "dot")
	red:SetSize(18, 18)
	red:SetPoint("CENTER")
	red:SetVertexColor(1, 0.37, 0.34)
	close:SetScript("OnEnter", function() red:SetSize(22, 22) end)
	close:SetScript("OnLeave", function() red:SetSize(18, 18) end)
	close:SetScript("OnClick", function() win:Hide() end)
	return close
end

-- Spelen stängs med ett vikt pappershörn med ett kryss. Hörnet viks upp lite mer under musen.
local function BuildFold(win)
	local close = CreateFrame("Button", nil, win)
	local fold = AB.Tex(close, "ARTWORK", "fold")
	fold:SetPoint("TOPLEFT")
	function close.Resize(size)
		close.size = size
		close:SetSize(size * 0.8, size * 0.8) -- skuggan under vikningen går inte att klicka på
		fold:SetSize(size, size)
	end
	close:SetScript("OnEnter", function() fold:SetSize(close.size * 1.14, close.size * 1.14) end)
	close:SetScript("OnLeave", function() fold:SetSize(close.size, close.size) end)
	close:SetScript("OnHide", function() fold:SetSize(close.size, close.size) end)
	close:SetScript("OnClick", function() win:Hide() end)
	return close
end

-- Grön knapp bredvid stängknappen: helskärm av och på.
local function BuildExpand(win)
	local b = CreateFrame("Button", nil, win)
	b:SetSize(28, 34)
	b:SetFrameLevel(win:GetFrameLevel() + 11) -- framför spelets egna knappar
	b.icon = AB.Tex(b, "ARTWORK", "wfull")
	b.icon:SetSize(22, 22)
	b.icon:SetPoint("CENTER")
	local function Tip()
		GameTooltip:SetOwner(b, "ANCHOR_BOTTOMRIGHT")
		GameTooltip:SetText(IsFull(win) and "Exit full screen" or "Full screen")
		GameTooltip:Show()
	end
	local function Leave()
		b.icon:SetSize(22, 22)
		if GameTooltip:IsOwned(b) then GameTooltip:Hide() end
	end
	b:SetScript("OnEnter", function()
		b.icon:SetSize(26, 26)
		Tip()
	end)
	b:SetScript("OnLeave", Leave)
	b:SetScript("OnHide", Leave)
	b:SetScript("OnClick", function()
		StopMouse(win)
		local s = AB.db[win.opts.key]
		s.full = not s.full or nil
		if s.full then Clear(win) end
		Focus(win)
		win.opts.Refresh()
		CheckFull()
		Tip()
	end)
	return b
end

-- opts: key (plats i GambaOSDB), title, x, y, w, h (första gången),
-- minW, maxW, maxH, phoneH, MinH(), Layout(w, h, head, compact, phone),
-- Refresh() (ska anropa win.Apply), OnShow(), bare (rita egen bakgrund),
-- och full (ett spel, kan visas i helskärm).
function AB.Window(d, opts)
	AB.db[opts.key] = AB.db[opts.key] or { x = opts.x, y = opts.y, w = opts.w, h = opts.h }

	local win = CreateFrame("Frame", nil, d)
	win:Hide()
	win.opts = opts
	win.baseLevel = d:GetFrameLevel() + 10
	win:SetFrameLevel(win.baseLevel)
	if not opts.bare then AB.Paint(AB.Nine(win, "BACKGROUND", "tile", 40 / 128, 24), 0.08, 0.075, 0.14) end
	win.title = AB.Text(win, 24)
	win.title:SetText(opts.title)
	win.close = opts.full and BuildFold(win) or BuildClose(win)
	if opts.full then win.close.Resize(64) end
	win.grip = BuildGrip(win)
	if opts.full then win.expand = BuildExpand(win) end

	win.drags = {}
	-- Låter användaren flytta fönstret genom att dra i `frame`.
	function win.AddDrag(frame)
		win.drags[#win.drags + 1] = frame
		frame:SetScript("OnDragStart", function() StartMouse(win, false) end)
		frame:SetScript("OnDragStop", function() StopMouse(win) end)
		frame:SetScript("OnMouseDown", function() Focus(win) end)
	end
	win.AddDrag(win)

	function win.Apply() Apply(win) end
	function win.Focus() Focus(win) end
	function win.Toggle()
		if win:IsShown() then
			win:Hide()
		else
			-- Byter man spel i helskärm öppnas det nya också i helskärm.
			if opts.full and FullWindow() then AB.db[opts.key].full = true end
			if IsFull(win) then Clear(win) end
			Focus(win)
			win:Show()
		end
	end

	win:SetScript("OnShow", function()
		if opts.OnShow then opts.OnShow() end
		CheckFull()
		opts.Refresh()
	end)
	win:SetScript("OnHide", function()
		StopMouse(win)
		CheckFull()
	end)
	windows[#windows + 1] = win
	return win
end

-- Anropas när skärmen byter mellan dator, mobil och bred mobil.
function AB.LayoutWindows(phone, wide)
	isPhone = phone
	phoneW = wide and 884 or 440
	local top
	local full = FullWindow()
	for i = #windows, 1, -1 do
		local win = windows[i]
		StopMouse(win)
		if win:IsShown() and win ~= full then
			if phone and top then win:Hide() end
			top = top or win
		end
		-- I mobilen sitter fönstret fast, och ett drag i det flyttar hela mobilen.
		win:EnableMouse(not phone)
		for _, frame in ipairs(win.drags) do
			if phone then frame:RegisterForDrag() else frame:RegisterForDrag("LeftButton") end
		end
		win.opts.Refresh()
	end
	shownFull = full
	if AB.OnFull then AB.OnFull(full ~= nil) end
end
