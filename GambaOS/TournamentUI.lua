-- Appen Tournament: inställningar och registrering, sedan en dashboard med nästa match, grupper, slutspel och resultat.
local _, AB = ...
local T, R = AB.Tour, AB.TourRules

local GOLD, GREEN, RED, DIM, WHITE = { 1, 0.8, 0.34 }, { 0.52, 0.95, 0.3 }, { 1, 0.42, 0.38 }, { 0.8, 0.68, 0.7 }, { 1, 1, 1 }
local ORD = { "1st", "2nd", "3rd", "4th", "5th" }
local MEDAL = { { 1, 0.85, 0.4 }, { 0.8, 0.85, 1 }, { 1, 0.65, 0.4 }, DIM, DIM }
local MAX_BUYIN, MAX_BONUS = 100000, 1000000

local win, kit, Label, Icon, Color, Comma
local empty, setup, people, tabs, views, foot, status
local tab, sure = "next", 0 -- sure: när Cancel trycktes första gången

---------------------------------------------------------------------------
-- Byggdelar
---------------------------------------------------------------------------
local function Card(parent, size)
	local f = CreateFrame("Frame", nil, parent)
	AB.Nine(f, "BACKGROUND", "tcard", 40 / 128, size or 12)
	return f
end

-- Knapp. Set(text, färg, func): grön är nästa steg, dov är resten. func = nil gör den grå.
local function Button(parent, size)
	local b = CreateFrame("Button", nil, parent)
	b.back = AB.Nine(b, "BACKGROUND", "tile", 40 / 128, 13)
	b.text = Label(b, size or 15)
	b.text:SetPoint("CENTER")
	local function Paint(k)
		local c = b.color or { 0.3, 0.2, 0.26 }
		AB.Paint(b.back, c[1] * k, c[2] * k, c[3] * k)
	end
	function b.Set(text, color, func)
		b.text:SetText(text)
		b.color, b.func = color, func
		b:SetAlpha(func and 1 or 0.45)
		Paint(1)
	end
	b:SetScript("OnEnter", function() if b.func then Paint(1.25) end end)
	b:SetScript("OnLeave", function() Paint(1) end)
	b:SetScript("OnClick", function() if b.func then b.func() end end)
	return b
end
local GO, QUIET, STOP = { 0.2, 0.55, 0.2 }, { 0.36, 0.2, 0.27 }, { 0.62, 0.17, 0.17 }

local function GameIcon(parent, size)
	local t = parent:CreateTexture(nil, "ARTWORK")
	t:SetSize(size, size)
	t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local mask = parent:CreateMaskTexture()
	mask:SetTexture(AB.TEX .. "tile.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(t)
	t:AddMaskTexture(mask)
	function t.Game(letter) t:SetTexture(AB.TEX .. T.Game(letter)[3] .. ".tga") end
	return t
end

-- Porträttet av spelare p i turneringen. Bottar får sin vanliga figur.
local function SetFace(face, p)
	face.Set({ guid = p.id, me = p.id == UnitGUID("player") })
end

-- Lista som rullas med mushjulet. Fill(rad, sak, nummer) fyller en rad.
local function List(parent, rowH, max, Build, Fill)
	local f = CreateFrame("Frame", nil, parent)
	f.rows, f.offset, f.items, f.fit = {}, 0, {}, 1
	for i = 1, max do f.rows[i] = Build(f) end
	f.more = Label(f, 12, DIM)
	f.more:SetPoint("BOTTOM", 0, 0)
	f:EnableMouseWheel(true)
	f:SetScript("OnMouseWheel", function(_, delta)
		f.offset = f.offset - delta
		f.Put(f.items)
	end)
	function f.Layout(w, h)
		f:SetSize(w, math.max(1, h))
		f.w, f.h = w, h
		for i, row in ipairs(f.rows) do
			row:SetSize(w, rowH - 3)
			AB.Move(row, "TOPLEFT", 0, -(i - 1) * rowH)
			if row.Layout then row.Layout(w) end
		end
	end
	function f.Put(items)
		f.items = items
		f.fit = AB.Clamp(math.floor((f.h + 3) / rowH), 0, max)
		if #items > f.fit then f.fit = AB.Clamp(math.floor((f.h - 13) / rowH), 0, max) end
		f.offset = AB.Clamp(f.offset, 0, math.max(0, #items - f.fit))
		for i, row in ipairs(f.rows) do
			local item = i <= f.fit and items[i + f.offset] or nil
			row:SetShown(item ~= nil)
			if item then Fill(row, item, i + f.offset) end
		end
		f.more:SetText(#items > f.fit and ("%d-%d of %d, scroll for more"):format(f.offset + 1, f.offset + f.fit, #items) or "")
	end
	return f
end

-- Knappar på rad där en är vald. list: { { värde, text } }
local function Choice(parent, title, list, Pick)
	local f = CreateFrame("Frame", nil, parent)
	f.title = Label(f, 13, DIM, true)
	f.title:SetPoint("TOPLEFT", 2, 0)
	f.title:SetText(title)
	f.bar = kit.Tabs(f, 14, list, function(value) if f.open then Pick(value) end end)
	f.bar:SetPoint("BOTTOMLEFT")
	function f.Layout(w)
		f:SetSize(w, 47)
		f.bar.Layout(w, 30)
	end
	function f.Set(value, open)
		f.open = open
		f.bar.current = value
		f.bar.Update()
	end
	return f
end

local function Field(parent, title, max, Commit)
	local f = CreateFrame("Frame", nil, parent)
	local label = Label(f, 13, DIM, true)
	label:SetPoint("TOPLEFT", 2, 0)
	label:SetText(title)
	local back = Card(f, 10)
	back:SetPoint("BOTTOMLEFT")
	local input = CreateFrame("EditBox", nil, back)
	f.input = input
	input:SetPoint("TOPLEFT", 10, 0)
	input:SetPoint("BOTTOMRIGHT", -26, 0)
	input:SetAutoFocus(false)
	input:SetNumeric(true)
	input:SetMaxLetters(#tostring(max))
	input:SetFont(STANDARD_TEXT_FONT, 16, "")
	input:SetTextColor(1, 0.9, 0.6)
	local g = Label(back, 15, GOLD)
	g:SetPoint("RIGHT", -11, 0)
	g:SetText("g")
	input:SetScript("OnEnterPressed", function() input:ClearFocus() end)
	input:SetScript("OnEscapePressed", function() input:ClearFocus() end)
	input:SetScript("OnEditFocusLost", function()
		Commit(AB.Clamp(tonumber(input:GetText()) or 0, 0, max))
	end)
	function f.Layout(w)
		f:SetSize(w, 47)
		back:SetSize(w, 30)
	end
	function f.Set(value, open)
		input:EnableMouse(open)
		back:SetAlpha(open and 1 or 0.6)
		if not input:HasFocus() then input:SetText(tostring(value)) end
	end
	return f
end

---------------------------------------------------------------------------
-- Innan start: inställningar och spelare
---------------------------------------------------------------------------
-- Flyttar 5 procent mellan första platsen och plats i. Bättre placering får aldrig mindre.
local function CanShift(e, i, step)
	local s = e.split
	local first, now = s[1] - step, s[i] + step
	return now >= 5 and first >= (i == 2 and now or s[2]) and (i == 2 or now <= s[i - 1]) and (not s[i + 1] or now >= s[i + 1])
end

local function BuildSetup()
	local f = CreateFrame("Frame", nil, win)
	f.gamesTitle = Label(f, 13, DIM, true)
	f.gamesTitle:SetText("Games")
	f.games = {}
	for i, g in ipairs(T.GAMES) do
		local b = CreateFrame("Button", nil, f)
		b.icon = GameIcon(b, 42)
		b.icon:SetPoint("CENTER")
		b.icon.Game(g[1])
		b.check = Label(b, 12)
		b.check:SetPoint("TOP", b, "BOTTOM", 0, 1)
		b:SetScript("OnClick", function()
			local e = T.State()
			if not T.Owner() or e.phase ~= "l" then return end
			T.Setup(function(s)
				local list, on = {}, false
				for _, c in ipairs(s.games) do if c == g[1] then on = true else list[#list + 1] = c end end
				if not on then list[#list + 1] = g[1] end
				if #list > 0 then s.games = list end -- minst ett spel
			end)
		end)
		b:SetScript("OnEnter", function()
			GameTooltip:SetOwner(b, "ANCHOR_BOTTOMRIGHT")
			GameTooltip:SetText(g[2])
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		f.games[i] = b
	end
	f.buyin = Field(f, "Buy in per player", MAX_BUYIN, function(v)
		local e = T.State()
		if e and T.Owner() and e.phase == "l" and v ~= e.buyin then T.Setup(function(s) s.buyin = v end) end
	end)
	f.bonus = Field(f, "Added by the leader", MAX_BONUS, function(v)
		local e = T.State()
		if e and T.Owner() and e.phase == "l" and v ~= e.bonus then T.Setup(function(s) s.bonus = v end) end
	end)
	f.places = Choice(f, "Paid places", { { 1, "1" }, { 2, "2" }, { 3, "3" }, { 4, "4" }, { 5, "5" } }, function(v)
		T.Setup(function(s) s.places, s.split = v, { unpack(R.SPLITS[v]) } end)
	end)
	f.rounds = Choice(f, "Group matches each", { { 1, "1" }, { 2, "2" }, { 3, "3" }, { 4, "4" }, { 5, "5" } }, function(v) T.Setup(function(s) s.rounds = v end) end)
	f.advance = Choice(f, "Through per group", { { 0, "Auto" }, { 1, "1" }, { 2, "2" }, { 4, "4" } }, function(v) T.Setup(function(s) s.advance = v end) end)
	f.prizes = {}
	for i = 1, 5 do
		local c = Card(f, 12)
		c.place = Label(c, 13, MEDAL[i])
		c.place:SetPoint("TOP", 0, -6)
		c.place:SetText(ORD[i])
		c.part = Label(c, 17)
		c.part:SetPoint("TOP", 0, -22)
		c.gold = Label(c, 12, GOLD)
		c.gold:SetPoint("TOP", 0, -42)
		if i > 1 then
			for k, step in ipairs({ -5, 5 }) do
				local b = Button(c, 15)
				b:SetSize(26, 20)
				b:SetPoint(k == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT", k == 1 and 7 or -7, 6)
				c[k] = b
				b.step = step
			end
		end
		f.prizes[i] = c
	end
	f.info = AB.Text(f, 13)
	Color(f.info, DIM)
	f.info:SetJustifyH("LEFT")

	-- Svarar med höjden.
	function f.Layout(w)
		AB.Move(f.gamesTitle, "TOPLEFT", 2, 0)
		for i, b in ipairs(f.games) do
			b:SetSize(48, 46)
			AB.Move(b, "TOPLEFT", (i - 1) * math.min(62, (w - 48) / (#f.games - 1)), -16)
		end
		local half = (w - 8) / 2
		f.buyin.Layout(half)
		AB.Move(f.buyin, "TOPLEFT", 0, -80)
		f.bonus.Layout(half)
		AB.Move(f.bonus, "TOPLEFT", half + 8, -80)
		f.places.Layout(w)
		AB.Move(f.places, "TOPLEFT", 0, -133)
		for i, c in ipairs(f.prizes) do
			c:SetSize((w - 16) / 5, 84)
			AB.Move(c, "TOPLEFT", (i - 1) * ((w - 16) / 5 + 4), -185)
		end
		f.rounds.Layout(half)
		AB.Move(f.rounds, "TOPLEFT", 0, -275)
		f.advance.Layout(half)
		AB.Move(f.advance, "TOPLEFT", half + 8, -275)
		f.info:SetWidth(w - 4)
		AB.Move(f.info, "TOPLEFT", 2, -329)
		f:SetSize(w, 366)
		return 366
	end

	function f.Refresh(e)
		local own = T.Owner()
		local solo = not IsInGroup()
		for i, g in ipairs(T.GAMES) do
			local on = false
			for _, c in ipairs(e.games) do on = on or c == g[1] end
			local b = f.games[i]
			b.icon:SetDesaturated(not on)
			b.icon:SetAlpha(on and 1 or 0.35)
			b.check:SetText(on and "On" or "Off")
			Color(b.check, on and GREEN or DIM)
		end
		f.buyin.Set(e.buyin, own and not solo)
		f.bonus.Set(e.bonus, own and not solo)
		f.places.Set(e.places, own)
		f.rounds.Set(e.rounds, own)
		f.advance.Set(e.advance, own)
		local n = T.Entered()
		local prizes = R.Prizes(e, n)
		for i, c in ipairs(f.prizes) do
			local paid = i <= e.places
			c:SetAlpha(paid and 1 or 0.3)
			c.part:SetText(paid and e.split[i] .. "%" or "-")
			c.gold:SetText(paid and R.Pot(e, n) > 0 and Comma(prizes[i]) .. "g" or "")
			for k = 1, i > 1 and 2 or 0 do
				local b = c[k]
				b:SetShown(own and paid)
				b.Set(k == 1 and "-" or "+", QUIET, paid and CanShift(e, i, b.step) and function()
					T.Setup(function(s) if CanShift(s, i, b.step) then s.split[i], s.split[1] = s.split[i] + b.step, s.split[1] - b.step end end)
				end or nil)
			end
		end
		local text = R.Pot(e, n) > 0 and "Pot with " .. n .. " in: " .. Comma(R.Pot(e, n)) .. "g. " or "Playing for the glory. "
		if n >= R.MIN then
			local adv = R.Advancing(n, e.advance)
			text = text .. R.Count(n, e.rounds) .. " group matches, then the top " .. (adv == 1 and "player" or adv) .. " of each group plays the " .. (adv == 1 and "final" or adv == 2 and "semifinals" or "quarterfinals") .. "."
		else
			text = text .. "At least " .. R.MIN .. " players."
		end
		f.info:SetText(text)
	end
	return f
end

local FLAGS = { y = { "In", GREEN }, w = { "Has not answered", GOLD }, n = { "Sitting out", DIM }, x = { "No answer yet", DIM } }

local function BuildPeople()
	local f = CreateFrame("Frame", nil, win)
	f.title = Label(f, 16, GOLD, true)
	f.title:SetPoint("TOPLEFT", 2, -3)
	f.bot = Button(f, 13)
	f.bot:SetSize(86, 24)
	f.bot:SetPoint("TOPRIGHT")
	f.list = List(f, 38, 16, function(parent)
		local row = Card(parent, 12)
		row.face = kit.Face(row)
		row.face.Size(30)
		row.face:SetPoint("LEFT", 5, 0)
		row.name = Label(row, 15, nil, true)
		row.name:SetPoint("LEFT", 42, 0)
		row.flag = Label(row, 13)
		row.kick = CreateFrame("Button", nil, row)
		row.kick:SetSize(26, 26)
		row.kick:SetPoint("RIGHT", -4, 0)
		local x = Label(row.kick, 16, RED)
		x:SetPoint("CENTER")
		x:SetText("x")
		row.kick:SetScript("OnClick", function() T.Remove(row.index) end)
		function row.Layout(w) row.name:SetWidth(w - 190) end
		return row
	end, function(row, p, i)
		local me = p.id == UnitGUID("player")
		row.index = i
		SetFace(row.face, p)
		row.name:SetText(p.name .. (me and " (you)" or ""))
		Color(row.name, me and GOLD or WHITE)
		local flag = FLAGS[p.flag] or FLAGS.x
		row.flag:SetText(flag[1])
		Color(row.flag, flag[2])
		local kick = T.Owner() and not me and p.flag ~= "n"
		row.kick:SetShown(kick)
		AB.Move(row.flag, "RIGHT", kick and -32 or -12, 0)
	end)
	f.list:SetPoint("TOPLEFT", 0, -30)
	function f.Layout(w, h)
		f:SetSize(w, h)
		f.list.Layout(w, h - 30)
	end
	function f.Refresh(e)
		f.title:SetText("Players " .. T.Entered() .. " / " .. #e.players)
		f.bot:SetShown(T.Owner() and e.buyin + e.bonus == 0)
		f.bot.Set("Add bot", QUIET, #e.players < R.MAX and T.AddBot or nil)
		f.list.Put(e.players)
	end
	return f
end

---------------------------------------------------------------------------
-- Dashboarden: nästa match
---------------------------------------------------------------------------
local ORDER = { l = 1, r = 2, p = 3 }

-- En rad med en match: spelet, spelarna och läget.
local function MatchRow(parent)
	local row = Card(parent, 12)
	row.icon = GameIcon(row, 30)
	row.icon:SetPoint("LEFT", 7, 0)
	row.names = Label(row, 14, nil, true)
	row.names:SetPoint("TOPLEFT", 45, -6)
	row.info = Label(row, 12, DIM, true)
	row.info:SetPoint("BOTTOMLEFT", 45, 6)
	row.state = Label(row, 13)
	row.state:SetPoint("RIGHT", -12, 0)
	row.skip = Button(row, 12)
	row.skip:SetSize(78, 26)
	row.skip:SetPoint("RIGHT", -7, 0)
	function row.Layout(w) row.names:SetWidth(w - 145) end
	return row
end
local function Versus(m)
	local names = {}
	for i, s in ipairs(m.seats) do names[i] = T.Name(s) end
	return table.concat(names, #m.seats > 2 and ", " or " vs ")
end
local function FillMatch(row, item)
	local e, m = T.State(), item.m
	row.icon.Game(m.game)
	row.names:SetText(item.text or Versus(m))
	Color(row.names, item.mine and GOLD or WHITE)
	row.info:SetText(R.STAGES[m.stage] .. ", " .. T.Game(m.game)[2])
	local skip = m.state ~= "d" and T.CanSkip(m)
	row.skip:SetShown(skip)
	row.state:SetShown(not skip)
	if skip then
		row.skip.Set("Walkover", STOP, function() T.Skip(item.n) end)
	elseif m.state == "r" then
		local ready = 0
		for s, seat in ipairs(m.seats) do if T.IsReady(m, s) or e.players[seat].id:sub(1, 1) == "b" then ready = ready + 1 end end
		row.state:SetText(ready .. "/" .. #m.seats .. " ready")
		Color(row.state, GOLD)
	else
		row.state:SetText(m.state == "l" and "Live" or m.state == "p" and "Up next" or "")
		Color(row.state, m.state == "l" and GREEN or DIM)
	end
end

local function Mine(m)
	local me = T.Mine()
	for _, s in ipairs(m.seats) do if s == me then return true end end
	return false
end

local function BuildNext()
	local f = CreateFrame("Frame", nil, win)
	f.hero = CreateFrame("Frame", nil, f)
	AB.Nine(f.hero, "BACKGROUND", "tframe", 36 / 128, 24)
	f.top = Label(f.hero, 13, GOLD)
	f.top:SetPoint("TOP", 0, -14)
	f.icon = GameIcon(f.hero, 46)
	f.icon:SetPoint("LEFT", 20, 4)
	f.cup = Icon(f.hero, "trophy", 50)
	f.cup:SetPoint("LEFT", 18, 4)
	f.big = Label(f.hero, 21, nil, true)
	f.big:SetPoint("TOPLEFT", 80, -34)
	f.small = Label(f.hero, 14, DIM, true)
	f.small:SetPoint("TOPLEFT", 80, -62)
	f.go = Button(f.hero, 17)
	f.go:SetPoint("BOTTOM", 0, 19)
	f.prize = AB.Text(f, 13)
	Color(f.prize, GOLD)
	f.title = Label(f, 16, GOLD, true)
	f.list = List(f, 45, 16, MatchRow, FillMatch)
	-- När allt är slut: prispallen i stället för matcherna.
	f.podium = List(f, 50, 5, function(parent)
		local row = Card(parent, 13)
		row.medal = Icon(row, "laurel", 34)
		row.medal:SetPoint("CENTER", row, "LEFT", 26, 0)
		row.place = Label(row, 15)
		row.place:SetPoint("CENTER", row, "LEFT", 26, 0)
		row.face = kit.Face(row)
		row.face.Size(38)
		row.face:SetPoint("LEFT", 50, 0)
		row.name = Label(row, 17, nil, true)
		row.name:SetPoint("LEFT", 98, 0)
		row.gold = Label(row, 17, GREEN)
		row.gold:SetPoint("RIGHT", -14, 0)
		function row.Layout(w) row.name:SetWidth(w - 200) end
		return row
	end, function(row, item)
		local c = MEDAL[item.place]
		row.medal:SetVertexColor(c[1], c[2], c[3])
		row.place:SetText(item.place)
		Color(row.place, c)
		SetFace(row.face, T.State().players[item.i])
		row.name:SetText(T.Name(item.i))
		Color(row.name, item.i == T.Mine() and GOLD or WHITE)
		row.gold:SetText(item.gold > 0 and "+" .. Comma(item.gold) .. "g" or "")
	end)

	function f.Layout(w, h)
		f:SetSize(w, h)
		f.w, f.h = w, h
		f.hero:SetSize(w, 148)
		AB.Move(f.hero, "TOP", 0, 0)
		f.big:SetWidth(w - 100)
		f.small:SetWidth(w - 100)
		f.go:SetSize(math.min(260, w - 60), 36)
		f.prize:SetWidth(w - 8)
		AB.Move(f.prize, "TOP", 0, -154)
		AB.Move(f.title, "TOPLEFT", 2, -188)
		AB.Move(f.list, "TOPLEFT", 0, -211)
		f.list.Layout(w, h - 211)
		AB.Move(f.podium, "TOPLEFT", 0, -211)
		f.podium.Layout(w, h - 211)
	end

	local function Hero(top, big, small, letter, text, color, func)
		f.top:SetText(top)
		f.big:SetText(big)
		f.small:SetText(small)
		f.icon:SetShown(letter ~= nil)
		f.cup:SetShown(letter == nil)
		if letter then f.icon.Game(letter) end
		f.go:SetShown(text ~= nil)
		if text then f.go.Set(text, color, func) end
	end

	function f.Refresh(e)
		local me = T.Mine()
		local n, m, s = T.Next()
		local places = R.Places(e)
		if e.phase == "d" then
			local w = T.Name(places[1])
			Hero("Champion", w, w == "You" and "You win the tournament!" or "wins the tournament!", nil,
				T.Leader() and "New tournament" or nil, GO, T.New)
		elseif not me then
			Hero("Tournament", "You are watching", "Good seats, too.")
		elseif not n then
			if R.Out(e, me) then
				Hero("Knocked out", "Your run is over", "Stay and see who wins.")
			else
				local place
				for p, i in pairs(places) do if i == me then place = p end end
				Hero(place and "All played" or "Still in it", place and "You finish " .. ORD[place] or "Waiting for the others", place and "The other matches are still on." or "Your next match shows up here.")
			end
		else
			local top, big = "Your " .. (m.state == "l" and "match" or "next match") .. ": " .. R.STAGES[m.stage], "vs " .. T.Opponents(m, m.seats[s])
			local game = T.Game(m.game)[2]
			if m.state == "p" then
				Hero(top, big, game .. ". Someone is still playing.", m.game)
			elseif m.state == "r" then
				local other = T.Busy()
				if T.IsReady(m, s) then
					Hero(top, big, game, m.game, "Waiting for the others...", QUIET)
				else
					Hero(top, big, other and "Finish your game of " .. other .. " first." or game, m.game, "I'm ready", GO, not other and function() T.Ready() end or nil)
				end
			else
				local L = AB.Lobbies[T.Game(m.game)[2]]
				if T.CanRestart() then
					Hero(top, big, "The game was closed.", m.game, "Play it again", GO, T.Restart)
				else
					Hero(top, big, game .. " is on!", m.game, "Go to the game", GO, function() L.hooks.Open() end)
				end
			end
		end
		local prizes, text = R.Prizes(e), {}
		for i = 1, e.places do text[i] = ORD[i] .. " " .. Comma(prizes[i]) .. "g" end
		f.prize:SetText(R.Pot(e) > 0 and "Pot " .. Comma(R.Pot(e)) .. "g:  " .. table.concat(text, "  ") or "Free tournament, no gold at stake")
		local over = e.phase == "d"
		f.list:SetShown(not over)
		f.podium:SetShown(over)
		f.title:SetText(over and "Final standings" or "Now and next")
		if over then
			local list = {}
			for i = 1, 5 do if places[i] then list[#list + 1] = { place = i, i = places[i], gold = i <= e.places and prizes[i] or 0 } end end
			f.podium.Put(list)
		else
			local list = {}
			for k, match in ipairs(e.matches) do if match.state ~= "d" then list[#list + 1] = { n = k, m = match, mine = Mine(match) } end end
			table.sort(list, function(x, y)
				if x.m.state ~= y.m.state then return ORDER[x.m.state] < ORDER[y.m.state] end
				return x.n < y.n
			end)
			f.list.Put(list)
		end
	end
	return f
end

---------------------------------------------------------------------------
-- Dashboarden: grupperna
---------------------------------------------------------------------------
local COLS = { { "P", 118 }, { "W", 90 }, { "L", 62 }, { "Pts", 26 } } -- avstånd från högerkanten

local function BuildGroup(parent, group)
	local f = CreateFrame("Frame", nil, parent)
	f.title = Label(f, 16, GOLD, true)
	f.title:SetPoint("TOPLEFT", 2, 0)
	f.title:SetText(R.STAGES[tostring(group)])
	for _, c in ipairs(COLS) do
		local t = Label(f, 12, DIM)
		t:SetPoint("CENTER", f, "TOPRIGHT", -c[2], -9)
		t:SetText(c[1])
	end
	f.list = List(f, 31, 20, function(p)
		local row = Card(p, 10)
		row.through = row:CreateTexture(nil, "ARTWORK")
		row.through:SetColorTexture(GREEN[1], GREEN[2], GREEN[3])
		row.through:SetSize(3, 16)
		row.through:SetPoint("LEFT", 5, 0)
		row.place = Label(row, 13, DIM)
		row.place:SetPoint("CENTER", row, "LEFT", 20, 0)
		row.name = Label(row, 14, nil, true)
		row.name:SetPoint("LEFT", 34, 0)
		row.cells = {}
		for i, c in ipairs(COLS) do
			row.cells[i] = Label(row, i == 4 and 15 or 13)
			row.cells[i]:SetPoint("CENTER", row, "RIGHT", -c[2], 0)
		end
		function row.Layout(w) row.name:SetWidth(w - 34 - 132) end
		return row
	end, function(row, r, place)
		local e = T.State()
		local p, me, out = e.players[r.i], r.i == T.Mine(), R.Out(e, r.i)
		row.through:SetShown(place <= e.advance)
		row.place:SetText(place)
		row.name:SetText(p.name .. (p.flag == "g" and " (left)" or ""))
		Color(row.name, me and GOLD or WHITE)
		for i, v in ipairs({ r.played, r.won, r.lost, r.points }) do row.cells[i]:SetText(v) end
		row:SetAlpha(out and 0.45 or 1)
	end)
	f.list:SetPoint("TOPLEFT", 0, -20)
	function f.Layout(w, h)
		f:SetSize(w, h)
		f.list.Layout(w, h - 20)
	end
	function f.Refresh(e) f.list.Put((R.Table(e, group))) end
	return f
end

local function BuildGroups()
	local f = CreateFrame("Frame", nil, win)
	f[1], f[2] = BuildGroup(f, 1), BuildGroup(f, 2)
	f.foot = Label(f, 12, DIM)
	f.foot:SetPoint("BOTTOM", 0, 0)
	function f.Layout(w, h)
		f:SetSize(w, h)
		h = h - 18
		if w >= 620 then
			for i = 1, 2 do
				f[i].Layout((w - 12) / 2, h)
				AB.Move(f[i], "TOPLEFT", (i - 1) * ((w + 12) / 2), 0)
			end
		else
			for i = 1, 2 do
				f[i].Layout(w, (h - 10) / 2)
				AB.Move(f[i], "TOPLEFT", 0, -(i - 1) * (h + 10) / 2)
			end
		end
	end
	function f.Refresh(e)
		f[1].Refresh(e)
		f[2].Refresh(e)
		f.foot:SetText("A win is " .. R.POINTS .. " points. Green goes through, faded is out.")
	end
	return f
end

---------------------------------------------------------------------------
-- Dashboarden: slutspelet
---------------------------------------------------------------------------
-- Namnen innan matchen finns.
local function Expected(e)
	local n = e.advance
	local out = { S = {}, Q = {}, F = {}, T = {}, V = {} }
	if n == 4 then
		out.Q = { { "1st Group A", "4th Group B" }, { "2nd Group B", "3rd Group A" }, { "1st Group B", "4th Group A" }, { "2nd Group A", "3rd Group B" } }
		out.S = { { "Quarterfinal 1", "Quarterfinal 2" }, { "Quarterfinal 3", "Quarterfinal 4" } }
	elseif n == 2 then
		out.S = { { "1st Group A", "2nd Group B" }, { "1st Group B", "2nd Group A" } }
	end
	out.F[1] = n == 1 and { "1st Group A", "1st Group B" } or { "Semifinal 1", "Semifinal 2" }
	if e.places >= 3 then out.T[1] = n == 1 and { "2nd Group A", "2nd Group B" } or { "Loser semi 1", "Loser semi 2" } end
	if e.places >= 5 then out.V[1] = n == 4 and { "Loser quarter 1", "Loser quarter 2", "Loser quarter 3", "Loser quarter 4" } or { "3rd Group A", "3rd Group B" } end
	return out
end

local function BuildFinals()
	local f = CreateFrame("Frame", nil, win)
	local boxes, lines = {}, {}
	for i = 1, 9 do
		local b = Card(f, 11)
		b.title = Label(b, 12, GOLD)
		b.title:SetPoint("BOTTOM", b, "TOP", 0, 1)
		b.seats = {}
		for s = 1, 4 do
			local t = Label(b, 13, nil, true)
			t:SetPoint("TOPLEFT", 10, -6 - (s - 1) * 19)
			b.seats[s] = t
		end
		boxes[i] = b
	end
	for i = 1, 18 do
		lines[i] = f:CreateTexture(nil, "BACKGROUND")
		lines[i]:SetColorTexture(0.95, 0.72, 0.36, 0.55)
	end
	function f.Layout(w, h)
		f:SetSize(w, h)
		f.w, f.h = w, h
	end
	function f.Refresh(e)
		local used, drawn = 0, 0
		local wait = Expected(e)
		local cols = e.advance == 4 and { "Q", "S", "F" } or e.advance == 2 and { "S", "F" } or { "F" }
		local gap = f.w > 500 and 34 or 16
		local bw = math.min(210, (f.w - gap * (#cols - 1)) / #cols)
		local left = (f.w - bw * #cols - gap * (#cols - 1)) / 2
		local function Box(stage, k, x, y)
			local m = R.Stage(e, stage)[k]
			local names = m and m.seats or wait[stage][k]
			used = used + 1
			local b = boxes[used]
			b:SetSize(bw, 8 + #names * 19)
			AB.Move(b, "TOPLEFT", x, -y)
			b.title:SetText(R.STAGES[stage] .. ((stage == "Q" or stage == "S") and " " .. k or ""))
			local winner = m and R.Winner(m)
			for s, t in ipairs(b.seats) do
				local who = names[s]
				t:SetShown(who ~= nil)
				t:SetWidth(bw - 18)
				if who and m then
					t:SetText(T.Name(who))
					Color(t, winner == who and GREEN or winner and DIM or who == T.Mine() and GOLD or WHITE)
					t:SetAlpha(winner and winner ~= who and 0.6 or 1)
				elseif who then
					t:SetText(who)
					Color(t, DIM)
					t:SetAlpha(0.7)
				end
			end
			b:SetShown(true)
		end
		local function Line(x, y, w, h)
			drawn = drawn + 1
			lines[drawn]:SetSize(math.max(1.5, w), math.max(1.5, h))
			AB.Move(lines[drawn], "TOPLEFT", x, -y)
			lines[drawn]:Show()
		end
		local step, first = 76, 22 -- avståndet mellan matcherna i första kolumnen
		local ys = {}
		for c, stage in ipairs(cols) do
			local count = 2 ^ (#cols - c)
			ys[c] = {}
			local x = left + (c - 1) * (bw + gap)
			for k = 1, count do
				local y = c == 1 and first + (k - 1) * step or (ys[c - 1][k * 2 - 1] + ys[c - 1][k * 2]) / 2
				ys[c][k] = y
				Box(stage, k, x, y)
				if c > 1 then
					local a, b = ys[c - 1][k * 2 - 1] + 23, ys[c - 1][k * 2] + 23
					Line(x - gap, a, gap / 2, 0)
					Line(x - gap, b, gap / 2, 0)
					Line(x - gap / 2, a, 0, b - a + 1.5)
					Line(x - gap / 2, (a + b) / 2, gap / 2, 0)
				end
			end
		end
		-- Matcherna om de lägre priserna under trädet.
		local y = first + (2 ^ (#cols - 1)) * step + 14
		local extra = {}
		if wait.T[1] then extra[#extra + 1] = "T" end
		local three = #R.Members(e, 2) >= 3 -- annars får gruppens ensamma trea femte platsen
		if wait.V[1] and (three or e.advance == 4) then extra[#extra + 1] = "V" end
		for i, stage in ipairs(extra) do Box(stage, 1, (f.w - #extra * bw - (#extra - 1) * gap) / 2 + (i - 1) * (bw + gap), y) end
		for i = used + 1, #boxes do boxes[i]:Hide() end
		for i = drawn + 1, #lines do lines[i]:Hide() end
	end
	return f
end

---------------------------------------------------------------------------
-- Dashboarden: alla resultat
---------------------------------------------------------------------------
local function BuildLog()
	local f = CreateFrame("Frame", nil, win)
	f.list = List(f, 45, 16, MatchRow, FillMatch)
	f.list:SetPoint("TOPLEFT")
	f.empty = Label(f, 14, DIM)
	f.empty:SetPoint("TOP", 0, -40)
	f.empty:SetText("No results yet.")
	function f.Layout(w, h)
		f:SetSize(w, h)
		f.list.Layout(w, h)
	end
	function f.Refresh(e)
		local list = {}
		for n = #e.matches, 1, -1 do
			local m = e.matches[n]
			local w = R.Winner(m)
			if w then list[#list + 1] = { n = n, m = m, mine = Mine(m), text = T.Name(w) .. " beat " .. T.Opponents(m, w):gsub(UnitName("player"), function() return w ~= T.Mine() and "you" or nil end) } end
		end
		f.empty:SetShown(#list == 0)
		f.list.Put(list)
	end
	return f
end

---------------------------------------------------------------------------
-- Fönstret
---------------------------------------------------------------------------
local function BuildEmpty()
	local f = CreateFrame("Frame", nil, win)
	f:SetAllPoints()
	local cup = Icon(f, "trophy", 120)
	cup:SetPoint("CENTER", 0, 110)
	f.text = AB.Text(f, 16)
	f.text:SetPoint("TOP", cup, "BOTTOM", 0, -14)
	f.go = Button(f, 18)
	f.go:SetSize(240, 44)
	f.go:SetPoint("TOP", f.text, "BOTTOM", 0, -20)
	return f
end

local function Badge(e)
	local n, m, s = T.Next()
	local p = e and e.phase == "l" and e.players[T.Mine() or 0]
	AB.SetBadge("Tournament", (n and m.state == "r" and not T.IsReady(m, s) or p and p.flag == "w") and 1 or 0)
end

local W, H = 0, 0
local function Layout(w, h, head)
	W, H = w, h
	local wide = w >= 760
	AB.Move(status, "TOP", win, "TOP", 0, -head + 8)
	local top, bottom = head + 14, 52
	local inner, body = w - 24, h - top - bottom
	foot:SetSize(inner, 38)
	AB.Move(foot, "BOTTOM", 0, 9)
	if wide then
		local half = (inner - 16) / 2
		setup.Layout(half)
		AB.Move(setup, "TOPLEFT", 12, -top)
		people.Layout(half, body)
		AB.Move(people, "TOPRIGHT", -12, -top)
		views.next.Layout(half - 30, body)
		AB.Move(views.next, "TOPLEFT", 12, -top)
		tabs[2].Layout(half + 30, 34)
		AB.Move(tabs[2], "TOPRIGHT", -12, -top)
		for _, key in ipairs({ "groups", "finals", "log" }) do
			views[key].Layout(half + 30, body - 44)
			AB.Move(views[key], "TOPRIGHT", -12, -top - 44)
		end
	else
		local used = setup.Layout(inner)
		AB.Move(setup, "TOP", 0, -top)
		people.Layout(inner, body - used - 6)
		AB.Move(people, "TOP", 0, -top - used - 6)
		tabs[1].Layout(inner, 34)
		AB.Move(tabs[1], "TOP", 0, -top)
		for _, view in pairs(views) do
			view.Layout(inner, body - 44)
			AB.Move(view, "TOP", 0, -top - 44)
		end
	end
end

local STATUS = { l = "Registration is open", o = "Drawing the groups", g = "Group stage", k = "Playoffs", d = "Finished", x = "Cancelled" }

local function Foot(e)
	local a, b = foot[1], foot[2]
	local list = {}
	if e and e.phase == "l" then
		local mine = e.players[T.Mine() or 0]
		if T.Owner() then
			local why = T.Blocked()
			list[1] = { "Start tournament", GO, not why and function()
				setup.buyin.input:ClearFocus()
				setup.bonus.input:ClearFocus()
				T.Start()
			end or nil }
		elseif mine and mine.flag ~= "y" then
			list[1] = { e.buyin > 0 and "I'm in for " .. Comma(e.buyin) .. "g" or "I'm in", GO, T.Join }
		end
		if mine and not T.Owner() and mine.flag ~= "n" then list[#list + 1] = { "Sit out", QUIET, T.Decline } end
	end
	if e and T.Owner() and T.Active() then
		local again = GetTime() - sure < 4
		list[#list + 1] = { again and "Sure? Click again" or "Cancel tournament", again and STOP or QUIET, function()
			if GetTime() - sure < 4 then
				sure = 0
				T.Cancel()
			else
				sure = GetTime()
				T.OnChange()
			end
		end }
	end
	local w = (W - 24 - 8 * (#list - 1)) / math.max(1, #list)
	for i, button in ipairs({ a, b }) do
		local spec = list[i]
		button:SetShown(spec ~= nil)
		if spec then
			button:SetSize(math.min(w, 320), 38)
			AB.Move(button, "CENTER", (i - (#list + 1) / 2) * (math.min(w, 320) + 8), 0)
			button.Set(unpack(spec, 1, 3))
		end
	end
end

local function Refresh()
	if not win then return end
	local e = T.State()
	Badge(e)
	if not win:IsVisible() then return end
	win.Apply()
	local wide = W >= 760
	local phase = e and e.phase
	local play = phase == "g" or phase == "k" or phase == "d"
	if wide and tab == "next" then tab = "groups" end
	empty:SetShown(not e or phase == "x" or phase == "o")
	setup:SetShown(phase == "l")
	people:SetShown(phase == "l")
	tabs[1]:SetShown(play and not wide)
	tabs[2]:SetShown(play and wide)
	for key, view in pairs(views) do view:SetShown(play and (key == tab or wide and key == "next")) end
	foot:SetShown(phase ~= "x" and e ~= nil)
	status:SetText(phase == "l" and T.Owner() and T.Blocked() or STATUS[phase or ""] or "")
	if empty:IsShown() then
		local lead = T.Leader()
		empty.text:SetText(phase == "o" and "Drawing the groups...\nEvery player's computer takes part,\nso nobody can control the draw." or (phase == "x" and (e.why or "The tournament was cancelled.") .. "\n\n" or "") ..
			(lead and "Everyone in your party or raid with GambaOS\nis signed up automatically." or "Only " .. T.LeaderName() .. " can start a tournament,\nas the leader of the group."))
		empty.go:SetShown(lead and phase ~= "o")
		empty.go.Set("New tournament", GO, T.New)
	elseif phase == "l" then
		setup.Refresh(e)
		people.Refresh(e)
	else
		for i = 1, 2 do
			tabs[i].current = tab
			tabs[i].Update()
		end
		for _, view in pairs(views) do if view:IsShown() then view.Refresh(e) end end
	end
	Foot(e)
end

function AB.BuildTournament(d)
	kit, Comma = AB.StatsKit, AB.DeathArt.Comma
	Label, Icon, Color = kit.Label, kit.Icon, kit.Color
	win = AB.Window(d, {
		key = "tournament", title = "Tournament", bare = true,
		x = 300, y = 90, w = 960, h = 700,
		minW = 400, maxW = 1100, maxH = 860, phoneH = 756,
		MinH = function() return 640 end,
		Layout = Layout,
		Refresh = function() Refresh() end,
	})
	AB.Nine(win, "BACKGROUND", "shadow", 0.45, 40, 14, -8)
	AB.Paint(AB.Nine(win, "BACKGROUND", "tile", 40 / 128, 24, 0, -7), 0.13, 0.045, 0.075)
	Color(win.title, GOLD)
	status = Label(win, 13, DIM)
	empty, setup, people = BuildEmpty(), BuildSetup(), BuildPeople()
	views = { next = BuildNext(), groups = BuildGroups(), finals = BuildFinals(), log = BuildLog() }
	local function Pick(key)
		tab = key
		Refresh()
	end
	tabs = {
		kit.Tabs(win, 14, { { "next", "Next" }, { "groups", "Groups" }, { "finals", "Finals" }, { "log", "Results" } }, Pick),
		kit.Tabs(win, 14, { { "groups", "Groups" }, { "finals", "Finals" }, { "log", "Results" } }, Pick),
	}
	foot = CreateFrame("Frame", nil, win)
	foot[1], foot[2] = Button(foot, 16), Button(foot, 16)
	-- Knapparna Walkover, Play it again och Sure? beror på tiden.
	local clock = 0
	local ticker = CreateFrame("Frame", nil, win)
	ticker:SetScript("OnUpdate", function(_, dt)
		clock = clock + dt
		if clock < 1 then return end
		clock = 0
		if T.Active() then Refresh() end
	end)
	T.OnChange = Refresh
	Refresh()
end

function AB.ToggleTournament() win.Toggle() end
function AB.OpenTournament()
	if not AB.IsOpen() then AB.Open() end
	if not win then return end
	if win:IsShown() then win.Focus() else win.Toggle() end
end
