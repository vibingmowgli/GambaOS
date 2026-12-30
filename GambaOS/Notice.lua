-- Notiser som glider ned under menyraden: påminnelsen om små insatser och inbjudningar till spel.
-- En i taget. Är GambaOS stängt glider inbjudningar ned från spelfönstrets överkant i stället.
-- Pekar man på notisen ligger den kvar.
local _, AB = ...

local REMINDER = {
	title = "Keep it friendly",
	body = "Play for small stakes and try not to trade over 100g again and again. Repeated big gold trades can look suspicious.",
	time = 10, desktop = true, polite = true,
}
local WAIT = 0.8 -- sekunder innan påminnelsen kommer
local DOWN, UP = 0.55, 0.4 -- hur länge notisen glider
local GAP = 12 -- avstånd till menyraden och kanten
local TEXT_X = 75
local GREEN, GREY = { 0.24, 0.62, 0.3 }, { 0.3, 0.28, 0.42 }

local queue = {} -- den första visas
local out, look = 0, 0 -- out: 0 gömd, 1 framme. look: sekunder till nästa koll av texten
local hover = false
local desk, loose -- notisrutan på skrivbordet, och den som visas när GambaOS är stängt
local ticker

-- Sparas, så att en /reload innan man öppnat inte tappar påminnelsen. /reload ger aldrig en ny.
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(_, _, login)
	if login then AB.db.notice = true end
end)

local function Body(item) return type(item.body) == "function" and item.body() or item.body end

local function BuildButton(box)
	local b = CreateFrame("Button", nil, box)
	b:SetSize(112, 30)
	b.back = AB.Nine(b, "BACKGROUND", "tile", 40 / 128, 10)
	b.text = AB.Text(b, 15)
	b.text:SetPoint("CENTER")
	b:SetScript("OnEnter", function() hover = true b:SetAlpha(1) end)
	b:SetScript("OnLeave", function() hover = false b:SetAlpha(0.9) end)
	b:SetScript("OnClick", function()
		local item = b.item
		if not item or item.left <= 0 then return end -- redan på väg upp
		item.left = 0
		b.func()
	end)
	return b
end

local function BuildBox(parent)
	local host = { width = 440, height = 100 }
	-- Allt ovanför överkanten klipps bort, så att rutan kommer fram bakom menyraden.
	local clip = CreateFrame("Frame", nil, parent)
	host.clip = clip
	clip:SetClipsChildren(true)
	clip:Hide()
	local box = CreateFrame("Button", nil, clip)
	for _, t in ipairs(AB.Nine(box, "BACKGROUND", "spanel", 20 / 64, 18, 0, 1)) do t:SetVertexColor(0.13, 0.11, 0.24, 0.97) end
	for _, t in ipairs(AB.Nine(box, "BACKGROUND", "srim", 20 / 64, 18, 0, 2)) do t:SetVertexColor(0.95, 0.72, 0.25, 0.75) end
	local logo = AB.Tex(box, "ARTWORK", "icon")
	logo:SetSize(46, 46)
	logo:SetPoint("LEFT", 15, 0)
	-- Spelets egen ikon, med rundade hörn som i dockan.
	local icon = box:CreateTexture(nil, "ARTWORK")
	icon:SetSize(46, 46)
	icon:SetPoint("LEFT", 15, 0)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local mask = box:CreateMaskTexture()
	mask:SetTexture(AB.TEX .. "tile.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(icon)
	icon:AddMaskTexture(mask)

	local title, body = AB.Text(box, 18), AB.Text(box, 15)
	title:SetPoint("TOPLEFT", TEXT_X, -13)
	title:SetJustifyH("LEFT")
	title:SetTextColor(1, 0.79, 0.24)
	body:SetPoint("TOPLEFT", TEXT_X, -37)
	body:SetJustifyH("LEFT")
	body:SetSpacing(2)
	local buttons = { BuildButton(box), BuildButton(box) }
	for i, b in ipairs(buttons) do
		b:SetPoint("BOTTOMLEFT", TEXT_X + (i - 1) * 122, 13)
		b:SetAlpha(0.9)
	end

	local close = CreateFrame("Button", nil, box)
	close:SetSize(30, 30)
	close:SetPoint("TOPRIGHT", -4, -4)
	local cross = AB.Text(close, 16)
	cross:SetPoint("CENTER")
	cross:SetText("x")
	cross:SetAlpha(0.5)
	local function Over(on)
		hover = on
		cross:SetAlpha(on and 1 or 0.5)
	end
	local function Dismiss() if host.item then host.item.left = 0 end end
	for _, f in ipairs({ box, close }) do
		f:SetScript("OnEnter", function() Over(true) end)
		f:SetScript("OnLeave", function() Over(false) end)
	end
	box:SetScript("OnHide", function() Over(false) end)
	close:SetScript("OnClick", Dismiss)
	-- En inbjudan ska inte försvinna av ett klick bredvid knapparna.
	box:SetScript("OnClick", function() if host.item and not host.item.buttons then Dismiss() end end)

	function host.Place()
		local k = out * out * (3 - 2 * out) -- mjuk start och mjukt stopp
		box:SetPoint("TOP", clip, "TOP", 0, (host.height + 4) * (1 - k) - GAP * k)
	end

	function host.Set(item)
		host.item, host.text = item, Body(item)
		logo:SetShown(not item.icon)
		icon:SetShown(item.icon ~= nil)
		if item.icon then icon:SetTexture(AB.TEX .. item.icon .. ".tga") end
		title:SetText(item.title)
		body:SetText(host.text)
		body:SetWidth(host.width - TEXT_X - 18)
		for i, b in ipairs(buttons) do
			local def = item.buttons and item.buttons[i]
			b:SetShown(def ~= nil)
			if def then
				b.item, b.func = item, def.func
				b.text:SetText(def.text)
				AB.Paint(b.back, unpack(i == 1 and GREEN or GREY))
			end
		end
		host.height = math.max(80, 37 + body:GetStringHeight() + 15 + (item.buttons and 40 or 0))
		box:SetSize(host.width, host.height)
		clip:SetSize(host.width, host.height + GAP + 4)
		host.Place()
	end
	return host
end

local function Loose()
	if not loose then
		loose = BuildBox(UIParent)
		loose.clip:SetFrameStrata("DIALOG")
		loose.clip:SetPoint("TOP", UIParent, "TOP", 0, 0)
	end
	return loose
end

local function Tick(dt)
	local item = queue[1]
	if not item then
		ticker:Hide()
		return
	end
	local open = AB.IsOpen() and desk ~= nil
	if item.desktop and not open then
		-- Påminnelsen väntar på att GambaOS öppnas, men får inte hindra en inbjudan.
		if queue[2] then
			table.remove(queue, 1)
			queue[#queue + 1], out = item, 0
		end
		return
	end
	local host = open and desk or Loose()
	local other = desk
	if open then other = loose end
	if other and other.clip:IsShown() then other.clip:Hide() end
	if item.valid and not item.valid() then item.left = 0 end
	look = look - dt
	if host.item ~= item or look <= 0 and item.left > 0 and Body(item) ~= host.text then host.Set(item) end
	if look <= 0 then look = 0.3 end
	host.clip:Show()

	local up = item.left <= 0 or item.polite and queue[2] ~= nil -- påminnelsen lämnar plats åt en inbjudan
	if up then
		out = math.max(0, out - dt / UP)
	else
		out = math.min(1, out + dt / DOWN)
		if out == 1 and not hover then item.left = item.left - dt end
	end
	host.Place()
	if up and out == 0 then
		host.clip:Hide()
		table.remove(queue, 1)
		if item.left > 0 then queue[#queue + 1] = item end
	end
end

-- item: title, body (text eller funktion), time (sekunder), icon (egen bild, annars loggan),
-- buttons ({ { text, func }, ... }, högst två) och valid() (falskt = ta bort den).
function AB.Notify(item)
	item.left = item.time
	queue[#queue + 1] = item
	if not ticker then
		ticker = CreateFrame("Frame", nil, UIParent)
		ticker:SetScript("OnUpdate", function(_, dt) Tick(math.min(dt, 0.1)) end)
	end
	ticker:Show()
end

-- d är skrivbordet. Det anropar Layout och Tick.
function AB.BuildNotice(d)
	local notice, wait = {}, WAIT
	desk = BuildBox(d)
	desk.clip:SetFrameLevel(d:GetFrameLevel() + 230) -- framför alla fönster, dockan och mobilens ram

	function notice.Layout(phone, w)
		desk.width = phone and math.min(w - 24, 440) or 440
		AB.Move(desk.clip, "TOPRIGHT", d, "TOPRIGHT", -12, phone and -104 or -39)
		if desk.item then desk.Set(desk.item) end
	end

	function notice.Tick(dt)
		if not AB.db.notice then return end
		wait = wait - dt
		if wait > 0 then return end
		AB.db.notice, wait = nil, WAIT
		if AB.db.noReminder then return end
		AB.Notify(REMINDER)
	end
	return notice
end
