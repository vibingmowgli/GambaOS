-- Death Roll: scenen, sifferrullen och hugget. Vet ingenting om reglerna.
local _, AB = ...
local Clamp = AB.Clamp

local Art = {}
AB.DeathArt = Art

local SRC_W, SRC_H = 1672, 941 -- originalbildens mått
local SLOPE = -0.36 -- snittets lutning: snett nedåt höger
local ROWS, DIGITS, GRID = 5, 5, 4 -- rullens rader, siffror per tal, rutor per sida i sifferbilden
local COLS, BANDS = 3, 4 -- bitar per siffra när talet går sönder
local TURN = 1 -- vinkel mellan två tal på trumman
local HIT = 0.55 -- från att rullen stannat tills yxan träffar

local function Smooth(k)
	k = Clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end

function Art.Comma(n)
	local text, count = tostring(n), 1
	while count > 0 do text, count = text:gsub("^(%d+)(%d%d%d)", "%1,%2") end
	return text
end

-- Hur het stämningen är, 0 till 1. Ju lägre tal, desto hetare.
function Art.Heat(number, start) return Clamp(1 - math.log(number) / math.log(start), 0, 1) end

-- Tider för ett slag. Rullens längd beror på taket, aldrig på resultatet, så att inget avslöjas.
local function Times(value, max, start)
	local dead = value == 1
	local spin = 2 + 1.1 * Art.Heat(max, start)
	local hit = spin + HIT + (dead and 0.5 or 0)
	return spin, hit, hit + (dead and 2.7 or 1.05)
end
function Art.Duration(last, start) return (select(3, Times(last.value, last.max, start))) end

---------------------------------------------------------------------------
-- Fria fyrhörningar: hörnen flyttas, så att en bild kan vridas eller skäras snett.
---------------------------------------------------------------------------
-- q: { övre vänster, nedre vänster, övre höger, nedre höger } som { x, y } från mitten.
local function Shape(tex, q)
	tex.q = q
	tex:SetSize(tex.side, tex.side)
end
local function Pose(tex, frame, x, y, angle, sx, sy)
	local c, s, h = math.cos(angle), math.sin(angle), tex.side / 2
	tex:SetPoint("CENTER", frame, "CENTER", x, y)
	for i, p in ipairs(tex.q) do
		local px, py = p[1] * sx, p[2] * (sy or sx)
		tex:SetVertexOffset(i, px * c - py * s - (i < 3 and -h or h), px * s + py * c - (i % 2 == 1 and h or -h))
	end
end
-- side: den vanliga rutans storlek. Den ska ligga i bild, annars kan spelet hoppa över bilden.
local function Quad(frame, layer, file, sub, w, h, side)
	local tex = AB.Tex(frame, layer, file, sub)
	tex.side = side or 10
	Shape(tex, { { -w / 2, h / 2 }, { -w / 2, -h / 2 }, { w / 2, h / 2 }, { w / 2, -h / 2 } })
	tex:Hide()
	return tex
end

---------------------------------------------------------------------------
-- Paneler och knappar
---------------------------------------------------------------------------
function Art.Stone(frame, size) return AB.Nine(frame, "BACKGROUND", "dpanel", 48 / 128, size, 0, 1) end

-- Knapprad i sten och glöd. Samma Set(list) som Art.Buttons i GoblinArt, men den första är störst.
function Art.Buttons(win, count)
	local bar, buttons = {}, {}
	for i = 1, count do
		local b = CreateFrame("Button", nil, win)
		b:SetFrameLevel(win:GetFrameLevel() + 10)
		local function Strip(sub)
			local t = {}
			for k, uv in ipairs({ { 0, 0.228 }, { 0.228, 0.772 }, { 0.772, 1 } }) do
				t[k] = AB.Tex(b, "BACKGROUND", "dbutton", sub)
				t[k]:SetTexCoord(uv[1], uv[2], 0, 1)
			end
			t[1]:SetPoint("TOPLEFT")
			t[1]:SetPoint("BOTTOMLEFT")
			t[3]:SetPoint("TOPRIGHT")
			t[3]:SetPoint("BOTTOMRIGHT")
			t[2]:SetPoint("TOPLEFT", t[1], "TOPRIGHT")
			t[2]:SetPoint("BOTTOMRIGHT", t[3], "BOTTOMLEFT")
			return t
		end
		local base, light = Strip(1), Strip(2)
		for _, t in ipairs(light) do t:SetBlendMode("ADD") end
		b.text = AB.Text(b, 20)
		b.text:SetPoint("CENTER", 0, 1)
		b.text:SetShadowColor(0, 0, 0, 1)
		b.text:SetShadowOffset(1, -2)
		b.text:SetWordWrap(false)
		local hover, time = 0, 0
		function b.Tick(dt)
			time = time + dt
			hover = Clamp(hover + (b.over and b:IsEnabled() and dt or -dt) * 6, 0, 1)
			local a = 0.3 * hover + (b.pulse and 0.16 * (1 + math.sin(time * 4)) or 0)
			for _, t in ipairs(light) do t:SetAlpha(a) end
		end
		-- off: grå. plain: mörk sten. Annars glödande röd.
		function b.Look(off, plain)
			for _, list in ipairs({ base, light }) do
				for _, t in ipairs(list) do
					t:SetDesaturated(off or plain)
					if off then t:SetVertexColor(0.5, 0.48, 0.5) elseif plain then t:SetVertexColor(1, 0.8, 0.7) else t:SetVertexColor(1, 1, 1) end
				end
			end
			if off then b.text:SetTextColor(0.6, 0.57, 0.57) else b.text:SetTextColor(1, 0.88, 0.62) end
		end
		function b.Size(w, h)
			b:SetSize(w, h)
			local tip = math.min(h * 0.85, w / 3)
			for _, list in ipairs({ base, light }) do
				list[1]:SetWidth(tip)
				list[3]:SetWidth(tip)
			end
		end
		b:SetScript("OnClick", function()
			win.Focus()
			if b.func then b.func() end
		end)
		b:SetScript("OnEnter", function() b.over = true end)
		b:SetScript("OnLeave", function() b.over = false end)
		b:SetScript("OnHide", function() b.over = false end)
		buttons[i] = b
	end

	-- x, w: radens mitt och bredd. h: knapparnas höjd. font: största knappens text.
	function bar.Layout(x, w, h, font) bar.x, bar.w, bar.h, bar.font = x, w, h, font end
	function bar.Set(list)
		local unit = (bar.w - 6 * (#list - 1)) / (#list == 1 and 1 or #list + 0.8)
		local left = bar.x - bar.w / 2
		for i, b in ipairs(buttons) do
			local o = list[i]
			b:SetShown(o ~= nil)
			if o then
				local w = #list > 1 and i == 1 and unit * 1.8 or unit
				b.func, b.pulse = o.func, o.pulse and not o.off
				b.text:SetText(o.text)
				b:SetEnabled(not o.off)
				b.Look(o.off or false, i > 1)
				b.Size(w, bar.h)
				AB.Font(b.text, math.min(i == 1 and bar.font or bar.font * 0.72, w * 1.45 / math.max(4, #o.text)))
				AB.Move(b, "BOTTOMLEFT", left, 12)
				left = left + w + 6
			end
		end
	end
	function bar.Tick(dt)
		for _, b in ipairs(buttons) do if b:IsShown() then b.Tick(dt) end end
	end
	return bar
end

---------------------------------------------------------------------------
-- Scenen: bakgrund, orch, partiklar, skakning
---------------------------------------------------------------------------
local FIRES = { { 1412, 262, 300 }, { 1598, 225, 420 }, { 1325, 715, 330 }, { 60, 60, 520 } } -- x, y, storlek i bilden

function Art.Build(win)
	local scene = { heat = 0, x = 0, y = 0 } -- heat styrs av spelet. x, y: skakningen just nu
	local level = win:GetFrameLevel()
	local s, winW, winH, time, heat = 1, 900, 700, 0, 0
	local shake, flash, rain, lunge, orcX, orcY, live = 0, 0, 0, nil, 0, 0, 0

	-- Det som kan sticka ut ligger i en ram som klipper vid kanten.
	local function Clipped(offset)
		local clip = CreateFrame("Frame", nil, win)
		clip:SetPoint("TOPLEFT", 4, -4)
		clip:SetPoint("BOTTOMRIGHT", -4, 4)
		clip:SetClipsChildren(true)
		clip:SetFrameLevel(level + offset)
		local inner = CreateFrame("Frame", nil, clip)
		inner:SetAllPoints()
		inner:SetFrameLevel(level + offset)
		return inner
	end
	local back = Clipped(1)
	local picture = AB.Tex(back, "BACKGROUND", "dscene", -7)
	local fires = {}
	for i in ipairs(FIRES) do
		fires[i] = AB.Tex(back, "BACKGROUND", "glow", -6)
		fires[i]:SetBlendMode("ADD")
		fires[i]:SetVertexColor(1, 0.45, 0.12)
	end
	local floor = AB.Tex(back, "BACKGROUND", "glow", -5)
	floor:SetBlendMode("ADD")
	floor:SetVertexColor(1, 0.16, 0.04)
	local orc = AB.Tex(back, "BACKGROUND", "dorc", -4)
	local title = AB.Tex(back, "ARTWORK", "dtitle", 5)

	local border = CreateFrame("Frame", nil, win)
	border:SetAllPoints()
	border:SetFrameLevel(level + 7)
	AB.Paint(AB.Nine(border, "ARTWORK", "gframe", 20 / 64, 20), 0.6, 0.5, 0.48)

	local front = Clipped(9)
	scene.front = front
	local red = front:CreateTexture(nil, "OVERLAY")
	red:SetAllPoints()
	red:SetTexture("Interface\\Buttons\\WHITE8X8")
	red:SetVertexColor(0.9, 0.05, 0.02)
	red:SetAlpha(0)

	-- Glöd och guldmynt i en pool, stenskärvor i en annan.
	local pool, stones = {}, {}
	for i = 1, 130 do
		pool[i] = { tex = AB.Tex(front, "ARTWORK", "glow"), life = 0 }
		pool[i].tex:Hide()
	end
	for i = 1, 40 do
		local tex = Quad(front, "ARTWORK", "dshard", 2, 1, 1)
		local u, v = i % 2 / 2, math.floor(i / 2) % 2 / 2
		tex:SetTexCoord(u, u + 0.5, v, v + 0.5)
		stones[i] = { tex = tex, life = 0 }
	end

	-- Alla mått räknas från fönstrets mitt.
	function scene.Emit(coin, x, y, vx, vy, gravity, life, size)
		for _, p in ipairs(pool) do
			if p.life <= 0 then
				p.x, p.y, p.vx, p.vy, p.g, p.life, p.max, p.size = x, y, vx, vy, gravity, life, life, size
				p.spin = math.random() * 6
				if p.coin ~= coin then
					p.coin = coin
					p.tex:SetTexture(AB.TEX .. (coin and "gcoin.tga" or "glow.tga"))
					p.tex:SetBlendMode(coin and "BLEND" or "ADD")
				end
				if coin then p.tex:SetVertexColor(1, 1, 1) else p.tex:SetVertexColor(1, 0.3 + math.random() * 0.45, 0.1) end
				return
			end
		end
	end
	function scene.Stone(x, y, vx, vy, size)
		for _, p in ipairs(stones) do
			if p.life <= 0 then
				p.x, p.y, p.vx, p.vy, p.size = x, y, vx, vy, size
				p.max = 0.7 + math.random() * 0.7
				p.life, p.turn, p.spin = p.max, math.random() * 6, (math.random() - 0.5) * 14
				return
			end
		end
	end
	-- Eldkvast från en punkt.
	function scene.Fire(x, y, count, speed)
		for _ = 1, count do
			local a, v = math.random() * 6.28, speed * (0.25 + math.random())
			scene.Emit(false, x, y, math.cos(a) * v, math.sin(a) * v, 90, 0.35 + math.random() * 0.75, 6 + math.random() ^ 2 * speed * 0.16)
		end
	end
	function scene.Shake(size) shake, scene.since = math.max(shake, size), 0 end
	function scene.Flash(a) flash = math.max(flash, a) end
	function scene.Rain(seconds) rain = math.max(rain, seconds) end
	function scene.Calm() rain = 0 end
	function scene.Lunge(power) lunge = { t = 0, power = power } end

	-- focus: ringens mitt i sidled. orcH, left, orcAt: orchens höjd, vänsterkant och överkant. head: titelns höjd.
	function scene.Layout(w, h, focus, orcH, left, orcAt, head)
		winW, winH = w, h
		s = math.max(w / SRC_W, h / SRC_H)
		-- Bilden flyttas så att väggen hamnar bakom ringen, men täcker alltid fönstret.
		local px = Clamp(focus - 845 * s, w - SRC_W * s, 0)
		picture:SetSize(SRC_W * s * 1.03, SRC_H * s * 1.03)
		scene.px, scene.py = px - SRC_W * s * 0.015, SRC_H * s * 0.015
		for i, f in ipairs(FIRES) do AB.Move(fires[i], "CENTER", back, "TOPLEFT", px + f[1] * s, -f[2] * s) end
		AB.Move(floor, "CENTER", back, "BOTTOMLEFT", focus, 40)
		floor:SetSize(w * 1.1, h * 0.5)
		orcX, orcY, scene.orcH = left, -orcAt, orcH
		title:SetSize(head * 4.14, head)
		AB.Move(title, "TOP", back, "TOPLEFT", focus, -4)
	end

	function scene.Reset()
		shake, flash, rain, lunge = 0, 0, 0, nil
		scene.x, scene.y = 0, 0
		red:SetAlpha(0)
		for _, list in ipairs({ pool, stones }) do
			for _, p in ipairs(list) do
				p.life = 0
				p.tex:Hide()
			end
		end
	end

	function scene.Tick(dt)
		time = time + dt
		heat = heat + (scene.heat - heat) * math.min(1, dt * 2)
		scene.x, scene.y = 0, 0
		if shake > 0 then
			-- Dämpad svängning, så att bilden aldrig hoppar slumpvis.
			scene.since = scene.since + dt
			local a = shake * math.exp(-scene.since * 5.5)
			scene.x, scene.y = a * math.sin(scene.since * 47), a * 0.8 * math.sin(scene.since * 61)
			if a < 0.2 then shake = 0 end
		end
		picture:SetPoint("TOPLEFT", back, "TOPLEFT", scene.px + scene.x * 0.6, scene.py + scene.y * 0.6)
		for i, fire in ipairs(fires) do
			local f = math.sin(time * 8.3 + i * 2) * math.sin(time * 3.7 + i)
			fire:SetAlpha(0.34 + 0.12 * f + 0.15 * heat)
			fire:SetSize((FIRES[i][3] + 16 * f) * s, (FIRES[i][3] + 16 * f) * s)
		end
		floor:SetAlpha(0.12 + 0.4 * heat + 0.05 * math.sin(time * 2.3))

		-- Orchen andas, och kastar sig fram när han hugger.
		local reach, lean = 0, 0
		if lunge then
			lunge.t = lunge.t + dt
			local back1, hit = Smooth(lunge.t / 0.22), Smooth((lunge.t - 0.22) / 0.12)
			local rest = Smooth((lunge.t - 0.45) / 0.6)
			reach = (-0.02 * back1 + 0.1 * hit) * (1 - rest) * lunge.power
			lean = (-0.5 * back1 + 1.3 * hit) * (1 - rest) * lunge.power
			if rest >= 1 then lunge = nil end
		end
		local breath = math.sin(time * 1.7)
		local size = scene.orcH
		-- Han är avskuren i vänsterkanten, så han sträcks framåt i stället för att flyttas in i bild.
		orc:SetSize(size * (0.744 * (1 - 0.004 * breath) + reach), size * (1 + 0.009 * breath - 0.02 * lean))
		orc:SetPoint("BOTTOMLEFT", back, "TOPLEFT", orcX + scene.x * 0.5, orcY - size + scene.y * 0.8)

		if flash > 0 then
			flash = math.max(0, flash - dt * 0.55)
			red:SetAlpha(flash)
		end
		if live < 45 and math.random() < dt * (6 + 22 * heat) then -- glöd som stiger
			scene.Emit(false, (math.random() - 0.5) * winW, -winH / 2 + 8, (math.random() - 0.5) * 26, 40 + math.random() * (50 + 70 * heat), 6, 3 + math.random() * 3, 4 + math.random(6))
		end
		if rain > 0 then
			rain = rain - dt
			for _ = 1, 2 do
				if math.random() < dt * 45 then
					scene.Emit(true, (math.random() - 0.5) * winW, winH / 2 + 15, (math.random() - 0.5) * 40, -60 - math.random() * 120, -260, 2.6, 14 + math.random(14))
				end
			end
		end
		live = 0
		for _, p in ipairs(pool) do
			if p.life > 0 then
				live = live + 1
				p.life = p.life - dt
				p.vy = p.vy + p.g * dt
				p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
				p.tex:SetShown(p.life > 0)
				if p.life > 0 then
					local turn = p.coin and math.max(0.12, math.abs(math.cos(p.spin + time * 7))) or 1
					local size2 = p.coin and p.size or p.size * (0.45 + 0.55 * p.life / p.max)
					p.tex:SetSize(size2 * turn, size2)
					p.tex:SetAlpha(math.min(1, p.life / p.max * 2) * (p.coin and 1 or 0.85))
					p.tex:SetPoint("CENTER", front, "CENTER", p.x, p.y)
				end
			end
		end
		for _, p in ipairs(stones) do
			if p.life > 0 then
				p.life = p.life - dt
				p.vy = p.vy - 620 * dt
				p.x, p.y, p.turn = p.x + p.vx * dt, p.y + p.vy * dt, p.turn + p.spin * dt
				p.tex:SetShown(p.life > 0)
				if p.life > 0 then
					p.tex:SetAlpha(math.min(1, p.life * 4))
					Pose(p.tex, front, p.x, p.y, p.turn, p.size)
				end
			end
		end
	end
	return scene
end

---------------------------------------------------------------------------
-- Ringen med rullen
---------------------------------------------------------------------------
-- cb: Land() rullen stannade, Done() allt är klart, Sound(namn)
function Art.Wheel(win, scene, cb)
	local wheel = { spinning = false, quiet = false, x = 0, y = 0 }
	local level = win:GetFrameLevel()
	local D, r = 300, 100 -- ringens storlek och hålets radie
	local shown = 100 -- talet som ligger i ringen, nil när den är tom
	local job, t = nil, 0 -- slaget som spelas upp
	local open, grow, pulse, time = 0, 1, 0, 0 -- grannarnas synlighet, talets framväxt, ljuspuls

	local frame = CreateFrame("Frame", nil, win)
	frame:SetFrameLevel(level + 3)
	wheel.frame = frame
	local disc = AB.Tex(frame, "BACKGROUND", "ddisc", 1)
	disc:SetPoint("CENTER")
	local window = CreateFrame("Frame", nil, frame)
	window:SetPoint("CENTER")
	window:SetClipsChildren(true)
	local rim = CreateFrame("Frame", nil, frame)
	rim:SetAllPoints()
	rim:SetFrameLevel(level + 5)
	AB.Tex(rim, "ARTWORK", "dring", 1):SetAllPoints()
	local fire = AB.Tex(rim, "ARTWORK", "dheat", 2)
	fire:SetPoint("CENTER")
	fire:SetBlendMode("ADD")

	-- Text i ringen när det inte finns något tal.
	local words = CreateFrame("Frame", nil, rim)
	words:SetAllPoints()
	words:SetFrameLevel(level + 6)
	words:SetAlpha(0)
	local top, bottom = AB.Text(words, 24), AB.Text(words, 34)
	for _, text in ipairs({ top, bottom }) do
		text:SetShadowColor(0, 0, 0, 1)
		text:SetShadowOffset(2, -2)
		text:SetWordWrap(false)
	end
	local say, written = 0, nil -- textens synlighet och texten som ligger i ringen

	local rows = {}
	for i = 0, ROWS - 1 do
		local row = CreateFrame("Frame", nil, window)
		row:SetAllPoints()
		row.sharp, row.blur = {}, {}
		for k = 1, DIGITS do
			row.sharp[k] = AB.Tex(row, "ARTWORK", "dnums", 1)
			row.blur[k] = AB.Tex(row, "ARTWORK", "dblur", 2)
		end
		row:Hide()
		rows[i] = row
	end

	-- Siffrornas storlek, så att talet fyller ringen.
	local function CellFor(count) return math.min(1.42 * r, 1.74 * r / (0.53 * count)) end

	-- Byter bara utsnitt i bilden, aldrig själva bilden: det är billigt mitt i farten.
	local function Fill(row, number)
		if row.number == number then return end
		row.number = number
		local text = tostring(number)
		row.count = #text
		for k = 1, DIGITS do
			local digit = tonumber(text:sub(k, k))
			row.sharp[k]:SetShown(digit ~= nil)
			row.blur[k]:SetShown(digit ~= nil)
			if digit then
				local u, v = digit % GRID / GRID, math.floor(digit / GRID) / GRID
				row.sharp[k]:SetTexCoord(u, u + 1 / GRID, v, v + 1 / GRID)
				row.blur[k]:SetTexCoord(u, u + 1 / GRID, v, v + 1 / GRID)
			end
		end
	end

	-- away: rader från mitten. Raderna ligger på en trumma, så de plattas till mot kanten.
	local function Place(row, away, blur, alpha, scale)
		local a = away * TURN
		if math.abs(a) > 1.42 or alpha <= 0.004 then
			row:Hide()
			return
		end
		row:Show()
		local c = math.cos(a)
		row:SetAlpha(alpha * c)
		local cell = CellFor(row.count) * scale
		local w, h, y = cell * (0.8 + 0.2 * c), cell * c, r * 1.02 * math.sin(a)
		for k = 1, row.count do
			local x = (k - (row.count + 1) / 2) * w * 0.53
			local sharp, soft = row.sharp[k], row.blur[k]
			sharp:SetSize(w, h)
			soft:SetSize(w, h)
			sharp:SetPoint("CENTER", x, y)
			soft:SetPoint("CENTER", x, y)
			sharp:SetAlpha(1 - blur)
			soft:SetAlpha(blur)
		end
	end

	-- Bitarna när talet huggs sönder.
	local tiles = {}
	for i = 1, DIGITS * COLS * BANDS do
		tiles[i] = { tex = Quad(scene.front, "ARTWORK", "dnums", 4, 1, 1), life = 0 }
	end
	local slash = Quad(scene.front, "OVERLAY", "dslash", 3, 1, 0.125, 100)
	slash:SetBlendMode("ADD")
	local axes = {} -- yxan och två skuggor efter den
	for i = 1, 3 do axes[i] = Quad(scene.front, "OVERLAY", "daxe", 3 - i, 1, 1, 250) end

	local function Break(number, power)
		local text = tostring(number)
		local cell = CellFor(#text)
		local n = 0
		for k = 1, #text do
			local digit = tonumber(text:sub(k, k))
			local u0, v0 = digit % GRID / GRID, math.floor(digit / GRID) / GRID
			local mid = (k - (#text + 1) / 2) * cell * 0.53
			local w, h = cell * 0.52, cell * 0.44
			-- Höjden i siffran för en gräns: över eller under snittet, som är rakt genom hela talet.
			local function Edge(x, band)
				local cut = Clamp(SLOPE * (mid + x), -h * 0.92, h * 0.92)
				local f = band / (BANDS / 2) - 1 -- -1 överst, 0 i snittet, 1 underst
				return f < 0 and cut + (h - cut) * -f or cut + (-h - cut) * f
			end
			for col = 0, COLS - 1 do
				local x0, x1 = (col / COLS - 0.5) * w, ((col + 1) / COLS - 0.5) * w
				for band = 0, BANDS - 1 do
					n = n + 1
					local tile = tiles[n]
					local q = { { x0, Edge(x0, band) }, { x0, Edge(x0, band + 1) }, { x1, Edge(x1, band) }, { x1, Edge(x1, band + 1) } }
					local cx, cy, uv = (x0 + x1) / 2, (q[1][2] + q[2][2] + q[3][2] + q[4][2]) / 4, {}
					for i, p in ipairs(q) do
						uv[i * 2 - 1] = u0 + (p[1] / cell + 0.5) / GRID
						uv[i * 2] = v0 + (0.5 - p[2] / cell) / GRID
						p[1], p[2] = p[1] - cx, p[2] - cy
					end
					tile.tex:SetTexCoord(unpack(uv))
					Shape(tile.tex, q)
					local side = band < BANDS / 2 and 1 or -1 -- över eller under snittet
					local spread = 0.6 + math.random() * 0.8
					tile.x, tile.y = wheel.x + mid + cx, wheel.y + cy
					tile.vx = (mid + cx) * 1.5 * spread + side * r * 0.5 + (math.random() - 0.5) * r
					tile.vy = side * r * (0.9 + math.random() * 1.3) * (0.7 + 0.5 * power) + r * 0.4
					tile.turn, tile.spin = 0, (math.random() - 0.5) * (5 + 9 * power)
					tile.max = 0.75 + math.random() * 0.4
					tile.life = tile.max
				end
			end
		end
	end

	-- Längs snittet: eld, gnistor och sten.
	local function Sparks(power)
		local count = math.floor(16 + 34 * power)
		for _ = 1, count do
			local along = (math.random() - 0.5) * 1.9 * r
			local side = math.random() < 0.5 and 1 or -1
			local v = r * (0.6 + math.random() * 2.4)
			scene.Emit(false, wheel.x + along, wheel.y + along * SLOPE, v * (0.3 * side + math.random() - 0.3), v * side * math.random(), 60,
				0.35 + math.random() * 0.8, r * (0.06 + math.random() ^ 2 * (0.25 + 0.25 * power)))
		end
		scene.Fire(wheel.x, wheel.y, math.floor(12 + 16 * power), r * (1.4 + power))
		for _ = 1, 8 + math.floor(16 * power) do
			local along = (math.random() - 0.5) * 2 * r
			scene.Stone(wheel.x + along, wheel.y + along * SLOPE, (math.random() - 0.5) * 5 * r, r * (0.5 + math.random() * 3), r * (0.1 + math.random() * 0.17))
		end
	end

	function wheel.Layout(x, y, size)
		D, r = size, size * 0.326 -- hålets radie i bilden
		wheel.x, wheel.y = x, y
		frame:SetSize(D, D)
		disc:SetSize(r * 2.12, r * 2.12)
		window:SetSize(r * 2, r * 1.96)
		fire:SetSize(r * 2.5, r * 2.5)
		AB.Font(top, Clamp(r * 0.24, 12, 40))
		AB.Font(bottom, Clamp(r * 0.4, 16, 58))
		top:SetWidth(r * 1.7)
		AB.Move(top, "CENTER", 0, r * 0.24)
		AB.Move(bottom, "CENTER", 0, -r * 0.18)
	end

	-- Talet i ringen när inget snurrar. nil: tom ring.
	function wheel.Set(number)
		if wheel.spinning then return end
		if number and number ~= shown then grow = 0 end
		shown = number
	end
	-- Text i ringen, eller nil. color: { r, g, b } för den stora raden.
	function wheel.Say(small, big, color)
		wheel.saying = big and { small, big, color } or nil
	end

	-- Rullar från talet i ringen till last.value. after: talet som visas efteråt (nil: inget).
	function wheel.Roll(last, start, after, quiet, name)
		local spin, hit, stop = Times(last.value, last.max, start)
		local rowsToGo = 20
		local up, down = 0.4, spin * 0.62 -- tid att accelerera och att bromsa
		job = { value = last.value, max = last.max, start = start, after = after, name = name, spin = spin, hit = hit, stop = stop,
			up = up, down = down, count = rowsToGo, speed = rowsToGo / (up / 2 + (spin - up - down) + down / 3), numbers = { [0] = shown or last.max } }
		for i = 1, rowsToGo + 2 do job.numbers[i] = i == rowsToGo and last.value or math.random(last.max) end
		job.power = 0.15 + 0.85 * Art.Heat(last.value, start)
		t, wheel.spinning, wheel.quiet, grow, job.passed = 0, true, quiet or false, 1, 0
		wheel.Say()
	end

	-- Hur långt rullen kommit, i rader, och hur fort den går.
	local function Travel(at)
		local j = job
		if at >= j.spin then return j.count, 0 end
		if at < j.up then return j.speed * at * at / j.up / 2, j.speed * at / j.up end
		local even = j.spin - j.down
		if at < even then return j.speed * (j.up / 2 + at - j.up), j.speed end
		local k = 1 - (at - even) / j.down
		return j.count - j.speed * j.down / 3 * k ^ 3, j.speed * k * k
	end

	local function Sound(name) if not wheel.quiet then cb.Sound(name) end end
	local function End()
		shown, grow = job.after, job.formed and grow or 1
		job, wheel.spinning = nil, false
		slash:Hide()
		for _, axe in ipairs(axes) do axe:Hide() end
	end

	-- Avbryter direkt.
	function wheel.Finish()
		if not job then return end
		End()
		wheel.quiet = false
		for _, tile in ipairs(tiles) do
			tile.life = 0
			tile.tex:Hide()
		end
	end

	-- u: sekunder från träffen. Yxan svingas över talet och ned genom det.
	local function Swing(u, dead)
		local size = D * (dead and 1.5 or 1.08)
		local reach = size * 0.66
		-- Grepp under ringen. Vid träffen pekar skaftet vinkelrätt mot snittet.
		local px, py = wheel.x - math.cos(1.22) * reach, wheel.y - math.sin(1.22) * reach
		for i, axe in ipairs(axes) do
			local at = u - (i - 1) * 0.022
			local wind = Smooth((at + 0.42) / 0.3)
			local cut = Smooth((at + 0.12) / 0.24)
			local angle = 1.22 + 0.55 + 0.4 * wind - 1.9 * cut
			local alpha = Smooth((at + 0.42) / 0.16) * (1 - Smooth((at - 0.1) / 0.22)) * (i == 1 and 1 or 0.36 - i * 0.07)
			if i > 1 and (at < -0.12 or at > 0.14) then alpha = 0 end
			axe:SetShown(alpha > 0.004)
			if axe:IsShown() then
				axe:SetAlpha(alpha)
				-- Bildens skaft lutar redan 0,38 radianer. Mitten av bilden ligger 0,5 bort från greppet.
				local turn = angle - 0.38
				local mx, my = 0.44 * size, 0.13 * size
				Pose(axe, scene.front, px + mx * math.cos(turn) - my * math.sin(turn), py + mx * math.sin(turn) + my * math.cos(turn), turn, size)
			end
		end
	end

	local function Light(u, power)
		local long, a = Smooth(u / 0.07), 1 - Smooth((u - 0.12) / 0.4)
		slash:SetShown(u > 0 and a > 0.004)
		if slash:IsShown() then
			local tilt, len = math.atan(SLOPE), r * (2.7 + 0.9 * power)
			slash:SetAlpha(a)
			local x = -len / 2 * (1 - long)
			Pose(slash, scene.front, wheel.x + x * math.cos(tilt), wheel.y + x * math.sin(tilt), tilt, len * math.max(0.02, long), len * (1.1 + 0.5 * a))
		end
	end

	local function Play(dt)
		local j = job
		t = t + dt
		local dead = j.value == 1
		if not j.landed then
			local at, speed = Travel(t)
			local near = math.floor(at + 0.5)
			if near > j.passed then
				j.passed = near
				if t - (j.tick or -1) > 0.075 then
					j.tick = t
					Sound("dtick")
				end
			end
			for i = 0, ROWS - 1 do
				-- Varje rad visar det tal som ligger närmast och har samma plats i ordningen.
				local index = near + (i - near + 2) % ROWS - 2
				if j.numbers[index] then
					Fill(rows[i], j.numbers[index])
					Place(rows[i], index - at, Clamp((speed - 4) / 9, 0, 1), index == near and 1 or open, 1)
				else
					rows[i]:Hide()
				end
			end
			if math.random() < dt * (10 + 50 * j.power) * speed / j.speed then
				local a = math.random() * 6.28
				scene.Emit(false, wheel.x + math.cos(a) * r, wheel.y + math.sin(a) * r, math.cos(a) * 30, 30 + math.random() * 60, 30, 0.8, r * 0.1)
			end
			if t >= j.spin then
				j.landed, pulse = true, 1
				Sound("dland")
				scene.Shake(2 + 2 * j.power)
				if not wheel.quiet then cb.Land() end
			end
			return
		end

		local u = t - j.hit
		if not j.sung and u >= -0.12 then
			j.sung = true
			Sound(dead and "dkill" or "dchop")
		end
		if not j.lunged and u >= -0.34 then
			j.lunged = true
			scene.Lunge(dead and 1.7 or 1)
		end
		if u > -0.45 and u < 0.45 then Swing(u, dead) else for _, axe in ipairs(axes) do axe:Hide() end end
		if u < 0 then
			-- Talet ligger still och glöder. En etta darrar inför det sista hugget.
			local row = rows[j.count % ROWS]
			for i = 0, ROWS - 1 do
				local index = j.count + (i - j.count + 2) % ROWS - 2
				if index ~= j.count and j.numbers[index] then Place(rows[i], index - j.count, 0, open, 1) end
			end
			local fear = dead and Smooth((t - j.spin) / 0.8) or 0
			Place(row, fear * 0.012 * math.sin(t * 55), 0, 1, 1 + 0.07 * pulse + 0.12 * fear)
			return
		end
		if not j.hitDone then
			j.hitDone = true
			for i = 0, ROWS - 1 do rows[i]:Hide() end
			Break(j.value, j.power)
			Sparks(dead and 1.5 or j.power)
			scene.Shake((dead and 17 or 4 + 8 * j.power) * D / 400)
			if dead and not wheel.quiet then
				scene.Flash(0.3)
				if j.name then wheel.Say(j.name, "DIED!", { 1, 0.16, 0.1 }) end
			end
			pulse = 1
		end
		Light(u, dead and 1 or j.power)
		if j.after and not j.formed and t >= j.stop - 0.5 then
			j.formed, grow, shown = true, 0, j.after
			wheel.Say()
			Sound("dform")
			for _ = 1, 14 do -- glöden sugs in mot mitten
				local a = math.random() * 6.28
				scene.Emit(false, wheel.x + math.cos(a) * r * 0.9, wheel.y + math.sin(a) * r * 0.9, -math.cos(a) * r * 2, -math.sin(a) * r * 2, 0, 0.42, r * 0.16)
			end
		end
		if t >= j.stop then
			local quiet = wheel.quiet
			End()
			if quiet then wheel.quiet = false else cb.Done() end
		end
	end

	function wheel.Tick(dt)
		time = time + dt
		frame:SetPoint("CENTER", win, "CENTER", wheel.x + scene.x, wheel.y + scene.y)
		open = Clamp(open + (job and t < job.spin and dt * 5 or -dt * 5), 0, 1)
		pulse = math.max(0, pulse - dt * 2.4)
		-- En ny text väntar tills den gamla tonat bort.
		local want = wheel.saying
		local same = want and written and want[1] == written[1] and want[2] == written[2]
		say = Clamp(say + (same and dt or -dt) * 4, 0, 1)
		if want and not same and say == 0 then
			written = want
			top:SetText(want[1])
			bottom:SetText(want[2])
			bottom:SetTextColor(unpack(want[3]))
		end
		words:SetAlpha(Smooth(say))
		fire:SetAlpha(Clamp(0.2 + 0.4 * scene.heat + 0.06 * math.sin(time * (2 + 4 * scene.heat)) + 0.4 * pulse, 0, 1))
		if job then Play(dt) end
		if not job or job.formed then
			-- Talet i vila. Ett nytt tal växer fram ur glöden.
			grow = math.min(1, grow + dt * 2.6)
			for i = 1, ROWS - 1 do rows[i]:Hide() end
			if shown then
				Fill(rows[0], shown)
				local k = Smooth(grow)
				Place(rows[0], 0, 0, k, (0.62 + 0.38 * k) * (1 + 0.006 * math.sin(time * 2)))
			else
				rows[0]:Hide()
			end
		end
		for _, tile in ipairs(tiles) do
			if tile.life > 0 then
				tile.life = tile.life - dt
				tile.vy = tile.vy - r * 4.2 * dt
				tile.x, tile.y, tile.turn = tile.x + tile.vx * dt, tile.y + tile.vy * dt, tile.turn + tile.spin * dt
				local k = Clamp(tile.life / tile.max, 0, 1)
				tile.tex:SetShown(k > 0)
				if k > 0 then
					tile.tex:SetVertexColor(1, 0.35 + 0.65 * k, 0.15 + 0.85 * k * k) -- guldet svalnar till glöd
					tile.tex:SetAlpha(math.min(1, k * 2.4))
					Pose(tile.tex, scene.front, tile.x, tile.y, tile.turn, 0.65 + 0.35 * k)
				end
			end
		end
	end
	return wheel
end
