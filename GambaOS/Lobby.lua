-- Lobbyn som spelen delar: partyledaren skapar och bjuder in med ett klick, de inbjudna går med själva.
-- Lobbyn (ROS) skickas alltid i sin helhet och upprepas, så ett tappat meddelande lagar sig självt.
-- Själva spelet räknar alla ut själva, se Fair.lua. Värden bestämmer bara i vilken ordning dragen kommer,
-- och läget (ST) som hen skickar är bara till för att den som missat något ska märka det.
-- Försvinner värden mitt i ett spel tar en annan spelare över: partyledaren först, sedan i bordets
-- ordning. Hen säger vilket läge hen har (TAKE), de andra skickar det hen missat, och spelet fortsätter därifrån.
-- Lobbyns term ökar vid varje byte. Är två värdar samtidigt gäller den högsta.
local _, AB = ...

local BEAT, LOST = 8, 45 -- så ofta upprepar värden läget, så länge väntar vi innan värden räknas som borta
local SILENT, AWAY, NEXT = 30, 2.5, 4 -- i ett spel: så länge får värden vara tyst eller frånkopplad, och så länge väntar nästa i kön
local GREEN = { 0.4, 0.9, 0.12 }
-- Läget för dem i partyt som inte sitter vid bordet.
local STATES = { r = "Not invited", v = "Other version", i = "Invited", c = "Contacting...", n = "Said no", u = "No answer", s = "Sitting out", o = "Offline", x = "No " .. AB.NAME }

local UnitFor = AB.UnitFor
local function Me() return UnitGUID("player") end
local function IsBot(id) return id:sub(1, 1) == "b" end

-- Partyledarens enhet, eller nil (ensam, eller en raid där ledaren är i en annan grupp).
local function Leader()
	if not IsInGroup() then return nil end
	for _, unit in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
		if UnitExists(unit) and UnitIsGroupLeader(unit) then return unit end
	end
end
-- Bara ledaren får skapa spel. Finns ingen ledare att fråga får vem som helst.
local function CanHost()
	local unit = Leader()
	return unit == nil or unit == "player"
end

-- Insatsen i klartext, så att alla vet vad de går med på.
function AB.BuyIn(room) return room.stake > 0 and " Buy in: " .. AB.DeathArt.Comma(room.stake) .. "g." or " No buy in, just for fun." end

-- o: app (namnet), icon (egen bild), prefix, bots (namn), seats (max antal), fields (spelets inställningar, tal
-- som skickas med lobbyn, t.ex. { "stake", "bank" }) och funktionerna
--   Refresh(), Visible(), Open() (visar spelets fönster)
--   Reset(closed)     läget försvinner. closed: även spelet, inte bara rundan
--   Message(text)     text i bandet
--   Receive(text)     nytt läge att visa
--   Plan(läge, efter) värden: ställ klockan för nästa drag. efter: direkt efter ett drag
--   Drop(plats)       platsen blev tom i lobbyn
--   Over()            sant när rundan är slut
-- och reglerna som Fair.lua behöver: Fresh, Step, Duty, Encode, Save, Load och ibland Out, Sealed och Left
--   Invited(vem, rum) text till den som är inbjuden
-- Lobbyn ger game och invite: { id, host, ids, wait, playing } plus inställningarna.
-- wait är { guid, läge } för dem i partyt som inte gått med. I meddelandet följer inbjudans nummer med,
-- så att en ny inbjudan gäller även för den som tackat nej till den förra.
AB.Lobbies = {} -- [appens namn] = lobbyn. Tournament startar sina matcher genom dem
function AB.Lobby(o)
	local L = { Me = Me, IsBot = IsBot, CanHost = CanHost, hooks = o }
	AB.Lobbies[o.app] = L
	local ended, was = {}, {} -- spel som stängts, och spel jag suttit i
	local num, no, shown = {}, {}, {} -- [spel] = senaste inbjudan, den jag tackat nej till, och den som visats som notis
	local heard, lastSync = 0, -100 -- när värden senast hördes av, och när vi senast frågade
	local watching, leaving = false, false
	local lost, passed, take -- när värden försvann, om hen lämnat över, och mitt pågående övertagande
	local raised -- när insatsen senast höjdes, enligt värden
	local Fair, Forged = AB.Fair, AB.Fair.Forged
	local Post = AB.Outbox(o.prefix, { "END", "PASS", "TAKE", "LEAVE", "SEEN", "DEC", "JOIN", "ROS", "ST", "ACT", "SYNC" })
	L.Post = Post

	local function Hosting() return L.game ~= nil and L.game.host == Me() end
	L.Hosting = Hosting

	local function Seat(id)
		for i, other in ipairs(L.game and L.game.ids or {}) do
			if other == id then return i end
		end
	end
	L.Seat = Seat

	local function Declined(id) return no[id] ~= nil and no[id] >= (num[id] or 0) end

	-- Jag har en värd igen, eller inget spel.
	local function Settle() lost, passed, take = nil, nil, nil end

	-- Omgången jag spelar i, eller nil.
	local function Run()
		local run = L.game and Fair.Run(L.game.id)
		if run and run.lobby == L and not run.dead then return run end
	end
	local function Live()
		local run = Run()
		return run and not run.over and run or nil
	end
	function L.Taking() return take ~= nil end

	local names = {}
	local function Name(id)
		if id == Me() then return "You" end
		if IsBot(id) then return L.game and AB.Tour.BotName(L.game.id, id) or o.bots[tonumber(id:sub(2))] or "Bot" end
		local unit = UnitFor(id)
		if unit then names[id] = UnitName(unit) end
		return names[id] or "Someone"
	end
	L.Name = Name

	-----------------------------------------------------------------------
	-- Värden
	-----------------------------------------------------------------------
	-- Partyt som inte sitter vid bordet, med läge. De som kan gå med först.
	local function Waiting()
		local game, can, ready, cannot = L.game, {}, {}, {}
		for _, p in ipairs(AB.Players()) do
			local id = p.guid
			if id and p.unit ~= "player" and not Seat(id) then
				local state
				if not p.online then
					state, game.reply[id], game.asked[id] = "o", nil, nil
				elseif not p.playing then
					state = "s"
				elseif p.addon == "no" then
					state = "x"
				elseif p.addon == "old" or p.addon == "new" then
					state = "v"
				elseif not game.invited[id] then
					state = "r"
				elseif game.reply[id] then
					state = game.reply[id]
				else
					if p.addon == "yes" then game.asked[id] = game.asked[id] or GetTime() end
					state = game.asked[id] and GetTime() - game.asked[id] > 15 and "u" or "c"
				end
				local list = (state == "i" or state == "c") and can or state == "r" and ready or cannot
				list[#list + 1] = { id, state, game.count[id] or 0 }
			end
		end
		for _, list in ipairs({ ready, cannot }) do
			for _, entry in ipairs(list) do can[#can + 1] = entry end
		end
		return can
	end

	-- Hur många som är inbjudna och fortfarande kan gå med.
	local function Open()
		local count = 0
		for _, entry in ipairs(L.game.wait) do
			if entry[2] == "i" or entry[2] == "c" then count = count + 1 end
		end
		return count
	end
	-- Bottar får inte ta platsen från någon i partyt som är inbjuden.
	function L.Full() return #L.game.ids + Open() >= o.seats end

	-- Skickar vilka som sitter vid bordet och hur det går för de andra.
	-- changed: bara om något ändrats, eller om det var länge sedan. Svarar om det skickades.
	local function PostRoster(changed)
		local game, wait = L.game, {}
		game.wait = game.playing and {} or Waiting()
		for i, entry in ipairs(game.wait) do wait[i] = entry[1] .. ":" .. entry[2] .. entry[3] end
		local parts = { game.id, game.host, game.playing and "p" or "l", table.concat(game.ids, ","), table.concat(wait, ",") }
		for _, field in ipairs(o.fields) do parts[#parts + 1] = game[field] end
		parts[#parts + 1] = game.term -- sist, så att äldre versioner inte märker den
		if (game.stake or 0) > (game.staked or 0) and game.sent then game.raised = GetTime() end
		game.staked = game.stake
		local text = table.concat(parts, ";")
		if changed and text == game.sent and GetTime() - game.sentAt < BEAT then return false end
		game.sent, game.sentAt = text, GetTime()
		Post("ROS", text)
		return true
	end
	L.PostRoster = PostRoster

	local function PostState()
		local run = L.game.playing and Run()
		if run and run.engine then Post("ST", L.game.id, o.Encode(run.engine)) end
	end

	function L.AddBot()
		if L.Full() then return end
		for i = 1, #o.bots do
			if not Seat("b" .. i) then
				L.game.ids[#L.game.ids + 1] = "b" .. i
				break
			end
		end
		PostRoster()
		o.Refresh()
	end

	-- En spelare försvinner: ur lobbyn direkt, i ett spel tar en bot över platsen när draget som pågår är klart.
	local function HostDrop(id)
		local game, seat, run = L.game, Seat(id), Run()
		if not seat or id == Me() or game.playing and run and run.over then return end
		if game.playing and run and run.ready then
			Fair.Drop(run, seat)
			return
		elseif not game.playing then
			table.remove(game.ids, seat)
			o.Drop(seat)
		else
			L.Unready(id)
			return
		end
		PostRoster()
		o.Refresh()
	end

	-----------------------------------------------------------------------
	-- Spelet, som alla räknar ut var för sig (Fair.lua)
	-----------------------------------------------------------------------
	-- Värden börjar en omgång. extra: fler tal som spelet behöver än o.fields.
	function L.Begin(extra)
		local game = L.game
		local wait = game.raised and game.raised + 2.5 - GetTime() or 0
		local people = false
		for _, id in ipairs(game.ids) do people = people or not IsBot(id) and id ~= Me() end
		if wait > 0 and people and not game.starting then
			-- Insatsen höjdes just. Alla ska hinna se den.
			game.starting = true
			o.Message("Starting...")
			o.Refresh()
			C_Timer.After(wait, function()
				game.starting = nil
				if L.game == game and not game.playing then L.Begin(extra) end
			end)
			return
		elseif game.starting then
			return
		end
		game.playing = true
		local values = {}
		for i, field in ipairs(o.fields) do values[i] = game[field] end
		for _, value in ipairs(extra or {}) do values[#values + 1] = value end
		game.extra = extra
		o.Reset(false)
		o.Message("Shuffling...")
		PostRoster()
		Fair.Begin(L, o.app, values)
		o.Refresh()
	end

	-- Någon svarade inte när spelet skulle börja. En bot tar platsen, och vi börjar om.
	function L.Unready(id)
		local seat = Seat(id)
		for i = 1, #o.bots do
			if seat and not Seat("b" .. i) then
				L.game.ids[seat] = "b" .. i
				break
			end
		end
		L.Begin(L.game.extra)
	end

	-- Värden vill börja. Gäller den insats jag sett och haft tid att säga nej till? Svarar om det går bra.
	function L.Agree(ids, params)
		local game = L.game
		for i, field in ipairs(o.fields) do
			local value = tonumber(params[i])
			if not value then return false end
			if field == "stake" and (value > game.stake or raised and GetTime() - raised < 1) then return false end
			game[field] = value
		end
		game.ids, game.playing = { unpack(ids) }, true
		o.Reset(false)
		o.Message("Shuffling...")
		o.Refresh()
		return true
	end

	-- Ett drag är klart. still: inget som syns har ändrats.
	function L.Moved(text, still)
		if not still then o.Receive(text) end
		if not L.game then return end
		if Hosting() then
			Post("ST", L.game.id, text)
			if still then PostRoster(true) end
		end
		if still then o.Refresh() end
	end

	-- Mitt val. secret: en del som de andra inte får se förrän alla valt. n: läget valet gäller, om det spelar roll.
	function L.Play(act, arg, secret, n)
		local run = Live()
		local mine = Seat(Me())
		if not run or not mine then return end
		arg = Fair.Choose(run, act, arg or "", secret)
		if Hosting() then Fair.Move(run, mine, act, arg, n) else Post("ACT", L.game.id, Me(), n or "", act, arg) end
	end
	-- Värden: en bot, eller någon som inte hinner. Plats 0: alla som inte valt.
	function L.Auto(seat)
		local run = Live()
		return run ~= nil and Hosting() and Fair.Auto(run, seat)
	end
	-- Värden: spelaren är borta, och ska inte vara med längre.
	function L.Gone(seat) HostDrop(L.game.ids[seat]) end
	function L.Now() local run = Run() return run and run.n or 0 end -- lägets nummer

	-- Bara de som värden klickar på blir inbjudna.
	local function Invite(id)
		local game = L.game
		if not Hosting() or game.playing or Seat(id) then return end
		game.invited[id], game.count[id] = true, (game.count[id] or 0) + 1
		game.reply[id], game.asked[id] = nil, nil
		PostRoster()
		o.Refresh()
	end

	-- Tar bort en spelare eller bot ur lobbyn, eller drar tillbaka en inbjudan.
	local function Remove(id)
		local game = L.game
		if not Hosting() or game.playing or id == Me() then return end
		game.invited[id], game.reply[id], game.asked[id] = nil, nil, nil
		if Seat(id) then
			HostDrop(id)
		else
			PostRoster()
			o.Refresh()
		end
	end

	-- final: spelet är borta för gott, annars kan det komma tillbaka när värden hörs igen.
	local function CloseGame(text, final)
		if L.game and final then ended[L.game.id] = true end
		if L.game and Live() then Fair.Leave(L.game.id) end -- följer med på håll, så att jag vet vem som vann
		L.game = nil
		Settle()
		o.Reset(true)
		o.Message(text or "")
		o.Refresh()
	end

	-- Skyddet stoppade spelet, eller så tog en bot min plats.
	function L.Stop(id, text)
		if L.game and L.game.id == id then CloseGame(text, true) end
	end

	-- Värden stämmer av bordet mot partyt.
	local function Check()
		local game = L.game
		if not game.playing and not CanHost() then
			Post("END", game.id)
			CloseGame("You're not the party leader anymore.", true)
			return
		end
		-- Försvann flera på en gång är det jag som lämnat partyt, och då spelar de vidare utan mig.
		if IsInGroup() then
			game.others, game.alone = GetNumGroupMembers() - 1, nil
		elseif game.playing and (game.others or 0) > 1 then
			game.alone = game.alone or GetTime() -- partyt kan vara tomt en kort stund under laddning
			if GetTime() - game.alone >= AWAY then CloseGame("You left the party.") end
			return
		end
		for i = #game.ids, 1, -1 do
			local id = game.ids[i]
			local unit = not IsBot(id) and UnitFor(id)
			if IsBot(id) or unit and (game.playing or UnitIsConnected(unit)) then
				game.gone[id] = nil
			else
				-- Partyt kan vara tomt en kort stund under laddning, så vänta lite.
				game.gone[id] = game.gone[id] or GetTime()
				if GetTime() - game.gone[id] >= 2.5 then HostDrop(id) end
			end
		end
		local again = GetTime() - (game.sentAt or 0) >= BEAT
		if PostRoster(true) and not game.playing then o.Refresh() end
		if again then PostState() end
	end

	local function Beat(id)
		if not Hosting() or L.game.id ~= id then return end
		Check()
		if not L.game then return end
		C_Timer.After(2, function() Beat(id) end)
	end

	-- settings: startvärden för o.fields.
	function L.New(settings)
		if not CanHost() then return end
		L.invite = nil
		o.Reset(true)
		o.Message("")
		local id = tostring(math.random(100000, 999999))
		local game = { id = id, host = Me(), ids = { Me() }, wait = {}, playing = false, term = 0,
			invited = {}, count = {}, reply = {}, asked = {}, gone = {} } -- vilka som är inbjudna och hur många gånger, vad de svarat, när de frågades och vilka som försvunnit
		for _, field in ipairs(o.fields) do game[field] = settings[field] end
		L.game = game
		AB.CheckAddons()
		Beat(id)
		o.Refresh()
	end

	-- En match i en turnering: bordet är redan bestämt och spelet börjar direkt.
	function L.Match(id, ids)
		if L.game then L.Quit() end
		L.invite = nil
		Settle()
		o.Reset(true)
		o.Message("")
		local game = { id = id, host = Me(), ids = ids, wait = {}, playing = true, term = 0,
			invited = {}, count = {}, reply = {}, asked = {}, gone = {} }
		for _, field in ipairs(o.fields) do game[field] = 0 end
		if game.start then game.start = 1000 end -- Death Roll
		if game.target then game.target = 100 end -- Greedy Goblin
		L.game = game
		o.Start()
		C_Timer.After(2, function() Beat(id) end)
	end

	-- Stänger bara hos mig. Matchen är slut, eller så ska en annan börja.
	function L.Quit(text)
		if L.game then CloseGame(text, true) end
	end

	-- Tillbaka till lobbyn med samma spelare, för att ändra något eller släppa in fler.
	function L.Back()
		L.game.playing = false
		L.game.raised = nil
		o.Reset(false)
		PostRoster()
		o.Refresh()
	end

	-----------------------------------------------------------------------
	-- Spelarens val
	-----------------------------------------------------------------------
	function L.Leave()
		local old = L.game
		if AB.Tour.Match(old.id) then
			if o.Over() then
				L.Quit()
				return
			end
			AB.Tour.Forfeit(old.id)
		end
		if Hosting() and old.playing and not o.Over() and L.Heirs()[1] then
			no[old.id] = 0
			Post("PASS", old.id, Me())
			CloseGame()
			return
		elseif Hosting() then
			Post("END", old.id)
			CloseGame(nil, true)
			return
		end
		no[old.id] = num[old.id] or 0
		Post("LEAVE", old.id, Me())
		CloseGame()
		-- Lobbyn finns kvar, så det går att ångra sig.
		if not old.playing then
			L.invite = old
			o.Refresh()
		end
	end

	-- Mitt i ett spel krävs två klick.
	local function ConfirmLeave()
		if leaving then
			leaving = false
			L.Leave()
			return
		end
		leaving = true
		C_Timer.After(3, function()
			leaving = false
			o.Refresh()
		end)
		o.Refresh()
	end

	-- Skickar igen tills värden svarar, men ger upp efter tre försök.
	local function Ask(id, tries)
		local invite = L.invite
		if not invite or invite.id ~= id or not invite.joining then return end
		if tries == 0 then
			invite.joining = nil
			o.Message("No answer from the host. Try again.")
			o.Refresh()
			return
		end
		Post("JOIN", id, Me())
		C_Timer.After(4, function() Ask(id, tries - 1) end)
	end

	local function Join()
		if not L.invite or L.invite.joining then return end
		no[L.invite.id] = nil
		L.invite.joining = true
		o.Message("")
		Ask(L.invite.id, 3)
		o.Refresh()
	end

	local function Decline()
		if not L.invite then return end
		local id = L.invite.id
		no[id] = num[id] or 0
		o.Message("")
		Post("DEC", id, Me(), num[id] or 0)
		o.Refresh()
	end

	-- Notisen som glider ned. Den försvinner när inbjudan inte gäller längre eller spelet syns.
	local function Announce(id, number)
		if AB.db.noInvites then return end -- raden i chatten och siffran på ikonen finns kvar
		AB.Notify({
			title = o.app, icon = o.icon, time = 20,
			body = function() return L.invite and o.Invited(Name(L.invite.host), L.invite) or "" end,
			valid = function()
				return L.Invited() and L.invite.id == id and num[id] == number and not L.invite.joining and not o.Visible()
			end,
			buttons = {
				{ text = "Join", func = function()
					Join()
					AB.Open()
					if AB.IsOpen() then o.Open() end
				end },
				{ text = "No thanks", func = Decline },
			},
		})
	end

	-----------------------------------------------------------------------
	-- Värdbyte
	-----------------------------------------------------------------------
	-- De som kan ta över efter värden, i tur och ordning.
	function L.Heirs()
		local list, unit = {}, Leader()
		local leader = unit and UnitGUID(unit)
		for _, id in ipairs(L.game.ids) do
			local at = not IsBot(id) and id ~= L.game.host and UnitFor(id)
			if at and UnitIsConnected(at) then
				if id == leader then table.insert(list, 1, id) else list[#list + 1] = id end
			end
		end
		return list
	end

	-- I chatten också, för bandets text byts så fort något händer i spelet.
	local function Dropped(id)
		if o.Over() or id == Me() then return end
		o.Message(Name(id) .. " dropped out.")
		AB.Print(Name(id) .. " dropped out of " .. o.app .. ". The game goes on!")
	end

	local function TakeOver()
		local game, old, left = L.game, L.game.host, passed == "left"
		game.host, game.term, game.raw = Me(), take.term, nil
		game.wait, game.invited, game.count, game.reply, game.asked, game.gone = {}, {}, {}, {}, {}, {}
		Settle()
		if not Fair.Take(L) then
			Post("END", game.id)
			CloseGame("The host left the game.", true)
			return
		end
		Dropped(old)
		if left then HostDrop(old) else PostRoster() end
		PostState()
		C_Timer.After(2, function() Beat(game.id) end)
		o.Refresh()
	end

	-- Är värden borta? Den första i kön tar över, nästa väntar lite ifall den första inte kan.
	local function Succeed()
		local game = L.game
		if not IsInGroup() then -- jag har lämnat partyt, eller så är det upplöst
			CloseGame("The host left the game.")
			return
		end
		local unit = UnitFor(game.host)
		if not passed and unit and UnitIsConnected(unit) and GetTime() - heard <= SILENT then
			lost = nil
			return
		end
		lost = lost or GetTime()
		if take then return end
		for i, id in ipairs(L.Heirs()) do
			if id == Me() and GetTime() - lost >= (passed and 0 or AWAY) + (i - 1) * NEXT then
				local mine = { term = game.term + 1 }
				take = mine
				Post("TAKE", game.id, Me(), L.Now())
				C_Timer.After(1.2, function()
					if take == mine and L.game and L.game.id == game.id and not Hosting() then TakeOver() end
				end)
			end
		end
	end

	-- Tystnar värden i en lobby stängs den här. Hörs hen igen kommer den tillbaka av sig själv.
	local Watch
	function Watch()
		if watching then return end
		watching = true
		C_Timer.After(1, function()
			watching = false
			if Hosting() or not (L.game or L.invite) then return end
			if L.game and L.game.playing then
				Succeed()
				if L.game then Watch() end
			elseif GetTime() - heard > LOST then
				L.invite = nil
				CloseGame("Lost contact with the host.")
			else
				Watch()
			end
		end)
	end

	-- Frågar partyt om det finns en lobby.
	function L.Sync()
		if Hosting() or not IsInGroup() or GetTime() - lastSync < 5 then return end
		lastSync = GetTime()
		Post("SYNC", Me())
	end

	-----------------------------------------------------------------------
	-- Mottagna meddelanden
	-----------------------------------------------------------------------
	local HANDLERS = {}
	-- Alla dessa säger vem de kommer från. Stämmer det inte med avsändaren är de förfalskade.
	local WHO = { SEEN = 2, DEC = 2, JOIN = 2, LEAVE = 2, PASS = 2, TAKE = 2, ACT = 2, ROS = 2, SYNC = 1 }

	-- En inbjuden har fått lobbyn på skärmen, eller tackat nej.
	local function Reply(id, guid, state, number)
		if not Hosting() or L.game.id ~= id or L.game.playing or Seat(guid) then return end
		if not L.game.invited[guid] or tonumber(number) ~= L.game.count[guid] then return end -- svar på en gammal inbjudan
		L.game.reply[guid] = state
		if PostRoster(true) then o.Refresh() end
	end
	function HANDLERS.SEEN(id, guid, number)
		AB.Seen(guid)
		Reply(id, guid, "i", number)
	end
	function HANDLERS.DEC(id, guid, number)
		AB.Seen(guid)
		Reply(id, guid, "n", number)
	end

	function HANDLERS.JOIN(id, guid)
		AB.Seen(guid)
		if not Hosting() or L.game.id ~= id then return end
		local game = L.game
		if not game.playing and game.invited[guid] and not Seat(guid) and UnitFor(guid) then
			-- Är det fullt lämnar en bot plats.
			if #game.ids >= o.seats then
				for i = #game.ids, 1, -1 do
					if IsBot(game.ids[i]) then HostDrop(game.ids[i]) break end
				end
			end
			if #game.ids < o.seats then
				game.ids[#game.ids + 1] = guid
				game.reply[guid] = "i"
			end
		end
		PostRoster()
		o.Refresh()
	end

	function HANDLERS.LEAVE(id, guid)
		AB.Seen(guid)
		if not Hosting() or L.game.id ~= id then return end
		L.game.reply[guid] = "n"
		HostDrop(guid)
	end

	function HANDLERS.END(id, _, sender)
		local room = L.game and L.game.id == id and L.game or L.invite and L.invite.id == id and L.invite
		if room and Forged(room.host, sender) then return end -- bara värden får stänga
		if L.game == room and room and not Hosting() and Live() then
			-- Mitt i ett spel går det inte att stänga för de andra. Hen har lämnat, och någon tar över.
			Fair.Left(id, room.host)
			passed = "left"
			Succeed()
			return
		end
		ended[id] = true
		if L.invite and L.invite.id == id then
			L.invite = nil
			o.Message("The host closed the game.")
			o.Refresh()
		elseif L.game and L.game.id == id and not Hosting() then
			CloseGame("The host closed the game.")
		end
	end

	function HANDLERS.ROS(...)
		local id, host, phase, list, wait = ...
		AB.Seen(host)
		if ended[id] or not wait or host == Me() or not UnitFor(host) then return end
		local term, leader = tonumber((select(6 + #o.fields, ...))) or 0, Leader()
		local match = AB.Tour.Match(id) ~= nil
		if L.game and L.game.id == id then
			local now = L.game
			if passed and host == now.host then return end -- ett försenat meddelande från den som just lämnat
			if term < now.term or term == now.term and host > now.host then -- en gammal värd
				if Hosting() then PostRoster() end
				return
			elseif Hosting() then
				-- Någon har tagit över medan jag var borta.
				now.host = host
				Post("SYNC", Me())
			end
			if phase ~= "p" and Live() then
				-- Värden vill avbryta mitt i spelet. Det räknas som att lämna det.
				Fair.Left(id, host)
				passed = "left"
				Succeed()
				return
			end
		elseif Hosting() then
			-- Partyledaren har startat ett nytt spel, och mitt är slut.
			if not (L.game.playing and o.Over() and (match or leader and UnitGUID(leader) == host)) then return end
			Post("END", L.game.id)
			CloseGame(nil, true)
		end
		local game, invite = L.game, L.invite
		-- Ett spel jag satt i före en omladdning känns igen på skuldboken.
		local known = match or was[id] or game and game.id == id or invite and invite.id == id
			or phase == "p" and list:find(Me(), 1, true) and AB.Debts.Knows(id)
		if not known and leader and UnitGUID(leader) ~= host then return end
		if game and game.id ~= id then
			-- Ett annat spel. Samma värd betyder att det gamla är borta, annars spelar jag klart först.
			if (game.host ~= host or Live()) and not o.Over() then return end
			CloseGame()
			game = nil
		end
		heard = GetTime()
		if game then Settle() end
		local run = game and Live()
		local room = { term = term, id = id, host = host, ids = {}, wait = {}, playing = phase == "p", raw = strjoin(";", ...) }
		for i, field in ipairs(o.fields) do room[field] = tonumber((select(5 + i, ...))) or 0 end
		local mine, state, number = false, nil, 0
		for guid in list:gmatch("[^,]+") do
			room.ids[#room.ids + 1] = guid
			mine = mine or guid == Me()
		end
		if run then
			if mine then
				run.expelled = nil
			elseif GetTime() - (run.expelled or GetTime()) > 6 then
				Fair.Lost(run) -- de andra spelar vidare utan mig, och jag har inte sett varför
				return
			else
				run.expelled = run.expelled or GetTime()
			end
			-- Spelet är igång, och då ändras platser och insats bara genom skyddet.
			mine, room.ids = true, { unpack(run.ids) }
			for _, field in ipairs(o.fields) do room[field] = game[field] end
		elseif room.stake then
			local before = game or invite and invite.id == id and invite
			if before and room.stake > before.stake then raised = GetTime() elseif not before then raised = nil end
		end
		for guid, letter, count in wait:gmatch("([^,:]+):(%l)(%d*)") do
			room.wait[#room.wait + 1] = { guid, letter }
			if guid == Me() then state, number = letter, tonumber(count) or 0 end
		end

		if mine then
			if Declined(id) then -- värden har missat att jag lämnat
				Post("LEAVE", id, Me())
				return
			end
			if game and game.raw == room.raw then
				if room.playing then L.Attach() end
				return
			end
			if not game or not room.playing then
				o.Reset(not game)
				o.Message("")
			end
			if game and game.host ~= host and room.playing then Dropped(game.host) end
			L.invite, L.game, was[id] = nil, room, true
			if room.playing then L.Attach() end
			if not L.game then return end
		else
			if game then CloseGame(state == "r" and not room.playing and "The host removed you from the game.") end
			if room.playing or not (state == "i" or state == "c" or state == "u" or state == "n") then
				if not invite then return end
				o.Message(room.playing and not Declined(id) and "The game started without you." or "")
				L.invite = nil
			else
				-- Svara om värden inte vet det rätta om mig.
				local old = invite and invite.id == id and invite
				num[id] = number
				if Declined(id) then
					if state ~= "n" then Post("DEC", id, Me(), number) end
				elseif state == "n" then
					-- Jag har laddat om efter ett nej. Håller jag på att gå med har värden bara inte sett det än.
					if not (old and old.joining) then no[id] = number end
				elseif state ~= "i" then
					Post("SEEN", id, Me(), number)
				end
				if old and old.raw == room.raw then return end
				room.joining = old and old.joining
				L.invite = room
				if not old then o.Message("") end
				if not Declined(id) and shown[id] ~= number then
					shown[id] = number
					if not o.Visible() then
						AB.Print(Name(host) .. " wants to play " .. o.app .. ". Open " .. AB.NAME .. " to join.")
						Announce(id, number)
					end
				end
			end
		end
		Watch()
		o.Refresh()
	end

	function HANDLERS.ST(id, text)
		if Hosting() or not text or not L.game or L.game.id ~= id or not L.game.playing then return end
		local run = Live()
		if run then heard, run.seen = GetTime(), tonumber(text:match("^%d+")) end
	end

	-- Följer med i omgången. Går det inte (jag har laddat om och inget fanns sparat) får en bot min plats.
	function L.Attach()
		local game = L.game
		if Fair.Attach(L) then return end
		game.lonely = game.lonely or GetTime()
		if GetTime() - game.lonely < 12 then
			if not game.asking then
				game.asking = true
				C_Timer.After(13, function()
					if L.game and L.game.id == game.id and L.game.playing and not Hosting() and not Run() then
						Post("LEAVE", game.id, Me())
						no[game.id] = num[game.id] or 0
						CloseGame("Couldn't get back into the game. A bot takes your seat.")
					end
				end)
			end
		end
	end

	-- Värden har lämnat spelet men inte partyt.
	function HANDLERS.PASS(id, guid)
		if not L.game or L.game.id ~= id or L.game.host ~= guid or guid == Me() then return end
		passed = "left"
		Fair.Left(id, guid)
		Succeed()
	end

	-- Någon tänker ta över. Är jag värd lever jag, och har jag ett nyare läge ska det gälla.
	function HANDLERS.TAKE(id, guid, n)
		if guid == Me() or not L.game or L.game.id ~= id then return end
		if Hosting() then
			PostRoster()
			PostState()
			return
		end
		lost = GetTime() -- vänta in hen
		if take and guid < Me() then take = nil end
		Fair.Help(id, tonumber(n) or 0)
	end

	function HANDLERS.ACT(id, guid, n, act, arg)
		AB.Seen(guid)
		local run, seat = Live(), Seat(guid)
		if Hosting() and run and L.game.id == id and seat and arg then Fair.Move(run, seat, act, arg, n) end
	end

	-- Någon har laddat om eller öppnat spelet. Är det värden har hen tappat det, och någon annan tar över.
	function HANDLERS.SYNC(guid)
		AB.Seen(guid)
		if Hosting() then
			PostRoster()
			if Seat(guid) then PostState() end
		elseif L.game and L.game.host == guid and L.game.playing then
			passed = passed or "reload"
			Succeed()
		elseif L.game and L.game.host == guid then
			CloseGame("The host left the game.", true)
		elseif L.invite and L.invite.host == guid then
			ended[L.invite.id], L.invite = true, nil
			o.Refresh()
		end
	end

	-----------------------------------------------------------------------
	-- Det som syns
	-----------------------------------------------------------------------
	function L.Invited() return L.invite ~= nil and not Declined(L.invite.id) end

	-- Bordet som visas: spelet, eller lobbyn jag är inbjuden till.
	function L.Room() return L.game or L.Invited() and L.invite or nil end

	-- Antal rader: alla vid bordet och sedan resten av partyt.
	function L.Lines()
		local room = L.Room()
		return room and math.min(o.seats, #room.ids + #room.wait) or 0
	end

	-- Rad i: guid, text om läget, om hen sitter vid bordet, och synlighet.
	function L.Row(i)
		local room = L.Room()
		if not room then return nil end
		local id = room.ids[i]
		if id then return id, id == room.host and "Host" or IsBot(id) and "Bot" or "Joined", true, 1 end
		local entry = room.wait[i - #room.ids]
		if not entry then return nil end
		local bright = entry[2] == "i" or entry[2] == "c" or entry[2] == "r" or L.Action(i) ~= nil
		return entry[1], STATES[entry[2]] or "", false, entry[2] == "r" and 1 or bright and 0.8 or 0.5
	end

	-- Vad värden kan göra med rad i i lobbyn: "Invite" eller "x" (ta bort), och funktionen.
	function L.Action(i)
		if not Hosting() or L.game.playing then return nil end
		local id = L.game.ids[i]
		if id then
			if id == Me() then return nil end
			return "x", function() Remove(id) end
		end
		local entry = L.game.wait[i - #L.game.ids]
		if not entry then return nil end
		local who, state = entry[1], entry[2]
		if state == "i" or state == "c" then return "x", function() Remove(who) end end
		if state == "r" or state == "n" or state == "u" then return "Invite", function() Invite(who) end end
	end

	-- Knappen längst till höger på raden. Update svarar med bredden, 0 när den är gömd.
	function L.RowButton(row)
		local b = CreateFrame("Button", nil, row)
		b:SetFrameLevel(row:GetFrameLevel() + 4) -- framför raden, så att klicket inte väljer bank
		b.back = AB.Nine(b, "BACKGROUND", "tile", 40 / 128, 8)
		b.text = AB.Text(b, 14)
		b.text:SetPoint("CENTER")
		b:SetAlpha(0.9)
		b:Hide()
		local function HideTip()
			b:SetAlpha(0.9)
			if GameTooltip:IsOwned(b) then GameTooltip:Hide() end
		end
		b:SetScript("OnEnter", function()
			b:SetAlpha(1)
			if b.kind ~= "x" then return end
			GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
			GameTooltip:SetText("Remove from the lobby")
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", HideTip)
		b:SetScript("OnHide", HideTip)
		b:SetScript("OnClick", function() if b.func then b.func() end end)
		function b.Update(i, height, maxWidth)
			local kind, func = L.Action(i)
			b.func = func
			b:SetShown(func ~= nil)
			if not func then return 0 end
			height = math.max(18, math.min(30, height))
			local width = kind == "x" and height or math.min(maxWidth or 72, 72)
			b:SetSize(width, height)
			if b.kind ~= kind then
				b.kind = kind
				b.text:SetText(kind)
				if kind == "x" then AB.Paint(b.back, 0.72, 0.2, 0.2) else AB.Paint(b.back, 0.24, 0.62, 0.3) end
			end
			return width
		end
		return b
	end

	-- Knapparna när jag inte är värd för en lobby eller spelar. func: skapar ett nytt spel.
	function L.Buttons(func)
		local invite = L.invite
		if invite then
			local join = { text = invite.joining and "Joining..." or "Join", color = GREEN, off = invite.joining, func = Join, pulse = true }
			if Declined(invite.id) or invite.joining then return { join } end
			return { join, { text = "No thanks", func = Decline } }
		elseif not L.game then
			if not CanHost() then return { { text = "Waiting for the party leader", off = true } } end
			return { { text = "New game", color = GREEN, func = func, pulse = true } }
		elseif not L.game.playing and not Hosting() then
			return { { text = "Leave", func = L.Leave } }
		end
	end

	-- Knapparna när rundan är slut. func: startar en revansch.
	function L.OverButtons(func)
		if AB.Tour.Match(L.game.id) then
			return { { text = "Back to the tournament", color = GREEN, pulse = true, func = function()
				L.Quit()
				AB.OpenTournament()
			end } }
		end
		if not Hosting() then return { { text = "Waiting for a rematch", off = true }, { text = "Leave", func = L.Leave } } end
		if not CanHost() then return { { text = "Close", func = L.Leave } } end
		return { { text = "Rematch", color = GREEN, func = func, pulse = true }, { text = "Lobby", func = L.Back }, { text = "Close", func = L.Leave } }
	end

	function L.LeaveButton()
		return { text = leaving and "Sure?" or L.game and AB.Tour.Match(L.game.id) and "Forfeit" or "Leave", func = ConfirmLeave }
	end

	-- Bandets text utanför ett spel, eller nil när spelet får bestämma själv.
	function L.Note()
		if L.game then
			local left = Hosting() and Open() or 0
			local count = #L.game.ids
			if left == 0 then
				for i = count + 1, L.Lines() do
					if count < 2 and L.Action(i) then return "Click Invite next to a player, or add a bot." end
				end
				return nil
			end
			return count < 2 and "Invited! Waiting for them to join..."
				or count .. " of " .. count + left .. " are in. Start when you're ready!"
		elseif L.invite then
			return Declined(L.invite.id) and "Changed your mind? You can still join." or o.Invited(Name(L.invite.host), L.invite)
		elseif not CanHost() then
			return "Waiting for " .. Name(UnitGUID(Leader())) .. " to invite you."
		end
	end

	-- Förklaring till den som inte får skapa spel, annars nil.
	function L.Intro()
		if L.game or L.invite or CanHost() then return nil end
		local unit = Leader()
		local name = UnitName(unit)
		if AB.AddonStatus(unit, UnitGUID(unit)) == "no" then
			return name .. " is the party leader but doesn't have " .. AB.NAME .. ".\nOnly the party leader can start a game."
		end
		return "Only the party leader can start a game.\nWhen " .. name .. " invites you, you can join here."
	end

	-----------------------------------------------------------------------
	C_ChatInfo.RegisterAddonMessagePrefix(o.prefix)

	local events = CreateFrame("Frame")
	for _, event in ipairs({ "CHAT_MSG_ADDON", "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "UNIT_CONNECTION" }) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", function(_, event, prefix, text, channel, sender)
		if event == "CHAT_MSG_ADDON" then
			if issecretvalue and (issecretvalue(prefix) or issecretvalue(text)) then return end
			if prefix ~= o.prefix or not AB.Heard(channel) then return end
			-- Egna meddelanden kommer tillbaka också. Värden har redan läget.
			local kind, rest = text:match("^(%u+);(.+)$")
			if not HANDLERS[kind] then return end
			local at = WHO[kind]
			if at and Forged((select(at, strsplit(";", rest))) or "", sender) then return end
			if kind == "END" then HANDLERS.END(rest, nil, sender) return end
			if kind == "ACT" then
				local id, guid, _, act, arg = strsplit(";", rest)
				if arg then Fair.Said(id, guid, act, arg) end
			end
			if kind == "LEAVE" or kind == "PASS" then Fair.Left(strsplit(";", rest)) end
			HANDLERS[kind](strsplit(";", rest))
		elseif event == "PLAYER_ENTERING_WORLD" then
			heard = GetTime() -- under laddningen hörs ingen
			C_Timer.After(4, L.Sync)
		elseif Hosting() then
			Check()
			o.Refresh()
		else
			if L.game and L.game.playing then
				Succeed()
			elseif L.game and not UnitFor(L.game.host) then
				CloseGame("The host left the game.")
			elseif L.invite and not UnitFor(L.invite.host) then
				L.invite = nil
			end
			o.Refresh()
		end
	end)
	return L
end
