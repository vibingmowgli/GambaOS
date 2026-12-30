-- Gemensamma hjälpfunktioner, inställningar och kommandon.
local ADDON, AB = ...

-- Namnet som syns.
AB.NAME = "GambaOS"

-- w, h = ritmått som allt skalas från. size = % av spelfönstret.
-- x = startplats i sidled, som andel av spelfönstrets bredd från mitten.
AB.DEVICES = {
	laptop = { w = 1600, h = 970, size = 88, x = 0 },
	phone = { w = 468, h = 984, size = 80, x = 0.25 },
}
local TEX = "Interface\\AddOns\\GambaOS\\Textures\\"
-- De stora bilderna är BLP, så att addonet blir litet nog att skicka. Resten är TGA.
local BLP = {}
for name in ("bscene barm bparrot bpirate bcards bbtn gblur fback dheat snum cray cback daxe dblur dbutton dface dnums dorc dring dscene dtitle fhero gface ggoblin gscene hills1 hills2 hills3 hills4 rcastle rface rgo rlich rlip rpillar rpoint rring rscene rtitle rwheel sback sbackf sblur sboss sbossf sdoor sfire sflame sgate sky slogo sportal ssym swords tcrown tgob tpod vframe vhero vmut vscene vscenep vsign vsym vtitle vwords"):gmatch("%S+") do BLP[name] = true end

function AB.Tex(parent, layer, file, sub)
	local t = parent:CreateTexture(nil, layer, nil, sub)
	if file then t:SetTexture(TEX .. file .. (BLP[file] and ".blp" or ".tga")) end
	-- Annars hoppar bilden i hela pixlar när den rör sig.
	t:SetSnapToPixelGrid(false)
	t:SetTexelSnappingBias(0)
	return t
end
AB.TEX = TEX

-- Ruta med rundade hörn: hörnen behåller storleken, mitten sträcks.
function AB.Nine(frame, layer, file, uv, size, outset, sub)
	local o = outset or 0
	local parts = {}
	local cuts = { { 0, uv }, { uv, 1 - uv }, { 1 - uv, 1 } }
	for row = 1, 3 do
		for col = 1, 3 do
			local t = AB.Tex(frame, layer, file, sub)
			t:SetTexCoord(cuts[col][1], cuts[col][2], cuts[row][1], cuts[row][2])
			local l = col == 1 and -o or col == 2 and size - o or -(size - o)
			local r = col == 1 and size - o or col == 2 and -(size - o) or o
			local top = row == 1 and o or row == 2 and -(size - o) or size - o
			local bot = row == 1 and -(size - o) or row == 2 and size - o or -o
			t:SetPoint("TOPLEFT", frame, (row == 3 and "BOTTOM" or "TOP") .. (col == 3 and "RIGHT" or "LEFT"), l, top)
			t:SetPoint("BOTTOMRIGHT", frame, (row == 1 and "TOP" or "BOTTOM") .. (col == 1 and "LEFT" or "RIGHT"), r, bot)
			parts[#parts + 1] = t
		end
	end
	return parts
end

-- Flytta till en enda ny ankarpunkt.
function AB.Move(region, ...)
	region:ClearAllPoints()
	region:SetPoint(...)
end

function AB.Text(parent, size)
	local f = parent:CreateFontString(nil, "OVERLAY")
	f:SetFont(STANDARD_TEXT_FONT, size, "")
	f:SetTextColor(0.94, 0.94, 0.97)
	return f
end

-- Jämn klocka. Tappar spelet en bildruta fortsätter animationen i jämn takt och tar igen
-- tiden lite i taget, i stället för att hoppa.
function AB.Smoother()
	local pace, owed = 1 / 60, 0
	return function(dt)
		pace = pace + (math.min(dt, 0.1) - pace) * 0.1
		local use = math.min(dt, pace * 1.6)
		owed = math.min(1, owed + dt - use)
		local extra = math.min(owed, use * 0.2)
		owed = owed - extra
		return use + extra
	end
end

function AB.Print(msg)
	print("|cffbf8f33" .. AB.NAME .. ":|r " .. msg)
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:SetScript("OnEvent", function(self, event, name)
	if event == "PLAYER_REGEN_DISABLED" then
		-- Datorn täcker skärmen och stängs i strid. Mobilen får vara kvar.
		if AB.db.device == "laptop" then AB.Close() end
	elseif name == ADDON then
		GambaOSDB = GambaOSDB or {}
		AB.db = GambaOSDB
		-- Datorn och mobilen minns var sin storlek och plats.
		local db = AB.db
		-- Mobilen är det som öppnas efter inloggning. Settings kan välja datorn i stället.
		db.device = db.startLaptop and "laptop" or "phone"
		db.laptop = db.laptop or { size = db.size, x = db.x, y = db.y }
		db.phone = db.phone or {}
		db.size, db.x, db.y = nil, nil, nil
		AB.db.angle = AB.db.angle or AB.db.minimapAngle or 205 -- minimapAngle: version 0.2
		AB.BuildMinimap()
		self:UnregisterEvent("ADDON_LOADED")
	end
end)

SLASH_GAMBAOS1 = "/gamba"
SLASH_GAMBAOS2 = "/gambaos"
SLASH_GAMBAOS3 = "/ab"
SLASH_GAMBAOS4 = "/computer"
SlashCmdList.GAMBAOS = function(msg)
	local cmd, value = strsplit(" ", strlower(strtrim(msg or "")), 2)
	if cmd == "" then
		AB.Toggle()
	elseif (cmd == "size" or cmd == "storlek") and tonumber(value) then
		local size = math.max(40, math.min(98, tonumber(value)))
		AB.db[AB.db.device].size = size
		AB.Refresh()
		AB.Print("Size: " .. size .. "% of the screen.")
	else
		AB.Print("/gamba opens or closes " .. AB.NAME .. ". /gamba size 40-98 changes the size of the current screen.")
	end
end

function GambaOS_OnCompartmentClick()
	AB.Toggle()
end
