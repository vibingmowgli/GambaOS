-- Skyddet mot fusk. Ingen litar på någon annans dator, inte ens på värdens:
--   * Slumpen görs av alla tillsammans. Var och en låser ett hemligt tal i förväg (skickar bara dess
--     fingeravtryck) och visar det först när draget är bestämt. Alla tal blandas till slumpen för det draget.
--     Räcker det att en enda är ärlig så kan ingen styra eller förutse den.
--   * Alla räknar ut varje drag själva, med samma regler och samma slump. Värden bestämmer bara i vilken
--     ordning dragen kommer. Räknar någon annorlunda på sin dator ändras ingenting hos de andra.
--   * Ett drag som bryter mot reglerna stoppar spelet, och då blir ingen skyldig något.
--   * Den som inte visar sitt tal åker ur, och en bot tar platsen. Insatsen är hen ändå skyldig.
local _, AB = ...

local F = {}
AB.Fair = F

local PREFIX = "ABFair1"
local PATIENCE, OFFLINE = 45, 25 -- så länge väntar vi på någons tal: uppkopplad, frånkopplad
local START = 40 -- så länge väntar vi på att alla ska låsa sitt första tal
local KEEP = 60 -- så många drag sparas för den som missat något

---------------------------------------------------------------------------
-- SHA-256. Vridningarna görs med vanlig räkning, så att det inte spelar någon roll om spelets
-- bitfunktioner svarar med eller utan tecken.
---------------------------------------------------------------------------
local band, bxor, floor = bit.band, bit.bxor, math.floor
local FULL = 4294967296
local K, H0 = {}, {}
do -- de första 32 bitarna av rötterna ur primtalen
	local n, count = 2, 0
	local function Root(x, power)
		-- heltalsdelen tas bort exakt, resten räcker i dubbel precision för kvadratroten men inte alltid för kubikroten
		local low, high = 0, FULL * 8 -- rot(x) * 2^32, sökt med hela tal
		local function Less(v) -- v^power < x * 2^(32 * power), räknat i 16-bitarssiffror
			local digits = { 1 }
			for _ = 1, power do
				local out = {}
				local parts = { v % 65536, floor(v / 65536) % 65536, floor(v / FULL) }
				for i = 1, #digits do
					for k = 1, 3 do
						local at, carry = i + k - 1, digits[i] * parts[k]
						while carry > 0 do
							local sum = (out[at] or 0) + carry
							out[at], carry, at = sum % 65536, floor(sum / 65536), at + 1
						end
						out[i + k - 1] = out[i + k - 1] or 0
					end
				end
				digits = out
			end
			local want = 2 * power + 1 -- platsen för x
			for i = math.max(#digits, want), 1, -1 do
				local a, b = digits[i] or 0, i == want and x or 0
				if a ~= b then return a < b end
			end
			return false
		end
		while high - low > 1 do
			local mid = floor((low + high) / 2)
			if Less(mid) then low = mid else high = mid end
		end
		return low % FULL
	end
	while count < 64 do
		local prime = true
		for d = 2, floor(math.sqrt(n)) do if n % d == 0 then prime = false break end end
		if prime then
			count = count + 1
			if count <= 8 then H0[count] = Root(n, 2) end
			K[count] = Root(n, 3)
		end
		n = n + 1
	end
end

local W = {}
local function Digest(text)
	local size = #text
	text = text .. "\128" .. ("\0"):rep((55 - size) % 64) .. "\0\0\0\0"
		.. string.char(floor(size * 8 / 16777216) % 256, floor(size * 8 / 65536) % 256, floor(size * 8 / 256) % 256, size * 8 % 256)
	local h1, h2, h3, h4, h5, h6, h7, h8 = unpack(H0)
	for from = 1, #text, 64 do
		for i = 1, 16 do
			local a, b, c, d = text:byte(from + i * 4 - 4, from + i * 4 - 1)
			W[i] = ((a * 256 + b) * 256 + c) * 256 + d
		end
		for i = 17, 64 do
			local x, y = W[i - 15], W[i - 2]
			local s0 = bxor(bxor(floor(x / 128) + x % 128 * 33554432, floor(x / 262144) + x % 262144 * 16384) % FULL, floor(x / 8)) % FULL
			local s1 = bxor(bxor(floor(y / 131072) + y % 131072 * 32768, floor(y / 524288) + y % 524288 * 8192) % FULL, floor(y / 1024)) % FULL
			W[i] = (W[i - 16] + s0 + W[i - 7] + s1) % FULL
		end
		local a, b, c, d, e, f, g, h = h1, h2, h3, h4, h5, h6, h7, h8
		for i = 1, 64 do
			local s1 = bxor(bxor(floor(e / 64) + e % 64 * 67108864, floor(e / 2048) + e % 2048 * 2097152) % FULL, floor(e / 33554432) + e % 33554432 * 128) % FULL
			local t1 = h + s1 + bxor(band(e, bxor(f, g) % FULL) % FULL, g) % FULL + K[i] + W[i]
			local s0 = bxor(bxor(floor(a / 4) + a % 4 * 1073741824, floor(a / 8192) + a % 8192 * 524288) % FULL, floor(a / 4194304) + a % 4194304 * 1024) % FULL
			local t2 = s0 + band(a, b) % FULL + band(c, bxor(a, b) % FULL) % FULL
			h, g, f, e, d, c, b, a = g, f, e, (d + t1) % FULL, c, b, a, (t1 + t2) % FULL
		end
		h1, h2, h3, h4 = (h1 + a) % FULL, (h2 + b) % FULL, (h3 + c) % FULL, (h4 + d) % FULL
		h5, h6, h7, h8 = (h5 + e) % FULL, (h6 + f) % FULL, (h7 + g) % FULL, (h8 + h) % FULL
	end
	return h1, h2, h3, h4, h5, h6, h7, h8
end
-- %x klarar inte tal över 2^31 överallt, så halvorna skrivs var för sig.
local function Hex(v) return ("%04x%04x"):format(floor(v / 65536), v % 65536) end
function F.Sha(text)
	local list = { Digest(text) }
	for i, v in ipairs(list) do list[i] = Hex(v) end
	return table.concat(list)
end
-- 128 bitar räcker för allt här och får plats i meddelandena.
local function Hash(...) return F.Sha(table.concat({ ... }, "|")):sub(1, 32) end
F.Hash = Hash

-- En tärning som ger samma svar hos alla som har samma frö. Anropas som math.random: (max) eller (min, max).
function F.Dice(seed)
	local words, at, block = {}, 8, 0
	local function Word()
		if at == 8 then
			block, at = block + 1, 0
			words = { Digest(seed .. "|" .. block) }
		end
		at = at + 1
		return words[at]
	end
	return function(low, high)
		if not high then low, high = 1, low end
		local size = high - low + 1
		local limit = FULL - FULL % size -- det som blir över kastas, annars vore de första svaren lite vanligare
		local v
		repeat v = Word() until v < limit
		return low + v % size
	end
end

---------------------------------------------------------------------------
-- Hemligheter och avsändare
---------------------------------------------------------------------------
local UnitFor = AB.UnitFor
local function Me() return UnitGUID("player") end
local function IsBot(id) return id:sub(1, 1) == "b" end

-- Allt som ingen annan kan veta om min dator just nu blandas in, och sparas mellan gångerna.
local pool = ""
local function Stir(extra)
	local x, y = GetCursorPosition()
	pool = Hash(pool, extra or "", GetTime(), debugprofilestop and debugprofilestop() or "", x, y, tostring({}), math.random(2 ^ 30), math.random(2 ^ 30), gcinfo and gcinfo() or "", time())
end
local function Secret(...)
	pool = Hash(pool, AB.db.pool or "")
	for _ = 1, 4 do Stir(...) end
	AB.db.pool = Hash(pool, "spara")
	return Hash(pool, "hemlig", ...)
end
F.Secret = Secret

-- Sant om meddelandet säkert kom från någon annan i gruppen än guid. Spelet självt intygar avsändarens namn.
function F.Forged(guid, sender)
	if not sender or issecretvalue and issecretvalue(sender) then return false end
	local short, home = sender:match("^([^%-]+)%-?(.*)$")
	if not short then return false end
	local other = false
	local function Try(unit)
		local name, realm = UnitName(unit)
		if name ~= short then return false end
		realm = (realm or ""):gsub("[%s%-']", "")
		home = home:gsub("[%s%-']", "")
		if realm ~= "" and home ~= "" and realm ~= home then return false end
		if UnitGUID(unit) == guid then return true end
		other = true
	end
	if Try("player") then return false end
	for _, unit in ipairs(AB.Others()) do if Try(unit) then return false end end
	return other
end
local Forged = F.Forged

---------------------------------------------------------------------------
-- Utkorg. Här får inget hoppas över, så det blir en kö.
---------------------------------------------------------------------------
local spoke = -100 -- när någon annan senast hördes
local queue, busy, tries = {}, false, 0
local function Flush()
	busy = false
	while queue[1] do
		if AB.SendGroup(PREFIX, queue[1]) then
			table.remove(queue, 1)
			tries = 0
		elseif not IsInGroup() or tries > 60 then
			queue, tries = {}, 0
		else
			busy, tries = true, tries + 1
			C_Timer.After(0.5, Flush)
			return
		end
	end
end
local function Send(...)
	local text = strjoin(";", ...)
	if not IsInGroup() then return text end
	for _, other in ipairs(queue) do if other == text then return text end end
	queue[#queue + 1] = text
	if not busy then Flush() end
	return text
end

---------------------------------------------------------------------------
-- En omgång. Alla vid bordet har en likadan, och följer den ett steg i taget:
--   B  värden: så här börjar vi (platser och inställningar)       C  mitt första fingeravtryck
--   M  värden: nästa drag, med sitt eget tal                      L  mitt tal för draget, och fingeravtrycket för nästa
--   X  värden: vänta inte på den platsen                          N  jag saknar allt från drag n
--   E  jag stoppade spelet, och varför
-- Drag: S start, A automatiskt (bottar, och den som inte hinner), D en bot tar platsen, annars spelarens val.
--
-- Spelen ger: Fresh(inställningar, antal, slump) nytt läge, Step(läge, plats, drag, värde, bot) svarar om det gick,
-- Encode, Save och Load (hela läget som text), Duty(läge, plats) svarar med vad platsen ska välja och hur länge den har på sig,
-- Out(läge, plats) när någon försvinner och Sealed(läge, plats) fingeravtrycket på en dold satsning.
---------------------------------------------------------------------------
local runs = {} -- [spelets nummer] = omgången
local heard = {} -- [spelets nummer] = { avsändare, starten }, om den kom innan jag visste att jag är med
local HANDLERS = {}
local Try, Advance, Wake, Chose

local REASONS = {
	two = "the host changed a move after it was locked",
	bot = "the host made up a move",
	rule = "the host made a move that breaks the rules",
	me = "the host changed one of your moves",
	made = "the host made a move for another player",
	early = "the host skipped a player's turn too early",
	drop = "the host removed a player who was still playing",
	link = "the host changed a locked number",
	setup = "the host changed the rules at the start",
}

local function MySeat(run)
	if run.left or run.watch then return nil end
	for i, id in ipairs(run.ids) do if id == Me() then return i end end
end
local function Hosting(run) return run.lobby ~= nil and run.lobby.Hosting() and run.lobby.game.id == run.id end
local function NameOf(run, id) return AB.Lobbies[run.app].Name(id) end

-- Mitt hemliga tal för slump nummer d.
local function Number(run, d) return Hash(run.key, "tal", d) end
local function Print(r) return Hash("lås", r) end

local function Alarm(run, code, quiet)
	if run.dead then return end
	local at = run.pending and run.pending.n
	run.dead, run.pending = code, nil
	if run.host ~= Me() then AB.Tour.Cheat(run.id, run.host) end
	local text = "Game stopped: " .. (REASONS[code] or "something doesn't add up") .. ". Nobody owes anything."
	if run.watch then return end
	AB.Debts.Void(run.id)
	if run.left then return end
	Send("E", run.id, Me(), code, at or run.n + 1)
	AB.db.fair = nil
	if not quiet then AB.Print(text) end
	run.lobby.Stop(run.id, text)
end

-- Kontakten med bordet är borta. Jag vet inte hur det gick, så för min del räknas det inte.
function F.Lost(run)
	run.dead, run.pending = "lost", nil
	AB.Debts.Void(run.id)
	AB.db.fair = nil
	run.lobby.Stop(run.id, "Lost contact with the table. The game went on without you.")
end

-- Sparas så att spelet kan fortsätta efter /reload.
local function Keep(run)
	if not MySeat(run) then return end
	AB.db.fair = { id = run.id, app = run.app, base = run.base, n = run.n, d = run.d, drew = run.drew, ids = { unpack(run.ids) }, params = run.params, setup = run.setup,
		key = run.key, coms = run.coms, save = run.save, choices = run.choices, open = run.open, links = run.sent, first = run.first, at = time() }
end

local function New(id, app, base, host, ids, params, more)
	local run = { id = id, app = app, o = AB.Lobbies[app].hooks, base = base, host = host, ids = ids, params = params, n = base, d = 0, coms = {}, skip = {}, bad = {}, gone = {},
		log = {}, later = {}, early = {}, said = {}, turns = {}, accused = {}, sent = {}, choices = {}, open = {}, asked = GetTime() - 10, dutyAt = GetTime(), started = GetTime(), setup = Hash(id, app, base, table.concat(ids, ","), params) }
	for key, value in pairs(more or {}) do run[key] = value end
	runs[id] = run
	Wake()
	return run
end

---------------------------------------------------------------------------
-- Ett drag
---------------------------------------------------------------------------
-- Gör draget. Svarar med läget, eller nil om det bryter mot reglerna.
local function Apply(run, mv, e, random)
	local o = run.o
	if mv.act == "S" then
		local params = { strsplit(",", run.params) }
		for i, value in ipairs(params) do params[i] = tonumber(value) or 0 end
		return o.Fresh(params, #run.ids, random, run.base)
	end
	e.random, e.open, e.bots = random, {}, {}
	for seat, id in ipairs(run.ids) do
		e.bots[seat] = IsBot(id) or nil
		e.open[seat] = mv.opens and mv.opens[seat] and mv.opens[seat]:match("^%x+%.(.*)$")
	end
	if mv.act == "D" then
		if o.Out then o.Out(e, mv.seat) end
		return e
	end
	return o.Step(e, mv.seat, mv.act, mv.arg, mv.seat > 0 and IsBot(run.ids[mv.seat])) and e or nil
end

-- Provar draget på en kopia: går det, och behövs slump?
local function Test(run, mv)
	if mv.act == "S" or mv.act == "D" then return true, true end
	local used = mv.act == "A"
	local e = run.o.Load(run.save)
	return Apply(run, mv, e, function(...)
		used = true
		return math.random(...)
	end) ~= nil, used
end

-- Får platsen tas över? Bara om spelaren är borta, har lämnat eller inte svarar.
local function Gone(run, seat)
	local id = run.ids[seat]
	if not id or IsBot(id) then return false end
	local unit, mv = UnitFor(id), run.pending
	return not unit or not UnitIsConnected(unit) or run.gone[id] or run.skip[seat] or run.bad[seat]
		or mv ~= nil and mv.draw and not mv.links[seat] and GetTime() - mv.at > PATIENCE * 0.7
end

-- Hörde jag spelaren göra det valet, sedan det blev hens tur?
function Chose(run, mv)
	local said, turn = run.said[mv.seat .. mv.act .. ":" .. mv.arg], run.turns[mv.seat]
	return said ~= nil and (not turn or said >= turn[2] - 1.5)
end

-- En spelare säger att värden spelat åt hen. Det går att ljuga om, så det gäller bara om jag själv sett samma sak.
local function Witness(run, n, seat, code)
	local mv = run.pending and run.pending.n == n and run.pending or run.log[n]
	if not mv or mv.by == seat then return false end
	if code == "me" then return mv.seat == seat and mv.act ~= "A" and mv.act ~= "D" and not mv.chosen and not Chose(run, mv) end
	local age = mv.ages[seat]
	return code == "early" and mv.act == "A" and (mv.seat == seat or mv.seat == 0) and age ~= nil and age[1] < age[2] * 0.7
end

-- "ok", "wait" (kanske, vänta lite) eller "bad" och varför.
local function Judge(run, mv)
	local mine = MySeat(run)
	if mv.act == "S" then
		if mv.n == run.base + 1 and mv.seat == 0 then return "ok" end
		return "bad", "rule"
	elseif not run.save then
		return "bad", "rule"
	end
	local id = run.ids[mv.seat]
	if mv.act == "D" then
		if not id or IsBot(id) or not mv.arg:find("^b%d$") then return "bad", "rule" end
		for _, other in ipairs(run.ids) do if other == mv.arg then return "bad", "rule" end end
		if Gone(run, mv.seat) or mv.seat == mine and run.fresh then return "ok" end
		return "wait", "drop"
	elseif mv.act == "A" then
		local duty, time = nil, nil
		if mine and (mv.seat == mine or mv.seat == 0) then duty, time = run.o.Duty(run.engine, mine) end
		if duty and not run.fresh and GetTime() - run.dutyAt < time * 0.7 then
			-- Fick jag veta att det var min tur för sent kan klockan ha gått ut på riktigt. Det godtas, men inte hur ofta som helst.
			if not run.slow or (run.excused or 0) >= 2 then return "bad", "early" end
			run.excused = (run.excused or 0) + 1
		end
	elseif not id or IsBot(id) then
		return "bad", "bot"
	elseif mv.seat == mine and not run.choices[mv.act .. ":" .. mv.arg] then
		return "bad", "me"
	elseif mv.seat ~= mine and mv.seat ~= mv.by and GetTime() - mv.at < 3 and not Chose(run, mv) then
		return "wait" -- jag hörde aldrig valet. Har värden hittat på det säger spelaren snart ifrån.
	end
	if mv.seat ~= 0 and not id then return "bad", "rule" end
	local ok, draw = Test(run, mv)
	if not ok or draw and not mv.draw then return "bad", "rule" end
	return "ok"
end

-- Ska den platsen visa sitt tal för draget?
local function Needed(run, mv, seat)
	return not IsBot(run.ids[seat]) and seat ~= mv.by and not run.skip[seat] and not (mv.act == "D" and mv.seat == seat)
end

-- Stämmer talet med fingeravtrycket, och den dolda satsningen med sitt?
local function Fits(run, mv, seat, r, open)
	if Print(r) ~= run.coms[seat] then return false end
	local seal = mv.act == "A" and mv.seat == 0 and run.o.Sealed and run.o.Sealed(run.engine, seat)
	return not seal or Hash("satsning", open) == seal
end

-- Fingeravtrycket på en satsning som ska vara hemlig tills alla låst sin. Saltet gör den omöjlig att gissa.
local function Seal(run, text)
	local open = Hash(run.key, "salt", run.n, text) .. "." .. text
	local seal = Hash("satsning", open)
	run.open[seal] = open
	return seal
end
-- Min låsta satsning, om det här draget öppnar den.
local function Opened(run, mv)
	local seal = mv.act == "A" and mv.seat == 0 and run.o.Sealed and run.o.Sealed(run.engine, MySeat(run))
	return seal and run.open[seal] or ""
end

-- Visar mitt tal. Först när draget är låst och alla andras nästa tal också är det.
local function Reveal(run, mv)
	local mine = MySeat(run)
	if not mine or mv.links[mine] or not Needed(run, mv, mine) then return end
	for seat in ipairs(run.ids) do
		if not run.coms[seat] and (Needed(run, mv, seat) or seat == mv.by) then return end
	end
	local r = Number(run, run.d + 1)
	mv.links[mine], mv.next[mine], mv.opens[mine] = r, Print(Number(run, run.d + 2)), Opened(run, mv)
	run.sent[mv.n] = Send("L", run.id, mv.n, mine, r, mv.next[mine], mv.opens[mine])
	Keep(run)
end

-- Någons tal för ett drag. relay: skickat av någon annan. Då litar vi på talet (det går att kolla) men inte på nästa fingeravtryck.
local function Link(run, mv, seat, r, c, open, relay)
	if mv.links[seat] or not run.ids[seat] or not Needed(run, mv, seat) then return end
	if not run.coms[seat] then return end
	if not Fits(run, mv, seat, r, open) then
		if not relay then run.bad[seat] = true end
		return
	end
	mv.links[seat], mv.opens[seat], mv.next[seat] = r, open, not relay and c or nil
end

-- Är allt på plats räknar jag ut draget.
function Try(run)
	local mv = run.pending
	if not mv or run.dead then return end
	if not mv.ok then
		local verdict, code = Judge(run, mv)
		if verdict == "wait" and (not code or GetTime() - mv.at < 5) then return end
		if verdict ~= "ok" then
			Alarm(run, code)
			return
		end
		mv.ok = true
	end
	if mv.draw then
		if not run.coms[mv.by] then return end
		if not mv.links[mv.by] then
			if not Fits(run, mv, mv.by, mv.r, mv.open) then
				Alarm(run, "link")
				return
			end
			mv.links[mv.by], mv.next[mv.by], mv.opens[mv.by] = mv.r, mv.c, mv.open
		end
		for seat, l in pairs(run.early[mv.n] or {}) do Link(run, mv, seat, unpack(l)) end
		Reveal(run, mv)
		local parts = { run.setup, mv.n, mv.seat, mv.act, mv.arg }
		for seat in ipairs(run.ids) do
			if mv.links[seat] then
				parts[#parts + 1] = seat .. ":" .. mv.links[seat]
			elseif Needed(run, mv, seat) then
				return
			end
		end
		mv.seed = Hash("slump", unpack(parts))
	end
	Advance(run, mv)
end

-- Jag är inte med längre, men följer spelet på håll. Insatsen gäller ändå.
local function Fold(run)
	if run.left or run.watch then return end
	local game = run.lobby.game or {}
	run.left, run.gone[Me()], run.stake, run.bank = true, true, game.stake or 0, game.bank
end

function Advance(run, mv)
	local o = run.o
	local e = Apply(run, mv, run.engine, mv.draw and F.Dice(mv.seed) or function() error("slump utan tal") end)
	if not e then
		Alarm(run, "rule")
		return
	end
	run.engine, run.n, e.n, run.pending, run.fresh = e, mv.n, mv.n, nil, nil
	mv.chosen = mv.seat > 0 and mv.act ~= "A" and mv.act ~= "D" and Chose(run, mv)
	if mv.draw then
		run.d, run.drew, run.coms = run.d + 1, mv.n, mv.next
		if mv.act == "A" and mv.seat == 0 then run.open = {} end
	end
	local out = mv.act == "D" and mv.seat == MySeat(run)
	if mv.act == "D" then
		run.ids[mv.seat], run.skip[mv.seat], run.bad[mv.seat], run.coms[mv.seat] = mv.arg, nil, nil, nil
		if run.lobby and run.lobby.game and run.lobby.game.id == run.id then run.lobby.game.ids = { unpack(run.ids) } end
	end
	run.log[mv.n], run.log[mv.n - KEEP], run.early[mv.n], run.later[mv.n] = mv, nil, nil, nil
	run.save, run.over, run.since = o.Save(e), e.phase == "d", nil
	for seat, id in ipairs(run.ids) do -- hur länge har var och en haft på sig?
		local key, time = nil, nil
		if not IsBot(id) then key, time = o.Duty(e, seat) end
		local turn = run.turns[seat]
		if not key then run.turns[seat] = nil elseif not turn or turn[1] ~= key then run.turns[seat] = { key, GetTime(), time } end
	end
	local mine = MySeat(run)
	local duty = mine and o.Duty(e, mine)
	if duty ~= run.duty then
		run.slow = GetTime() - mv.at > 2.5 or run.asked > mv.at - 6 -- något kom bort på vägen hit
		run.duty, run.dutyAt, run.choices = duty, GetTime(), {}
	end
	Keep(run)
	if out then
		Fold(run)
		run.lobby.Stop(run.id, "You were gone too long. A bot took your seat.")
	end
	if run.left then
		-- Jag har lämnat, men vill veta vem jag är skyldig.
		if o.Left then o.Left(run, e) else AB.Debts.Round(run.app, run, e) end
	elseif not run.watch then
		run.lobby.Moved(o.Encode(e), mv.act == "D" and not o.Out)
	end
	if run.over then AB.Tour.Seen(run.id, e.turn, run.ids) end
	if run.over or run.dead or runs[run.id] ~= run then return end
	local nextMove = run.later[run.n + 1]
	if nextMove then
		run.later[run.n + 1] = nil
		F.Accept(run, nextMove)
	elseif Hosting(run) then
		F.Next(run, true)
	end
end

function F.Accept(run, mv)
	mv.at, mv.links, mv.next, mv.opens, mv.ages = GetTime(), {}, {}, {}, {}
	for seat, turn in pairs(run.turns) do mv.ages[seat] = { GetTime() - turn[2], turn[3] } end
	run.pending = mv
	for seat, code in pairs(run.accused[mv.n] or {}) do
		if Witness(run, mv.n, seat, code) then
			Alarm(run, code == "me" and "made" or code)
			return
		end
	end
	Try(run)
end

---------------------------------------------------------------------------
-- Värden
---------------------------------------------------------------------------
-- Bestämmer nästa drag. Svarar om det gick.
local function Issue(run, seat, act, arg)
	local mine = MySeat(run)
	if run.dead or run.over or run.pending or not run.ready or not mine or run.hold and GetTime() < run.hold then return false end
	local mv = { n = run.n + 1, by = mine, seat = seat, act = act, arg = tostring(arg or "") }
	if act ~= "S" and not run.save then return false end
	local ok, draw = Test(run, mv)
	if not ok then return false end
	mv.draw, mv.r, mv.c, mv.open = draw, "", "", ""
	if draw then mv.r, mv.c, mv.open = Number(run, run.d + 1), Print(Number(run, run.d + 2)), Opened(run, mv) end
	mv.raw = Send("M", run.id, mv.n, mv.by, mv.seat, mv.act, mv.arg, mv.r, mv.c, mv.open)
	F.Accept(run, mv)
	return true
end

-- Vad händer nu? De som försvunnit först, sedan de val som väntar, sedan spelets egna klockor.
-- after: direkt efter ett drag, annars när jag just tagit över.
function F.Next(run, after)
	if run.pending or run.dead or run.over or not run.ready then return end
	if not run.save then
		Issue(run, 0, "S")
		return
	end
	for seat, id in ipairs(run.ids) do
		if run.dropping and run.dropping[id] then
			for i = 1, #run.o.bots do
				local bot, free = "b" .. i, true
				for _, other in ipairs(run.ids) do free = free and other ~= bot end
				if free then
					Issue(run, seat, "D", bot)
					return
				end
			end
		end
	end
	run.o.Plan(run.engine, after)
	local list = run.waiting
	run.waiting = nil
	for _, m in ipairs(list or {}) do
		if F.Move(run, unpack(m)) then break end
	end
end

-- En spelares val. n: läget det gällde, "" om det inte spelar någon roll.
function F.Move(run, seat, act, arg, n)
	if run.dead or #act ~= 1 or act:find("[SAD]") then return false end
	if tonumber(n) and tonumber(n) ~= run.n or not run.ids[seat] or IsBot(run.ids[seat]) then return false end
	if run.pending then
		run.waiting = run.waiting or {}
		run.waiting[#run.waiting + 1] = { seat, act, arg, n }
		return false
	end
	return Issue(run, seat, act, arg)
end

-- En bot, eller någon som inte hinner. Plats 0: alla som inte valt.
function F.Auto(run, seat) return Issue(run, seat, "A") end

-- Någon är borta. En bot tar platsen så snart det går.
function F.Drop(run, seat)
	local id, mv = run.ids[seat], run.pending
	run.dropping = run.dropping or {}
	run.dropping[id] = true
	if mv and mv.draw and Needed(run, mv, seat) and not mv.links[seat] then
		Send("X", run.id, mv.n, seat) -- räknas när det kommer tillbaka, så att alla ser det i samma ordning
	elseif not mv then
		F.Next(run)
	end
end

---------------------------------------------------------------------------
-- Till och från lobbyn
---------------------------------------------------------------------------
function F.Run(id) return id and runs[id] end

-- Pågår spelet, eller har jag sett slutet själv? Då behöver jag inte lita på vad någon annan säger om det.
function F.Knows(id) return runs[id] ~= nil and not runs[id].watch and not runs[id].lost end

-- Jag låser mitt första tal.
local function Commit(run)
	run.key = Secret(run.id, run.base)
	local mine = MySeat(run)
	run.coms[mine] = Print(Number(run, 1))
	run.first = Send("C", run.id, run.base, mine, run.coms[mine])
end
local function Ready(run)
	if run.ready then return end
	for seat, id in ipairs(run.ids) do if not IsBot(id) and not run.coms[seat] then return end end
	run.ready = true
	if Hosting(run) then F.Next(run) else Try(run) end
end

-- Värden startar en omgång. values: spelets inställningar, tal.
function F.Begin(lobby, app, values)
	local game, old = lobby.game, runs[lobby.game.id]
	local base = (old and math.max(old.n, old.base) + 1 or 0) + 1
	for i, value in ipairs(values) do values[i] = tostring(value) end
	local run = New(game.id, app, base, Me(), { unpack(game.ids) }, table.concat(values, ","), { lobby = lobby })
	run.raw = Send("B", run.id, app, base, table.concat(run.ids, ","), run.params)
	Commit(run)
	Ready(run)
end

-- Jag är med i spelet enligt lobbyn. Är omgången inte igång hos mig startas den, eller hämtas efter en omladdning.
function F.Attach(lobby)
	local game = lobby.game
	local run = runs[game.id]
	if run and not run.watch then
		run.host = game.host
		return run
	end
	local start = heard[game.id]
	if start then
		HANDLERS.B(start[1], start[2], unpack(start[3]))
		if runs[game.id] and not runs[game.id].watch then return runs[game.id] end
	end
	local rec = AB.db.fair
	if not rec or rec.id ~= game.id or not rec.key then return nil end
	run = New(rec.id, rec.app, rec.base, game.host, rec.ids, rec.params, { lobby = lobby, n = rec.n, d = rec.d, drew = rec.drew, key = rec.key, coms = rec.coms, save = rec.save,
		choices = rec.choices or {}, open = rec.open or {}, sent = rec.links or {}, first = rec.first, setup = rec.setup, fresh = true })
	if run.save then
		run.engine, run.ready = run.o.Load(run.save), true
		run.engine.n, run.over = run.n, run.engine.phase == "d"
		run.duty = MySeat(run) and run.o.Duty(run.engine, MySeat(run))
		lobby.Moved(run.o.Encode(run.engine), nil, true)
	end
	Send("N", run.id, run.n + 1)
	return run
end

-- Jag tar över som värd. De andra får en stund på sig att skicka det jag missat.
function F.Take(lobby)
	local run = runs[lobby.game.id]
	if not run or run.dead or not MySeat(run) then return false end
	run.host, run.hold, run.fresh = Me(), GetTime() + 1.5, nil
	Send("N", run.id, run.n + 1)
	C_Timer.After(1.6, function()
		if runs[run.id] == run and Hosting(run) then
			Ready(run)
			F.Next(run)
		end
	end)
	return true
end

function F.Leave(id)
	local run = runs[id]
	if run then
		Fold(run)
		if run.pending then Try(run) end
	end
	if AB.db.fair and AB.db.fair.id == id then AB.db.fair = nil end
end

-- Någon har sagt att hen lämnar.
function F.Left(id, guid)
	local run = runs[id]
	if run then
		run.gone[guid] = true
		if run.pending then Try(run) end
	end
end

-- Mitt val. Svarar med värdet att skicka, eller nil om jag är värd och det redan är gjort.
function F.Choose(run, act, arg, secret)
	if secret then arg = arg .. Seal(run, secret) end
	arg = tostring(arg or "")
	run.choices[act .. ":" .. arg] = true
	Keep(run)
	return arg
end

-- De som spelet väntar på, eller nil.
function F.Missing(run)
	local mv, list = run.pending, {}
	for seat, id in ipairs(run.ids) do
		if not IsBot(id) and (not run.ready and not run.coms[seat] or mv and mv.draw and Needed(run, mv, seat) and not mv.links[seat]) then list[#list + 1] = id end
	end
	return list[1] and list
end

-- Lever omgången fortfarande, så vitt jag ser?
function F.Live(id)
	local run = runs[id]
	if not run or run.dead or run.lost or run.over then return false end
	local last = run.pending or run.log[run.n]
	return GetTime() - (last and last.at or run.started) < 120
end
-- Spelet ska vara slut, säger någon. Då har jag missat något, och frågar efter det.
function F.Nudge(id)
	local run = runs[id]
	if run and not run.over then run.seen = math.max(run.seen or 0, run.n + 1) end
end
-- Jag har missat början på en match: ber bordet att visa den.
function F.Ask(id) if not runs[id] then Send("N", id, 1) end end

-- Följer en match som andra spelar, i en turnering.
function F.Watch(id)
	if runs[id] or not heard[id] then return end
	HANDLERS.B(heard[id][1], heard[id][2], unpack(heard[id][3]))
end
function F.Forget(id)
	runs[id], heard[id] = nil, nil
end

---------------------------------------------------------------------------
-- Mottagna meddelanden: avsändaren, hela texten och fälten
---------------------------------------------------------------------------
function HANDLERS.B(sender, raw, id, app, base, list, params)
	base = tonumber(base)
	local lobby = AB.Lobbies[app]
	if not lobby or not base or not params then return end
	heard[id] = { sender, raw, { id, app, base, list, params } }
	local run, game = runs[id], lobby.game
	if run and run.raw == raw and not run.save and run.first and not lobby.Hosting() then Send(run.first) end -- värden saknar någons fingeravtryck
	if run and (run.raw == raw or base <= math.max(run.n, run.base)) and not (run.watch and game and game.id == id) then return end -- samma start igen, eller ett försök att använda gamla tal
	local ids, mine, seen, host = {}, false, {}, nil
	for guid in list:gmatch("[^,]+") do
		if seen[guid] then return end
		ids[#ids + 1], seen[guid] = guid, true
		mine = mine or guid == Me()
		if not IsBot(guid) and not host and not Forged(guid, sender) then host = guid end
	end
	if #ids < 2 or #ids > lobby.hooks.seats or not host then return end
	if mine and game and game.id == id then
		if lobby.Hosting() or Forged(game.host, sender) then return end
		-- Efter en omladdning gäller det sparade, om det är samma omgång.
		local rec = AB.db.fair
		if rec and rec.id == id and rec.base >= base then return end
		run = New(id, app, base, game.host, ids, params, { lobby = lobby, raw = raw })
		if not lobby.Agree(ids, { strsplit(",", params) }) then
			Alarm(run, "setup")
			return
		end
		Commit(run)
	elseif not mine and AB.Tour.Follows(id, ids, host) then
		New(id, app, base, host, ids, params, { watch = true, raw = raw })
	end
end

function HANDLERS.C(sender, _, id, base, seat, c)
	local run = runs[id]
	seat = tonumber(seat)
	if not run or run.save or tonumber(base) ~= run.base or not run.ids[seat] or run.coms[seat] or not c or #c ~= 32 or Forged(run.ids[seat], sender) then return end
	run.coms[seat] = c
	Ready(run)
end

-- Får avsändaren bestämma dragen? Är värden borta i en match jag bara tittar på får nästa vid bordet göra det.
local function Rules(run, sender)
	if not Forged(run.host, sender) then return true end
	if run.lobby and not run.left then
		return run.lobby.Taking() or Hosting(run) and run.hold ~= nil and GetTime() < run.hold -- någon hjälper mig ikapp när jag tar över
	end
	local unit = UnitFor(run.host)
	if unit and UnitIsConnected(unit) and not run.gone[run.host] then return false end
	for _, guid in ipairs(run.ids) do
		if not IsBot(guid) and guid ~= run.host and not Forged(guid, sender) then
			run.host = guid
			return true
		end
	end
end

function HANDLERS.M(sender, raw, id, n, by, seat, act, arg, r, c, open)
	local run = runs[id]
	n, by, seat = tonumber(n), tonumber(by), tonumber(seat)
	if not run or run.dead or not open or not n or not run.ids[by] or not seat or by == MySeat(run) and not run.fresh or not Rules(run, sender) then return end
	local mv = { n = n, by = by, seat = seat, act = act, arg = arg, r = r, c = c, open = open, draw = r ~= "", raw = raw }
	local old = run.pending and run.pending.n == n and run.pending or run.log[n]
	if old then
		if old.raw ~= raw then
			if old.by == by and not Forged(run.ids[by], sender) then Alarm(run, "two") end
		elseif run.sent[n] and MySeat(run) and GetTime() - (run.resent or 0) > 1 then
			run.resent = GetTime()
			Send(run.sent[n]) -- värden frågar igen, så mitt tal kom nog bort
		end
	elseif n == run.n + 1 then
		run.ready = run.ready or run.save ~= nil
		F.Accept(run, mv)
	elseif n > run.n then
		run.later[n] = mv
	end
end

function HANDLERS.L(sender, _, id, n, seat, r, c, open)
	local run = runs[id]
	n, seat = tonumber(n), tonumber(seat)
	if not run or run.dead or not open or not n or not run.ids[seat] then return end
	local relay, mv = Forged(run.ids[seat], sender), run.pending
	if n == run.drew and not relay and not run.coms[seat] and run.log[n] and run.log[n].links[seat] == r then
		run.coms[seat] = c -- jag hade bara fått talet av någon annan
		if mv then Try(run) end
	elseif mv and mv.n == n and mv.ok and run.coms[seat] then
		Link(run, mv, seat, r, c, open, relay)
		Try(run)
	elseif n > run.n then
		run.early[n] = run.early[n] or {}
		if not relay or not run.early[n][seat] then run.early[n][seat] = { r, c, open, relay } end
		if mv and mv.n == n then Try(run) end
	end
end

function HANDLERS.X(sender, _, id, n, seat)
	local run = runs[id]
	n, seat = tonumber(n), tonumber(seat)
	local mv = run and run.pending
	if not mv or run.dead or mv.n ~= n or not run.ids[seat] or Forged(run.host, sender) then return end
	if mv.links[seat] then
		-- Jag har redan talet, och då gäller det. Värden får det av mig om det kommit bort på vägen.
		if not Hosting(run) then Send("L", run.id, n, seat, mv.links[seat], "", mv.opens[seat] or "") end
	elseif Hosting(run) or Gone(run, seat) then
		run.skip[seat] = true
		Try(run)
	else
		run.since = run.since or GetTime()
		if GetTime() - run.since > 5 then Alarm(run, "drop") end
	end
end

-- Skickar om det jag har från drag n. all: även de andras delar, till den som tar över.
local function Again(run, n, all)
	local mine = MySeat(run)
	local host = Hosting(run) or run.over and run.host == Me()
	if n <= run.base + 1 then
		if host and run.raw then Send(run.raw) end
		if mine and run.first then Send(run.first) end
	end
	local last = run.pending and run.pending.n or run.n
	for k = math.max(n, last - KEEP + 1), last do
		local mv = run.log[k] or run.pending and run.pending.n == k and run.pending
		if mv and (host or all) then Send(mv.raw) end
		if mine and run.sent[k] then Send(run.sent[k]) end
		if mv and mv.draw and (host or all) then
			for seat, r in pairs(mv.links) do
				local id = run.ids[seat]
				local unit = not IsBot(id) and UnitFor(id)
				if seat ~= mine and seat ~= mv.by and (all or not unit or not UnitIsConnected(unit)) then Send("L", run.id, k, seat, r, "", mv.opens[seat] or "") end
			end
		end
	end
end
function HANDLERS.N(_, _, id, n)
	local run = runs[id]
	n = tonumber(n)
	if not run or run.dead or run.watch or run.left and not run.over or not n then return end
	-- Flera frågar ofta samtidigt. Ett svar räcker till alla.
	if run.answered and run.answered <= n and GetTime() - run.answeredAt < 1.5 then return end
	run.answered, run.answeredAt = n, GetTime()
	Again(run, n)
end
-- Någon tar över som värd och är på läge n.
function F.Help(id, n)
	local run = runs[id]
	if run and not run.watch and not run.left then Again(run, n + 1, true) end
end

-- Någon gör ett val och ber värden om det. Alla hör det.
function F.Said(id, guid, act, arg)
	local run = runs[id]
	for seat, other in ipairs(run and run.ids or {}) do
		if other == guid then
			run.said[seat .. act .. ":" .. arg] = GetTime()
			if run.pending and not run.pending.ok then Try(run) end
			return
		end
	end
end

function HANDLERS.E(sender, _, id, guid, code, n)
	local run = runs[id]
	if not run or run.left or guid == Me() or Forged(guid, sender) or not REASONS[code] then return end
	n = tonumber(n)
	for seat, other in ipairs(run.ids) do
		if other == guid and n then
			run.accused[n] = run.accused[n] or {}
			run.accused[n][seat] = code
			if not run.dead and not Hosting(run) and Witness(run, n, seat, code) then
				Alarm(run, code == "me" and "made" or code)
				return
			end
		end
	end
	run.gone[guid] = true
	if run.watch then return end
	AB.Print(NameOf(run, guid) .. " stopped playing " .. run.app .. ": " .. REASONS[code] .. ".")
end

---------------------------------------------------------------------------
-- Klockan: frågar efter det som saknas, och släpper den som inte svarar
---------------------------------------------------------------------------
local function Look(run)
	local now, mv = GetTime(), run.pending
	local wait = mv and now - mv.at or not run.ready and now - run.started or 0
	if mv then Try(run) end
	mv = run.pending
	if run.dead or run.over then return end
	local behind = next(run.later) ~= nil or run.seen and run.seen > (mv and mv.n or run.n)
	if behind then run.behind = run.behind or now else run.behind = nil end
	if (mv and wait > 2.5 or not run.ready and wait > 2.5 or behind and now - run.behind > 2) and now - run.asked > 2 then
		run.asked = now
		-- Saknar jag någons fingeravtryck behövs draget där det skickades.
		local from = run.n + 1
		for seat, id in ipairs(run.ids) do if run.ready and not IsBot(id) and not run.coms[seat] and run.drew then from = math.min(from, run.drew) end end
		if run.watch and wait > 60 then run.lost = true return end
		if mv and Hosting(run) and from > run.n then
			Send(mv.raw)
		elseif Hosting(run) and not run.ready then
			Send(run.raw)
			Send(run.first)
		else
			Send("N", run.id, from)
		end
	end
	if run.watch or run.left then return end
	local list = F.Missing(run)
	if list and wait > 3 and run.lobby.game and run.lobby.game.id == run.id then
		local names = {}
		for i, id in ipairs(list) do names[i] = NameOf(run, id):gsub("^You$", "you") end
		run.o.Message("Waiting for " .. table.concat(names, " and ") .. "...")
		run.o.Refresh()
	end
	if not Hosting(run) then return end
	for seat, id in ipairs(run.ids) do
		local missing = false
		for _, other in ipairs(list or {}) do missing = missing or other == id end
		if missing and id ~= Me() then
			local unit = UnitFor(id)
			local online = unit and UnitIsConnected(unit)
			if online and not run.gone[id] and now - spoke > 12 and wait < PATIENCE * 2 then
				-- Jag hör ingen alls. Då är det nog jag som tappat kontakten, inte hen.
			elseif run.dropping and run.dropping[id] and mv then
				Send("X", run.id, mv.n, seat)
			elseif run.gone[id] or wait > (not run.ready and START or online and PATIENCE or OFFLINE) then
				if run.ready then F.Drop(run, seat) else run.lobby.Unready(id) end
				return
			end
		end
	end
end

local ticking = false
function Wake()
	if ticking then return end
	ticking = true
	C_Timer.After(1, function()
		ticking = false
		local more = false
		local list = {}
		for _, run in pairs(runs) do list[#list + 1] = run end
		for _, run in ipairs(list) do
			if not run.dead and not run.over and not run.lost then
				more = true
				Look(run)
			end
		end
		if more then Wake() end
	end)
end

C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
local events = CreateFrame("Frame")
events:RegisterEvent("CHAT_MSG_ADDON")
events:SetScript("OnEvent", function(_, _, prefix, text, channel, sender)
	if issecretvalue and (issecretvalue(prefix) or issecretvalue(text)) then return end
	if prefix ~= PREFIX or not AB.Heard(channel) then return end -- alla ska få samma sak, så viskningar gäller inte
	local kind, rest = text:match("^(%u);(.+)$")
	if Forged(Me(), sender) then spoke = GetTime() end
	if HANDLERS[kind] then HANDLERS[kind](sender, text, strsplit(";", rest)) end
end)
