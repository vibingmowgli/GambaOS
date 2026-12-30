-- Knappen vid minikartan. Dra för att flytta den.
local _, AB = ...

function AB.BuildMinimap()
	local b = CreateFrame("Button", "GambaOSMinimapButton", Minimap)
	b:SetSize(28, 28)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(Minimap:GetFrameLevel() + 10)
	b:RegisterForDrag("LeftButton")
	AB.Tex(b, "ARTWORK", "icon"):SetAllPoints()

	local function Move()
		local a, r = math.rad(AB.db.angle), Minimap:GetWidth() / 2 + 8
		b:ClearAllPoints()
		b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
	end
	local function Follow()
		local mx, my = Minimap:GetCenter()
		local s = Minimap:GetEffectiveScale()
		local cx, cy = GetCursorPosition()
		AB.db.angle = math.deg(math.atan2(cy / s - my, cx / s - mx))
		Move()
	end
	b:SetScript("OnDragStart", function() b:SetScript("OnUpdate", Follow) end)
	b:SetScript("OnDragStop", function() b:SetScript("OnUpdate", nil) end)
	b:SetScript("OnClick", function() AB.Toggle() end)
	b:SetScript("OnEnter", function()
		GameTooltip:SetOwner(b, "ANCHOR_LEFT")
		GameTooltip:SetText(AB.NAME)
		GameTooltip:AddLine("Click to open or close. Drag to move.", 1, 1, 1)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	Move()
	function AB.UpdateMinimap() b:SetShown(not AB.db.hideMinimap) end
	AB.UpdateMinimap()
end
