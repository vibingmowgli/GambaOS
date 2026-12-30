-- Chat: flikarna Party och Everyone.
-- Party är spelets vanliga partychatt. Everyone är en egen chattkanal som
-- alla med GambaOS går med i. Spelet kräver att kanalmeddelanden skickas
-- av en knapptryckning, så Send får bara anropas från Enter i skrivfältet.
local _, AB = ...

local CHANNEL = AB.NAME
local MAX_LINES = 200
local LABELS = { party = "Party", all = "Everyone" }

local history = { party = {}, all = {} }
local unread = { party = 0, all = 0 }
local win, body, input, placeholder, inputBox
local tabs = {}
local current = "party"
local warned = false

local function InstanceGroup() return IsInGroup(LE_PARTY_CATEGORY_INSTANCE or 2) end

local function UpdateTabs()
	for key, tab in pairs(tabs) do
		local n = unread[key]
		tab.text:SetText(n > 0 and LABELS[key] .. " (" .. n .. ")" or LABELS[key])
		if key == current then
			AB.Paint(tab.bg, 0.3, 0.28, 0.48)
		else
			AB.Paint(tab.bg, 0.15, 0.14, 0.24)
		end
	end
	if placeholder then
		if current == "all" then
			placeholder:SetText("Message everyone")
		else
			placeholder:SetText(IsInGroup() and "Message your party" or "You're not in a party")
		end
		placeholder:SetShown(input:GetText() == "" and not input:HasFocus())
	end
	AB.SetBadge("Chat", unread.party + unread.all)
end

local function Add(key, text, r, g, b, quiet)
	local list = history[key]
	list[#list + 1] = { text, r, g, b }
	if #list > MAX_LINES then table.remove(list, 1) end
	local visible = win and win:IsVisible() and key == current
	if key == current and body then body:AddMessage(text, r, g, b) end
	if not visible and not quiet then unread[key] = unread[key] + 1 end
	UpdateTabs()
end

local function Notice(key, text) Add(key, text, 0.68, 0.68, 0.76, true) end

local function Join()
	if (GetChannelName(CHANNEL) or 0) == 0 then JoinTemporaryChannel(CHANNEL) end
end

-- Kanalens nummer, eller 0 medan vi går med. Find Players använder samma kanal.
function AB.ChannelId()
	Join()
	return GetChannelName(CHANNEL) or 0
end

-- Returnerar true när texten är skickad.
local function Send(text)
	if text:sub(1, 1) == "/" then
		Notice(current, "Commands don't work here. Use the normal chat for those.")
		return false
	end
	if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
		Notice(current, "The game doesn't let addons chat right now. Try again later.")
		return false
	end
	local send = C_ChatInfo.SendChatMessage or SendChatMessage
	if current == "party" then
		if not IsInGroup() then
			Notice("party", "You're not in a party.")
			return false
		end
		send(text, InstanceGroup() and "INSTANCE_CHAT" or "PARTY")
		return true
	end
	local id = GetChannelName(CHANNEL) or 0
	if id == 0 then
		Join()
		Notice("all", "Connecting. Try again in a few seconds.")
		return false
	end
	send(text, "CHANNEL", nil, id)
	return true
end

local function SelectTab(key)
	current = key
	AB.db.chatTab = key
	unread[key] = 0
	body:Clear()
	for _, line in ipairs(history[key]) do body:AddMessage(line[1], line[2], line[3], line[4]) end
	UpdateTabs()
end

local function BuildTab(key)
	local tab = CreateFrame("Button", nil, win)
	tab.bg = AB.Nine(tab, "BACKGROUND", "tile", 40 / 128, 14)
	tab.text = AB.Text(tab, 16)
	tab.text:SetPoint("CENTER")
	tab:SetScript("OnClick", function()
		win.Focus()
		SelectTab(key)
	end)
	tabs[key] = tab
end

local function Layout(w, h, head, compact, phone)
	local pad = compact and 12 or 20
	local tabW = (w - pad * 2 - 8) / 2
	for i, key in ipairs({ "party", "all" }) do
		tabs[key]:SetSize(tabW, 32)
		AB.Move(tabs[key], "TOPLEFT", pad + (i - 1) * (tabW + 8), -head + 4)
		AB.Font(tabs[key].text, compact and 14 or 16)
	end
	local size = compact and 14 or 17
	AB.Font(body, size)
	body:ClearAllPoints()
	body:SetPoint("TOPLEFT", pad + 4, -head - 40)
	body:SetPoint("BOTTOMRIGHT", -pad - 4, 64)
	-- På datorn behöver hörnet plats för storleksprickarna.
	inputBox:ClearAllPoints()
	inputBox:SetPoint("BOTTOMLEFT", pad, 14)
	inputBox:SetPoint("BOTTOMRIGHT", phone and -pad or -36, 14)
	inputBox:SetHeight(40)
	AB.Font(input, size)
	AB.Font(placeholder, size)
end

local function BuildInput()
	inputBox = CreateFrame("Frame", nil, win)
	local bg = AB.Nine(inputBox, "BACKGROUND", "tile", 40 / 128, 16)
	AB.Paint(bg, 0.15, 0.14, 0.24)
	input = CreateFrame("EditBox", nil, inputBox)
	input:SetPoint("TOPLEFT", 14, 0)
	input:SetPoint("BOTTOMRIGHT", -14, 0)
	input:SetAutoFocus(false)
	input:SetMultiLine(false)
	input:SetMaxBytes(255) -- spelets gräns för ett meddelande
	AB.Font(input, 17)
	input:SetTextColor(0.94, 0.94, 0.97)
	placeholder = AB.Text(inputBox, 17)
	placeholder:SetPoint("LEFT", 14, 0)
	placeholder:SetTextColor(0.55, 0.55, 0.64)

	input:SetScript("OnEditFocusGained", function()
		win.Focus()
		AB.Paint(bg, 0.21, 0.2, 0.33)
		UpdateTabs()
	end)
	input:SetScript("OnEditFocusLost", function()
		AB.Paint(bg, 0.15, 0.14, 0.24)
		UpdateTabs()
	end)
	input:SetScript("OnEscapePressed", function() input:ClearFocus() end)
	input:SetScript("OnEnterPressed", function()
		local text = strtrim(input:GetText())
		if text == "" or Send(text) then
			input:SetText("")
			input:ClearFocus() -- så att du kan röra dig direkt igen
		end
	end)
end

function AB.BuildChat(d)
	win = AB.Window(d, {
		key = "chat", title = "Chat",
		x = 20, y = 139, w = 370, h = 572,
		minW = 300, maxW = 1000, maxH = 800, phoneH = 720,
		MinH = function() return 260 end,
		Layout = Layout,
		Refresh = function() win.Apply() end,
		OnShow = function()
			Join()
			unread[current] = 0
			UpdateTabs()
		end,
	})
	BuildTab("party")
	BuildTab("all")

	body = CreateFrame("ScrollingMessageFrame", nil, win)
	AB.Font(body, 17)
	body:SetJustifyH("LEFT")
	body:SetFading(false)
	body:SetMaxLines(MAX_LINES)
	body:SetSpacing(4)
	body:SetIndentedWordWrap(true)
	body:SetHyperlinksEnabled(true)
	body:EnableMouse(true)
	body:EnableMouseWheel(true)
	body:SetScript("OnMouseWheel", function(_, delta)
		for _ = 1, 3 do
			if delta > 0 then body:ScrollUp() else body:ScrollDown() end
		end
	end)
	-- Klick på ett namn: whisper. Högerklick: spelets meny (ignorera, rapportera).
	body:SetScript("OnHyperlinkClick", function(_, link, text, button) SetItemRef(link, text, button) end)
	win.AddDrag(body)

	BuildInput()
	SelectTab(LABELS[AB.db.chatTab] and AB.db.chatTab or "party")
	return win
end

function AB.ToggleChat() win.Toggle() end

local EVENTS = {
	CHAT_MSG_PARTY = "party",
	CHAT_MSG_PARTY_LEADER = "party",
	CHAT_MSG_INSTANCE_CHAT = "party",
	CHAT_MSG_INSTANCE_CHAT_LEADER = "party",
	CHAT_MSG_CHANNEL = "all",
}

local function Secret(...)
	if not issecretvalue then return false end
	for i = 1, select("#", ...) do
		if issecretvalue((select(i, ...))) then return true end
	end
	return false
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
for event in pairs(EVENTS) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, text, sender, _, _, _, _, _, _, channel, _, _, guid)
	local key = EVENTS[event]
	if event == "PLAYER_ENTERING_WORLD" then
		-- Vänta tills spelets egna kanaler har fått sina nummer.
		C_Timer.After(10, Join)
		return
	elseif not key then
		UpdateTabs()
		return
	end
	-- I vissa instanser döljer spelet chatten för addons.
	if Secret(text, sender, channel, guid) then
		if key == "party" and not warned then
			warned = true
			Notice("party", "The game hides messages from addons here. Use the normal chat.")
		end
		return
	end
	if key == "all" and strlower(channel or "") ~= strlower(CHANNEL) then return end
	if key == "all" and AB.Finder.OnChannel(text, sender, guid) then return end -- annonser visas i Find Players

	local class
	if guid and guid ~= "" then class = select(2, GetPlayerInfoByGUID(guid)) end
	local color = class and RAID_CLASS_COLORS[class]
	local r, g, b = 0.94, 0.94, 0.97
	if color then r, g, b = color.r, color.g, color.b end
	local name = ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, Ambiguate(sender, "none"))
	local line = "|cff77778a" .. date("%H:%M") .. "|r |Hplayer:" .. sender .. "|h" .. name .. "|h: " .. text
	Add(key, line, 0.94, 0.94, 0.97, guid == UnitGUID("player"))
end)
