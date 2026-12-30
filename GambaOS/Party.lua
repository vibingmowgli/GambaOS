-- Party: visar vilka du är i grupp med och vilka som ska vara med och spela.
local _, AB = ...

local Clamp, Font, Paint = AB.Clamp, AB.Font, AB.Paint
local UNITS = { "player", "party1", "party2", "party3", "party4" }
local win, rows, summary, hint, help
local compact, shown = false, 1
local out = {} -- [guid] = true för den som står över

-- Alla i gruppen, du själv först. Spelen använder fältet `playing`.
-- I en raid är party1-4 de andra i din egen raidgrupp.
function AB.Players()
	local list = {}
	for _, unit in ipairs(UNITS) do
		if UnitExists(unit) then
			local guid = UnitGUID(unit)
			local name, realm = UnitName(unit)
			local className, class = UnitClass(unit)
			local online = UnitIsConnected(unit)
			list[#list + 1] = {
				unit = unit,
				guid = guid,
				name = name or "?",
				realm = realm,
				className = className or "",
				class = class,
				level = UnitLevel(unit),
				leader = UnitIsGroupLeader(unit),
				online = online,
				addon = AB.AddonStatus(unit, guid), -- se AB.AddonStatus
				playing = online and guid ~= nil and not out[guid],
			}
		end
	end
	return list
end

-- Rutan bredvid namnet: grön prick = har GambaOS, rött utropstecken = saknar, gult = annan version.
local function UpdateBadge(row, p)
	local badge = row.badge
	badge:SetShown(p.addon ~= nil and p.unit ~= "player")
	badge.dot:SetShown(p.addon == "yes")
	badge.mark:SetShown(p.addon ~= "yes")
	for _, t in ipairs(badge.box) do t:SetShown(p.addon ~= "yes") end
	local sent = p.guid and AB.WhisperedRecently(p.guid)
	if sent then Paint(badge.box, 0.4, 0.38, 0.48) elseif p.addon ~= "no" then Paint(badge.box, 0.8, 0.55, 0.12) else Paint(badge.box, 0.8, 0.24, 0.22) end
	local width = math.min(row.name:GetStringWidth(), row.name:GetWidth())
	AB.Move(badge, "LEFT", row.name, "LEFT", width + 8, 0)
end

local function BadgeTooltip(badge)
	local p = badge:GetParent().player
	if not p then return end
	GameTooltip:SetOwner(badge, "ANCHOR_RIGHT")
	if p.addon == "yes" then
		GameTooltip:SetText(AB.NAME .. " installed")
	elseif p.addon == "new" then
		GameTooltip:SetText("Update " .. AB.NAME)
		GameTooltip:AddLine(p.name .. " has a newer version than you.", 1, 1, 1)
	else
		GameTooltip:SetText(p.addon == "old" and "Older version of " .. AB.NAME or AB.NAME .. " not installed")
		if p.guid and AB.WhisperedRecently(p.guid) then
			GameTooltip:AddLine("Whisper sent.", 0.7, 0.7, 0.75)
		else
			GameTooltip:AddLine("Click to whisper " .. p.name .. ":", 1, 1, 1)
			GameTooltip:AddLine(AB.WhisperText(p.guid), 1, 0.5, 1, true)
		end
	end
	GameTooltip:Show()
end

-- Räknar ut allt i rutan från dess bredd och höjd. Raderna krymper när det
-- blir trångt, och rutan växer själv om fler går med än vad som får plats.
local function Layout(w, h, head, isCompact, phone)
	compact = isCompact
	local n = math.max(2, shown)
	local foot = Clamp(h * 0.1, 42, 58)
	local pitch = math.min(88, (h - head - foot) / n)
	local rowH = pitch - Clamp(pitch * 0.09, 6, 8)
	local rowW = w - (compact and 24 or 40)
	local portrait = math.min(rowH * 0.75, compact and 50 or 60)
	local left = portrait + (compact and 21 or 30)
	local pillW = w < 380 and 84 or compact and 94 or 124
	local margin = compact and 10 or 18
	local badge = Clamp(rowH * 0.4, 18, 26)
	local room = rowW - left - pillW - margin - 6
	for i, row in ipairs(rows) do
		row:SetSize(rowW, rowH)
		AB.Move(row, "TOP", 0, -head - (i - 1) * pitch)
		row.portrait:SetSize(portrait, portrait)
		AB.Move(row.portrait, "LEFT", (left - portrait) / 2, 0)
		Font(row.name, Clamp(rowH * 0.29, 15, compact and 20 or 23))
		Font(row.info, Clamp(rowH * 0.2, 12, compact and 14 or 16))
		AB.Move(row.name, "BOTTOMLEFT", row, "LEFT", left, 1)
		AB.Move(row.info, "TOPLEFT", row, "LEFT", left, -4)
		row.name:SetWidth(room - badge - 8) -- plats för rutan bredvid namnet
		row.info:SetWidth(room)
		row.badge:SetSize(badge, badge)
		Font(row.badge.mark, badge * 0.7)
		row.pillFrame:SetSize(pillW, Clamp(rowH * 0.48, 32, 38))
		AB.Move(row.pillFrame, "RIGHT", -margin, 0)
		Font(row.status, w < 380 and 13 or compact and 15 or 17)
	end

	Font(hint, compact and 14 or 18)
	hint:SetWidth(rowW - 20)
	AB.Move(hint, "CENTER", win, "TOP", 0, -(head + pitch + (h - head - pitch - foot) / 2))
	Font(summary, compact and 16 or 18)
	AB.Move(summary, "LEFT", win, "BOTTOMLEFT", compact and 18 or 26, foot / 2)
	Font(help, compact and 14 or 16)
	AB.Move(help, "RIGHT", win, "BOTTOMRIGHT", phone and -18 or -36, foot / 2)
	help:SetShown(w >= 380)
end

local function Refresh()
	local players = AB.Players()
	shown = #players
	win.Apply()
	local count = 0
	for i, row in ipairs(rows) do
		local p = players[i]
		row.player = p
		row:SetShown(p ~= nil)
		if p then
			SetPortraitTexture(row.portrait, p.unit)
			row.name:SetText(p.name)
			local color = p.class and RAID_CLASS_COLORS[p.class]
			if color then
				row.name:SetTextColor(color.r, color.g, color.b)
			else
				row.name:SetTextColor(0.94, 0.94, 0.97)
			end

			local level = p.level and p.level > 0 and p.level or "??"
			local info = (compact and "Lv " or "Level ") .. level .. " " .. p.className
			if p.leader then info = info .. " · Leader" end
			if p.unit == "player" then info = info .. " · You" end
			row.info:SetText(info)

			if p.playing then
				count = count + 1
				row.status:SetText("Playing")
				Paint(row.pill, 0.16, 0.52, 0.3)
			else
				row.status:SetText(p.online and "Sitting out" or "Offline")
				Paint(row.pill, 0.3, 0.29, 0.38)
			end
			row:SetAlpha(p.playing and 1 or 0.6)
			UpdateBadge(row, p)
		end
	end
	hint:SetShown(#players < 2)
	summary:SetText(count .. " of " .. #players .. " playing")
end

local function BuildRow()
	local row = CreateFrame("Button", nil, win)
	local bg = AB.Nine(row, "BACKGROUND", "tile", 40 / 128, 20)
	Paint(bg, 0.15, 0.14, 0.24)

	row.portrait = row:CreateTexture(nil, "ARTWORK")
	row.name = AB.Text(row, 23)
	row.info = AB.Text(row, 16)
	row.info:SetTextColor(0.68, 0.68, 0.76)
	for _, text in ipairs({ row.name, row.info }) do
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false) -- för lång text kortas med ...
	end

	local pill = CreateFrame("Frame", nil, row)
	row.pillFrame = pill
	row.pill = AB.Nine(pill, "BACKGROUND", "tile", 40 / 128, 16)
	row.status = AB.Text(pill, 17)
	row.status:SetPoint("CENTER")

	local badge = CreateFrame("Button", nil, row)
	badge.box = AB.Nine(badge, "BACKGROUND", "tile", 40 / 128, 9)
	badge.mark = AB.Text(badge, 18)
	badge.mark:SetPoint("CENTER")
	badge.mark:SetText("!")
	badge.dot = AB.Tex(badge, "ARTWORK", "dot")
	badge.dot:SetSize(12, 12)
	badge.dot:SetPoint("CENTER")
	badge.dot:SetVertexColor(0.3, 0.85, 0.45)
	local function HideTip()
		if GameTooltip:IsOwned(badge) then GameTooltip:Hide() end
	end
	badge:SetScript("OnEnter", BadgeTooltip)
	badge:SetScript("OnLeave", HideTip)
	badge:SetScript("OnHide", HideTip)
	badge:SetScript("OnClick", function()
		local p = row.player
		if not p or p.addon ~= "no" and p.addon ~= "old" then return end
		AB.WhisperInvite(p.unit, p.guid)
		Refresh()
		BadgeTooltip(badge)
	end)
	row.badge = badge

	row:SetScript("OnEnter", function() Paint(bg, 0.21, 0.2, 0.33) end)
	row:SetScript("OnLeave", function() Paint(bg, 0.15, 0.14, 0.24) end)
	win.AddDrag(row)
	row:SetScript("OnClick", function()
		local p = row.player
		if not p or not p.guid or not p.online then return end
		out[p.guid] = not out[p.guid] or nil
		Refresh()
	end)
	return row
end

function AB.BuildParty(d)
	win = AB.Window(d, {
		key = "party", title = "Party",
		x = 402, y = 139, w = 760, h = 572,
		minW = 300, maxW = 900, maxH = 572, phoneH = 572,
		MinH = function() return 94 + math.max(2, shown) * 50 end,
		Layout = Layout,
		Refresh = Refresh,
		OnShow = function() AB.CheckAddons() end,
	})
	rows = {}
	for i = 1, #UNITS do rows[i] = BuildRow() end

	hint = AB.Text(win, 18)
	hint:SetTextColor(0.68, 0.68, 0.76)
	hint:SetText("You're not in a party. Invite someone and they'll show up here.")

	summary = AB.Text(win, 18)
	help = AB.Text(win, 16)
	help:SetTextColor(0.68, 0.68, 0.76)
	help:SetText("Click a player to change")

	for _, event in ipairs({
		"GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "UNIT_CONNECTION",
		"UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_PORTRAIT_UPDATE",
	}) do
		win:RegisterEvent(event)
	end
	win:SetScript("OnEvent", function(_, event, unit)
		if not win:IsVisible() then return end
		if event:find("^UNIT_") and unit ~= "player" and not (unit and unit:find("^party%d$")) then return end
		Refresh()
	end)
end

function AB.RefreshParty()
	if win and win:IsVisible() then Refresh() end
end

function AB.ToggleParty() win.Toggle() end
