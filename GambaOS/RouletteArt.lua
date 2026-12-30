-- Scholomance Roulette: salen, dödsmagikern, hjulet med kulan, bordet och markerna. Vet inget om spelets gång.
local _, AB = ...
local C, Clamp = AB.Roulette, AB.Clamp

local Art = {}
AB.RouletteArt = Art

-- Hjulet ses lite från sidan. Alla mått på det är i bildens punkter, där runringen är 296.
local SQUASH, RING, WHEEL, CASTLE = 0.835, 296, 235, 139.8
local TRACK, REST = 241, 166 -- kulans väg runt kanten, och där den ligger i en ficka
local STEP = 2 * math.pi / 37
-- Tidsplanen. Ljudet "rspin" följer den.
local DROP, LAND, STOP, DONE = 5.6, 7.2, 8.6, 12.4
Art.STOP, Art.DURATION = STOP, DONE

-- Spelarnas färger, i bordets ordning.
Art.COLORS = { { 1, 0.78, 0.22 }, { 0.3, 0.62, 1 }, { 1, 0.42, 0.72 }, { 0.42, 0.9, 0.32 }, { 0.72, 0.45, 1 } }
local TINT = { red = { 0.85, 0.08, 0.1 }, black = { 0.2, 0.17, 0.25 }, green = { 0.12, 0.62, 0.12 } }
Art.TINT = TINT

local function Smooth(k)
	k = Clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end
local function Mix(a, b, k) return a + (b - a) * k end

-- Bild ur rbits: 0 markens botten, 1 markens ränder, 2 kulan, 3 hänglåset.
function Art.Bit(parent, layer, i, sub)
	local t = AB.Tex(parent, layer, "rbits", sub)
	t:SetTexCoord(i / 4, (i + 1) / 4, 0, 1)
	return t
end

-- Vrider bilden medurs inne i sin ruta, så att den kan vara tillplattad.
local function Turn(t, a)
	local c, s = math.cos(a) / 2, math.sin(a) / 2
	t:SetTexCoord(0.5 - c - s, 0.5 + s - c, 0.5 - c + s, 0.5 + s + c, 0.5 + c - s, 0.5 - s - c, 0.5 + c + s, 0.5 - s + c)
end

---------------------------------------------------------------------------
-- Knapparna: den gröna med lågor, och de i brons
---------------------------------------------------------------------------
-- hull: hur stor del av bildens höjd som är själva knappen. cap: spetsens bredd, side: ljuset utanför, i bildens höjd.
local LOOKS = { go = { file = "rgo", u = 98 / 512, cap = 98 / 128, hull = 0.6, side = 12 / 126 }, plain = { file = "rbtn", u = 44 / 256, cap = 44 / 64, hull = 0.866, side = 4 / 82 } }
local function Skin(frame, look, sub, blend)
	local o, parts = LOOKS[look], {}
	for i, uv in ipairs({ { 0, o.u }, { o.u, 1 - o.u }, { 1 - o.u, 1 } }) do
		parts[i] = AB.Tex(frame, "BACKGROUND", o.file, sub)
		parts[i]:SetTexCoord(uv[1], uv[2], 0, 1)
		if blend then parts[i]:SetBlendMode("ADD") end
	end
	function parts.Size(w, h)
		local tall = h / o.hull
		local out, cap = tall * o.side, math.min(tall * o.cap, w * 0.45)
		for _, t in ipairs(parts) do t:SetHeight(tall) end
		parts[1]:SetWidth(cap)
		parts[3]:SetWidth(cap)
		parts[2]:SetWidth(math.max(1, w + out * 2 - cap * 2))
		AB.Move(parts[1], "LEFT", frame, "LEFT", -out, 0)
		AB.Move(parts[2], "LEFT", parts[1], "RIGHT", 0, 0)
		AB.Move(parts[3], "LEFT", parts[2], "RIGHT", 0, 0)
	end
	function parts.Look(gray, r, g, b)
		for _, t in ipairs(parts) do
			t:SetDesaturated(gray)
			t:SetVertexColor(r, g, b)
		end
	end
	return parts
end

function Art.Buttons(win, count)
	local bar, buttons, box = {}, {}, nil
	for i = 1, count do
		local b = CreateFrame("Button", nil, win)
		b:SetFrameLevel(win:GetFrameLevel() + 10)
		local look = i == 1 and "go" or "plain"
		b.skin = Skin(b, look, 1)
		local light = CreateFrame("Frame", nil, b)
		light:SetAllPoints()
		b.light = Skin(light, look, 2, true)
		b.text = AB.Text(b, 20)
		b.text:SetWordWrap(false)
		b.text:SetShadowColor(0, 0, 0, 1)
		b.text:SetShadowOffset(1, -2)
		b.lock = Art.Bit(b, "OVERLAY", 3)
		local hover, time = 0, 0
		function b.Tick(dt)
			time = time + dt
			hover = Clamp(hover + (b.over and b:IsEnabled() and dt or -dt) * 6, 0, 1)
			light:SetAlpha(0.45 * hover + (b.pulse and 0.16 * (1 + math.sin(time * 4.5)) or 0))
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
	-- o: { x, y, w, h, font }. x, y: nedre vänstra hörnet.
	function bar.Layout(o) box = o end
	function bar.Set(list)
		local gap = box.gap or 10
		local weight = 0
		for i, o in ipairs(list) do weight = weight + (i == 1 and #list > 1 and 2.1 or o.weight or 1) end
		local unit, x = (box.w - gap * (#list - 1)) / weight, box.x
		if #list == 1 then
			unit = math.min(unit, box.h * 6.5)
			x = box.x + (box.w - unit) / 2
		end
		local small = box.font * 0.78 -- de mindre knapparna får samma storlek på texten
		for i, o in ipairs(list) do if i > 1 then small = math.max(9, math.min(small, unit * (o.weight or 1) * 1.55 / (#o.text + 2))) end end
		for i, b in ipairs(buttons) do
			local o = list[i]
			b:SetShown(o ~= nil)
			if o then
				b.func, b.pulse = o.func, o.pulse and not o.off
				b.text:SetText(o.text)
				b:SetEnabled(not o.off)
				if o.off then
					b.skin.Look(i == 1, 0.55, 0.55, 0.6)
					b.text:SetTextColor(0.62, 0.6, 0.62)
				else
					b.skin.Look(false, 1, 1, 1)
					b.text:SetTextColor(1, 0.95, 0.8)
				end
				local w = unit * (i == 1 and #list > 1 and 2.1 or o.weight or 1)
				local h = i == 1 and box.h or box.h * 0.88
				b:SetSize(w, h)
				b.skin.Size(w, h)
				b.light.Size(w, h)
				AB.Move(b, "LEFT", win, "BOTTOMLEFT", x, box.y + box.h / 2)
				local size = i > 1 and small or Clamp(w * 1.55 / (#o.text + (o.lock and 5 or 2)), 9, box.font)
				AB.Font(b.text, size)
				b.lock:SetShown(o.lock == true)
				b.lock:SetSize(size * 1.7, size * 1.7)
				b.lock:SetPoint("RIGHT", b.text, "LEFT", -size * 0.1, size * 0.08)
				AB.Move(b.text, "CENTER", o.lock and size * 0.7 or 0, 1)
				x = x + w + gap
			end
		end
	end
	function bar.Tick(dt)
		for _, b in ipairs(buttons) do if b:IsShown() then b.Tick(dt) end end
	end
	return bar
end

---------------------------------------------------------------------------
-- Grön eld: samma 16 bilder som i Gate of Scholomance, färgade gröna
---------------------------------------------------------------------------
local FRAMES, FPS = 16, 15
local function Flame(parent, sub, shift)
	local f = { AB.Tex(parent, "ARTWORK", "sfire", sub), AB.Tex(parent, "ARTWORK", "sfire", sub) }
	for _, t in ipairs(f) do
		t:SetBlendMode("ADD")
		t:SetDesaturated(true)
	end
	local function Cell(t, k)
		if t.cell == k then return end
		t.cell = k
		local u, v = k % 4 / 4, math.floor(k / 4) / 4
		t:SetTexCoord(u + 0.002, u + 0.248, v + 0.002, v + 0.248)
	end
	function f.Tick(time, w, h, anchor, x, y, alpha, r, g, b)
		local at = time * FPS + shift * FRAMES
		local k = math.floor(at)
		Cell(f[1], k % FRAMES)
		Cell(f[2], (k + 1) % FRAMES)
		f[1]:SetAlpha(alpha * (1 - at + k))
		f[2]:SetAlpha(alpha * (at - k))
		for _, t in ipairs(f) do
			t:SetVertexColor(r, g, b)
			t:SetSize(w, math.max(1, h))
			t:SetPoint("BOTTOM", anchor, "TOPLEFT", x, y)
		end
	end
	return f
end

---------------------------------------------------------------------------
-- Scenen
---------------------------------------------------------------------------
local LICH_W, LICH_H, LICH_EYES, HAND = 324, 384, { { 235, 60 }, { 264, 68 } }, { 292, 182 } -- i dödsmagikerns bild
-- Ljus i salen: x, y i bilden (från höger kant om x är negativt), storlek, färg
local LAMPS = {
	{ 38, 385, 110, 1, 0.55, 0.15 }, { 80, 442, 60, 1, 0.55, 0.15 }, { 187, 716, 90, 1, 0.55, 0.15 }, { 219, 748, 70, 1, 0.55, 0.15 },
	{ -86, 96, 230, 1, 0.55, 0.12 }, { -28, 702, 90, 1, 0.55, 0.15 }, { -110, 504, 60, 0.35, 1, 0.15 }, { -66, 504, 60, 0.35, 1, 0.15 },
	{ -28, 340, 110, 0.75, 0.2, 1 }, { 192, 530, 80, 0.75, 0.2, 1 }, { -105, 640, 170, 0.6, 0.1, 0.9 }, { 105, 630, 170, 0.6, 0.1, 0.9 },
}
local PYRE = { { -0.93, 0.35 }, { -0.8, -0.3 }, { -0.52, -0.72 }, { 0.52, -0.72 }, { 0.8, -0.3 }, { 0.93, 0.35 } } -- lågorna runt hjulet

function Art.Build(win)
	local scene = { heat = 0 } -- heat: hur starkt magin brinner, 0 till 1
	local level = win:GetFrameLevel()
	local winW, winH, time, goal, cast, rain, flash, shake, since = 900, 700, 0, 0, 0, 0, 0, 0, 0
	local function Clipped(offset)
		local clip = CreateFrame("Frame", nil, win)
		clip:SetPoint("TOPLEFT", 4, -4)
		clip:SetPoint("BOTTOMRIGHT", -4, 4)
		clip:SetClipsChildren(true)
		clip:SetFrameLevel(level + offset)
		local inner = CreateFrame("Frame", nil, clip)
		inner:SetPoint("TOPLEFT", win)
		inner:SetPoint("BOTTOMRIGHT", win)
		inner:SetFrameLevel(level + offset)
		return inner, clip
	end
	local back, hero, front = Clipped(1), Clipped(4), Clipped(12)
	scene.Clipped = Clipped

	-- Salen i tre delar: sidorna behåller formen, bara stenen i mitten sträcks.
	local hall = {}
	for i, uv in ipairs({ { 0, 420 / 1024 }, { 422 / 1024, 701 / 1024 }, { 703 / 1024, 1 } }) do
		hall[i] = AB.Tex(back, "BACKGROUND", "rscene", -8)
		hall[i]:SetTexCoord(uv[1], uv[2], 0, 1)
	end
	local lamps, pyre = {}, {}
	for i, l in ipairs(LAMPS) do
		lamps[i] = AB.Tex(back, "BACKGROUND", "glow", -6)
		lamps[i]:SetBlendMode("ADD")
		lamps[i]:SetVertexColor(l[4], l[5], l[6])
	end
	local mist = {}
	for i = 1, 4 do
		mist[i] = AB.Tex(back, "BACKGROUND", "glow", -5)
		mist[i]:SetBlendMode("ADD")
	end
	local aura = AB.Tex(back, "ARTWORK", "glow", 1)
	aura:SetBlendMode("ADD")
	for i in ipairs(PYRE) do pyre[i] = Flame(back, 2, i * 0.37 % 1) end

	local pillars, eyes = {}, {}
	for i = 1, 2 do
		pillars[i] = AB.Tex(hero, "BACKGROUND", "rpillar", 1)
		if i == 2 then pillars[i]:SetTexCoord(1, 0, 0, 1) end
	end
	local lich = AB.Tex(hero, "BACKGROUND", "rlich", 3)
	for i = 1, 6 do
		eyes[i] = AB.Tex(hero, "BACKGROUND", "glow", i < 5 and 2 or 5)
		eyes[i]:SetBlendMode("ADD")
		eyes[i]:SetVertexColor(0.35, 1, 0.15)
	end
	local hand = AB.Tex(hero, "BACKGROUND", "glow", 6)
	hand:SetBlendMode("ADD")
	hand:SetVertexColor(0.3, 1, 0.12)
	local title = AB.Tex(hero, "ARTWORK", "rtitle", 1)

	local border = CreateFrame("Frame", nil, win)
	border:SetAllPoints()
	border:SetFrameLevel(level + 11)
	AB.Paint(AB.Nine(border, "ARTWORK", "gframe", 20 / 64, 20), 0.62, 0.5, 0.75)
	local white = front:CreateTexture(nil, "BACKGROUND")
	white:SetAllPoints()
	white:SetTexture("Interface\\Buttons\\WHITE8X8")
	white:SetVertexColor(0.35, 1, 0.2)
	white:SetAlpha(0)

	-- Partiklar. Mått från fönstrets övre vänstra hörn, nedåt är negativt.
	local pool = {}
	for i = 1, 130 do
		pool[i] = { tex = AB.Tex(front, "ARTWORK", "glow", 1), life = 0 }
		pool[i].tex:SetBlendMode("ADD")
		pool[i].tex:Hide()
	end
	function scene.Emit(coin, x, y, vx, vy, gravity, life, size, color)
		for _, p in ipairs(pool) do
			if p.life <= 0 then
				p.x, p.y, p.vx, p.vy, p.g, p.life, p.max, p.size = x, y, vx, vy, gravity, life, life, size
				p.spin = math.random() * 6
				if p.coin ~= coin then
					p.coin = coin
					p.tex:SetTexture(AB.TEX .. (coin and "gcoin.tga" or "glow.tga"))
					p.tex:SetBlendMode(coin and "BLEND" or "ADD")
				end
				if coin then p.tex:SetVertexColor(1, 1, 1) else p.tex:SetVertexColor(color[1], color[2], color[3]) end
				return
			end
		end
	end
	function scene.Burst(x, y, count, speed, color, size)
		for _ = 1, count do
			local a, v = math.random() * 6.28, speed * (0.3 + math.random() * 0.8)
			scene.Emit(false, x, y, math.cos(a) * v, math.sin(a) * v, -speed * 0.5, 0.4 + math.random() * 0.7, (size or 16) * (0.5 + math.random()), color)
		end
	end
	-- Mitten av en ram, i samma koordinater.
	function scene.Where(frame)
		local x, y = frame:GetCenter()
		local wx, wy = win:GetCenter()
		if not x or not wx then return winW / 2, -winH / 2 end
		return x - wx + winW / 2, y - wy - winH / 2
	end
	function scene.Shake(size) shake, since = math.max(shake, size), 0 end
	function scene.Flash(a) flash = math.max(flash, a) end
	function scene.Rain(seconds) rain = math.max(rain, seconds) end
	function scene.Fire(on) goal = on and 1 or 0 end
	function scene.Cast(power) cast = math.max(cast, power) end

	-- o: { wide, x, y, unit (hjulets mitt och skala), lichX, lichY, lichS, titleX, titleY, titleW, lip (hjulets nederkant) }
	function scene.Layout(w, h, o)
		winW, winH, scene.o = w, h, o
		local s = h / 930
		local left, right = o.wide and 420 * s or 0, o.wide and 321 * s or 0
		if left + right > w then left, right = w * 0.56, w * 0.44 end
		hall[1]:SetShown(o.wide)
		hall[3]:SetShown(o.wide)
		hall[1]:SetSize(math.max(1, left), h)
		hall[3]:SetSize(math.max(1, right), h)
		if o.wide then hall[2]:SetTexCoord(422 / 1024, 701 / 1024, 0, 1) else hall[2]:SetTexCoord(455 / 1024, 632 / 1024, 0, 1) end
		hall[2]:SetSize(math.max(1, w - left - right), h)
		AB.Move(hall[1], "TOPLEFT", 0, 0)
		AB.Move(hall[2], "TOPLEFT", left, 0)
		AB.Move(hall[3], "TOPRIGHT", 0, 0)
		for i, l in ipairs(LAMPS) do
			lamps[i]:SetShown(o.wide)
			lamps[i].x, lamps[i].y, lamps[i].size = l[1] < 0 and w + l[1] * s or l[1] * s, -l[2] * s, l[3] * s * 1.6
		end
		for i, p in ipairs(pillars) do
			p:SetSize(186 * o.unit, 158 * o.unit)
			AB.Move(p, "BOTTOM", hero, "TOPLEFT", o.x + (i == 1 and -302 or 302) * o.unit, -o.lip)
		end
		title:SetSize(o.titleW, o.titleW * 168 / 576)
		AB.Move(title, "CENTER", hero, "TOPLEFT", o.titleX, -o.titleY)
	end

	function scene.Reset()
		rain, flash, shake, cast, goal, scene.heat = 0, 0, 0, 0, 0, 0
		white:SetAlpha(0)
		for _, p in ipairs(pool) do
			p.life = 0
			p.tex:Hide()
		end
	end

	local motes, sparks = 0, 0
	function scene.Tick(dt)
		time = time + dt
		local o = scene.o
		if not o then return end
		scene.heat = scene.heat + (goal - scene.heat) * (1 - math.exp(-dt * (goal > scene.heat and 2.6 or 1.2)))
		local heat = scene.heat
		cast = math.max(0, cast - dt * 0.55)
		local lean = Smooth(cast)
		local sx, sy = 0, 0
		if shake > 0 then -- dämpad svängning, aldrig slumpvisa hopp
			since = since + dt
			local a = shake * math.exp(-since * 5)
			sx, sy = a * math.sin(since * 47), a * 0.8 * math.sin(since * 61)
			if a < 0.2 then shake = 0 end
		end
		for i, t in ipairs(lamps) do
			local f = math.sin(time * 7.3 + i * 2) * math.sin(time * 3.1 + i)
			t:SetSize(t.size * (1 + 0.07 * f), t.size * (1 + 0.07 * f))
			t:SetPoint("CENTER", back, "TOPLEFT", t.x, t.y)
			t:SetAlpha(0.4 + 0.12 * f)
		end
		for i, m in ipairs(mist) do
			local x = (i / 4 + time * 0.012 * (1 + i % 3)) % 1.4 - 0.2
			m:SetSize(winW * 0.6, winH * 0.5)
			m:SetPoint("CENTER", back, "BOTTOMLEFT", x * winW, winH * (0.12 + 0.05 * math.sin(time * 0.5 + i * 2)))
			if i % 2 == 0 then m:SetVertexColor(0.3, 1, 0.2) else m:SetVertexColor(0.6, 0.2, 1) end
			m:SetAlpha(math.sin(Clamp((x + 0.2) / 1.4, 0, 1) * math.pi) * (0.08 + 0.08 * heat))
		end
		local u, x, y = o.unit, o.x + sx, -o.y + sy
		aura:SetSize(RING * u * 3.1, RING * u * 2.7)
		aura:SetPoint("CENTER", back, "TOPLEFT", x, y)
		aura:SetVertexColor(Mix(0.55, 0.3, heat), Mix(0.2, 1, heat), Mix(1, 0.2, heat))
		aura:SetAlpha(0.42 + 0.05 * math.sin(time * 1.7) + 0.2 * heat)
		for i, p in ipairs(PYRE) do
			local size = (190 + 40 * math.sin(time * 0.9 + i * 1.7) + 130 * heat) * u
			pyre[i].Tick(time * 0.75, size * 0.85, size, back, x + p[1] * RING * u, y - p[2] * RING * SQUASH * u - 45 * u, 0.5 + 0.4 * heat, 0.35, 1, 0.18)
		end

		-- Dödsmagikern svävar. När kulan kastas sträcker han sig fram och ögonen flammar.
		local k = o.lichS
		local lx, ly = o.lichX + 16 * lean * k + sx - 2 * k, -o.lichY + 4 * k * math.sin(time * 1.15) + sy
		lich:SetSize(LICH_W * k * (1 + 0.03 * lean), LICH_H * k * (1 + 0.004 * math.sin(time * 1.7) + 0.03 * lean))
		lich:SetPoint("TOPLEFT", hero, "TOPLEFT", lx, ly)
		for i = 1, 2 do
			local e, size = LICH_EYES[i], (62 + 8 * math.sin(time * 3 + i) + 70 * lean) * k
			eyes[4 + i]:SetSize(size, size)
			eyes[4 + i]:SetPoint("CENTER", hero, "TOPLEFT", lx + e[1] * k, ly - e[2] * k)
			eyes[4 + i]:SetAlpha(0.6 + 0.15 * math.sin(time * 2.3 + i) + 0.25 * lean)
		end
		local glow = (120 + 14 * math.sin(time * 4) + 150 * math.max(lean, heat * 0.6)) * k
		hand:SetSize(glow, glow)
		hand:SetPoint("CENTER", hero, "TOPLEFT", lx + HAND[1] * k, ly - HAND[2] * k)
		hand:SetAlpha(0.4 + 0.08 * math.sin(time * 5) + 0.4 * math.max(lean, heat * 0.5))
		for i = 1, 4 do -- pelarnas ögon
			local side = i < 3 and -1 or 1
			local size = (46 + 6 * math.sin(time * 2.6 + i)) * u * (1 + 0.7 * heat)
			eyes[i]:SetSize(size, size)
			eyes[i]:SetPoint("CENTER", hero, "TOPLEFT", o.x + (side * 303 + (i % 2 == 0 and 11 or -11)) * u, -o.lip + 76 * u)
			eyes[i]:SetAlpha(0.55 + 0.35 * heat)
		end

		if flash > 0 then
			flash = math.max(0, flash - dt * 0.8)
			white:SetAlpha(flash)
		end
		sparks = sparks + dt * (5 + 30 * math.max(heat, lean)) -- magin strömmar från handen till hjulet
		while sparks > 1 do
			sparks = sparks - 1
			local hx, hy = lx + HAND[1] * k, ly - HAND[2] * k
			scene.Emit(false, hx, hy, (x - hx) * (0.3 + math.random() * 0.5), (y - hy) * 0.4 + (math.random() - 0.3) * 90 * u, 20, 0.6 + math.random() * 0.6, (7 + math.random(12)) * k, { 0.35, 1, 0.15 })
		end
		motes = motes + dt * (6 + 14 * heat)
		while motes > 1 do
			motes = motes - 1
			local green = math.random() < 0.35 + 0.4 * heat
			scene.Emit(false, math.random() * winW, -winH * (0.6 + math.random() * 0.4), (math.random() - 0.5) * 30, 22 + math.random() * 45, 4, 2 + math.random() * 2, 5 + math.random(8), green and { 0.35, 1, 0.2 } or { 0.7, 0.25, 1 })
		end
		if rain > 0 then
			rain = rain - dt
			for _ = 1, 2 do
				if math.random() < dt * 38 then
					scene.Emit(true, math.random() * winW, 15, (math.random() - 0.5) * 40, -60 - math.random() * 120, -260, 2.6, 16 + math.random(14))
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
					p.tex:SetSize(p.size * (p.coin and math.max(0.12, math.abs(math.cos(p.spin + time * 7))) or 1), p.size)
					p.tex:SetAlpha(math.min(1, p.life / p.max * 2, (p.max - p.life) * 8) * 0.9)
					p.tex:SetPoint("CENTER", front, "TOPLEFT", p.x, p.y)
				end
			end
		end
		scene.sx, scene.sy = sx, sy
	end
	return scene
end

---------------------------------------------------------------------------
-- Hjulet och kulan
---------------------------------------------------------------------------
-- Mjuk start och lång inbromsning, från 0 till 1.
local function Coast(x, power)
	x = Clamp(x, 0, 1)
	return 1 - (1 - x * x / (x + 0.06) * 1.06) ^ power
end

-- hooks: Sound(namn), Land(nummer), Done()
function Art.Wheel(win, scene, hooks)
	local m = { spinning = false, landed = false }
	local level = win:GetFrameLevel()
	local clip = CreateFrame("Frame", nil, win) -- bordet döljer hjulets nederkant
	clip:SetPoint("TOPLEFT", 4, -4)
	clip:SetClipsChildren(true)
	clip:SetFrameLevel(level + 2)
	local f = CreateFrame("Frame", nil, clip)
	f:SetPoint("TOPLEFT", win)
	f:SetSize(1, 1)
	f:SetFrameLevel(level + 2)
	local dark = AB.Tex(f, "BACKGROUND", "ddisc", 1)
	dark:SetVertexColor(0.3, 0.2, 0.35)
	local wheel, ring, runes = AB.Tex(f, "ARTWORK", "rwheel", 1), AB.Tex(f, "ARTWORK", "rring", 2), AB.Tex(f, "ARTWORK", "rring", 3)
	runes:SetBlendMode("ADD")
	local castle, swirl, gate = AB.Tex(f, "ARTWORK", "rcastle", 4), AB.Tex(f, "ARTWORK", "sportal", 5), AB.Tex(f, "ARTWORK", "glow", 6)
	swirl:SetBlendMode("ADD")
	swirl:SetDesaturated(true)
	swirl:SetVertexColor(0.25, 1, 0.2)
	gate:SetBlendMode("ADD")
	gate:SetVertexColor(0.4, 1, 0.2)
	local pointer, spot = AB.Tex(f, "OVERLAY", "rpoint", 1), AB.Tex(f, "OVERLAY", "glow", 2)
	spot:SetBlendMode("ADD")
	local ball, shine, trail = Art.Bit(f, "OVERLAY", 2, 4), AB.Tex(f, "OVERLAY", "glow", 3), {}
	shine:SetBlendMode("ADD")
	shine:SetVertexColor(0.6, 1, 0.45)
	for i = 1, 7 do
		trail[i] = AB.Tex(f, "OVERLAY", "glow", 3)
		trail[i]:SetBlendMode("ADD")
		trail[i]:SetVertexColor(0.4, 1, 0.25)
	end
	-- Vinnarnumret i guld framför slottet, på en platta i numrets färg
	local plate = CreateFrame("Frame", nil, win)
	plate:SetFrameLevel(level + 8)
	plate:SetSize(1, 1)
	plate:SetAllPoints(f)
	local halo, disc, edge = AB.Tex(plate, "ARTWORK", "glow", 1), Art.Bit(plate, "ARTWORK", 0, 2), Art.Bit(plate, "ARTWORK", 1, 3)
	halo:SetBlendMode("ADD")
	local number = AB.GateArt.Number(plate, 4)

	local time, clock, angle, drift, from, turn, start, place, number0, shown = 0, 0, 0.4, 0.1, 0, 0, 0, nil, nil, 0
	local x, y, u = 200, 200, 0.5
	local ballA, ballR = 0, REST

	function m.Layout(o, w)
		x, y, u = o.x, -o.y, o.unit
		clip:SetSize(w - 8, o.lip - 4)
		local function Oval(t, r) t:SetSize(r * 2 * u, r * 2 * u * SQUASH) end
		Oval(dark, 252)
		Oval(wheel, WHEEL)
		Oval(ring, RING)
		Oval(runes, RING)
		Oval(castle, CASTLE)
		Oval(swirl, 104)
		pointer:SetSize(50 * u, 172 * u)
		ball:SetSize(21 * u, 21 * u)
		shine:SetSize(60 * u, 60 * u)
		for i, t in ipairs(trail) do t:SetSize((34 - i * 3) * u, (34 - i * 3) * u) end
	end

	-- Kulan ligger i fickan med numret n, eller är borta om n är nil.
	local function Rest(n)
		number0 = n
		place = n and C.PLACE[n] or nil
		if place then angle = -place * STEP end
		ballA, ballR = 0, REST
	end
	function m.Put(n)
		m.spinning, m.landed, clock, drift, shown = false, false, 0, 0, 0
		Rest(n)
		scene.Fire(false)
	end
	function m.Spin(n)
		local was = place and ballA or -2.2
		Rest(n) -- sätter place, vinkeln räknas ut nedan
		angle = m.angle or angle
		m.spinning, m.landed, clock, shown = true, false, 0, 0
		from = angle
		turn = (-place * STEP - from) % (2 * math.pi) + 4 * math.pi
		start = (was - from - place * STEP) % (2 * math.pi) + 18 * math.pi -- kulan går åt andra hållet, nio varv mer
		scene.Fire(true)
		scene.Cast(1)
		hooks.Sound("rspin")
	end
	local function Land()
		if m.landed then return end
		m.landed = true
		scene.Fire(false)
		hooks.Land(number0)
	end
	local function Done()
		m.spinning, clock, drift = false, 0, 0
		hooks.Done()
	end
	-- Fönstret stängs, eller ett nytt läge kommer: hoppa till slutet utan ljud.
	function m.Finish()
		if not m.spinning then return end
		m.spinning, m.landed, clock, drift = false, false, 0, 0
		Rest(number0)
		m.angle = angle
		scene.Fire(false)
	end

	function m.Tick(dt)
		time = time + dt
		local wx, wy = x + (scene.sx or 0), y + (scene.sy or 0)
		local fast = 0
		if m.spinning then
			clock = clock + dt
			angle = from + turn * Coast(clock / STOP, 2.4)
			local rel = start * (1 - Coast(clock / LAND, 1.9))
			fast = Clamp(rel / 6, 0, 1)
			ballA = angle + place * STEP + rel
			local fall = (clock - DROP) / (LAND - DROP)
			if fall <= 0 then ballR = Mix(REST, TRACK, Smooth(clock / 0.4))
			elseif fall < 1 then ballR = Mix(TRACK, REST, Smooth(fall)) + 30 * math.abs(math.sin(fall * math.pi * 3.5)) * (1 - fall)
			else ballR = REST end
			if clock >= STOP then Land() end
			if clock >= DONE then Done() end
		else
			clock = clock + dt
			drift = drift + (0.09 - drift) * (1 - math.exp(-dt * 0.8)) -- hjulet glider sakta mellan snurren
			angle = angle + drift * dt
			if place then ballA = angle + place * STEP end
		end
		m.angle = angle
		for _, t in ipairs({ dark, wheel, ring, runes, castle }) do t:SetPoint("CENTER", f, "TOPLEFT", wx, wy) end
		Turn(wheel, angle)
		Turn(ring, -time * 0.05)
		Turn(runes, -time * 0.05)
		runes:SetAlpha(0.2 + 0.14 * math.sin(time * 2.2) + 0.5 * scene.heat)
		swirl:SetPoint("CENTER", f, "TOPLEFT", wx, wy + 8 * u)
		Turn(swirl, time * (0.35 + 1.4 * scene.heat))
		swirl:SetAlpha(0.13 + 0.03 * math.sin(time * 1.3) + 0.25 * scene.heat)
		gate:SetPoint("CENTER", f, "TOPLEFT", wx + 19 * u, wy - 78 * u)
		gate:SetSize((110 + 12 * math.sin(time * 2.7)) * u, (120 + 12 * math.sin(time * 2.7)) * u)
		gate:SetAlpha(0.5 + 0.12 * math.sin(time * 2.7) + 0.3 * scene.heat)
		pointer:SetPoint("CENTER", f, "TOPLEFT", wx, wy + 150 * u)

		local on = place ~= nil
		ball:SetShown(on)
		shine:SetShown(on)
		local function At(t, a, r) t:SetPoint("CENTER", f, "TOPLEFT", wx + math.sin(a) * r * u, wy + math.cos(a) * r * u * SQUASH) end
		if on then
			At(ball, ballA, ballR)
			At(shine, ballA, ballR)
			shine:SetAlpha(0.3 + 0.4 * fast + (m.landed and 0.25 or 0))
		end
		for i, t in ipairs(trail) do
			t:SetShown(on and fast > 0.02)
			if t:IsShown() then
				At(t, ballA + i * 0.055 * fast, ballR)
				t:SetAlpha(fast * 0.55 * (1 - i / 8))
			end
		end

		shown = Clamp(shown + (m.landed and clock < DONE - 0.35 and dt or -dt) * 3.4, 0, 1)
		plate:SetShown(shown > 0)
		spot:SetShown(shown > 0)
		if shown > 0 and number0 then
			local k = Smooth(shown)
			local tint = TINT[C.Color(number0)]
			local size = 150 * u * (0.55 + 0.45 * k) * (1 + 0.02 * math.sin(time * 5))
			disc:SetSize(size, size)
			edge:SetSize(size, size)
			halo:SetSize(size * 2.6, size * 2.6)
			for _, t in ipairs({ disc, edge, halo }) do t:SetPoint("CENTER", plate, "TOPLEFT", wx, wy + 4 * u) end
			disc:SetVertexColor(tint[1], tint[2], tint[3])
			edge:SetVertexColor(1, 0.82, 0.4)
			halo:SetVertexColor(Mix(tint[1], 1, 0.3), Mix(tint[2], 1, 0.3), Mix(tint[3], 1, 0.3))
			disc:SetAlpha(k)
			edge:SetAlpha(k)
			halo:SetAlpha(k * 0.75)
			number.Place(tostring(number0), size * 0.62, disc, 0, 0, k)
			spot:SetPoint("CENTER", f, "TOPLEFT", wx, wy + 190 * SQUASH * u)
			spot:SetSize(130 * u, 150 * u)
			spot:SetVertexColor(1, 0.85, 0.4)
			spot:SetAlpha(k * (0.5 + 0.25 * math.sin(time * 6)))
		else
			number.Hide()
		end
	end
	return m
end

---------------------------------------------------------------------------
-- Bordet och markerna
---------------------------------------------------------------------------
local CUT = 20 / 64
-- En ruta i nio delar vars hörn följer bordets lutning.
local function Tile(frame, layer, q, sub)
	local u0, v0 = q % 2 / 2, math.floor(q / 2) / 2
	local cuts, parts = { 0, CUT, 1 - CUT, 1 }, {}
	for row = 1, 3 do
		for col = 1, 3 do
			local t = AB.Tex(frame, layer, "rcell", sub)
			t:SetTexCoord(u0 + cuts[col] / 2, u0 + cuts[col + 1] / 2, v0 + cuts[row] / 2, v0 + cuts[row + 1] / 2)
			parts[#parts + 1] = t
		end
	end
	-- x0, y0, x1, y1 räknas nedåt från bordets övre vänstra hörn. lean(x, y) ger den nya x-platsen.
	function parts.Place(x0, y0, x1, y1, corner, lean)
		local xs, ys = { x0, x0 + corner, x1 - corner, x1 }, { y0, y0 + corner, y1 - corner, y1 }
		for row = 1, 3 do
			for col = 1, 3 do
				local t, l, r, a, b = parts[(row - 1) * 3 + col], xs[col], xs[col + 1], ys[row], ys[row + 1]
				t:SetSize(math.max(0.1, r - l), math.max(0.1, b - a))
				AB.Move(t, "TOPLEFT", frame, "TOPLEFT", l, -a)
				t:SetVertexOffset(1, lean(l, a) - l, 0)
				t:SetVertexOffset(2, lean(l, b) - l, 0)
				t:SetVertexOffset(3, lean(r, a) - r, 0)
				t:SetVertexOffset(4, lean(r, b) - r, 0)
			end
		end
	end
	function parts.Show(on) for _, t in ipairs(parts) do t:SetShown(on) end end
	function parts.Alpha(a) for _, t in ipairs(parts) do t:SetAlpha(a) end end
	return parts
end

-- hooks: Bet(ruta), Unbet(ruta), CanBet()
function Art.Table(win, scene, hooks)
	local m = { cells = {} }
	local level = win:GetFrameLevel()
	local frame = CreateFrame("Frame", nil, win)
	frame:SetFrameLevel(level + 5)
	m.frame = frame
	local over = CreateFrame("Frame", nil, win) -- markerna ligger ovanpå allt på bordet
	over:SetAllPoints(win)
	over:SetFrameLevel(level + 9)
	local lip = AB.Tex(frame, "BACKGROUND", "rlip", -6)
	local tray = Tile(frame, "BACKGROUND", 1, -5)
	local hover, time, chipSize = nil, 0, 30

	for spot = 0, C.LAST do
		local cell = CreateFrame("Button", nil, frame)
		cell:SetFrameLevel(level + 6)
		cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		local q = spot == 0 and 2 or (spot >= 37 and spot <= 39) and 2 or spot == 45 and 0 or spot <= 36 and C.RED[spot] and 0 or 1
		cell.spot, cell.face, cell.lit, cell.goal, cell.win = spot, Tile(frame, "ARTWORK", q, 1), 0, 0, 0
		if spot >= 37 and spot <= 39 then for _, t in ipairs(cell.face) do t:SetVertexColor(0.55, 0.62, 0.6) end end
		cell.glow = Tile(frame, "OVERLAY", 3, 1)
		for _, t in ipairs(cell.glow) do t:SetBlendMode("ADD") end
		cell.glow.Show(false)
		cell.text = AB.Text(cell, 16)
		cell.text:SetText(spot <= 36 and spot or spot <= 39 and "2:1" or C.NAMES[spot]:gsub("%-", "\226\128\147"))
		cell.text:SetWordWrap(false)
		cell.text:SetTextColor(1, 0.96, 0.86)
		cell.text:SetShadowColor(0, 0, 0, 1)
		cell.text:SetShadowOffset(1, -1.5)
		cell:SetScript("OnClick", function(_, button)
			win.Focus()
			if button == "RightButton" then hooks.Unbet(spot) else hooks.Bet(spot) end
		end)
		cell:SetScript("OnEnter", function() hover = spot end)
		cell:SetScript("OnLeave", function() if hover == spot then hover = nil end end)
		m.cells[spot] = cell
	end

	-- o: { x (mitten), y (överkant), w, row, dozen, outer (höjder), gap, lean }
	function m.Layout(o)
		local border = Clamp(o.row * 0.13, 3, 7)
		local gridH = o.row * 3
		local total = gridH + border * 2 + o.gap + o.dozen + o.gap + o.outer
		frame:SetSize(o.w, total)
		AB.Move(frame, "TOP", win, "TOPLEFT", o.x, -o.y)
		local mid = o.w / 2
		local function Lean(x, y) return mid + (x - mid) * (1 + o.lean * (y / total - 0.35)) end
		local unit = (o.w - border * 2) / 14.05
		local zero = unit * 1.12
		tray.Place(0, 0, o.w, gridH + border * 2, border * 2.6, Lean)
		lip:SetSize(o.lipW, math.min(o.y - o.lip + border * 1.2 + 3, o.lean == 0 and 9 or 16))
		AB.Move(lip, "TOP", win, "TOPLEFT", o.lipX, -o.lip + 3)
		local function Put(spot, x0, y0, x1, y1)
			local cell = m.cells[spot]
			local w, h = x1 - x0, y1 - y0
			local corner = math.min(w, h) * 0.3
			cell.face.Place(x0, y0, x1, y1, corner, Lean)
			cell.glow.Place(x0 - 1, y0 - 1, x1 + 1, y1 + 1, corner, Lean)
			local cx, cy = Lean((x0 + x1) / 2, (y0 + y1) / 2), (y0 + y1) / 2
			cell:SetSize(w, h)
			AB.Move(cell, "CENTER", frame, "TOPLEFT", cx, -cy)
			cell.w, cell.h, cell.x, cell.y = w, h, o.x - o.w / 2 + cx, -o.y - cy
			AB.Font(cell.text, Clamp(math.min(h * 0.52, w * (spot > 42 and 0.27 or spot > 39 and 0.2 or spot > 36 and 0.42 or 0.5)), 8, 34))
			cell.aside = nil
		end
		local top = border
		Put(0, border, top, border + zero, top + gridH)
		for n = 1, 36 do
			local col, row = math.floor((n - 1) / 3), 2 - (n - 1) % 3
			local x = border + zero + col * unit
			Put(n, x, top + row * o.row, x + unit, top + (row + 1) * o.row)
		end
		for i = 0, 2 do Put(37 + i, border + zero + 12 * unit, top + i * o.row, o.w - border, top + (i + 1) * o.row) end
		local inset = o.inset or 0
		local y, width = top + gridH + border + o.gap, o.w - inset * 2
		for i = 0, 2 do Put(40 + i, inset + width / 3 * i + (i > 0 and o.gap / 2 or 0), y, inset + width / 3 * (i + 1) - (i < 2 and o.gap / 2 or 0), y + o.dozen) end
		y = y + o.dozen + o.gap
		for i = 0, 5 do Put(43 + i, inset + width / 6 * i + (i > 0 and o.gap / 2 or 0), y, inset + width / 6 * (i + 1) - (i < 5 and o.gap / 2 or 0), y + o.outer) end
		chipSize = Clamp(math.min(o.row * 0.78, unit * 0.86), 15, 44)
		m.chipSize = chipSize
		m.Arrange(true)
	end

	-----------------------------------------------------------------------
	-- Markerna: { seat, spot, amount, x, y, tx, ty, t, state }
	-----------------------------------------------------------------------
	local chips = {}
	local function Chip()
		for _, c in ipairs(chips) do if not c.on then return c end end
		local f = CreateFrame("Frame", nil, over) -- egen nivå, så att marken överst döljer siffran under
		f:SetAllPoints()
		local c = { frame = f, body = Art.Bit(f, "ARTWORK", 0, 1), mark = Art.Bit(f, "ARTWORK", 1, 2), text = AB.Text(f, 12) }
		c.text:SetShadowColor(0, 0, 0, 1)
		c.text:SetShadowOffset(1, -1)
		c.text:SetTextColor(1, 1, 1)
		chips[#chips + 1] = c
		return c
	end
	local function Hide(c)
		c.on = false
		c.body:Hide()
		c.mark:Hide()
		c.text:Hide()
	end
	local function Add(seat, spot, amount, x, y, delay)
		local c = Chip()
		local color = Art.COLORS[seat]
		c.on, c.seat, c.spot, c.amount, c.x0, c.y0, c.t, c.state, c.fade = true, seat, spot, amount, x, y, -(delay or 0), "fly", 1
		c.body:SetVertexColor(color[1], color[2], color[3])
		c.text:SetText(amount)
		return c
	end
	-- Ger varje marker en plats i sin ruta, bredvid siffran.
	function m.Arrange(now)
		local count, at = {}, {}
		for _, c in ipairs(chips) do if c.on and c.state ~= "gone" then count[c.spot] = (count[c.spot] or 0) + 1 end end
		for _, c in ipairs(chips) do
			if c.on and c.state ~= "gone" then
				at[c.spot] = (at[c.spot] or 0) + 1
				local cell, n = m.cells[c.spot], count[c.spot]
				if cell.x then
					local side = cell.w > cell.h
					local tight = c.spot > 0 and c.spot < 40 and side and cell.w < 40 -- ingen plats för både siffra och marker
					local size = c.spot > 39 and math.min(chipSize, cell.h * 0.8) or side and not tight and math.min(chipSize, cell.w * 0.54) or chipSize
					local room = math.max(0, (side and cell.w * 0.62 or cell.w) - size)
					local step = n > 1 and math.min(size * 0.55, room / (n - 1)) or 0
					local slide = (at[c.spot] - (n + 1) / 2) * step
					c.frame:SetFrameLevel(over:GetFrameLevel() + at[c.spot]) -- fönstrets nivå ändras när det läggs överst
					c.x1 = cell.x + (side and not tight and cell.w / 2 - size * (c.spot > 39 and 0.62 or 0.54) - (n - 1) * step / 2 or 0) + slide
					c.y1 = cell.y - ((side or tight) and 0 or cell.h * 0.2)
					if c.spot == 0 then c.x1, c.y1 = cell.x + slide, cell.y - cell.h * 0.27 end
					if now and c.state == "fly" then c.t = 1 end
					AB.Font(c.text, math.max(7, size * (c.amount > 99 and 0.34 or 0.42)))
					c.body:SetSize(size, size)
					c.mark:SetSize(size, size)
				end
			end
		end
		for spot, cell in pairs(m.cells) do -- siffran flyttar undan
			local aside = count[spot] and true or false
			if cell.aside ~= aside and cell.w then
				cell.aside = aside
				local side = cell.w > cell.h
				cell.text:SetAlpha(aside and spot > 0 and spot < 40 and side and cell.w < 40 and 0 or 1)
				if spot == 0 then AB.Move(cell.text, "CENTER", 0, aside and cell.h * 0.12 or 0)
				elseif spot > 39 then AB.Move(cell.text, "CENTER", aside and -math.min(chipSize, cell.h * 0.8) * 0.5 or 0, 0)
				elseif side then AB.Move(cell.text, "CENTER", aside and -cell.w * 0.25 or 0, 0)
				else AB.Move(cell.text, "CENTER", 0, aside and cell.h * 0.24 or 0) end
			end
		end
	end

	-- Mina marker medan jag satsar. x, y: där en ny marker kommer ifrån.
	function m.Mine(seat, bets, x, y)
		local have = {}
		for _, c in ipairs(chips) do
			if c.on and c.state ~= "gone" then
				if c.seat ~= seat or not bets[c.spot] then Hide(c)
				else
					have[c.spot] = true
					if c.amount ~= bets[c.spot] then
						c.amount, c.pop = bets[c.spot], 1
						c.text:SetText(c.amount)
					end
				end
			end
		end
		for spot, amount in pairs(bets) do if not have[spot] then Add(seat, spot, amount, x, y) end end
		m.Arrange()
	end
	-- Allas marker visas. from(plats) ger x, y. mine: min plats, vars marker redan ligger där.
	function m.Reveal(last, from, mine)
		m.won = nil
		if not mine or not last[mine] then m.Clear() else m.Mine(mine, last[mine], from(mine)) end
		for seat, bets in ipairs(last) do
			if bets and seat ~= mine then
				local x, y = from(seat)
				local k = 0
				for spot, amount in pairs(bets) do
					Add(seat, spot, amount, x, y, 0.15 + k * 0.07 + seat * 0.05)
					k = k + 1
				end
			end
		end
		m.Arrange()
	end
	-- Numret är klart: vinnande rutor lyser, resten sopas bort, och vinsterna går hem till spelarna.
	function m.Result(n, from)
		m.won = n
		for _, c in ipairs(chips) do
			if c.on then
				local hit = C.Covers(c.spot, n)
				c.x0, c.y0, c.state, c.t = c.x or c.x1, c.y or c.y1, "gone", hit and -1.5 or -0.35
				if hit then c.x1, c.y1 = from(c.seat) else c.x1, c.y1 = c.x0, c.y0 + 14 end
				c.hit = hit
			end
		end
		for spot, cell in pairs(m.cells) do cell.win = C.Covers(spot, n) and 1 or 0 end
	end
	function m.Clear()
		m.won = nil
		for _, c in ipairs(chips) do Hide(c) end
		for _, cell in pairs(m.cells) do cell.win = 0 end
		m.Arrange()
	end

	function m.Tick(dt)
		time = time + dt
		local can = hooks.CanBet()
		local has = {}
		for _, c in ipairs(chips) do
			if c.on then
				if c.state ~= "gone" then has[c.spot] = true end
				c.t = c.t + dt / (c.state == "gone" and 0.55 or 0.32)
				local k = Smooth(c.t)
				if c.state == "gone" and c.t >= 1 then
					Hide(c)
					m.Arrange() -- siffran går tillbaka till mitten
				else
					c.x = Mix(c.x0, c.x1, k)
					c.y = Mix(c.y0, c.y1, k) + math.sin(k * math.pi) * (c.state == "gone" and (c.hit and 40 or 0) or 26)
					c.pop = math.max(0, (c.pop or 0) - dt * 4)
					local alpha = c.state == "gone" and not c.hit and 1 - k or c.t > 0 and 1 or c.state == "gone" and 1 or 0
					local bump = 3 * math.sin((c.pop or 0) * math.pi) + (c.state == "gone" and c.hit and c.t < 0 and 2 * math.sin(time * 9) or 0)
					for _, t in ipairs({ c.body, c.mark, c.text }) do
						t:SetShown(alpha > 0)
						t:SetAlpha(alpha)
						t:SetPoint("CENTER", over, "TOPLEFT", c.x, c.y + bump)
					end
				end
			end
		end
		for spot, cell in pairs(m.cells) do
			local near = can and hover and (hover == spot or hover > 36 and spot <= 36 and C.Covers(hover, spot))
			local goal = cell.win > 0 and 0.75 + 0.25 * math.sin(time * 7) or has[spot] and 0.62 or near and (hover == spot and 0.7 or 0.4) or 0
			cell.lit = cell.lit + (goal - cell.lit) * (1 - math.exp(-dt * 12))
			if cell.lit < 0.01 then
				if cell.on then
					cell.on = false
					cell.glow.Show(false)
				end
			else
				if not cell.on then
					cell.on = true
					cell.glow.Show(true)
				end
				local r, g, b = 1, 0.55, 0.16
				if cell.win > 0 then r, g, b = 0.6, 1, 0.3 end
				for _, t in ipairs(cell.glow) do t:SetVertexColor(r, g, b, cell.lit) end
			end
		end
	end
	return m
end
