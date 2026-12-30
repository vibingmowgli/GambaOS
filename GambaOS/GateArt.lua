-- Gate of Scholomance: scenen, Gandling, hjulen, elden, portalen och dörrarna. Vet inget om spelets gång.
local _, AB = ...
local C, Clamp = AB.Gate, AB.Clamp

local Art = {}
AB.GateArt = Art

local REELS, ROWS, WILD, GATE = C.REELS, C.ROWS, C.WILD, C.GATE
local GAP = 7 / 124 -- mellanrum mellan rutorna, i rutor
-- Ljusets färg vid varje symbol, i samma ordning som C.SYMBOLS.
local COLORS = { { 0.4, 1, 0.3 }, { 0.3, 0.75, 1 }, { 0.8, 0.45, 1 }, { 1, 0.75, 0.25 }, { 1, 0.25, 0.25 }, { 0.65, 0.4, 1 }, { 0.6, 1, 0.3 }, { 0.85, 0.5, 1 }, { 1, 0.7, 0.2 }, { 0.5, 1, 0.3 } }
Art.WORDS = { fire = 0, portal = 1, gate = 2, exam = 3, big = 4, epic = 5, legend = 6, win = 7 }

local function Smooth(k)
	k = Clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end
-- Växer förbi 1 och studsar tillbaka.
local function Pop(k)
	k = Clamp(k, 0, 1) - 1
	return 1 + 2.7 * k * k * k + 1.7 * k * k
end
local function Mix(a, b, k) return a + (b - a) * k end

function Art.Comma(n) return AB.DeathArt.Comma(n) end

function Art.Symbol(texture, i)
	if texture.cell == i then return end
	texture.cell = i
	local u, v = (i - 1) % 4 / 4, math.floor((i - 1) / 4) / 4
	texture:SetTexCoord(u, u + 0.25, v, v + 0.25)
end

-- Mörk ruta med ljus kant. Ger två funktioner som färgar ytan och kanten.
function Art.Panel(frame, size)
	local fill = AB.Nine(frame, "BACKGROUND", "spanel", 22 / 64, size, 0, 1)
	local rim = AB.Nine(frame, "BACKGROUND", "srim", 22 / 64, size, 0, 2)
	return function(r, g, b, a) for _, t in ipairs(fill) do t:SetVertexColor(r, g, b, a or 1) end end,
		function(r, g, b, a) for _, t in ipairs(rim) do t:SetVertexColor(r, g, b, a or 1) end end
end

-- Flyttar hörnen så att bilden kan vridas och töjas utan att bytas.
local CORNERS = { { -0.5, 0.5 }, { -0.5, -0.5 }, { 0.5, 0.5 }, { 0.5, -0.5 } }
local function Pose(t, anchor, x, y, size, rot, sx, sy)
	if t.size ~= size then
		t.size = size
		t:SetSize(size, size)
	end
	t:SetPoint("CENTER", anchor, "CENTER", x, y)
	local c, s = math.cos(rot), math.sin(rot)
	for i, p in ipairs(CORNERS) do
		local px, py = p[1] * sx, p[2] * sy
		t:SetVertexOffset(i, (px * c - py * s - p[1]) * size, (px * s + py * c - p[2]) * size)
	end
end

---------------------------------------------------------------------------
-- Siffror i guld
---------------------------------------------------------------------------
local GLYPH = { ["+"] = 10, x = 11, [","] = 12 }
local WIDE = { [10] = 0.6, [11] = 0.56, [12] = 0.28 }
function Art.Number(parent, sub)
	local n, glyphs, count, width, text = {}, {}, 0, 0, nil
	for i = 1, 8 do
		glyphs[i] = AB.Tex(parent, "OVERLAY", "snum", sub or 2)
		glyphs[i]:Hide()
	end
	function n.Hide() for _, g in ipairs(glyphs) do g:Hide() end n.on = false end
	function n.Place(value, size, anchor, x, y, alpha)
		if value ~= text then
			text, count, width = value, #value, 0
			for i, g in ipairs(glyphs) do
				local char = value:sub(i, i)
				if char ~= "" then
					local k = tonumber(char) or GLYPH[char]
					local u, v = k % 4 / 4, math.floor(k / 4) / 4
					g:SetTexCoord(u, u + 0.25, v, v + 0.25)
					g.w = WIDE[k] or 0.56
					g.x = width + g.w / 2
					width = width + g.w
				end
			end
		end
		n.on = alpha > 0.004 and size > 1
		for i, g in ipairs(glyphs) do
			g:SetShown(n.on and i <= count)
			if n.on and i <= count then
				g:SetSize(size, size)
				g:SetPoint("CENTER", anchor, "CENTER", x + (g.x - width / 2) * size, y)
				g:SetAlpha(alpha)
			end
		end
	end
	return n
end

---------------------------------------------------------------------------
-- Eld: 16 bilder i en slinga, där varje bild tonar över i nästa.
---------------------------------------------------------------------------
local FRAMES, FPS = 16, 15
local function Flame(parent, file, sub, shift)
	local f = { a = AB.Tex(parent, "ARTWORK", file, sub), b = AB.Tex(parent, "ARTWORK", file, sub) }
	for _, t in ipairs({ f.a, f.b }) do
		t:SetBlendMode("ADD")
		t:Hide()
	end
	local edge = file == "sfire" and 0.002 or 0.0008 -- inte in på grannbilden
	local function Cell(t, k)
		if t.cell == k then return end
		t.cell = k
		local u, v = k % 4 / 4, math.floor(k / 4) / 4
		t:SetTexCoord(u + edge, u + 0.25 - edge, v + edge, v + 0.25 - edge)
	end
	-- x, y: nedre mitten. alpha 0 döljer.
	function f.Tick(time, w, h, anchor, point, x, y, alpha)
		local on = alpha > 0.01
		f.a:SetShown(on)
		f.b:SetShown(on)
		if not on then return end
		local at = time * FPS + shift * FRAMES
		local k = math.floor(at)
		Cell(f.a, k % FRAMES)
		Cell(f.b, (k + 1) % FRAMES)
		f.a:SetAlpha(alpha * (1 - at + k))
		f.b:SetAlpha(alpha * (at - k))
		for _, t in ipairs({ f.a, f.b }) do
			t:SetSize(w, math.max(1, h))
			t:SetPoint("BOTTOM", anchor, point, x, y)
		end
	end
	return f
end

Art.Flame, Art.Pose = Flame, Pose -- används också av Wailing Caverns

---------------------------------------------------------------------------
-- Knapparna: den första är stor, resten mindre.
---------------------------------------------------------------------------
function Art.Buttons(win, count)
	local bar, buttons, box = {}, {}, nil
	for i = 1, count do
		local b = CreateFrame("Button", nil, win)
		b:SetFrameLevel(win:GetFrameLevel() + 10)
		local Fill = Art.Panel(b, 14)
		AB.Nine(b, "BACKGROUND", "cgloss", 22 / 64, 14, 0, 3)
		b.text = AB.Text(b, 20)
		b.text:SetPoint("CENTER", 0, 1)
		b.text:SetWordWrap(false)
		b.text:SetShadowColor(0, 0, 0, 1)
		b.text:SetShadowOffset(1, -2)
		local shine = CreateFrame("Frame", nil, b)
		shine:SetAllPoints()
		for _, t in ipairs(AB.Nine(shine, "BACKGROUND", "spanel", 22 / 64, 14)) do t:SetBlendMode("ADD") end
		local hover, time = 0, 0
		function b.Tick(dt, heat)
			time = time + dt
			hover = Clamp(hover + (b.over and b:IsEnabled() and dt or -dt) * 6, 0, 1)
			shine:SetAlpha(0.22 * hover + (b.pulse and 0.09 * (1 + math.sin(time * 4.5)) or 0))
			if b.off then Fill(0.2, 0.22, 0.24)
			elseif i > 1 then Fill(0.2, 0.32, 0.24)
			else Fill(Mix(0.52, 0.95, heat), Mix(0.18, 0.32, heat), Mix(0.9, 0.05, heat)) end -- lila, eller eld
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
	-- o: { x, y, w, h, font, stack }. x, y: nedre vänstra hörnet. stack: stora knappen ovanför de andra.
	function bar.Layout(o) box = o end
	function bar.Set(list)
		local gap = 8
		local low = box.stack and math.floor(box.h * 0.58) or 0
		local unit = (box.w - gap * (#list - 1)) / (#list == 1 and 1 or #list + 0.8)
		local x = box.x
		for i, b in ipairs(buttons) do
			local o = list[i]
			b:SetShown(o ~= nil)
			if o then
				b.func, b.off, b.pulse = o.func, o.off or false, o.pulse and not o.off
				b.text:SetText(o.text)
				b:SetEnabled(not o.off)
				if o.off then b.text:SetTextColor(0.6, 0.62, 0.6) else b.text:SetTextColor(1, 1, 1) end
				local w, h, y = unit, box.h, box.y
				if box.stack then
					if i == 1 then
						w, y = box.w, box.y + low + gap
						AB.Move(b, "BOTTOMLEFT", box.x, y)
					else
						w, h = (box.w - gap * (#list - 2)) / (#list - 1), low
						AB.Move(b, "BOTTOMLEFT", box.x + (i - 2) * (w + gap), y)
					end
				else
					if i == 1 and #list > 1 then w = unit * 1.8 end
					AB.Move(b, "BOTTOMLEFT", x, y)
					x = x + w + gap
				end
				b:SetSize(w, h)
				AB.Font(b.text, math.max(9, math.min(i == 1 and box.font or box.font * 0.62, w * 1.6 / math.max(4, #o.text))))
			end
		end
	end
	function bar.Tick(dt, heat)
		for _, b in ipairs(buttons) do if b:IsShown() then b.Tick(dt, heat) end end
	end
	return bar
end

---------------------------------------------------------------------------
-- Scenen: grottan, Gandling, porten av sten, partiklar och de stora orden
---------------------------------------------------------------------------
local IMG_W, IMG_H = 793, 1022 -- måtten i sboss
local EYES = { { 415, 306, 70, 1 }, { 468, 306, 70, 1 }, { 243, 373, 100, 0.8 }, { 453, 622, 170, 0.5 } } -- x, y, storlek, styrka
local BLAZE = { { 90, 960, 330, 420 }, { 260, 1010, 380, 560 }, { 450, 1015, 400, 620 }, { 640, 1010, 360, 480 }, { 600, 470, 200, 260 }, { 200, 330, 240, 300 }, { 440, 170, 190, 260 } } -- x, y, bredd, höjd
local FRAME_W, FRAME_H, HOLE_X, HOLE_Y = 896 / 124, 736 / 124, 124 / 124, 150 / 124 -- porten räknat i rutor

function Art.Build(win)
	local scene = { heat = 0, x = 0, y = 0, cell = 100 } -- heat: 0 grönt, 1 allt brinner. x, y: skakningen just nu
	local level = win:GetFrameLevel()
	local winW, winH, time, goal, cast, rain, flash, shake, since = 900, 700, 0, 0, 0, 0, 0, 0, 0
	local function Clipped(offset)
		local clip = CreateFrame("Frame", nil, win)
		clip:SetPoint("TOPLEFT", 4, -4)
		clip:SetPoint("BOTTOMRIGHT", -4, 4)
		clip:SetClipsChildren(true)
		clip:SetFrameLevel(level + offset)
		local inner = CreateFrame("Frame", nil, clip)
		inner:SetAllPoints()
		inner:SetFrameLevel(level + offset)
		return inner, clip
	end
	local back, front = Clipped(1), Clipped(11)
	local hero, stage = Clipped(4)
	scene.front = front
	local green, red = AB.Tex(back, "BACKGROUND", "sback", -8), AB.Tex(back, "BACKGROUND", "sbackf", -7)
	green:SetVertexColor(0.68, 0.68, 0.68)
	red:SetVertexColor(0.8, 0.8, 0.8)
	local mist = {}
	for i = 1, 5 do
		mist[i] = AB.Tex(back, "BACKGROUND", "glow", -6)
		mist[i]:SetBlendMode("ADD")
	end
	local stone, light = AB.Tex(back, "ARTWORK", "sgate", 1), AB.Tex(back, "ARTWORK", "sglow", 2)
	light:SetBlendMode("ADD")
	-- I smala fönster finns ingen plats för porten. Då räcker en mörk ruta med lysande kant.
	local thin = CreateFrame("Frame", nil, back)
	local ThinFill, ThinRim = Art.Panel(thin, 14)
	local logo = AB.Tex(back, "ARTWORK", "slogo", 6)

	local aura = AB.Tex(hero, "BACKGROUND", "glow", 1)
	aura:SetBlendMode("ADD")
	local boss, bossFire = AB.Tex(hero, "BACKGROUND", "sboss", 2), AB.Tex(hero, "BACKGROUND", "sbossf", 3)
	local eyes, blaze, floor, wicks = {}, {}, {}, {}
	for i in ipairs(EYES) do
		eyes[i] = AB.Tex(hero, "BACKGROUND", "glow", 5)
		eyes[i]:SetBlendMode("ADD")
	end
	for i in ipairs(BLAZE) do blaze[i] = Flame(hero, "sfire", 3, i * 0.37 % 1) end
	for i = 1, 4 do floor[i] = Flame(back, "sflame", 7, i * 0.29 % 1) end
	local candles = AB.Tex(back, "ARTWORK", "scandles", 3)
	for i = 1, 5 do wicks[i] = Flame(back, "sfire", 4, i * 0.23 % 1) end

	local border = CreateFrame("Frame", nil, win)
	border:SetAllPoints()
	border:SetFrameLevel(level + 9)
	AB.Paint(AB.Nine(border, "ARTWORK", "gframe", 20 / 64, 20), 0.6, 0.66, 0.6)
	local white = front:CreateTexture(nil, "BACKGROUND")
	white:SetAllPoints()
	white:SetTexture("Interface\\Buttons\\WHITE8X8")
	white:SetVertexColor(1, 0.35, 0.05)
	white:SetAlpha(0)

	-----------------------------------------------------------------------
	-- Partiklar. Mått från fönstrets mitt.
	-----------------------------------------------------------------------
	local pool = {}
	for i = 1, 150 do
		pool[i] = { tex = AB.Tex(front, "ARTWORK", "glow", 1), life = 0, kind = "glow" }
		pool[i].tex:SetBlendMode("ADD")
		pool[i].tex:Hide()
	end
	-- kind: "glow", "ash" eller "coin"
	function scene.Emit(kind, x, y, vx, vy, gravity, life, size, color)
		for _, p in ipairs(pool) do
			if p.life <= 0 then
				p.x, p.y, p.vx, p.vy, p.g, p.life, p.max, p.size = x, y, vx, vy, gravity, life, life, size
				p.spin = math.random() * 6
				if p.kind ~= kind then
					p.kind = kind
					p.tex:SetTexture(AB.TEX .. (kind == "coin" and "gcoin.tga" or kind == "ash" and "dot.tga" or "glow.tga"))
					p.tex:SetBlendMode(kind == "glow" and "ADD" or "BLEND")
				end
				if kind == "coin" then p.tex:SetVertexColor(1, 1, 1)
				elseif kind == "ash" then p.tex:SetVertexColor(0.13, 0.09, 0.08)
				else p.tex:SetVertexColor(color[1], color[2], color[3]) end
				return
			end
		end
	end
	function scene.Burst(x, y, count, speed, color, size)
		for _ = 1, count do
			local a, v = math.random() * 6.28, speed * (0.3 + math.random() * 0.8)
			scene.Emit("glow", x, y, math.cos(a) * v, math.sin(a) * v, -speed * 0.6, 0.4 + math.random() * 0.6, (size or 16) * (0.5 + math.random()), color)
		end
	end
	function scene.Shake(size) shake, since = math.max(shake, size), 0 end
	function scene.Flash(a) flash = math.max(flash, a) end
	function scene.Rain(seconds) rain = math.max(rain, seconds) end
	function scene.Fire(on) goal = on and 1 or 0 end
	function scene.Cast(power) cast = math.max(cast, power) end -- han lutar sig fram och ögonen flammar upp

	-- Marker flyger mellan två ramar.
	local flights = {}
	for i = 1, 20 do
		flights[i] = { tex = AB.Tex(front, "OVERLAY", "gcoin", 4) }
		flights[i].tex:SetSize(24, 24)
		flights[i].tex:Hide()
	end
	local function Where(frame)
		local x, y = frame:GetCenter()
		local wx, wy = win:GetCenter()
		if not x or not wx then return 0, 0 end
		return x - wx, y - wy
	end
	function scene.Pay(from, to, count)
		local x0, y0 = Where(from)
		local x1, y1 = Where(to)
		for _, f in ipairs(flights) do
			if count > 0 and not f.t then
				f.t, f.x0, f.y0, f.x1, f.y1, f.bend = -count * 0.07, x0, y0, x1, y1, 20 + math.random(50)
				count = count - 1
			end
		end
	end

	-----------------------------------------------------------------------
	-- De stora orden, med siffror som räknar upp
	-----------------------------------------------------------------------
	local word, shade = AB.Tex(front, "OVERLAY", "swords", 5), AB.Tex(front, "OVERLAY", "glow", 3) -- shade: mörkret bakom orden
	shade:SetVertexColor(0, 0, 0)
	shade:Hide()
	word:Hide()
	local number, small = Art.Number(front, 6), Art.Number(front, 6)
	local say, tag -- { index, t, life, from, to } och den lilla siffran vid en vinst
	-- name: ur Art.WORDS eller nil. from, to: siffran under ordet, eller nil. prefix: "+" eller "x".
	function scene.Say(name, life, from, to, prefix)
		say = { t = 0, life = life, from = from, to = to, prefix = prefix or "+", word = name }
		if name then
			local v = Art.WORDS[name] / 8
			word:SetTexCoord(0, 1, v, v + 0.125)
		end
	end
	function scene.Tag(text, life) tag = { text = text, t = 0, life = life } end
	local function TickWords(dt)
		local s = scene.cell
		if say then
			say.t = say.t + dt
			local k, out = Pop(say.t / 0.35), Smooth((say.life - say.t) / 0.3)
			local a = Smooth(say.t / 0.12) * out
			local size = s * 5 * (0.4 + 0.6 * k) * (1 + 0.012 * math.sin(time * 5))
			shade:SetShown(a > 0.004)
			if shade:IsShown() then
				shade:SetSize(s * 7.5, s * (say.to and 4.6 or 2.6))
				shade:SetPoint("CENTER", front, "CENTER", scene.gx + scene.x, scene.gy + scene.y)
				shade:SetAlpha(a * 0.9)
			end
			word:SetShown(say.word ~= nil and a > 0.004)
			if word:IsShown() then
				word:SetSize(size, size / 8)
				word:SetPoint("CENTER", front, "CENTER", scene.gx + scene.x, scene.gy + (say.to and s * 0.42 or 0) + scene.y)
				word:SetAlpha(a)
			end
			if say.to then
				local up = Smooth((say.t - 0.15) / math.max(0.3, math.min(1.6, say.life - 1)))
				local value = math.floor(Mix(say.from, say.to, up) / 5 + 0.5) * 5
				if say.prefix == "x" then value = say.to end
				number.Place(say.prefix .. Art.Comma(value), s * (0.75 + 0.35 * k + 0.12 * (1 - up) * up * 4), front, scene.gx + scene.x, scene.gy - (say.word and s * 0.45 or 0) + scene.y, a)
			elseif number.on then
				number.Hide()
			end
			if say.t >= say.life then
				say = nil
				word:Hide()
				shade:Hide()
				number.Hide()
			end
		end
		if tag then
			tag.t = tag.t + dt
			small.Place(tag.text, s * (0.35 + 0.35 * Pop(tag.t / 0.25)), front, scene.gx, scene.gy + s * 0.12 * tag.t, Smooth(tag.t / 0.1) * Smooth((tag.life - tag.t) / 0.2))
			if tag.t >= tag.life then
				tag = nil
				small.Hide()
			end
		end
	end

	-----------------------------------------------------------------------
	-- o: { cell, x, y, wide, bossX, bossH, bossY, logoX, logoY, logoW, candleX }. x, y: spelplanens mitt från fönstrets
	-- övre vänstra hörn. bossX, bossY: Gandlings vänsterkant och underkant.
	function scene.Layout(w, h, o)
		winW, winH = w, h
		scene.o, scene.cell = o, o.cell
		scene.gx, scene.gy = o.x - w / 2, h / 2 - o.y
		-- Bakgrunden täcker fönstret utan att tänjas.
		local ratio, want = 1564 / 799, w / h
		local u, v = math.min(1, want / ratio), math.min(1, ratio / want)
		for _, t in ipairs({ green, red }) do
			t:SetTexCoord(0.5 - u / 2, 0.5 + u / 2, 0.5 - v / 2, 0.5 + v / 2)
			t:SetSize(w * 1.03, h * 1.03)
		end
		-- I smala fönster står Gandling bakom spelplanen, så att han aldrig täcker symbolerna.
		stage:SetPoint("BOTTOMRIGHT", -4, o.wide and 4 or h - o.y + o.cell * (ROWS + GAP * 3) / 2 + 8)
		stone:SetShown(o.wide)
		light:SetShown(o.wide)
		thin:SetShown(not o.wide)
		local s = o.cell
		stone:SetSize(FRAME_W * s, FRAME_H * s)
		light:SetSize(FRAME_W * s, FRAME_H * s)
		thin:SetSize(s * (REELS + GAP * 4) + 16, s * (ROWS + GAP * 3) + 16)
		logo:SetSize(o.logoW, o.logoW / 640 * 132)
		candles:SetShown(o.candleX ~= nil)
		if o.candleX then
			candles:SetSize(200, 100)
			AB.Move(candles, "BOTTOM", back, "BOTTOMLEFT", o.candleX, 4)
		end
	end

	function scene.Reset()
		rain, flash, shake, cast, goal, scene.heat, say, tag = 0, 0, 0, 0, 0, 0, nil, nil
		scene.x, scene.y = 0, 0
		white:SetAlpha(0)
		word:Hide()
		shade:Hide()
		number.Hide()
		small.Hide()
		for _, p in ipairs(pool) do
			p.life = 0
			p.tex:Hide()
		end
		for _, f in ipairs(flights) do
			f.t = nil
			f.tex:Hide()
		end
	end

	local motes = 0
	function scene.Tick(dt)
		time = time + dt
		local o = scene.o
		if not o then return end
		scene.heat = scene.heat + (goal - scene.heat) * (1 - math.exp(-dt * (goal > scene.heat and 3.2 or 1.4)))
		if scene.heat < 0.002 then scene.heat = 0 end
		local heat = scene.heat
		cast = math.max(0, cast - dt * 0.8)
		scene.x, scene.y = 0, 0
		if shake > 0 then -- dämpad svängning, aldrig slumpvisa hopp
			since = since + dt
			local a = shake * math.exp(-since * 6)
			scene.x, scene.y = a * math.sin(since * 47), a * 0.8 * math.sin(since * 61)
			if a < 0.2 then shake = 0 end
		end
		local sx, sy = scene.x, scene.y
		green:SetPoint("CENTER", back, "CENTER", sx * 0.5, sy * 0.5)
		red:SetPoint("CENTER", back, "CENTER", sx * 0.5, sy * 0.5)
		red:SetAlpha(heat)
		local cr, cg, cb = Mix(0.45, 1, heat), Mix(1, 0.42, heat), Mix(0.2, 0.08, heat) -- ljusets färg
		for i, m in ipairs(mist) do
			local x = (i / 5 + time * 0.011 * (1 + i % 3)) % 1.4 - 0.2
			m:SetSize(winW * 0.55, winH * 0.5)
			m:SetPoint("CENTER", back, "BOTTOMLEFT", x * winW, winH * (0.1 + 0.05 * math.sin(time * 0.5 + i * 2)))
			m:SetVertexColor(cr, cg, cb)
			m:SetAlpha(math.sin(Clamp((x + 0.2) / 1.4, 0, 1) * math.pi) * (0.09 + 0.12 * heat))
		end

		local s, px, py = o.cell, o.x + sx, -o.y + sy
		if o.wide then
			local fx, fy = px + (FRAME_W / 2 - HOLE_X - (REELS + GAP * 4) / 2) * s, py - (FRAME_H / 2 - HOLE_Y - (ROWS + GAP * 3) / 2) * s
			stone:SetPoint("CENTER", back, "TOPLEFT", fx, fy)
			light:SetPoint("CENTER", back, "TOPLEFT", fx, fy)
			stone:SetVertexColor(Mix(0.72, 1, heat), Mix(0.86, 0.66, heat), Mix(0.74, 0.5, heat))
			light:SetVertexColor(cr, cg, cb)
			light:SetAlpha(0.72 + 0.2 * math.sin(time * 2.1) + 0.08 * math.sin(time * 5.7))
		else
			thin:SetPoint("CENTER", back, "TOPLEFT", px, py)
			ThinFill(0.03, 0.045, 0.04)
			ThinRim(cr, cg, cb)
		end
		logo:SetPoint("CENTER", back, "TOPLEFT", o.logoX, -o.logoY)

		-- Gandling andas. När han kastar något lutar han sig framåt och ögonen flammar.
		local k = o.bossH / IMG_H
		local breath, lean = math.sin(time * 1.5), Smooth(cast)
		local bw, bh = IMG_W * k * (1 + 0.03 * lean), o.bossH * (1 + 0.006 * breath + 0.03 * lean)
		local bx, by = o.bossX + sx * 0.8, o.bossY + sy * 0.8
		boss:SetSize(bw, bh)
		boss:SetPoint("BOTTOMLEFT", hero, "TOPLEFT", bx, by)
		bossFire:SetSize(bw, bh)
		bossFire:SetPoint("BOTTOMLEFT", hero, "TOPLEFT", bx, by)
		bossFire:SetAlpha(heat)
		aura:SetSize(bw * 1.7, bh * 1.35)
		aura:SetPoint("CENTER", hero, "TOPLEFT", bx + bw * 0.48, by + bh * 0.55)
		aura:SetVertexColor(Mix(0.6, 1, heat), Mix(0.2, 0.4, heat), Mix(1, 0.05, heat))
		aura:SetAlpha(Clamp(0.34 + 0.07 * breath + 0.3 * lean + 0.25 * heat, 0, 1))
		for i, e in ipairs(EYES) do
			local size = e[3] * k * (1 + 0.12 * math.sin(time * 3 + i) + 1.1 * lean + 0.4 * heat)
			eyes[i]:SetSize(size, size)
			eyes[i]:SetPoint("CENTER", hero, "TOPLEFT", bx + e[1] / IMG_W * bw, by + (1 - e[2] / IMG_H) * bh)
			eyes[i]:SetVertexColor(Mix(0.75, 1, heat), Mix(0.3, 0.55, heat), Mix(1, 0.1, heat))
			eyes[i]:SetAlpha(Clamp(e[4] * (0.55 + 0.2 * math.sin(time * 2.3 + i) + 0.5 * lean + 0.3 * heat), 0, 1))
		end
		for i, b in ipairs(BLAZE) do
			blaze[i].Tick(time, b[3] * k, b[4] * k * (0.55 + 0.45 * heat), hero, "TOPLEFT", bx + b[1] / IMG_W * bw, by + (1 - b[2] / IMG_H) * bh, 0.42 * heat)
		end
		for i, f in ipairs(floor) do -- eld längs golvet
			local w = winW / 3
			f.Tick(time * 0.8, w, math.min(winH * 0.24, w * 0.5) * heat, back, "BOTTOMLEFT", (i - 0.75) * w, -6, 0.8 * heat)
		end
		if o.candleX then
			for i, c in ipairs({ { 40, 34 }, { 84, 24 }, { 128, 48 }, { 172, 28 }, { 216, 38 } }) do
				wicks[i].Tick(time * 0.7, 13, 24 + 2 * math.sin(time * 5 + i), back, "BOTTOMLEFT", o.candleX + (c[1] - 128) / 256 * 200, 4 + c[2] / 128 * 100 + 4, 0.95)
			end
		else
			for _, f in ipairs(wicks) do f.Tick(0, 1, 1, back, "BOTTOMLEFT", 0, 0, 0) end
		end

		if flash > 0 then
			flash = math.max(0, flash - dt * 0.7)
			white:SetAlpha(flash)
		end
		-- Själar som stiger, eller gnistor när det brinner.
		motes = motes + dt * (7 + 42 * heat)
		while motes > 1 do
			motes = motes - 1
			scene.Emit("glow", (math.random() - 0.5) * winW, -winH / 2 + math.random() * winH * 0.35, (math.random() - 0.5) * 30, 25 + math.random() * (40 + 150 * heat), 5, 2 + math.random() * 2,
				5 + math.random(9), { cr, cg, cb })
		end
		if rain > 0 then
			rain = rain - dt
			for _ = 1, 2 do
				if math.random() < dt * 38 then
					scene.Emit("coin", (math.random() - 0.5) * winW, winH / 2 + 15, (math.random() - 0.5) * 40, -60 - math.random() * 120, -260, 2.6, 16 + math.random(14))
				end
			end
		end
		for _, p in ipairs(pool) do
			if p.life > 0 then
				p.life = p.life - dt
				p.vy = p.vy + p.g * dt
				p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
				p.tex:SetShown(p.life > 0)
				if p.life > 0 then
					local turn = p.kind == "coin" and math.max(0.12, math.abs(math.cos(p.spin + time * 7))) or 1
					p.tex:SetSize(p.size * turn, p.size)
					p.tex:SetAlpha(math.min(1, p.life / p.max * 2, (p.max - p.life) * 8) * 0.9)
					p.tex:SetPoint("CENTER", front, "CENTER", p.x, p.y)
				end
			end
		end
		for _, f in ipairs(flights) do
			if f.t then
				f.t = f.t + dt / 0.65
				f.tex:SetShown(f.t > 0 and f.t < 1)
				if f.t >= 1 then
					f.t = nil
				elseif f.t > 0 then
					local q = Smooth(f.t)
					f.tex:SetPoint("CENTER", front, "CENTER", Mix(f.x0, f.x1, q) + math.sin(q * math.pi) * f.bend, Mix(f.y0, f.y1, q))
				end
			end
		end
		TickWords(dt)
	end
	return scene
end

---------------------------------------------------------------------------
-- Tidsplanen. Räknas ur snurret, så att den blir likadan hos alla.
---------------------------------------------------------------------------
local START, STEP, TENSE = 0.95, 0.24, 0.85
local BIG, EPIC, LEGEND = 250, 1000, 2500
function Art.Level(points) return points >= LEGEND and 3 or points >= EPIC and 2 or points >= BIG and 1 or 0 end
local LEVELS = { [0] = { nil, 0.95 }, { "big", 2 }, { "epic", 2.8 }, { "legend", 3.4 } }

-- När hjulen stannar. Hjulet dröjer bara när det verkligen kan ge något: två portar är framme,
-- eller en av de två bästa symbolerna har nått tre hjul eller mer.
local function Stops(base)
	local stops, tense, at, gates = {}, {}, START - STEP, 0
	local alive = { [7] = true, [8] = true }
	for reel = 1, REELS do
		at = at + STEP
		if gates >= 2 then
			at, tense[reel] = at + TENSE, true
		elseif reel >= 4 and (alive[7] or alive[8]) then
			at, tense[reel] = at + TENSE * 0.6, true
		end
		stops[reel] = at
		local here = {}
		for row = 1, ROWS do
			local s = base[C.Cell(reel, row)]
			here[s] = true
			if s == GATE then gates = gates + 1 end
		end
		for s in pairs(alive) do alive[s] = alive[s] and (here[s] or here[WILD]) or false end
	end
	return stops, tense
end

function Art.Plan(last, quiet)
	local p = { start = last.exam and not quiet and 1.25 or 0 }
	p.stops, p.tense = Stops(last.base)
	for reel = 1, REELS do p.stops[reel] = p.stops[reel] + p.start end
	local t = p.stops[REELS] + 0.35
	if last.kind == "p" then
		p.portal, t = t, t + 2
	elseif last.kind == "f" then
		p.fire, t = t, t + 3
	end
	p.wins, p.each = {}, #last.wins > 3 and 0.62 or 0.85
	for i in ipairs(last.wins) do p.wins[i], t = t, t + p.each end
	if #last.wins > 0 then
		p.total, t = t, t + LEVELS[Art.Level(last.points)][2]
	else
		t = t + 0.3
	end
	if not quiet then
		if C.HasBonus(last) then
			p.gate, t = t, t + 2.1
		elseif last.exam then
			p.double, t = t, t + 1.5
		end
	end
	p.ends = t
	return p
end

function Art.PickPlan(last)
	if C.PicksLeft(last) > 0 then return { ends = 1 } end
	local p = { reveal = 1.1, total = 1.9 }
	p.ends = p.total + 2
	if last.exam then p.double, p.ends = p.ends, p.ends + 1.5 end
	return p
end
-- Hur länge ett snurr, eller den senast valda dörren, visas.
function Art.Duration(last, pick) return (pick and Art.PickPlan(last) or Art.Plan(last)).ends end

---------------------------------------------------------------------------
-- Hjulen och dörrarna
---------------------------------------------------------------------------
local SPEED, RAMP, SETTLE = 24, 0.28, 30 -- rader per sekund, tid att få upp farten, hur hårt hjulet bromsas
local TILES = ROWS + 1

-- hooks: Sound(namn), Win(nummer, vinst), Total(), Doubled(), Doors(), Pick(dörr), CanPick(), Done()
function Art.Machine(win, scene, hooks)
	local m = { spinning = false, quiet = false }
	local level = win:GetFrameLevel()
	local cell, gap, time, clock, plan, last, fired, doorA = 100, 6, 0, 0, nil, nil, {}, 0
	local frame = CreateFrame("Frame", nil, win)
	frame:SetFrameLevel(level + 2)
	m.frame = frame
	local field = CreateFrame("Frame", nil, frame)
	field:SetAllPoints()
	field:SetClipsChildren(true)
	field:SetFrameLevel(level + 3)
	local under = CreateFrame("Frame", nil, field)
	under:SetAllPoints()
	under:SetFrameLevel(level + 3)
	local over = CreateFrame("Frame", nil, frame) -- ljus och eld framför symbolerna, utan klippning
	over:SetAllPoints()
	over:SetFrameLevel(level + 5)

	local reels = {}
	for r = 1, REELS do
		local reel = { sharp = {}, blur = {}, rim = {}, glow = {}, slab = {}, strip = {}, shown = {}, hot = {}, dim = {}, wait = 0 }
		reel.beam = AB.Tex(under, "BACKGROUND", "glow", 3)
		reel.beam:SetBlendMode("ADD")
		reel.beam:Hide()
		for i = 1, TILES do
			reel.sharp[i], reel.blur[i] = AB.Tex(under, "ARTWORK", "ssym", 2), AB.Tex(under, "ARTWORK", "sblur", 1)
		end
		for row = 1, ROWS do
			reel.slab[row] = under:CreateTexture(nil, "BACKGROUND", nil, 1) -- syns bara i smala fönster, annars finns skiffret i porten
			reel.slab[row]:SetColorTexture(0.2, 0.22, 0.22)
			reel.glow[row] = AB.Tex(under, "BACKGROUND", "glow", 5)
			reel.rim[row] = AB.Tex(over, "ARTWORK", "srim", 2)
			for _, t in ipairs({ reel.glow[row], reel.rim[row] }) do
				t:SetBlendMode("ADD")
				t:Hide()
			end
			reel.shown[row], reel.hot[row], reel.dim[row] = (row * 3 + r * 2) % 8 + 1, 0, 0
		end
		reels[r] = reel
	end
	local portal, portal2 = AB.Tex(over, "ARTWORK", "sportal", 4), AB.Tex(over, "ARTWORK", "sportal", 5)
	portal:Hide()
	portal2:Hide()
	portal2:SetBlendMode("ADD")
	local low, high = {}, {}
	for i = 1, 3 do
		low[i], high[i] = Flame(over, "sflame", 6, i * 0.31 % 1), Flame(over, "sflame", 3, i * 0.47 % 1)
	end

	local function X(reel) return (reel - (REELS + 1) / 2) * (cell + gap) end
	local function Y(row) return ((ROWS + 1) / 2 - row) * (cell + gap) end
	local function At(reel, row) return scene.gx + X(reel), scene.gy + Y(row) end -- från fönstrets mitt

	-----------------------------------------------------------------------
	-- Dörrarna
	-----------------------------------------------------------------------
	local hall = CreateFrame("Frame", nil, frame)
	hall:SetAllPoints()
	hall:SetFrameLevel(level + 6)
	hall:Hide()
	local dark = hall:CreateTexture(nil, "BACKGROUND")
	dark:SetAllPoints()
	dark:SetColorTexture(0.045, 0.06, 0.055)
	local doors = {}
	for i = 1, #C.DOORS do
		local d = CreateFrame("Button", nil, hall)
		d:SetFrameLevel(level + 7)
		d.Fill, d.Rim = Art.Panel(d, 10)
		d.halo = AB.Tex(d, "ARTWORK", "glow", 1)
		d.halo:SetBlendMode("ADD")
		d.arch, d.leaf = AB.Tex(d, "ARTWORK", "sdoor", 2), AB.Tex(d, "ARTWORK", "sdoor", 3)
		d.arch:SetTexCoord(0, 0.5, 0, 1)
		d.leaf:SetTexCoord(0.5, 1, 0, 1)
		d.leaf:SetPoint("CENTER", d.arch)
		local top = CreateFrame("Frame", nil, d)
		top:SetAllPoints()
		top:SetFrameLevel(level + 8)
		d.number, d.top = Art.Number(top, 3), top
		d.name = AB.Text(top, 14)
		d.name:SetText(C.CHAMBERS[i])
		d.name:SetShadowColor(0, 0, 0, 1)
		d.name:SetShadowOffset(1, -1)
		d.open, d.over, d.value, d.chosen, d.pop = 0, 0, 0, false, 0
		d:SetScript("OnClick", function() if doorA > 0.6 and d.value == 0 then hooks.Pick(i) end end)
		d:SetScript("OnEnter", function() d.mouse = true end)
		d:SetScript("OnLeave", function() d.mouse = false end)
		d:SetScript("OnHide", function() d.mouse = false end)
		doors[i] = d
	end
	local function SetDoors(from, instant)
		for i, d in ipairs(doors) do
			local chosen = false
			for _, pick in ipairs(from.picks) do chosen = chosen or pick == i end
			d.chosen = chosen
			d.value = (chosen or instant) and from.doors[i] or 0
			if instant then d.open = d.value > 0 and 1 or 0 end
		end
	end

	function m.Layout(size)
		cell, gap = size, size * GAP
		local w, h = REELS * cell + (REELS - 1) * gap, ROWS * cell + (ROWS - 1) * gap
		frame:SetSize(w, h)
		for r, reel in ipairs(reels) do
			reel.beam:SetSize(cell * 2.1, h * 1.3)
			reel.beam:SetPoint("CENTER", under, "CENTER", X(r), 0)
			for row = 1, ROWS do
				reel.slab[row]:SetShown(not scene.o.wide)
				reel.slab[row]:SetSize(cell, cell)
				reel.slab[row]:SetPoint("CENTER", under, "CENTER", X(r), Y(row))
				reel.glow[row]:SetPoint("CENTER", under, "CENTER", X(r), Y(row))
				reel.rim[row]:SetPoint("CENTER", over, "CENTER", X(r), Y(row))
			end
		end
		local dw, dh = w / 3, h / 2
		local text = Clamp(dw * 0.083, 9, 17)
		local arch = math.min(dh - text * 1.9 - 10, dw * 0.95)
		for i, d in ipairs(doors) do
			d:SetSize(dw - 6, dh - 6)
			AB.Move(d, "CENTER", hall, "CENTER", ((i - 1) % 3 - 1) * dw, (i <= 3 and 0.5 or -0.5) * dh)
			d.size = arch
			d.arch:SetSize(arch * 0.9, arch)
			AB.Move(d.arch, "TOP", 0, -4)
			d.leaf:SetSize(arch * 0.9, arch)
			d.halo:SetSize(arch * 1.7, arch * 1.5)
			d.halo:SetPoint("CENTER", d.arch)
			AB.Font(d.name, text)
			d.name:SetWidth(dw - 8)
			AB.Move(d.name, "BOTTOM", 0, text * 0.4)
		end
	end

	-----------------------------------------------------------------------
	-- Snurret
	-----------------------------------------------------------------------
	local function Put(cells)
		for r, reel in ipairs(reels) do
			for row = 1, ROWS do reel.shown[row] = cells[C.Cell(r, row)] end
			reel.moving = false
		end
	end
	local function Rest()
		portal:Hide()
		portal2:Hide()
		for _, reel in ipairs(reels) do reel.wait = 0 end
	end

	-- quiet: lockar när ingen spelar, utan ljud och ord.
	function m.Spin(from, quiet)
		last, m.quiet, m.spinning, m.picking, clock, fired = from, quiet or false, true, false, 0, {}
		plan = Art.Plan(last, m.quiet)
		m.doors = false
		scene.Fire(false)
		for r, reel in ipairs(reels) do
			local delay = (r - 1) * 0.04
			local seconds = plan.stops[r] - plan.start - delay
			local count = math.floor(SPEED * (seconds - RAMP / 2) + 0.5)
			reel.at, reel.seconds, reel.count, reel.speed, reel.moving = plan.start + delay, seconds, count, count / (seconds - RAMP / 2), true
			reel.strip = {}
			for k = 0, count + ROWS + 1 do reel.strip[k] = C.Draw(math.random, r) end
			for row = 1, ROWS do
				reel.strip[ROWS - row] = reel.shown[row]
				reel.strip[count + ROWS - row] = last.base[C.Cell(r, row)]
			end
		end
		if last.exam and not quiet then
			scene.Say("exam", 1.35, 2, 2, "x")
			hooks.Sound("sexam")
		end
	end

	-- En dörr har öppnats.
	function m.Open(from)
		last, m.quiet, m.spinning, m.picking, clock, fired = from, false, true, true, 0, {}
		plan = Art.PickPlan(last)
		m.doors = true
		Put(last.board)
		SetDoors(last)
		hooks.Sound("sdoor")
	end

	-- Visar slutläget direkt, utan animation.
	function m.Put(from)
		last, m.spinning, m.picking = from, false, false
		Put(last.board)
		Rest()
		m.doors = C.PicksLeft(last) > 0
		if C.HasBonus(last) then SetDoors(last, true) end
		if not m.doors then doorA = 0 end
	end
	function m.Finish()
		if m.spinning then m.Put(last) end
	end
	-- En ny omgång eller tillbaka till lobbyn.
	function m.Clear()
		m.Finish()
		m.doors = false
		last = nil
		scene.Fire(false)
	end

	local function Due(key, at)
		if at and clock >= at and not fired[key] then
			fired[key] = true
			return true
		end
	end

	local function Total(level)
		local name = LEVELS[level][1]
		if m.quiet then return end
		if last.kind == "f" and level > 0 then name = "fire" end
		scene.Say(name, LEVELS[level][2], 0, last.points)
		hooks.Total(level)
		if level > 0 then
			hooks.Sound(level > 1 and "sepic" or "sbig")
			scene.Cast(0.5)
			scene.Rain(level * 1.3)
			scene.Shake(3 + level * 2)
		else
			hooks.Sound("swin")
		end
	end

	local function Events()
		if m.picking then
			if Due("open", 0.45) then
				local d = doors[last.picks[#last.picks]]
				d.pop = 1
				local dx, dy = (((last.picks[#last.picks] - 1) % 3) - 1) * (cell * 5 + gap * 4) / 3, (last.picks[#last.picks] <= 3 and 0.25 or -0.25) * (cell * 4 + gap * 3)
				scene.Burst(scene.gx + dx, scene.gy + dy, 26, cell * 2.4, { 0.6, 1, 0.3 }, 20)
				hooks.Sound(C.DOORS[last.doors[last.picks[#last.picks]]] >= 250 and "sbig" or "swin")
			end
			if Due("reveal", plan.reveal) then
				for i, d in ipairs(doors) do d.value = last.doors[i] end
				hooks.Sound("sdoor")
			end
			if Due("total", plan.total) then
				scene.Say(LEVELS[Art.Level(C.Bonus(last))][1], 2, 0, C.Bonus(last))
				scene.Rain(1.6)
				scene.Cast(0.6)
				hooks.Sound("sepic")
				hooks.Total(1)
			end
		else
			for r, reel in ipairs(reels) do
				if plan.tense[r] and Due(-r, plan.stops[r - 1]) and not m.quiet then hooks.Sound("stension") end
				if Due(r, plan.stops[r]) then
					local gates = 0
					for i = 1, r * ROWS do if last.base[i] == GATE then gates = gates + 1 end end
					local here = false
					for row = 1, ROWS do
						if last.base[C.Cell(r, row)] == GATE then
							here = true
							local x, y = At(r, row)
							if not m.quiet then scene.Burst(x, y, 12, cell * 1.6, COLORS[GATE], 16) end
						end
					end
					scene.Shake(1.6)
					if not m.quiet then
						hooks.Sound("sstop" .. r)
						if here then hooks.Sound("sgate" .. math.min(gates, 3)) end
					end
				end
			end
			if Due("portal", plan.portal) then
				scene.Cast(1)
				if not m.quiet then
					hooks.Sound("sportal")
					scene.Say("portal", 1.5)
				end
			end
			if Due("fire", plan.fire) then
				scene.Fire(true)
				scene.Cast(1.3)
				scene.Shake(11)
				scene.Flash(0.5)
				if not m.quiet then
					hooks.Sound("sfire")
					scene.Say("fire", 1.5)
				end
			end
			for i, at in ipairs(plan.wins) do
				if Due(100 + i, at) then
					local w = last.wins[i]
					for r = 1, w.len do
						for row = 1, ROWS do
							local s = last.board[C.Cell(r, row)]
							if s == w.symbol or s == WILD then
								local x, y = At(r, row)
								scene.Burst(x, y, 3, cell * 1.3, COLORS[w.symbol], 14)
							end
						end
					end
					if not m.quiet then
						if #last.wins > 1 then scene.Tag("+" .. Art.Comma(w.points), plan.each) end
						hooks.Win(i, w)
						hooks.Sound("sline" .. math.min(i, 6))
					end
				end
			end
			if Due("total", plan.total) then Total(Art.Level(last.points)) end
			if Due("gate", plan.gate) then
				scene.Say("gate", 1.7)
				scene.Cast(1)
				scene.Shake(7)
				hooks.Sound("sopen")
				hooks.Doors()
			end
			if plan.gate and Due("hall", plan.gate + 1.2) then
				SetDoors(last, true)
				m.doors = true
			end
		end
		if Due("double", plan.double) then
			local points = math.min(C.MAX, last.points + C.Bonus(last))
			if points == 0 then points = C.NONE end
			scene.Say("exam", 1.5, points, points * 2)
			scene.Shake(5)
			hooks.Sound("sdouble")
			hooks.Doubled()
		end
		if clock >= plan.ends then
			local quiet = m.quiet
			if m.picking then m.doors = C.PicksLeft(last) > 0 end
			scene.Fire(false)
			m.spinning, m.picking = false, false
			Rest()
			if not quiet then hooks.Done() end
		end
	end

	-- Hur långt hjulet kommit, i rader, och hur fort det går.
	local function Travel(reel)
		local t = clock - reel.at
		if t <= 0 then return 0, 0 end
		if t < RAMP then return reel.speed * t * t / RAMP / 2, reel.speed * t / RAMP end
		if t < reel.seconds then return reel.speed * (t - RAMP / 2), reel.speed end
		local late = t - reel.seconds
		return reel.count + reel.speed * late * math.exp(-late * SETTLE), 0
	end

	-- En ruta i vila: vad den visar och hur den är vriden. Portalen och elden byter symbol
	-- när den gamla är helt borta.
	local function Cell(r, row)
		local i, scale, rot, y, alpha, burn = C.Cell(r, row), 1, 0, Y(row), 1, 0
		local reel = reels[r]
		if not m.spinning or m.picking then return reel.shown[row], scale, rot, y, alpha, burn end
		local symbol = last.base[i]
		if plan.portal and r == last.reel then
			local t = clock - plan.portal - 0.4 - row * 0.05
			if t > 0.75 then
				local k = (t - 0.75) / 0.4
				symbol, scale, y, rot = WILD, math.max(0, Pop(k)), y * Smooth(k * 1.4), (1 - Smooth(k)) * 1.5
			elseif t > 0 then
				local k = Clamp(t / 0.6, 0, 1)
				scale, rot, y = (1 - k * k), -k * k * 5, y * (1 - k * k)
			end
		elseif plan.fire and last.burnt[i] then
			local t = clock - plan.fire - 1 - (r - 1) * 0.1 - (ROWS - row) * 0.06
			if t > 0.55 then
				symbol, scale = last.board[i], math.max(0, Pop((t - 0.55) / 0.35))
				burn = 1 - Smooth((t - 0.6) / 0.5)
			elseif t > 0 then
				burn = Smooth(t / 0.2)
				scale, alpha = 1 - 0.15 * Smooth(t / 0.5), 1 - Smooth((t - 0.2) / 0.32)
				if not m.quiet and math.random() < 0.12 then
					local x, y2 = At(r, row)
					scene.Emit("ash", x + (math.random() - 0.5) * cell * 0.7, y2, (math.random() - 0.5) * 50, 30 + math.random() * 70, -40, 0.9, 4 + math.random(6))
				end
			end
		end
		reel.shown[row] = symbol
		return symbol, scale, rot, y, alpha, burn
	end

	-- Hör rutan till vinsten som visas nu?
	local function Hot(r, row)
		if not last or m.picking or not (m.spinning and #plan.wins > 0 and clock >= plan.wins[1]) then return false, false end
		local s = last.board[C.Cell(r, row)]
		if clock >= plan.wins[#plan.wins] + plan.each then
			for _, w in ipairs(last.wins) do if r <= w.len and (s == w.symbol or s == WILD) then return true, true end end
			return false, true
		end
		for i = #plan.wins, 1, -1 do
			if clock >= plan.wins[i] then
				local w = last.wins[i]
				return r <= w.len and (s == w.symbol or s == WILD), true
			end
		end
	end

	local function TickReels(dt)
		local ease = 1 - math.exp(-dt * 12)
		for r, reel in ipairs(reels) do
			local at, speed = 0, 0
			local moving = m.spinning and not m.picking and reel.moving
			if moving then
				at, speed = Travel(reel)
				if clock > plan.stops[r] + 0.35 then
					reel.moving, moving = false, false
					for row = 1, ROWS do reel.shown[row] = last.base[C.Cell(r, row)] end
				end
			end
			if moving then
				local first = math.floor(at)
				local soft = Clamp((speed - 6) / 12, 0, 1)
				for i = 0, TILES - 1 do
					local k = first + i
					local sharp, blur = reel.sharp[k % TILES + 1], reel.blur[k % TILES + 1]
					local y = (k - at - (ROWS - 1) / 2) * (cell + gap)
					local symbol = reel.strip[k] or 1
					Art.Symbol(sharp, symbol)
					Art.Symbol(blur, symbol)
					Pose(sharp, under, X(r), y, cell, 0, 1, 1)
					sharp:SetVertexColor(1, 1, 1)
					blur:SetSize(cell, cell * 1.25)
					blur:SetPoint("CENTER", under, "CENTER", X(r), y)
					sharp:SetAlpha(1 - soft)
					blur:SetAlpha(soft)
					sharp:SetShown(soft < 1)
					blur:SetShown(soft > 0)
				end
				for row = 1, ROWS do
					reel.hot[row], reel.dim[row] = reel.hot[row] * (1 - ease), reel.dim[row] * (1 - ease)
				end
			else
				for i = 1, TILES do
					reel.blur[i]:Hide()
					reel.sharp[i]:SetShown(i <= ROWS)
				end
				for row = 1, ROWS do
					local symbol, scale, rot, y, alpha, burn = Cell(r, row)
					local hot, some = Hot(r, row)
					-- Portar som ligger framme glöder medan de sista hjulen snurrar, och när porten öppnas.
					local calling = symbol == GATE and m.spinning and not m.picking and plan.gate and clock > plan.stops[REELS]
					reel.hot[row] = reel.hot[row] + ((hot and 1 or calling and 0.9 or 0) - reel.hot[row]) * ease
					reel.dim[row] = reel.dim[row] + ((some and not hot and 1 or 0) - reel.dim[row]) * ease
					local h, t = reel.hot[row], reel.sharp[row]
					Art.Symbol(t, symbol)
					local beat = math.sin(time * 9 - r * 0.7)
					local grow = scale * (1 + h * (0.07 + 0.05 * beat))
					Pose(t, under, X(r), y, cell, rot + h * 0.05 * math.sin(time * 6 + r), grow, grow)
					local shade = 1 - 0.62 * reel.dim[row]
					t:SetVertexColor(shade, shade * (1 - 0.55 * burn), shade * (1 - 0.85 * burn))
					t:SetAlpha(alpha)
				end
			end
			for row = 1, ROWS do
				local h = reel.hot[row]
				local glow, rim = reel.glow[row], reel.rim[row]
				glow:SetShown(h > 0.02)
				rim:SetShown(h > 0.02)
				if h > 0.02 then
					local c = COLORS[reel.shown[row]]
					glow:SetSize(cell * 1.9, cell * 1.9)
					glow:SetVertexColor(c[1], c[2], c[3])
					glow:SetAlpha(h * 0.8)
					local s = cell * (1.05 + 0.03 * math.sin(time * 9 - r * 0.7))
					rim:SetSize(s, s)
					rim:SetVertexColor(1, 0.85, 0.4)
					rim:SetAlpha(h)
				end
			end
			-- Hjulet som kan avgöra lyser medan det snurrar.
			local waiting = moving and plan.tense[r] and clock < plan.stops[r] and clock >= plan.stops[r - 1]
			reel.wait = Clamp(reel.wait + (waiting and dt or -dt) * 5, 0, 1)
			reel.beam:SetShown(reel.wait > 0)
			if reel.wait > 0 then
				reel.beam:SetVertexColor(0.55, 1, 0.3)
				reel.beam:SetAlpha(reel.wait * (0.75 + 0.25 * math.sin(time * 16)))
			end
		end
	end

	local function TickPortal()
		local t = m.spinning and not m.picking and plan.portal and clock - plan.portal or -1
		local k = t > 0 and Smooth(t / 0.35) * (1 - Smooth((t - 1.45) / 0.45)) or 0
		portal:SetShown(k > 0.01)
		portal2:SetShown(k > 0.01)
		if k <= 0.01 then return end
		for i, p in ipairs({ portal, portal2 }) do
			p:SetSize(cell * 1.75 * k * (i == 2 and 1.12 or 1), cell * 4.7 * k)
			p:SetPoint("CENTER", over, "CENTER", X(last.reel), 0)
			p:SetRotation(time * (i == 1 and 5 or -3))
		end
		-- Symbolerna ska synas när de sugs in och när jokrarna kastas ut.
		portal:SetAlpha(k * 0.55)
		portal2:SetAlpha(k * 0.4)
		if math.random() < 0.6 then
			local a = math.random() * 6.28
			local x, y = scene.gx + X(last.reel), scene.gy
			local dx, dy = math.cos(a) * cell * 0.95, math.sin(a) * cell * 2.4
			scene.Emit("glow", x + dx, y + dy, -dx * 1.6, -dy * 1.6, 0, 0.5, cell * 0.16, { 0.75, 0.35, 1 })
		end
	end

	local function TickDoors(dt)
		doorA = Clamp(doorA + (m.doors and dt or -dt) * 2.6, 0, 1)
		hall:SetShown(doorA > 0)
		if doorA <= 0 then return end
		hall:SetAlpha(Smooth(doorA))
		local can = m.doors and hooks.CanPick()
		for i, d in ipairs(doors) do
			d.open = Clamp(d.open + (d.value > 0 and dt or -dt) * 1.7, 0, 1)
			d.over = Clamp(d.over + (can and d.mouse and d.value == 0 and dt or -dt) * 7, 0, 1)
			d.pop = math.max(0, d.pop - dt * 2)
			local swing = Smooth(d.open)
			-- Dörren svänger upp kring gångjärnen till vänster.
			local w, h = d.size * 0.9, d.size
			local hinge, c, tilt = -0.3 * w, math.cos(swing * 1.42), 0.12 * math.sin(swing * 1.42) * h
			for v, p in ipairs(CORNERS) do
				local x = p[1] * w
				d.leaf:SetVertexOffset(v, hinge + (x - hinge) * c - x, p[1] > 0 and p[2] * 2 * tilt or 0)
			end
			local lit = d.chosen or d.value == 0
			local shade = Mix(1, lit and 0.5 or 0.35, swing)
			d.leaf:SetVertexColor(shade, shade, shade)
			local a = lit and 1 or 0.5
			d.arch:SetVertexColor(a, a, a)
			local pulse = can and 0.5 + 0.5 * math.sin(time * 4 - i * 0.8) or 0
			d.Fill(0.1 + 0.08 * d.over, 0.13 + 0.14 * d.over, 0.12 + 0.05 * d.over)
			local r = d.chosen and d.open or 0
			d.Rim(0.3 + 0.7 * r + 0.2 * d.over, 0.45 + 0.4 * r + 0.55 * d.over + 0.2 * pulse, 0.32)
			d.halo:SetVertexColor(0.5, 1, 0.25)
			d.halo:SetAlpha(Clamp(0.12 * pulse + 0.4 * d.over + (d.chosen and 0.45 * d.open or 0) + 0.5 * d.pop, 0, 1))
			local show = Smooth((d.open - 0.35) / 0.4)
			if d.value > 0 and show > 0 then
				d.number.Place("+" .. C.DOORS[d.value], d.size * (lit and 0.36 or 0.27) * (1 + 0.5 * d.pop), d.arch, 0, -d.size * 0.06, show * (lit and 1 or 0.6))
			elseif d.number.on then
				d.number.Hide()
			end
			if lit then d.name:SetTextColor(1, 0.95 - 0.1 * r, 0.8 - 0.35 * r) else d.name:SetTextColor(0.6, 0.62, 0.58) end
		end
	end

	function m.Tick(dt)
		time = time + dt
		if m.spinning then
			clock = clock + dt
			Events()
		end
		frame:SetPoint("CENTER", win, "CENTER", scene.gx + scene.x, scene.gy + scene.y)
		TickReels(dt)
		TickPortal()
		TickDoors(dt)
		local heat, w = scene.heat, frame:GetWidth()
		for i = 1, 3 do
			low[i].Tick(time, w / 3 + 1, cell * 0.8 * heat, over, "BOTTOM", (i - 2) * w / 3, -cell * 0.06, 0.8 * heat)
			high[i].Tick(time + 0.4, w / 3 + 1, cell * 0.55 * heat, over, "TOP", (i - 2) * w / 3, -cell * 0.02, 0.9 * heat)
		end
	end
	return m
end
