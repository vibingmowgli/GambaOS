-- Skärmen: dator eller mobil. Visa, dölj, storlek och flytt med musen.
local _, AB = ...

local stage, screen, desktop, laptopBack, phoneBack, phoneFront, wideFront
local full = 1 -- skärmens skala
local ox, oy = 0, 0 -- skärmens förskjutning från mitten
local drag
local SLIM = AB.DEVICES.phone.w
local WIDE = SLIM + 444 -- den breda mobilen: dubbelt så bred skärm, samma höjd

-- Skärmen får gå utanför spelfönstrets kanter, men överkanten med
-- menyraden är alltid åtkomlig så att den går att dra tillbaka.
local function SetOffset(x, y)
	local spec = AB.DEVICES[AB.db.device]
	local w, h = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
	local halfW, halfH = spec.w * full / 2, spec.h * full / 2
	local mx = w + halfW - 150
	ox = math.max(-mx, math.min(mx, x))
	oy = math.max(80 - h - halfH, math.min(h - halfH, y))
	screen:SetScale(full)
	AB.Move(screen, "CENTER", stage, "CENTER", ox / full, oy / full)
end

local function Cursor()
	local x, y = GetCursorPosition()
	local s = UIParent:GetEffectiveScale()
	return x / s, y / s
end

local function StopDrag()
	if not drag then return end
	drag = nil
	local saved = AB.db[AB.db.device]
	saved.x, saved.y = ox, oy
end

local function Build()
	stage = CreateFrame("Frame", "GambaOSFrame", UIParent)
	stage:SetAllPoints()
	stage:SetFrameStrata("HIGH")
	stage:Hide()
	tinsert(UISpecialFrames, "GambaOSFrame") -- Esc stänger

	screen = CreateFrame("Frame", nil, stage)
	screen:EnableMouse(true) -- klicka inte igenom till spelvärlden
	screen:RegisterForDrag("LeftButton")
	screen:SetScript("OnDragStart", function()
		local x, y = Cursor()
		drag = { x - ox, y - oy }
	end)
	screen:SetScript("OnDragStop", StopDrag)

	laptopBack = CreateFrame("Frame", nil, screen)
	laptopBack:SetAllPoints()
	AB.Nine(laptopBack, "BACKGROUND", "shadow", 0.45, 48, 24, -8)
	AB.Nine(laptopBack, "BACKGROUND", "bezel", 24 / 128, 24, 0, -7)
	local cam = AB.Tex(laptopBack, "ARTWORK", "dot")
	cam:SetSize(7, 7)
	cam:SetPoint("TOP", 0, -10)
	cam:SetVertexColor(0.25, 0.32, 0.5)

	phoneBack = CreateFrame("Frame", nil, screen)
	phoneBack:SetAllPoints()
	AB.Nine(phoneBack, "BACKGROUND", "shadow", 0.45, 110, 24, -8)

	desktop = AB.BuildDesktop(screen)

	-- Mobilens ram har ett hål för skärmen och ligger därför överst.
	phoneFront = CreateFrame("Frame", nil, screen)
	phoneFront:SetSize(512, 1024)
	phoneFront:SetPoint("CENTER")
	phoneFront:SetFrameLevel(desktop:GetFrameLevel() + 200) -- ovanför alla appfönster
	AB.Tex(phoneFront, "ARTWORK", "phone"):SetAllPoints()

	-- Den breda ramen är samma bild i bitar: kanterna och ön behåller formen, biten mellan dem dras ut.
	wideFront = CreateFrame("Frame", nil, screen)
	wideFront:SetSize(WIDE + 44, 1024)
	wideFront:SetPoint("CENTER")
	wideFront:SetFrameLevel(desktop:GetFrameLevel() + 200)
	for _, p in ipairs({ { "LEFT", 0, 160, 0 }, { "CENTER", 160, 352, 0 }, { "RIGHT", 352, 512, 0 } }) do
		local t = AB.Tex(wideFront, "ARTWORK", "phone", 1)
		t:SetTexCoord(p[2] / 512, p[3] / 512, 0, 1)
		t:SetSize(p[3] - p[2], 1024)
		t:SetPoint(p[1])
	end
	for _, side in ipairs({ -1, 1 }) do
		local t = AB.Tex(wideFront, "ARTWORK", "phone")
		t:SetTexCoord(150 / 512, 156 / 512, 0, 1)
		local from, to = 94, (WIDE + 44) / 2 - 158 -- två punkter in under grannarna, så att ingen skarv syns
		t:SetSize(to - from, 1024)
		t:SetPoint("CENTER", side * (from + to) / 2, 0)
	end

	stage:SetScript("OnUpdate", function(_, dt)
		if drag then
			local x, y = Cursor()
			SetOffset(x - drag[1], y - drag[2])
		end
		desktop.Tick(math.min(dt, 0.1))
	end)
	stage:SetScript("OnHide", StopDrag)
	stage:RegisterEvent("DISPLAY_SIZE_CHANGED")
	stage:RegisterEvent("UI_SCALE_CHANGED")
	stage:SetScript("OnEvent", function() AB.Refresh() end)
end

function AB.Refresh()
	if not stage then return end
	local spec, saved = AB.DEVICES[AB.db.device], AB.db[AB.db.device]
	local phone = AB.db.device == "phone"
	local wide = phone and AB.db.phone.wide or false
	if phone then spec.w = wide and WIDE or SLIM end
	local p = (saved.size or spec.size) / 100
	full = math.min(UIParent:GetWidth() * p / spec.w, UIParent:GetHeight() * p / spec.h)
	screen:SetSize(spec.w, spec.h)
	SetOffset(saved.x or spec.x * UIParent:GetWidth(), saved.y or 0)
	laptopBack:SetShown(not phone)
	phoneBack:SetShown(phone)
	phoneFront:SetShown(phone and not wide)
	wideFront:SetShown(wide)
	desktop.Layout(phone, wide)
	desktop.Tick(0) -- allt på plats direkt
end

-- Datorn täcker skärmen och är därför spärrad i strid.
local function LaptopBlocked()
	if not InCombatLockdown() then return false end
	AB.Print("The laptop can't be opened in combat.")
	return true
end

function AB.SwitchDevice()
	if AB.db.device == "phone" and LaptopBlocked() then return end
	StopDrag()
	AB.db.device = AB.db.device == "phone" and "laptop" or "phone"
	AB.Refresh()
end

-- Mobilen dubbelt så bred, och tillbaka. Den breda flyttas in om den annars hamnar utanför
-- spelfönstret, och den smala går tillbaka dit den var om man inte flyttat den.
function AB.ToggleWide()
	StopDrag()
	local s = AB.db.phone
	if s.wide then
		if s.x == s.wideX then s.x = s.slimX end
		s.wide, s.wideX, s.slimX = nil, nil, nil
	else
		s.wide, s.slimX = true, ox
		AB.Refresh()
		local edge = math.max(0, UIParent:GetWidth() / 2 - WIDE * full / 2)
		s.x = AB.Clamp(s.slimX, -edge, edge)
		s.wideX = s.x
	end
	AB.Refresh()
end

function AB.Open()
	if AB.db.device == "laptop" and LaptopBlocked() then return end
	if not stage then Build() end
	AB.Refresh()
	stage:Show()
end

function AB.Close()
	if stage then stage:Hide() end
end

function AB.IsBuilt() return stage ~= nil end
function AB.IsOpen() return stage ~= nil and stage:IsShown() end

function AB.Toggle()
	if AB.IsOpen() then AB.Close() else AB.Open() end
end
