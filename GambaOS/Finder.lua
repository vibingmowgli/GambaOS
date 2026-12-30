-- Find Players: listan över alla med GambaOS som söker folk att spela med.
-- En annons är en vanlig, läsbar rad i chattkanalen GambaOS. Spelet kräver att sådana skickas
-- av ett klick, så Post, Remove och Ask får BARA anropas direkt från en knapptryckning.
-- Den som öppnar appen frågar kanalen, och alla som söker svarar hen direkt med en addon-whisper.
-- Medan appen är öppen frågas alla i listan om och om igen (PING, en addon-whisper som inte behöver
-- något klick). Den som loggat ut, slutat söka eller inte svarar försvinner av sig själv.
-- Den som söker minns vilka som har listan framme (viewers) och säger till dem direkt när något
-- ändras: platserna, att gruppen blev full, eller att hen loggar ut. Släpper spelet fram dolda
-- meddelanden i kanalen (live, provas vid inloggningen) når samma besked alla på en gång.
local _, AB = ...

local F = {}
AB.Finder = F

local PREFIX, TAG = "ABFind1", "[LFG] "
local ASK, GONE = TAG .. "Who wants to play?", TAG .. "Not looking anymore."
local ANSWER = 8 -- sekunder att svara innan någon försvinner ur listan
local PULSE, CHECK, MISSES = 1.1, 5, 2 -- sekunder mellan två PING, hur ofta samma person frågas (glesare när många är online), och missade svar innan hen försvinner
local LISTED = 3600 -- så länge står en annons kvar
local SEATS = 5

-- namn, ikon
F.GAMES = { { "Greedy Goblin", "gicon" }, { "Candy Slots", "cicon" }, { "Death Roll", "dicon" }, { "Gate of Scholomance", "sicon" }, { "Wailing Caverns", "vicon" }, { "Roulette", "ricon" }, { "Blackjack", "jicon" } }
F.MAX_NOTE = 80
F.notice = nil -- text till spelaren, till exempel om något gick fel

local entries = {} -- [namn] = { name, class, level, games = { [nr] = true }, spots, note, at (senast hörd), since (upplagd), asked, missed }
local talks = {} -- [namn] = { lines = { { text, mig } }, unread, class, asked, gone (loggat ut) }
local invited = {} -- [namn] = när
local answered = {} -- [namn] = när vi senast svarade
local posted -- när jag la upp min annons, eller nil
local lastAsk = -100
local pinged, wrote = {}, {} -- [namn] = när vi frågade automatiskt, och när jag själv skrev
local watching = false
local viewers = {} -- [namn] = när hen senast frågade mig, alltså har listan framme
local live, probed = false, -100 -- når dolda meddelanden kanalen, och när vi senast provade
local told -- det senaste jag berättat: annonsen, eller false när jag inte söker
local leaving = false -- på väg att logga ut

local function Changed() if F.OnChange then F.OnChange() end end
local function Say(text)
	F.notice = text
	Changed()
	C_Timer.After(8, function()
		if F.notice == text then
			F.notice = nil
			Changed()
		end
	end)
end

-- Tar bort sådant som kan ändra färg, lägga in länkar eller bryta rader.
local function Clean(text) return strtrim((text or ""):gsub("[|%c]", "")) end
local function Short(name) return Ambiguate(name, "none") end
local function Ignored(name) return C_FriendList and C_FriendList.IsIgnored and C_FriendList.IsIgnored(name) or false end
local function Secret(...)
	if not issecretvalue then return false end
	for i = 1, select("#", ...) do
		if issecretvalue((select(i, ...))) then return true end
	end
	return false
end

-- Min annons sparas per konto ("finder" är fönstrets plats): { games = { [nr] = true }, note }
function F.Mine()
	local mine = AB.db.finderPost or { games = {}, note = "" }
	AB.db.finderPost = mine
	for i in ipairs(F.GAMES) do
		if mine.games[i] == nil then mine.games[i] = true end -- nya spel är valda från början
	end
	return mine
end

function F.Spots() return math.max(0, SEATS - math.max(1, GetNumGroupMembers() or 0)) end
function F.Posted()
	if posted and GetTime() - posted > LISTED then posted, AB.db.finderPosted = nil, nil end
	return posted ~= nil
end

---------------------------------------------------------------------------
-- Annonsen som text, och tillbaka
---------------------------------------------------------------------------
local function Write()
	local mine, names = F.Mine(), {}
	for i, game in ipairs(F.GAMES) do
		if mine.games[i] then names[#names + 1] = game[1] end
	end
	local games = #names > 0 and #names < #F.GAMES and table.concat(names, ", ") or "Any game"
	return ("%s%s - %d spots - Lv %d - %s"):format(TAG, games, F.Spots(), UnitLevel("player") or 1, Clean(mine.note))
end

local function Read(text)
	local games, spots, level, note = text:match("^%[LFG%] (.-) %- (%d) spots %- Lv (%d+) %- ?(.*)$")
	spots, level = tonumber(spots), tonumber(level)
	if not spots or spots >= SEATS or level > 200 then return end
	local list = {}
	for i, game in ipairs(F.GAMES) do
		if games == "Any game" or games:find(game[1], 1, true) then list[i] = true end
	end
	if not next(list) then return end
	return { games = list, spots = spots, level = level, note = Clean(note) }
end

-- post: hen la upp sig nyss, annars är det ett svar på en fråga.
local function Heard(name, class, text, post)
	local entry = Read(text)
	if not entry or Ignored(name) then return end
	if entry.spots == 0 then
		entries[name] = nil
	else
		local old = entries[name]
		entry.name, entry.at, entry.asked, entry.missed = name, GetTime(), GetTime(), 0
		entry.since = not post and old and old.since or entry.at
		entry.class = RAID_CLASS_COLORS[class or ""] and class or nil
		entries[name] = entry
	end
	Changed()
end

---------------------------------------------------------------------------
-- Vilka som är kvar
---------------------------------------------------------------------------
-- Namn kan skrivas med bindestreck, mellanslag och olika stora bokstäver.
local function Key(name) return (name:lower():gsub("[%s%-']", "")) end

local function Offline(name)
	local key = Key(name)
	for _, all in ipairs({ entries, talks }) do
		for other in pairs(all) do
			if Key(other) == key then
				entries[other] = nil
				if talks[other] then talks[other].gone, talks[other].unread = true, 0 end
			end
		end
	end
	Changed()
end

local function Ping(name)
	local entry, talk, now = entries[name], talks[name], GetTime()
	if entry and entry.missed >= MISSES then
		entries[name] = nil
		Changed()
		return
	end
	local result = C_ChatInfo.SendAddonMessage(PREFIX, "PING", "WHISPER", name)
	local codes = Enum and Enum.SendAddonMessageResult
	if talk then talk.asked = now end
	if entry then entry.asked = now end
	if codes and codes.TargetOffline and result == codes.TargetOffline then
		Offline(name)
	elseif result == nil or result == true or result == 0 then
		pinged[name] = now
		if entry then entry.missed = entry.missed + 1 end -- nollas av svaret
	end
end

-- Den som det var längst sedan vi frågade.
local function Pulse()
	-- Så många kan ha listan framme samtidigt. Den som söker ska hinna svara alla.
	local pick, oldest = nil, GetTime() - math.max(CHECK, math.min(60, F.Online() or 0))
	for name, entry in pairs(entries) do
		if entry.asked <= oldest then pick, oldest = name, entry.asked end
	end
	for name, talk in pairs(talks) do
		if talk.unread > 0 and not entries[name] and (talk.asked or -100) <= oldest then pick, oldest = name, talk.asked or -100 end
	end
	if pick then Ping(pick) end
end

---------------------------------------------------------------------------
-- Besked utan klick
---------------------------------------------------------------------------
-- Texten är skriven av en spelare och ska då skickas "loggad", så att den går att anmäla.
local function Tell(text, name)
	local send = text ~= "GONE" and C_ChatInfo.SendAddonMessageLogged or C_ChatInfo.SendAddonMessage
	send(PREFIX, text, "WHISPER", name)
end
local function Hidden(text)
	local id = AB.ChannelId()
	if id == 0 then return end
	local send = text:sub(1, 3) == "AD;" and C_ChatInfo.SendAddonMessageLogged or C_ChatInfo.SendAddonMessage
	pcall(send, PREFIX, text, "CHANNEL", id) -- en klient som inte tillåter det kan svara med ett fel
end

-- Provar om dolda meddelanden kommer fram i kanalen: då hör vi oss själva.
local function Probe()
	if live or GetTime() - probed < 60 then return end
	probed = GetTime()
	Hidden("HI")
end

local function Ad() return select(2, UnitClass("player")) .. ";" .. Write() end

-- Berättar för alla som tittar om något ändrats sedan sist. Högst åtta whispers, resten märker det när de frågar.
local function Update()
	local now = F.Posted() and F.Spots() > 0 and Ad() or false
	if now == told or told == nil and not now then return end
	told = now
	if live then Hidden(now and "AD;" .. now or "GONE") end
	local count = 0
	for name, at in pairs(viewers) do
		if GetTime() - at > 90 then
			viewers[name] = nil
		elseif not live and count < 8 then
			count = count + 1
			Tell(now or "GONE", name)
		end
	end
end

---------------------------------------------------------------------------
-- Hur många som har GambaOS igång: antalet i den gemensamma kanalen, mig själv inräknad
---------------------------------------------------------------------------
local COUNT = 20 -- sekunder mellan två frågor
local online, lastCount, counting = nil, -100, false

-- nil när spelet inte säger något. Då visas ingen siffra alls.
function F.Online() return online end

-- Kanalens plats i spelets egen kanallista, och hur många som är där.
local function Display()
	if not (GetNumDisplayChannels and GetChannelDisplayInfo) then return end
	local total = GetNumDisplayChannels()
	if Secret(total) then return end
	for i = 1, total or 0 do
		local name, header, _, _, members = GetChannelDisplayInfo(i)
		if not Secret(name, header, members) and not header and type(name) == "string" and name:lower() == AB.NAME:lower() then
			return i, members
		end
	end
end

local function ReadOnline()
	local _, members = Display()
	-- Jag är själv med, så noll betyder att spelet inte har hämtat antalet än.
	members = type(members) == "number" and members > 0 and members or nil
	if members ~= online then
		online = members
		Changed()
	end
end

-- Spelet hämtar antalet när kanalen väljs i kanallistan. Spelarens eget val läggs tillbaka,
-- och har hen listan framme rörs den inte.
local function Count()
	if GetTime() - lastCount < COUNT then return end
	AB.ChannelId() -- går med igen om spelaren har lämnat kanalen
	lastCount = GetTime()
	ReadOnline()
	local index = Display()
	if not index or not SetSelectedDisplayChannel or ChannelFrame and ChannelFrame:IsShown() then return end
	local was = GetSelectedDisplayChannel and GetSelectedDisplayChannel()
	if Secret(was) then return end
	SetSelectedDisplayChannel(index)
	C_Timer.After(2, function()
		ReadOnline()
		if was and was > 0 and was ~= index and GetSelectedDisplayChannel() == index and not (ChannelFrame and ChannelFrame:IsShown()) then
			SetSelectedDisplayChannel(was)
		end
	end)
end

-- Någon kom eller gick: räkna om strax, men högst var femte sekund.
local function CountSoon()
	if counting or not watching then return end
	counting = true
	C_Timer.After(5, function()
		counting = false
		if watching then
			lastCount = -100
			Count()
		end
	end)
end

-- Anropas när appen visas. Slutar av sig själv när den stängs.
function F.Watch()
	if watching then return end
	watching = true
	-- Listan kan vara gammal: kolla alla direkt, och fråga efter nya om det går utan klick.
	for _, entry in pairs(entries) do entry.asked = math.min(entry.asked, GetTime() - 60) end
	if live then Hidden("ASK") else Probe() end
	local function Step()
		if not (F.Visible and F.Visible()) then
			watching = false
			return
		end
		Pulse()
		Count()
		C_Timer.After(PULSE, Step)
	end
	Step()
end

-- "No player named X is currently playing." på spelarens eget språk. Svarar med namnet.
local missing = ERR_CHAT_PLAYER_NOT_FOUND_S and "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0"):gsub("%%s", "(.+)") .. "$"
local function Missing(text) return missing and text and text:match(missing) end

local function Recent(list, name, limit)
	local key = Key(name)
	for other, at in pairs(list) do
		if Key(other) == key and GetTime() - at < (limit or 10) then return true end
	end
	return false
end

-- Raden ska inte synas i chatten när det var appen som frågade, bara när spelaren själv skrev.
local function Filter(_, _, text)
	if Secret(text) then return false end
	local name = Missing(text)
	return name ~= nil and Recent(pinged, name) and not Recent(wrote, name)
end
local addFilter = ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter or ChatFrame_AddMessageEventFilter
if addFilter then addFilter("CHAT_MSG_SYSTEM", Filter) end

---------------------------------------------------------------------------
-- Knappar: får bara anropas av ett klick
---------------------------------------------------------------------------
local function ToAll(text)
	if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
		Say("The game doesn't let addons chat right now. Try again later.")
		return false
	end
	local id = AB.ChannelId()
	if id == 0 then
		Say("Connecting. Try again in a few seconds.")
		return false
	end
	local send = C_ChatInfo.SendChatMessage or SendChatMessage
	send(text, "CHANNEL", nil, id)
	F.notice = nil
	return true
end

function F.Post()
	if F.Spots() == 0 then
		Say("Your party is full.")
	elseif ToAll(Write()) then
		posted, AB.db.finderPosted = GetTime(), time()
		Update()
		Changed()
	end
end

function F.Remove()
	posted, AB.db.finderPosted = nil, nil
	Update() -- når fram även om spelet stoppar raden i kanalen
	ToAll(GONE)
	Changed()
end

-- Frågar vilka som söker. De som inte svarar försvinner ur listan.
function F.Ask()
	local now = GetTime()
	if F.Asking() then return end
	-- De som redan syns frågas direkt, så att den som loggat ut försvinner på en gång.
	local count = 0
	for name, entry in pairs(entries) do
		if count < 6 and now - entry.asked > 2 then
			count = count + 1
			Ping(name)
		end
	end
	if not ToAll(ASK) then return end
	lastAsk = now
	Changed()
	C_Timer.After(ANSWER, function()
		for name, entry in pairs(entries) do
			-- Den som svarade alldeles innan frågan svarar inte en gång till, och är alltså kvar.
			if entry.at < now - 5 then entries[name] = nil end
		end
		Changed()
	end)
end
function F.Asking() return GetTime() - lastAsk < ANSWER end

function F.Whisper(name, text)
	text = strtrim(text or "")
	if text == "" then return false end
	local send = C_ChatInfo.SendChatMessage or SendChatMessage
	wrote[name] = GetTime()
	F.Talk(name) -- så att raden visas när spelet bekräftar den
	send(text, "WHISPER", nil, name)
	return true
end

function F.Invite(name)
	if F.InviteState(name) ~= "Invite" then return end
	C_PartyInfo.InviteUnit(name)
	invited[name] = GetTime()
	Changed()
	C_Timer.After(30.1, Changed)
end

---------------------------------------------------------------------------
-- Det som syns
---------------------------------------------------------------------------
local function InParty(name)
	for i = 1, 4 do
		if UnitExists("party" .. i) and GetUnitName("party" .. i, true) == name then return true end
	end
	return false
end

-- "Invite" när det går att bjuda in, annars varför inte.
function F.InviteState(name)
	if InParty(name) then return "In party" end
	if IsInGroup() and not UnitIsGroupLeader("player") then return "Not leader" end
	if F.Spots() == 0 then return "Full" end
	if invited[name] and GetTime() - invited[name] < 30 then return "Invited" end
	return "Invite"
end

function F.Talk(name)
	talks[name] = talks[name] or { lines = {}, unread = 0 }
	return talks[name]
end

function F.Unread()
	local n = 0
	for _, talk in pairs(talks) do n = n + talk.unread end
	return n
end

-- Först de som skrivit till mig. Den som inte söker syns bara medan hen har en oläst whisper.
function F.List()
	local list = {}
	for name, entry in pairs(entries) do list[#list + 1] = { name = name, entry = entry, talk = talks[name] } end
	for name, talk in pairs(talks) do
		if not entries[name] and talk.unread > 0 and not talk.gone then list[#list + 1] = { name = name, talk = talk } end
	end
	table.sort(list, function(a, b)
		local ua, ub = a.talk and a.talk.unread > 0 or false, b.talk and b.talk.unread > 0 or false
		if ua ~= ub then return ua end
		if (a.entry == nil) ~= (b.entry == nil) then return a.entry ~= nil end
		return a.name < b.name
	end)
	return list
end

---------------------------------------------------------------------------
-- Händelser
---------------------------------------------------------------------------
C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)

local function Answer(name)
	viewers[name] = GetTime()
	if not F.Posted() or F.Spots() == 0 or GetTime() - (answered[name] or -100) < 1.5 then return end
	answered[name] = GetTime()
	C_Timer.After(math.random() * 0.6, function()
		if F.Posted() and F.Spots() > 0 then Tell(Ad(), name) end
	end)
end

-- Chat.lua lämnar hit kanalens rader. Svarar sant om raden hörde till appen.
function F.OnChannel(text, sender, guid)
	if text:sub(1, #TAG) ~= TAG then return false end
	local name = Short(sender)
	if guid == UnitGUID("player") or name == UnitName("player") then return true end
	if talks[name] then talks[name].gone = nil end
	if text == ASK then
		Answer(sender)
	elseif text == GONE then
		entries[name] = nil
		Changed()
	else
		Heard(name, guid and guid ~= "" and select(2, GetPlayerInfoByGUID(guid)) or nil, text, true)
	end
	return true
end

-- Whisper visas i appen om jag söker folk, eller redan pratar med personen här.
local function OnWhisper(text, player, guid, mine)
	if AB.IsInvite(text) then return end
	local name = Short(player)
	if not talks[name] and (mine or not F.Posted() and not entries[name]) then return end
	local talk = F.Talk(name)
	talk.gone = nil
	talk.lines[#talk.lines + 1] = { text, mine }
	if #talk.lines > 100 then table.remove(talk.lines, 1) end
	if not mine then
		if guid and guid ~= "" then talk.class = select(2, GetPlayerInfoByGUID(guid)) end
		if not (F.Reading and F.Reading(name)) then talk.unread = talk.unread + 1 end
	end
	if F.OnLine then F.OnLine(name, text, mine) end
	Changed()
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "CHAT_MSG_ADDON", "CHAT_MSG_ADDON_LOGGED", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_SYSTEM", "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE", "CHANNEL_COUNT_UPDATE", "CHANNEL_ROSTER_UPDATE", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "PLAYER_CAMPING", "PLAYER_QUITING", "LOGOUT_CANCEL", "PLAYER_LOGOUT" }) do
	events:RegisterEvent(event)
end
-- Utloggning på ett värdshus är omedelbar och ger ingen nedräkning, så knapparna följs också.
for _, name in ipairs({ "Logout", "Quit", "ForceQuit" }) do
	if hooksecurefunc and type(_G[name]) == "function" then hooksecurefunc(name, function() leaving = true end) end
end

-- /reload: annonsen gäller fortfarande. Säg till dem som tittade, för de kan ha strukit mig under tiden.
local function Restore()
	local at, seen = AB.db.finderPosted, AB.db.finderViewers
	AB.db.finderViewers = nil
	if not at or time() - at > LISTED then return end
	posted = GetTime() - (time() - at)
	for _, name in ipairs(seen or {}) do viewers[name] = GetTime() end
	Changed()
	C_Timer.After(3, Update)
end

events:SetScript("OnEvent", function(_, event, a, b, channel, sender, ...)
	if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_LEVEL_UP" then
		C_Timer.After(0.5, Update) -- flera ändringar brukar komma på en gång
		Changed()
	elseif event == "PLAYER_ENTERING_WORLD" then
		leaving = false
		if a then AB.db.finderPosted, AB.db.finderViewers = nil, nil elseif b then Restore() end
		C_Timer.After(8, Probe)
	elseif event == "PLAYER_CAMPING" or event == "PLAYER_QUITING" then
		leaving = true
	elseif event == "LOGOUT_CANCEL" then
		leaving = false
	elseif event == "PLAYER_LOGOUT" then -- kommer även vid /reload
		if leaving then
			posted, AB.db.finderPosted = nil, nil
			Update()
		elseif posted then
			local list = {}
			for name, at in pairs(viewers) do if GetTime() - at < 90 and #list < 8 then list[#list + 1] = name end end
			AB.db.finderViewers = list
		end
	elseif event == "CHAT_MSG_SYSTEM" then
		local name = not Secret(a) and Missing(a)
		if name then Offline(name) end
	elseif event == "CHANNEL_COUNT_UPDATE" or event == "CHANNEL_ROSTER_UPDATE" then
		if watching then ReadOnline() end
	elseif event == "CHAT_MSG_CHANNEL_JOIN" or event == "CHAT_MSG_CHANNEL_LEAVE" then
		-- Den som loggar ut lämnar också kanalen.
		local base = select(5, ...)
		if Secret(b, base) or not b or type(base) ~= "string" or base:lower() ~= AB.NAME:lower() then return end
		CountSoon()
		if event == "CHAT_MSG_CHANNEL_LEAVE" and entries[Short(b)] then
			entries[Short(b)] = nil
			Changed()
		end
	elseif event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM" then
		local guid = select(8, ...)
		if not Secret(a, b, guid) then OnWhisper(a, b, guid, event == "CHAT_MSG_WHISPER_INFORM") end
	elseif not Secret(a, b, channel, sender) and a == PREFIX and channel == "CHANNEL" then
		local first = not live
		live = true
		local name = Short(sender)
		if first then
			told = nil
			Update()
			if watching then Hidden("ASK") end
		end
		if name == UnitName("player") then return end
		if b == "ASK" then
			Answer(sender)
		elseif b == "GONE" then
			if entries[name] then
				entries[name] = nil
				Changed()
			end
		else
			local class, text = b:match("^AD;(%u+);(.+)$")
			if class then Heard(name, class, text, entries[name] == nil) end
		end
	elseif not Secret(a, b, channel, sender) and a == PREFIX and channel == "WHISPER" then
		if b == "PING" then
			if F.Posted() and F.Spots() > 0 then Answer(sender) else Tell("GONE", sender) end
			return
		elseif b == "GONE" then
			if entries[Short(sender)] then
				entries[Short(sender)] = nil
				Changed()
			end
			return
		end
		local class, text = b:match("^(%u+);(.+)$")
		-- Bara från den jag nyss frågat, eller redan har i listan.
		if class and (GetTime() - lastAsk < 90 or entries[Short(sender)] or Recent(pinged, Short(sender), 90)) then Heard(Short(sender), class, text) end
	end
end)
