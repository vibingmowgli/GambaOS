-- Känner av vilka i gruppen som har GambaOS.
-- "HELLO" frågar gruppen, "HERE" svarar. Båda innehåller avsändarens GUID,
-- så att vi slipper tolka namn och realm.
local _, AB = ...

local PREFIX = "GambaOS" -- syns aldrig. Byts det slutar äldre versioner att hittas
local PROTOCOL = 3 -- höjs när spelen inte längre går ihop med äldre versioner
local WAIT, TRIES = 3, 3 -- så många sekunder väntar vi på svar, och så många gånger frågar vi innan någon räknas som "saknar addonet"
local INVITE = "Hey! I'm using " .. AB.NAME .. ", a laptop and phone addon for WoW. Install it so we can play together!"
local UPDATE = "Hey! There is a new version of " .. AB.NAME .. ". Update it so we can play together!"

local has = {} -- [guid] = protokollet som hen svarat med
local asked = {} -- [guid] = { när vi senast frågade, antal frågor }
local whispered = {} -- [guid] = när vi senast skickade whisper
local lastHello = -100
local helloQueued, forceHello, replyQueued
local failed = 0 -- frågor i rad som spelet har stoppat

-- Skickar till partyt. Returnerar false om spelet stoppade meddelandet.
function AB.SendGroup(prefix, text)
	if not IsInGroup() then return false end
	local channel = IsInGroup(LE_PARTY_CATEGORY_INSTANCE or 2) and "INSTANCE_CHAT" or IsInRaid() and "RAID" or "PARTY"
	local result = C_ChatInfo.SendAddonMessage(prefix, text, channel)
	-- Äldre klienter svarar true, nyare 0, när det gick bra.
	return result == nil or result == true or result == 0
end

-- Hör hela gruppen den kanalen? I en raid når partykanalen bara några, och då kunde någon säga olika saker till olika spelare.
function AB.Heard(channel)
	if channel == "PARTY" then return not IsInRaid() and not IsInGroup(LE_PARTY_CATEGORY_INSTANCE or 2) end
	return channel == "RAID" or channel == "INSTANCE_CHAT"
end

-- Alla andra i gruppen, som enheter. I en raid är det hela raiden.
function AB.Others()
	local list, raid = {}, IsInRaid()
	for i = 1, raid and 40 or 4 do
		local unit = (raid and "raid" or "party") .. i
		if UnitExists(unit) and not UnitIsUnit(unit, "player") then list[#list + 1] = unit end
	end
	return list
end

-- Var i gruppen en spelare finns, eller nil.
function AB.UnitFor(guid)
	if guid == UnitGUID("player") then return "player" end
	for i = 1, 4 do
		if UnitGUID("party" .. i) == guid then return "party" .. i end
	end
	if not guid or not IsInRaid() then return nil end
	for i = 1, 40 do
		if UnitGUID("raid" .. i) == guid then return "raid" .. i end
	end
end

-- Utkorg för spelen. Läget skickas alltid i sin helhet, så om spelet bromsar
-- meddelandena räcker det att skicka det senaste av varje sort, i given ordning.
function AB.Outbox(prefix, order)
	local outbox, waiting, tries = {}, false, 0
	local function Flush()
		waiting = false
		for _, kind in ipairs(order) do
			if outbox[kind] then
				if AB.SendGroup(prefix, outbox[kind]) then
					outbox[kind], tries = nil, 0
				elseif not IsInGroup() or tries >= 20 then
					outbox, tries = {}, 0
					return
				else
					waiting, tries = true, tries + 1
					C_Timer.After(1, Flush)
					return
				end
			end
		end
	end
	return function(kind, ...)
		outbox[kind] = strjoin(";", kind, ...)
		if not waiting then Flush() end
	end
end

local function Send(kind)
	return AB.SendGroup(PREFIX, kind .. " " .. PROTOCOL .. " " .. UnitGUID("player"))
end

-- De i gruppen som är online, inte har svarat och ska få en fråga till.
local function Unanswered()
	local new = {}
	for _, unit in ipairs(AB.Others()) do
		local guid = UnitGUID(unit)
		if guid then
			if not UnitIsConnected(unit) then
				has[guid], asked[guid] = nil, nil -- fråga på nytt när hen är tillbaka
			elseif not has[guid] and (not asked[guid] or asked[guid][2] < TRIES) then
				new[#new + 1] = guid
			end
		end
	end
	return new
end

local function Hello()
	local force = forceHello
	helloQueued, forceHello = nil, nil
	local new = Unanswered()
	if #new == 0 and not force then return end
	if not Send("HELLO") then
		-- Spelet bromsade frågan. Försök igen, annars ser alla ut att sakna addonet.
		failed = failed + 1
		if IsInGroup() and failed < 20 then AB.QueueHello(force) end
		return
	end
	failed, lastHello = 0, GetTime()
	for _, guid in ipairs(new) do asked[guid] = { lastHello, (asked[guid] and asked[guid][2] or 0) + 1 } end
	if #new == 0 then return end
	C_Timer.After(WAIT, function()
		AB.QueueHello()
		AB.RefreshParty()
	end)
end

function AB.QueueHello(force)
	forceHello = forceHello or force
	if helloQueued then return end
	helloQueued = true
	C_Timer.After(1.5, Hello) -- samlar ihop flera händelser till en fråga
end

-- Frågar igen, men inte oftare än var tionde sekund.
function AB.CheckAddons()
	if GetTime() - lastHello > 10 then AB.QueueHello(true) end
end

-- Ett spelmeddelande från någon bevisar att hen har samma version, även om svaret på frågan kom bort.
function AB.Seen(guid)
	if not guid or guid == UnitGUID("player") or has[guid] == PROTOCOL or not AB.UnitFor(guid) then return end
	has[guid] = PROTOCOL
	AB.RefreshParty()
end

-- "yes", "no", "old" (hen har en äldre version), "new" (hen har en nyare) eller nil när vi inte vet än.
function AB.AddonStatus(unit, guid)
	if not guid or not UnitIsPlayer(unit) then return nil end
	if unit == "player" or has[guid] == PROTOCOL then return "yes" end
	if has[guid] then return has[guid] < PROTOCOL and "old" or "new" end
	local a = asked[guid]
	if not UnitIsConnected(unit) or not a or a[2] < TRIES then return nil end
	return GetTime() - a[1] >= WAIT and "no" or nil
end

function AB.WhisperedRecently(guid)
	return whispered[guid] ~= nil and GetTime() - whispered[guid] < 60
end

-- Sådana whispers är inget samtal och ska inte synas i Find Players.
function AB.IsInvite(text) return text == INVITE or text == UPDATE end

function AB.WhisperText(guid) return has[guid] and UPDATE or INVITE end

-- Körs bara när spelaren själv klickar på rutan.
function AB.WhisperInvite(unit, guid)
	if AB.WhisperedRecently(guid) or UnitGUID(unit) ~= guid then return end
	local target = GetUnitName(unit, true)
	if not target then return end
	local send = C_ChatInfo.SendChatMessage or SendChatMessage
	send(AB.WhisperText(guid), "WHISPER", nil, target)
	whispered[guid] = GetTime()
end

C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)

local events = CreateFrame("Frame")
events:RegisterEvent("CHAT_MSG_ADDON")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("UNIT_CONNECTION")
events:SetScript("OnEvent", function(_, event, prefix, text)
	if event ~= "CHAT_MSG_ADDON" then
		failed = 0
		AB.QueueHello(event == "PLAYER_ENTERING_WORLD") -- berätta alltid att vi är här
		return
	end
	if issecretvalue and (issecretvalue(prefix) or issecretvalue(text)) then return end
	if prefix ~= PREFIX then return end
	local kind, version, guid = strsplit(" ", text)
	if not guid or guid == UnitGUID("player") then return end
	has[guid] = tonumber(version) or 1
	if kind == "HELLO" and not replyQueued then
		replyQueued = true
		local tries = 0
		local function Reply()
			tries = tries + 1
			if not Send("HERE") and IsInGroup() and tries < 10 then
				C_Timer.After(1, Reply)
			else
				replyQueued = nil
			end
		end
		C_Timer.After(0.3 + math.random() * (IsInRaid() and 5 or 1), Reply) -- en hel raid ska inte svara samtidigt
	end
	AB.RefreshParty()
end)
