-- Appen Settings: skärm, ljud och notiser. Varje rad ändrar direkt.
local _, AB = ...

local win, rows
local MUTES = { "candyMute", "deathMute", "gateMute", "caveMute", "rouletteMute", "blackjackMute" }
local SILENTS = { "goblinSilent", "candySilent", "deathSilent", "gateSilent", "caveSilent", "rouletteSilent", "blackjackSilent" }

-- På om något av spelen har ljudet på. Spelens egna knappar styr sitt eget spel.
local function AnyOn(keys)
	for _, key in ipairs(keys) do
		if not AB.db[key] then return true end
	end
	return false
end
local function SetAll(keys, on)
	for _, key in ipairs(keys) do AB.db[key] = not on or nil end
	AB.GoblinArt.RefreshSwitches()
end

local function Size() return AB.db[AB.db.device].size or AB.DEVICES[AB.db.device].size end
local function SetSize(size)
	AB.db[AB.db.device].size = AB.Clamp(size, 40, 98)
	AB.Refresh()
end

local function Phone() return AB.db.device == "phone" end

-- head: rubrik. text: funktion eller text. on/set: av/på. func: hela raden är en knapp. steps: minus och plus.
local ROWS = {
	{ head = "Screen" },
	{ text = function() return Phone() and "Open laptop view" or "Back to phone view" end, func = function() AB.SwitchDevice() end },
	{ text = "Start with laptop view", on = function() return AB.db.startLaptop end, set = function(on) AB.db.startLaptop = on or nil end },
	{ text = "Size", steps = true },
	{ text = "Move back to the middle", func = function()
		local saved = AB.db[AB.db.device]
		saved.x, saved.y = 0, 0
		AB.Refresh()
	end },
	{ head = "Sound" },
	{ text = "Music", on = function() return AnyOn(MUTES) end, set = function(on) SetAll(MUTES, on) end },
	{ text = "Sound effects", on = function() return AnyOn(SILENTS) end, set = function(on) SetAll(SILENTS, on) end },
	{ head = "Notifications" },
	{ text = "Game invites", on = function() return not AB.db.noInvites end, set = function(on) AB.db.noInvites = not on or nil end },
	{ text = "Trade reminder", on = function() return not AB.db.noReminder end, set = function(on) AB.db.noReminder = not on or nil end },
	{ head = "Other" },
	{ text = "Minimap button", on = function() return not AB.db.hideMinimap end, set = function(on)
		AB.db.hideMinimap = not on or nil
		AB.UpdateMinimap()
		if not on then AB.Print("Type /gamba to open " .. AB.NAME .. ".") end
	end },
}

local function Refresh()
	if not win or not win:IsVisible() then return end
	win.Apply()
	for _, row in ipairs(rows) do row.Update() end
end

-- Reglage som på en telefon: knoppen glider över.
local function BuildSwitch(row)
	local s = CreateFrame("Frame", nil, row)
	s:SetSize(54, 30)
	s:SetPoint("RIGHT", -14, 0)
	local track = AB.Nine(s, "ARTWORK", "dot", 0.5, 15)
	local knob = AB.Tex(s, "OVERLAY", "dot")
	knob:SetSize(25, 25)
	local at, goal
	local function Place()
		knob:SetPoint("CENTER", s, "LEFT", 15 + 24 * at, 0)
		AB.Paint(track, 0.27 - 0.07 * at, 0.27 + 0.45 * at, 0.36 - 0.01 * at)
	end
	local function Slide(_, dt)
		at = goal > at and math.min(goal, at + dt / 0.14) or math.max(goal, at - dt / 0.14)
		Place()
		if at == goal then s:SetScript("OnUpdate", nil) end
	end
	function s.Set(on)
		goal = on and 1 or 0
		if not at then
			at = goal
			Place()
		elseif at ~= goal then
			s:SetScript("OnUpdate", Slide)
		end
	end
	return s
end

local function BuildStep(row, text, x, by)
	local b = CreateFrame("Button", nil, row)
	b:SetSize(38, 32)
	b:SetPoint("RIGHT", x, 0)
	local back = AB.Nine(b, "BACKGROUND", "tile", 40 / 128, 10, 0, 2)
	AB.Paint(back, 0.36, 0.33, 0.55)
	local label = AB.Text(b, 21)
	label:SetPoint("CENTER", 0, 1)
	label:SetText(text)
	b:SetScript("OnEnter", function() AB.Paint(back, 0.5, 0.45, 0.75) end)
	b:SetScript("OnLeave", function() AB.Paint(back, 0.36, 0.33, 0.55) end)
	b:SetScript("OnClick", function() SetSize(Size() + by) end)
end

local function BuildRow(spec)
	local row = CreateFrame("Button", nil, win)
	row.spec = spec
	row.text = AB.Text(row, spec.head and 14 or 17)
	if spec.head then
		row.text:SetPoint("BOTTOMLEFT", 6, 5)
		row.text:SetText(spec.head:upper())
		row.text:SetTextColor(1, 0.8, 0.3)
		row:EnableMouse(false)
		function row.Update() end
		return row
	end
	local back = AB.Nine(row, "BACKGROUND", "tile", 40 / 128, 12)
	local function Shade(over) AB.Paint(back, over and 0.23 or 0.16, over and 0.21 or 0.15, over and 0.36 or 0.26) end
	Shade()
	row.text:SetPoint("LEFT", 16, 0)
	local switch, value
	if spec.on then
		switch = BuildSwitch(row)
	elseif spec.steps then
		BuildStep(row, "+", -12, 5)
		BuildStep(row, "-", -112, -5)
		value = AB.Text(row, 17)
		value:SetPoint("CENTER", row, "RIGHT", -81, 0)
	else
		local arrow = AB.Text(row, 20)
		arrow:SetPoint("RIGHT", -18, 0)
		arrow:SetText(">")
		arrow:SetTextColor(0.7, 0.68, 0.85)
	end
	if not spec.steps then
		row:SetScript("OnEnter", function() Shade(true) end)
		row:SetScript("OnLeave", function() Shade(false) end)
		row:SetScript("OnClick", function()
			if spec.func then spec.func() else spec.set(not spec.on()) end
			Refresh()
		end)
	end
	function row.Update()
		row.text:SetText(type(spec.text) == "function" and spec.text() or spec.text)
		if switch then switch.Set(spec.on()) end
		if value then value:SetText(Size() .. "%") end
	end
	return row
end

local function Layout(w, h, head)
	local rowH, headH, gap = 44, 30, 5
	local y = head - 4
	for _, row in ipairs(rows) do
		local tall = row.spec.head and headH or rowH
		row:SetSize(w - 32, tall)
		AB.Move(row, "TOP", 0, -y)
		y = y + tall + gap
	end
end

function AB.BuildSettings(d)
	win = AB.Window(d, {
		key = "settings", title = "Settings",
		x = 552, y = 80, w = 460, h = 700,
		minW = 380, maxW = 640, maxH = 780, phoneH = 700,
		MinH = function() return 680 end,
		Layout = Layout,
		Refresh = function() Refresh() end,
	})
	rows = {}
	for i, spec in ipairs(ROWS) do rows[i] = BuildRow(spec) end
	local version = AB.Text(win, 13)
	version:SetPoint("BOTTOM", 0, 12)
	version:SetTextColor(0.55, 0.53, 0.68)
	local read = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
	version:SetText(AB.NAME .. " " .. (read and read("GambaOS", "Version") or ""))
end

function AB.ToggleSettings() win.Toggle() end
