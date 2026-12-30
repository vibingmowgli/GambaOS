-- Wailing Caverns: grottan, ormen, skyltarna, rutorna som faller, äggen och Mutanus. Vet inget om spelets gång.
local _, AB = ...
local C, Clamp = AB.Cave, AB.Clamp
local Gate = AB.GateArt

local Art = { Comma = Gate.Comma }
AB.CaveArt = Art

local REELS, EGG, WILD, SCATTER = C.REELS, C.EGG, C.WILD, C.SCATTER
-- Spelplanens mått i användarens bild: rutornas bredd, avståndet mellan hjulen, och planens bredd och höjd.
local TILE, PITCH, GRID_W, GRID_H, SEAM = 152, 171.3, 1012, 501, 17
Art.FRAME_W, Art.FRAME_H = 1120, 568 -- ramen i samma mått
-- Ljusets färg vid varje symbol, i samma ordning som C.SYMBOLS.
local COLORS = { { 0.5, 1, 0.45 }, { 0.8, 0.45, 0.85 }, { 1, 0.75, 0.25 }, { 1, 0.35, 0.35 }, { 0.95, 0.75, 0.45 }, { 0.7, 0.4, 1 }, { 0.3, 0.85, 1 }, { 1, 0.6, 0.2 }, { 0.6, 1, 0.3 }, { 0.4, 1, 0.3 }, { 1, 0.85, 0.2 }, { 1, 0.25, 0.15 } }
Art.WORDS = { free = 0, hatch = 1, mutanus = 2, final = 3, big = 4, epic = 5, legend = 6, win = 7 }

local function Smooth(k)
	k = Clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end
-- Växer förbi 1 och studsar tillbaka.
local function Pop(k)
	k = Clamp(k, 0, 1) - 1
	return math.max(0.001, 1 + 2.7 * k * k * k + 1.7 * k * k)
end
local function Mix(a, b, k) return a + (b - a) * k end

-- Bild i i symbolbilden: symbolerna 1-12, sedan plattorna 13-15 och skalbiten 16.
function Art.Symbol(texture, i)
	if texture.cell == i then return end
	texture.cell = i
	local u, v, e = (i - 1) % 4 / 4, math.floor((i - 1) / 4) / 4, i > 12 and 0.004 or 0
	texture:SetTexCoord(u + e, u + 0.25 - e, v + e, v + 0.25 - e)
end
local function Slab(symbol) return symbol < C.FIRST_HIGH and 13 or (symbol == EGG or symbol == 9) and 15 or 14 end

-- Träramen från bilden, och en mörk platta med tunn kant.
function Art.Wood(frame, size, sub)
	frame.wood, frame.corner = AB.Nine(frame, "BACKGROUND", "vwood", 34 / 128, size or 26, 0, sub or 2), size or 26
	return frame.wood
end
-- Hörnen får aldrig gå omlott när ramen är låg.
function Art.Size(frame, w, h)
	frame:SetSize(w, h)
	local size = math.min(frame.corner, h * 0.46)
	if frame.cut == size then return end
	frame.cut = size
	for i, t in ipairs(frame.wood) do
		local row, col = math.floor((i - 1) / 3) + 1, (i - 1) % 3 + 1
		t:SetPoint("TOPLEFT", frame, (row == 3 and "BOTTOM" or "TOP") .. (col == 3 and "RIGHT" or "LEFT"), col == 1 and 0 or col == 2 and size or -size, row == 1 and 0 or row == 2 and -size or size)
		t:SetPoint("BOTTOMRIGHT", frame, (row == 1 and "TOP" or "BOTTOM") .. (col == 1 and "LEFT" or "RIGHT"), col == 1 and size or col == 2 and -size or 0, row == 1 and -size or row == 2 and size or 0)
	end
end
Art.Panel = Gate.Panel

---------------------------------------------------------------------------
-- Knapparna: den första är den stora gröna, resten är av trä.
---------------------------------------------------------------------------
function Art.Buttons(win, count)
	local bar, buttons = {}, {}
	for i = 1, count do
		local b = CreateFrame("Button", nil, win)
		b:SetFrameLevel(win:GetFrameLevel() + 10)
		b.corner = i == 1 and 40 or 20
		b.wood = AB.Nine(b, "BACKGROUND", i == 1 and "vbtn" or "vwood", i == 1 and 42 / 128 or 34 / 128, b.corner, 0, 1)
		local shine = AB.Tex(b, "ARTWORK", "glow")
		shine:SetBlendMode("ADD")
		shine:SetPoint("TOPLEFT", 4, -4)
		shine:SetPoint("BOTTOMRIGHT", -4, 4)
		shine:SetVertexColor(0.55, 1, 0.25)
		b.text = AB.Text(b, 20)
		b.text:SetPoint("CENTER", 0, 1)
		b.text:SetWordWrap(false)
		b.text:SetShadowColor(0, 0, 0, 1)
		b.text:SetShadowOffset(1, -2)
		local hover, time = 0, 0
		function b.Tick(dt)
			time = time + dt
			hover = Clamp(hover + (b.over and b:IsEnabled() and dt or -dt) * 6, 0, 1)
			shine:SetAlpha(0.35 * hover + (b.pulse and 0.22 * (1 + math.sin(time * 4.5)) or 0))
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
	local big, rest
	-- a: den stora knappen, b: resten. { x, y, w, h, font, stack } från fönstrets övre vänstra hörn.
	-- Utan b ligger alla på en rad. stack: under varandra.
	function bar.Layout(a, b) big, rest = a, b end
	function bar.Set(list)
		local gap = 6
		for i, b in ipairs(buttons) do
			local o = list[i]
			b:SetShown(o ~= nil)
			if o then
				b.func, b.off, b.pulse = o.func, o.off or false, o.pulse and not o.off
				b:SetEnabled(not o.off)
				b.text:SetText(o.text)
				AB.Paint(b.wood, o.off and 0.5 or 1, o.off and 0.52 or 1, o.off and 0.5 or 1)
				if o.off then b.text:SetTextColor(0.62, 0.62, 0.56) else b.text:SetTextColor(1, 0.9, 0.58) end
				local x, y, w, h, font
				if i == 1 then
					x, y, w, h, font = big.x, big.y, big.w, big.h, big.font
					if not rest and #list > 1 then w = (big.w - gap * (#list - 1)) * 1.9 / (#list + 0.9) end
				elseif rest then
					local n = #list - 1
					h, w, font = (rest.h - gap * (n - 1)) / n, rest.w, rest.font
					if n == 1 and rest.single then h = rest.single end -- lämnar plats för räknaren ovanför
					x, y = rest.x, rest.y + rest.h - h - (n - i + 1) * (h + gap)
				else
					w = (big.w - gap * (#list - 1)) / (#list + 0.9)
					x, y, h, font = big.x + w * 1.9 + gap + (i - 2) * (w + gap), big.y, big.h, big.font * 0.62
				end
				Art.Size(b, w, h)
				AB.Move(b, "TOPLEFT", x, -y)
				AB.Font(b.text, math.max(9, math.min(font, (w - 22) * 1.75 / math.max(4, #o.text))))
			end
		end
	end
	function bar.Tick(dt)
		for _, b in ipairs(buttons) do if b:IsShown() then b.Tick(dt) end end
	end
	return bar
end

---------------------------------------------------------------------------
-- Scenen
---------------------------------------------------------------------------
-- Glitter på vattnet och ljusstrålen, i bildens mått: x, y, bredd, höjd, styrka
local WATER = { { 1440, 560, 150, 26, 0.5 }, { 1530, 640, 190, 34, 0.55 }, { 1610, 600, 130, 22, 0.4 }, { 1490, 610, 120, 20, 0.35 }, { 1500, 400, 90, 330, 0.3 }, { 1480, 282, 90, 60, 0.5 } }
-- Skyltarna i vsign: vänster, bredd, höjd, repens höjd, siffrans mitt (från skyltens övre vänstra hörn) och storlek
local SIGNS = { free = { 0, 262, 198, 70, 200, 130, 74 }, ways = { 300, 200, 208, 84, 97, 128, 46 } }

function Art.Build(win)
	-- free: 0 vanligt, 1 gratissnurr. x, y: skakningen just nu. s: bildens skala på spelplanen.
	local scene = { free = 0, x = 0, y = 0, s = 1, cell = 100, gx = 0, gy = 0, mult = 1, ways = 729, left = 0 }
	local level = win:GetFrameLevel()
	local winW, winH, time, goal, rain, flash, shake, since, strike, reach, o = 900, 700, 0, 0, 0, 0, 0, 0, 0, 0, nil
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
	local back, over, front = Clipped(1), Clipped(5), Clipped(11)
	scene.front = front
	local wide, tall = AB.Tex(back, "BACKGROUND", "vscene", -8), AB.Tex(back, "BACKGROUND", "vscenep", -8)
	local tint = back:CreateTexture(nil, "BACKGROUND", nil, -5)
	tint:SetAllPoints()
	tint:SetTexture("Interface\\Buttons\\WHITE8X8")
	tint:SetVertexColor(0.25, 0, 0.45)
	local water, mist = {}, {}
	for i in ipairs(WATER) do water[i] = AB.Tex(back, "BACKGROUND", "glow", -4) water[i]:SetBlendMode("ADD") end
	for i = 1, 5 do mist[i] = AB.Tex(back, "BACKGROUND", "glow", -3) mist[i]:SetBlendMode("ADD") end
	local torch, halo = Gate.Flame(back, "sfire", 2, 0.3), AB.Tex(back, "ARTWORK", "glow", 1)
	halo:SetBlendMode("ADD")
	local snake, eye = AB.Tex(back, "ARTWORK", "vhero", 3), AB.Tex(back, "ARTWORK", "glow", 4)
	eye:SetBlendMode("ADD")

	-- Framför spelplanen: ramen, titeln, skyltarna och multiplikatorn
	local frame, title = AB.Tex(over, "ARTWORK", "vframe", 1), AB.Tex(over, "ARTWORK", "vtitle", 3)
	local signs = {}
	for name, def in pairs(SIGNS) do
		signs[name] = { def = def, tex = AB.Tex(over, "ARTWORK", "vsign", 2), number = Gate.Number(over, 3), pop = 0 }
	end
	local medalFrame = CreateFrame("Frame", nil, over)
	medalFrame:SetAllPoints()
	medalFrame:SetFrameLevel(level + 6)
	local medalGlow, medal, medalNumber = AB.Tex(medalFrame, "ARTWORK", "glow", 1), AB.Tex(medalFrame, "ARTWORK", "vsign", 2), Gate.Number(medalFrame, 3)
	medalGlow:SetBlendMode("ADD")
	medal:SetTexCoord(150 / 512, 258 / 512, 78 / 256, 192 / 256)
	local medalPop, medalOn, shownMult, shownWays = 0, 0, 1, 729

	local border = CreateFrame("Frame", nil, win)
	border:SetAllPoints()
	border:SetFrameLevel(level + 9)
	AB.Paint(AB.Nine(border, "ARTWORK", "gframe", 20 / 64, 20), 0.55, 0.5, 0.38)
	local white = front:CreateTexture(nil, "BACKGROUND")
	white:SetAllPoints()
	white:SetTexture("Interface\\Buttons\\WHITE8X8")
	white:SetBlendMode("ADD")
	white:SetVertexColor(0.5, 0.8, 0.35)
	white:SetAlpha(0)

	-----------------------------------------------------------------------
	-- Partiklar. Mått från fönstrets mitt. kind: "glow", "coin" eller "shell"
	-----------------------------------------------------------------------
	local pool = {}
	for i = 1, 170 do
		pool[i] = { tex = AB.Tex(front, "ARTWORK", "glow", 1), life = 0, kind = "glow" }
		pool[i].tex:SetBlendMode("ADD")
		pool[i].tex:Hide()
	end
	local FILES = { glow = "glow.tga", coin = "gcoin.tga", shell = "vsym.blp" }
	function scene.Emit(kind, x, y, vx, vy, gravity, life, size, color)
		for _, p in ipairs(pool) do
			if p.life <= 0 then
				p.x, p.y, p.vx, p.vy, p.g, p.life, p.max, p.size = x, y, vx, vy, gravity, life, life, size
				p.spin = math.random() * 6
				if p.kind ~= kind then
					p.kind = kind
					p.tex:SetTexture(AB.TEX .. FILES[kind])
					if kind == "shell" then p.tex:SetTexCoord(0.754, 0.996, 0.754, 0.996) else p.tex:SetTexCoord(0, 1, 0, 1) end
					p.tex:SetBlendMode(kind == "glow" and "ADD" or "BLEND")
					p.tex:SetRotation(0)
				end
				color = kind == "glow" and color or { 1, 1, 1 }
				p.tex:SetVertexColor(color[1], color[2], color[3])
				return
			end
		end
	end
	function scene.Burst(x, y, count, speed, color, size, kind)
		for _ = 1, count do
			local a, v = math.random() * 6.28, speed * (0.3 + math.random() * 0.8)
			scene.Emit(kind or "glow", x, y, math.cos(a) * v, math.sin(a) * v, -speed * (kind and 2.2 or 0.6), 0.4 + math.random() * 0.6, (size or 16) * (0.5 + math.random()), color)
		end
	end
	function scene.Shake(size) shake, since = math.max(shake, size), 0 end
	function scene.Flash(a) flash = math.max(flash, a) end
	function scene.Rain(seconds) rain = math.max(rain, seconds) end
	function scene.Free(on) goal = on and 1 or 0 end
	function scene.Strike(power) strike = math.max(strike, power) end -- ormen hugger
	function scene.Mult(value)
		if value > scene.mult then medalPop = 1 end
		scene.mult = value
	end
	function scene.Left(value)
		if value ~= scene.left then signs.free.pop = 1 end
		scene.left = value
	end
	function scene.Ways(value)
		if value > scene.ways then signs.ways.pop = 1 end
		scene.ways = value
	end

	-- Marker flyger mellan två ramar.
	local flights = {}
	for i = 1, 20 do
		flights[i] = { tex = AB.Tex(front, "OVERLAY", "gcoin", 4) }
		flights[i].tex:SetSize(24, 24)
		flights[i].tex:Hide()
	end
	local function Where(region)
		local x, y = region:GetCenter()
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
	local word, shade = AB.Tex(front, "OVERLAY", "vwords", 5), AB.Tex(front, "OVERLAY", "glow", 3) -- shade: mörkret bakom orden
	shade:SetVertexColor(0, 0, 0)
	shade:Hide()
	word:Hide()
	local number, small = Gate.Number(front, 6), Gate.Number(front, 6)
	local say, tag
	-- name: ur Art.WORDS. to: siffran under ordet, eller nil. prefix: "+", "x" eller "".
	function scene.Say(name, life, to, prefix)
		say = { t = 0, life = life, to = to, prefix = prefix or "+" }
		local v = Art.WORDS[name] / 8
		word:SetTexCoord(0, 1, v, v + 0.125)
	end
	function scene.Tag(text, life, big) tag = { text = text, t = 0, life = life, big = big and 1.7 or 1 } end
	local function TickWords(dt)
		local s = scene.cell
		if say then
			say.t = say.t + dt
			local k, a = Pop(say.t / 0.35), Smooth(say.t / 0.12) * Smooth((say.life - say.t) / 0.3)
			local size = s * 5.6 * (0.4 + 0.6 * k) * (1 + 0.012 * math.sin(time * 5))
			shade:SetShown(a > 0.004)
			word:SetShown(a > 0.004)
			if a > 0.004 then
				shade:SetSize(s * 8, s * (say.to and 4.6 or 2.6))
				shade:SetPoint("CENTER", front, "CENTER", scene.gx + scene.x, scene.gy + scene.y)
				shade:SetAlpha(a * 0.95)
				word:SetSize(size, size / 8)
				word:SetPoint("CENTER", front, "CENTER", scene.gx + scene.x, scene.gy + (say.to and s * 0.45 or 0) + scene.y)
				word:SetAlpha(a)
			end
			if say.to then
				local up = Smooth((say.t - 0.15) / math.max(0.3, math.min(1.7, say.life - 1)))
				local value = say.prefix == "+" and math.floor(say.to * up + 0.5) or say.to
				number.Place((say.prefix == "" and "" or say.prefix) .. Art.Comma(value), s * (0.8 + 0.35 * k + 0.12 * (1 - up) * up * 4), front, scene.gx + scene.x, scene.gy - s * 0.45 + scene.y, a)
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
			small.Place(tag.text, s * tag.big * (0.4 + 0.4 * Pop(tag.t / 0.25)), front, scene.gx, scene.gy + s * 0.12 * tag.t, Smooth(tag.t / 0.1) * Smooth((tag.life - tag.t) / 0.2))
			if tag.t >= tag.life then
				tag = nil
				small.Hide()
			end
		end
	end

	-----------------------------------------------------------------------
	-- l: { wide, s, gx, gy, title = { x, y, w }, free = { x, y, s, rope }, ways = { ... }, snake = { x, y, h }, torch = { x, y, s } }
	-- Allt mätt från fönstrets övre vänstra hörn, nedåt. s: hur stor bilden är vid spelplanen. free och ways: repets
	-- övre fäste (rope) eller skyltens överkant.
	function scene.Layout(w, h, l)
		winW, winH, o = w, h, l
		scene.s, scene.cell = l.s, PITCH * l.s
		scene.gx, scene.gy = l.gx - w / 2, h / 2 - l.gy
		wide:SetShown(l.wide)
		tall:SetShown(not l.wide)
		wide:SetSize(w * 1.02, h * 1.02)
		-- Den höga bilden täcker fönstret utan att tänjas.
		local ratio, want = 270 / 580, w / h
		local u, v = math.min(1, want / ratio), math.min(1, ratio / want)
		tall:SetTexCoord(0.5 - u / 2, 0.5 + u / 2, 0.62 - v * 0.62, 0.62 + v * 0.38)
		tall:SetSize(w * 1.02, h * 1.02)
		frame:SetSize(Art.FRAME_W * l.s, Art.FRAME_H * l.s)
		title:SetSize(l.title.w, l.title.w * 218 / 782)
		for name, sign in pairs(signs) do
			local d, p = sign.def, l[name]
			local top = p.rope and 0 or d[4]
			sign.tex:SetTexCoord(d[1] / 512, (d[1] + d[2]) / 512, top / 256, d[3] / 256)
			sign.w, sign.h, sign.top = d[2] * p.s, (d[3] - top) * p.s, top
			sign.tex:SetSize(sign.w, sign.h)
		end
		snake:SetShown(l.snake ~= nil)
		eye:SetShown(l.snake ~= nil)
		for i, t in ipairs(water) do t:SetShown(l.wide) t:SetSize(WATER[i][3] * w / 1674, WATER[i][4] * h / 898) end
	end

	function scene.Reset()
		rain, flash, shake, strike, goal, scene.free, say, tag = 0, 0, 0, 0, 0, 0, nil, nil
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
		if not o then return end
		scene.free = scene.free + (goal - scene.free) * (1 - math.exp(-dt * 2.6))
		if scene.free < 0.002 then scene.free = 0 end
		local free = scene.free
		strike = math.max(0, strike - dt * 1.5)
		scene.x, scene.y = 0, 0
		if shake > 0 then -- dämpad svängning, aldrig slumpvisa hopp
			since = since + dt
			local a = shake * math.exp(-since * 6)
			scene.x, scene.y = a * math.sin(since * 47), a * 0.8 * math.sin(since * 61)
			if a < 0.2 then shake = 0 end
		end
		local sx, sy = scene.x, scene.y
		wide:SetPoint("CENTER", back, "CENTER", sx * 0.4, sy * 0.4)
		tall:SetPoint("CENTER", back, "CENTER", sx * 0.4, sy * 0.4)
		tint:SetAlpha(0.32 * free)
		if o.wide then
			for i, d in ipairs(WATER) do
				water[i]:SetPoint("CENTER", back, "TOPLEFT", (d[1] + 5 * math.sin(time * 0.7 + i * 2)) * winW / 1674, -(d[2] - 42) * winH / 898)
				water[i]:SetVertexColor(Mix(0.15, 0.65, free), Mix(1, 0.4, free), Mix(0.7, 1, free))
				water[i]:SetAlpha(d[5] * (0.55 + 0.45 * math.sin(time * (0.8 + i * 0.23) + i * 1.7)))
			end
		end
		for i, m in ipairs(mist) do
			local x = (i / 5 + time * 0.012 * (1 + i % 3)) % 1.4 - 0.2
			m:SetSize(winW * 0.55, winH * 0.45)
			m:SetPoint("CENTER", back, "BOTTOMLEFT", x * winW, winH * (0.12 + 0.05 * math.sin(time * 0.5 + i * 2)))
			m:SetVertexColor(Mix(0.1, 0.6, free), Mix(0.8, 0.3, free), Mix(0.55, 1, free))
			m:SetAlpha(math.sin(Clamp((x + 0.2) / 1.4, 0, 1) * math.pi) * (0.1 + 0.12 * free))
		end
		-- Facklan
		local f = o.torch
		if f then
			local flick = 0.85 + 0.1 * math.sin(time * 11) + 0.05 * math.sin(time * 23)
			torch.Tick(time, 74 * f.s, 112 * f.s * (1 + 0.15 * strike), back, "TOPLEFT", f.x + sx * 0.4, -f.y + sy * 0.4, 1)
			halo:SetSize(330 * f.s * flick, 330 * f.s * flick)
			halo:SetPoint("CENTER", back, "TOPLEFT", f.x, -f.y + 40 * f.s)
			halo:SetVertexColor(1, 0.5, 0.12)
			halo:SetAlpha(0.4 * flick)
			halo:Show()
		else
			torch.Tick(0, 1, 1, back, "TOPLEFT", 0, 0, 0)
			halo:Hide()
		end
		-- Ormen vajar från roten. När något händer hugger den fram.
		if o.snake then
			local h = o.snake.h
			local w = h * 236 / 160
			reach = reach + (Smooth(strike) - reach) * (1 - math.exp(-dt * 7))
			local hit = reach
			local lean = (0.02 * math.sin(time * 1.1) + 0.012 * math.sin(time * 2.3) + 0.16 * hit) * w
			local lift = (0.012 * math.sin(time * 1.7) + 0.05 * hit) * h
			snake:SetSize(w, h)
			snake:SetPoint("BOTTOMLEFT", back, "TOPLEFT", o.snake.x + sx * 0.6, -o.snake.y + sy * 0.6)
			snake:SetVertexOffset(1, lean * 0.6, lift)
			snake:SetVertexOffset(3, lean, lift)
			snake:SetVertexOffset(4, lean * 0.35, 0)
			local size = h * (0.2 + 0.02 * math.sin(time * 3) + 0.35 * strike)
			eye:SetSize(size, size)
			eye:SetPoint("CENTER", back, "TOPLEFT", o.snake.x + w * 0.735 + lean * 0.8 + sx * 0.6, -o.snake.y + h * 0.785 + lift + sy * 0.6)
			eye:SetVertexColor(1, 0.75, 0.15)
			eye:SetAlpha(Clamp(0.35 + 0.12 * math.sin(time * 2.1) + 0.6 * strike, 0, 1))
		end

		-- Ramen, titeln och skyltarna. Skyltarna gungar i sina rep.
		local s = o.s
		frame:SetPoint("CENTER", over, "TOPLEFT", o.gx + s + sx, -o.gy - 4.5 * s + sy)
		frame:SetVertexColor(1, Mix(1, 0.86, free), Mix(1, 0.95, free))
		title:SetPoint("CENTER", over, "TOPLEFT", o.title.x + sx * 0.7, -o.title.y + sy * 0.7)
		for name, sign in pairs(signs) do
			local d, p = sign.def, o[name]
			sign.pop = math.max(0, sign.pop - dt * 1.8)
			local swing = (0.012 * math.sin(time * 1.3 + d[1]) + 0.05 * sign.pop * math.sin(time * 9)) * sign.h * (p.rope and 1 or 0.5)
			sign.tex:SetPoint("TOPLEFT", over, "TOPLEFT", p.x + sx * 0.7, -p.y + sy * 0.7)
			sign.tex:SetVertexOffset(2, swing, 0)
			sign.tex:SetVertexOffset(4, swing, 0)
			local value, alpha
			if name == "free" then
				value, alpha = tostring(scene.left), Mix(0.45, 1, math.max(free, sign.pop))
			else
				shownWays = shownWays + (scene.ways - shownWays) * (1 - math.exp(-dt * 7))
				if math.abs(scene.ways - shownWays) < 2 then shownWays = scene.ways end
				value, alpha = Art.Comma(math.floor(shownWays + 0.5)), 1
			end
			local deep = (d[6] - sign.top) / (d[3] - sign.top)
			sign.number.Place(value, d[7] * p.s * (1 + 0.35 * sign.pop), over, p.x + d[5] * p.s - winW / 2 + swing * deep + sx * 0.7, winH / 2 - p.y - (d[6] - sign.top) * p.s + sy * 0.7, alpha)
		end
		-- Multiplikatorn hänger under titeln när den är mer än x1.
		medalOn = Clamp(medalOn + (scene.mult > 1 and dt or -dt) * 4, 0, 1)
		medalPop = math.max(0, medalPop - dt * 1.6)
		if scene.mult > 1 then shownMult = scene.mult end
		medal:SetShown(medalOn > 0)
		medalGlow:SetShown(medalOn > 0)
		if medalOn > 0 then
			local size = 112 * s * Pop(medalOn) * (1 + 0.5 * medalPop) * o.medal
			local x, y = o.gx + sx, -o.gy + (GRID_H / 2 + 6) * s + sy
			medal:SetSize(size, size * 114 / 108)
			medal:SetPoint("CENTER", medalFrame, "TOPLEFT", x, y)
			medalGlow:SetSize(size * 2.2, size * 2.2)
			medalGlow:SetPoint("CENTER", medalFrame, "TOPLEFT", x, y)
			medalGlow:SetVertexColor(0.6, 1, 0.25)
			medalGlow:SetAlpha(Clamp(0.35 + 0.1 * math.sin(time * 4) + 0.6 * medalPop, 0, 1))
			medalNumber.Place("x" .. shownMult, size * (shownMult > 9 and 0.38 or 0.5), medalFrame, x - winW / 2, y + winH / 2, medalOn)
		elseif medalNumber.on then
			medalNumber.Hide()
		end

		if flash > 0 then
			flash = math.max(0, flash - dt * 1.3)
			white:SetAlpha(flash)
		end
		-- Eldflugor och sporer
		motes = motes + dt * (8 + 26 * free)
		while motes > 1 do
			motes = motes - 1
			scene.Emit("glow", (math.random() - 0.5) * winW, -winH / 2 + math.random() * winH * 0.6, (math.random() - 0.5) * 34, 12 + math.random() * (28 + 80 * free), 3, 2 + math.random() * 2.5,
				4 + math.random(8), { Mix(0.45, 0.8, free), Mix(1, 0.5, free), Mix(0.35, 1, free) })
		end
		if rain > 0 then
			rain = rain - dt
			for _ = 1, 2 do
				if math.random() < dt * 40 then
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
					if p.kind == "shell" then p.tex:SetRotation(p.spin + time * 6) end
					p.tex:SetAlpha(math.min(1, p.life / p.max * 2, (p.max - p.life) * 8) * 0.9)
					p.tex:SetPoint("CENTER", front, "CENTER", p.x, p.y)
				end
			end
		end
		for _, m in ipairs(flights) do
			if m.t then
				m.t = m.t + dt / 0.65
				m.tex:SetShown(m.t > 0 and m.t < 1)
				if m.t >= 1 then
					m.t = nil
				elseif m.t > 0 then
					local q = Smooth(m.t)
					m.tex:SetPoint("CENTER", front, "CENTER", Mix(m.x0, m.x1, q) + math.sin(q * math.pi) * m.bend, Mix(m.y0, m.y1, q))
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
local BIG, EPIC, LEGEND = 500, 1500, 4000
function Art.Level(points) return points >= LEGEND and 3 or points >= EPIC and 2 or points >= BIG and 1 or 0 end
local LEVELS = { [0] = { nil, 0.5 }, { "big", 2 }, { "epic", 2.8 }, { "legend", 3.4 } }

-- En lista med händelser: { at, kind, game, step, dur }. kind: final, free, deal, w, h, m, fall, total.
function Art.Plan(last)
	if last.plan then return last.plan end
	local plan, t = {}, 0
	local function Add(kind, dur, more)
		local entry = more or {}
		entry.at, entry.kind, entry.dur = t, kind, dur
		plan[#plan + 1] = entry
		t = t + dur
		return entry
	end
	if last.final then Add("final", 1.25) end
	for g, game in ipairs(last.games) do
		if g == 2 then Add("free", 2.3) end
		-- Hjulet dröjer bara när två baner verkligen är framme: inga falska nästan-vinster.
		local stops, tense, at, flags = {}, {}, 0.4, 0
		for r = 1, REELS do
			at = at + (g > 1 and 0.07 or 0.11)
			if g == 1 and flags >= 2 then at, tense[r] = at + 0.7, true end
			stops[r] = at
			for _, symbol in ipairs(game.steps[1].board[r]) do if symbol == SCATTER then flags = flags + 1 end end
		end
		Add("deal", at + 0.2, { game = g, step = 1, stops = stops, tense = tense })
		for i, step in ipairs(game.steps) do
			if step.act then
				-- Långa kedjor går allt fortare.
				local pace = math.max(0.62, 1 - 0.055 * (i - 1))
				Add(step.act, step.act == "m" and 2 or (step.act == "h" and 1.15 or 0.95) * pace, { game = g, step = i })
				Add("fall", 0.46, { game = g, step = i + 1 })
			end
		end
	end
	if last.points > 0 then Add("total", LEVELS[Art.Level(last.points)][2] + 0.4) else t = t + 0.3 end
	plan.ends = t
	last.plan = plan
	return plan
end
function Art.Duration(last) return Art.Plan(last).ends end

---------------------------------------------------------------------------
-- Rutorna
---------------------------------------------------------------------------
-- hooks: Sound(namn), Win(steg, poäng hittills), Free(antal), Total(poäng), Done()
function Art.Machine(win, scene, hooks)
	local m = { spinning = false, quiet = false, won = 0 }
	local level = win:GetFrameLevel()
	local s, time, clock, plan, last, at = 1, 0, 0, nil, nil, 1
	local rows, rowsFrom, rowsTo, rowsAt = 3, 3, 3, -9 -- rader just nu, och hur de växer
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
	local top = CreateFrame("Frame", nil, field) -- ljuset framför rutorna, och Mutanus
	top:SetAllPoints()
	top:SetFrameLevel(level + 4)
	local wall = AB.Tex(under, "BACKGROUND", "vsym", 0)
	Art.Symbol(wall, 13)
	wall:SetAllPoints()
	wall:SetVertexColor(0.8, 0.78, 0.74)
	local beams = {}
	for r = 1, REELS do
		beams[r] = AB.Tex(top, "ARTWORK", "glow", 1)
		beams[r]:SetBlendMode("ADD")
		beams[r].on = 0
	end
	local mutanus = AB.Tex(top, "ARTWORK", "vmut", 6)
	mutanus:Hide()

	local tiles, cells = {}, {} -- cells[hjul][rad uppifrån] = rutan som ligger där
	for i = 1, REELS * C.MAX_ROWS * 2 + 8 do
		local t = { slab = AB.Tex(under, "BACKGROUND", "vsym", 2), fig = AB.Tex(under, "ARTWORK", "vsym", 1), glow = AB.Tex(top, "ARTWORK", "glow", 2), rim = AB.Tex(top, "ARTWORK", "srim", 3) }
		t.glow:SetBlendMode("ADD")
		t.rim:SetBlendMode("ADD")
		t.Show = function(on)
			t.used = on
			t.slab:SetShown(on)
			t.fig:SetShown(on)
			if not on then t.glow:Hide() t.rim:Hide() end
		end
		t.Show(false)
		tiles[i] = t
	end
	for r = 1, REELS do cells[r] = {} end

	local function X(reel) return (reel - (REELS + 1) / 2) * PITCH * s end
	local function Y(b) return ((b + 0.5) / rows - 0.5) * GRID_H * s end -- b: rader från botten
	local function Spot(reel, b) return scene.gx + X(reel), scene.gy + Y(b) end

	-- En ny ruta. b: raden från botten där den ska ligga.
	local function New(reel, symbol, b)
		for _, t in ipairs(tiles) do
			if not t.used then
				t.reel, t.symbol, t.b, t.b1, t.mode, t.hot, t.dim, t.lit, t.drew = reel, symbol, b, b, nil, 0, 0, false, false
				t.Show(true)
				return t
			end
		end
	end
	local function Fall(t, from, to, start, length) t.mode, t.b0, t.b, t.b1, t.t0, t.len = "fall", from, from, to, start, length end
	local function Set(board, count)
		for _, t in ipairs(tiles) do t.Show(false) end
		rows, rowsFrom, rowsTo, rowsAt = count, count, count, -9
		for r = 1, REELS do
			cells[r] = {}
			for k, symbol in ipairs(board[r]) do cells[r][k] = New(r, symbol, count - k) end
		end
	end
	local function Status(mult, count, left)
		scene.Mult(mult)
		scene.Ways(C.Ways(count))
		scene.Left(left)
	end

	function m.Layout(scale)
		s = scale
		frame:SetSize(GRID_W * s, GRID_H * s)
		for r, beam in ipairs(beams) do
			beam:SetSize(PITCH * s * 1.9, GRID_H * s * 1.4)
			beam:SetPoint("CENTER", top, "CENTER", X(r), 0)
		end
	end

	-- quiet: lockar när ingen spelar, utan ljud och ord.
	function m.Spin(from, quiet)
		last, m.quiet, m.spinning, clock, at, m.won = from, quiet or false, true, 0, 1, 0
		plan = Art.Plan(last)
		for _, e in ipairs(plan) do e.begun, e.done = nil, nil end -- samma snurr kan ha avbrutits förut
		if not quiet then Status(1, C.ROWS, 0) end
	end
	-- Visar slutläget direkt, utan animation.
	function m.Put(from)
		last, m.spinning, m.won = from, false, from.points
		local game = last.games[#last.games]
		Set(game.steps[#game.steps].board, game.steps[#game.steps].rows)
		mutanus:Hide()
		Status(1, C.ROWS, 0)
		scene.Free(false)
		hooks.Free(false)
	end
	function m.Finish() if m.spinning then m.Put(last) end end
	-- En ny omgång eller tillbaka till lobbyn.
	function m.Clear()
		m.Finish()
		m.won, last = 0, nil
		Status(1, C.ROWS, 0)
	end

	local function Sound(name) if not m.quiet then hooks.Sound(name) end end
	local function Step(e) return last.games[e.game].steps[e.step] end

	-- Allt som händer när en händelse börjar
	local START = {}
	function START.final(e)
		if m.quiet then return end
		scene.Say("final", 1.3, 2, "x")
		scene.Mult(2)
		Sound("vfinal")
		scene.Strike(1)
	end
	function START.free()
		if m.quiet then return end
		scene.Free(true)
		hooks.Free(true, last.free)
		scene.Say("free", 2.3, last.free, "")
		scene.Left(last.free)
		scene.Mult(1)
		scene.Shake(8)
		scene.Flash(0.45)
		scene.Rain(1.5)
		scene.Strike(1.2)
		Sound("vfree")
		for r = 1, REELS do for _, t in pairs(cells[r]) do if t.symbol == SCATTER then t.lit = true end end end
	end
	function START.deal(e)
		local game = last.games[e.game]
		local board, n = game.steps[1].board, C.ROWS
		if e.game > 1 then scene.Left(#last.games - e.game) end
		scene.Mult(game.start)
		scene.Ways(C.Ways(n))
		for _, t in ipairs(tiles) do
			if t.used then
				t.mode, t.t0, t.b0, t.lit = "out", clock + (t.reel - 1) * 0.035, t.b, false
			end
		end
		-- Ramen krymper tillbaka när de gamla är på väg ut.
		rowsFrom, rowsTo, rowsAt = rows, n, clock
		for r = 1, REELS do
			cells[r] = {}
			for k = 1, n do
				local t = New(r, board[r][k], n - k)
				cells[r][k] = t
				local land = e.at + e.stops[r] - (k - 1) * 0.035
				Fall(t, n + 1.2 + (n - k) * 0.5, n - k, land - 0.3, 0.3)
			end
		end
	end
	function START.w(e)
		local step = Step(e)
		local game = last.games[e.game]
		local before = m.won
		m.won = math.min(C.MAX, m.won + step.points)
		for r = 1, REELS do for k, t in pairs(cells[r]) do t.lit = step.gone[r][k] or false t.dimmed = not t.lit end end
		if m.quiet then return end
		local chain = 0
		for i = 1, e.step do if game.steps[i].act == "w" then chain = chain + 1 end end
		scene.Tag("+" .. Art.Comma(step.points), e.dur, step.points >= BIG)
		hooks.Win(step, m.won)
		Sound("vline" .. math.min(chain, 6))
		scene.Strike(step.points >= 150 and 1 or 0.35)
		if step.points >= BIG and before < BIG then scene.Shake(4) end
	end
	function START.h(e)
		for r = 1, REELS do for _, t in pairs(cells[r]) do if t.symbol == EGG then t.shake, t.lit = clock, true end end end
		Sound("vegg")
	end
	function START.m()
		if not m.quiet then
			scene.Say("mutanus", 1.5)
			hooks.Mutanus()
		end
		Sound("vmut")
	end
	function START.fall(e)
		local step = Step(e)
		local n = step.rows
		if n ~= rowsTo then rowsFrom, rowsTo, rowsAt = rows, n, clock end
		if not m.quiet then scene.Ways(C.Ways(n)) scene.Mult(step.mult) end
		local old = cells
		cells = {}
		for r = 1, REELS do
			cells[r] = {}
			local fresh = 0
			for k = 1, n do if not step.from[r][k] then fresh = fresh + 1 end end
			for k = 1, n do
				local from, b, t = step.from[r][k], n - k, nil
				if from then
					t = old[r][from]
					t.symbol, t.lit, t.dimmed, t.shake = step.board[r][k], false, false, nil
					if t.b > b then Fall(t, t.b, b, clock + (r - 1) * 0.02, 0.14 + 0.06 * (t.b - b)) end
				else
					t = New(r, step.board[r][k], b)
					Fall(t, n + fresh - k + 0.4, b, clock + (r - 1) * 0.02, 0.2 + 0.04 * (fresh + 1))
				end
				cells[r][k] = t
			end
		end
	end
	function START.total(e)
		if m.quiet then return end
		m.won = last.points
		scene.Free(false)
		hooks.Free(false)
		scene.Left(0)
		local size = Art.Level(last.points)
		hooks.Total(last.points)
		if size > 0 then
			scene.Say(LEVELS[size][1], e.dur, last.points)
			Sound(size > 1 and "vepic" or "vbig")
			scene.Rain(size * 1.4)
			scene.Shake(3 + size * 2)
			scene.Strike(1.2)
		else
			Sound("vwin")
		end
	end

	-- Det som händer mitt i en händelse
	local function Once(e, key, when)
		if clock < e.at + when or e.done and e.done[key] then return false end
		e.done = e.done or {}
		e.done[key] = true
		return true
	end
	local function Remove(step, how)
		for r = 1, REELS do
			for k, t in pairs(cells[r]) do
				if step.gone[r][k] then
					t.mode, t.t0 = how, clock
					local x, y = Spot(r, t.b)
					scene.Burst(x, y, 5, PITCH * s * 1.4, COLORS[t.symbol], PITCH * s * 0.15)
				end
			end
		end
	end
	local DURING = {}
	function DURING.deal(e)
		local board = last.games[e.game].steps[1].board
		local flags = 0
		for r = 1, REELS do
			for _, symbol in ipairs(board[r]) do if symbol == SCATTER then flags = flags + 1 end end
			if e.tense[r] and Once(e, -r, e.stops[r - 1]) then Sound("vtense") end
			if Once(e, r, e.stops[r]) then
				Sound("vdrop" .. r)
				scene.Shake(1.4)
				local here = false
				for k, symbol in ipairs(board[r]) do
					if symbol == SCATTER then
						here = true
						local x, y = Spot(r, C.ROWS - k)
						if not m.quiet then scene.Burst(x, y, 12, PITCH * s * 1.7, COLORS[SCATTER], PITCH * s * 0.16) end
					end
				end
				if here then Sound("vscat" .. math.min(flags, 3)) end
			end
		end
	end
	function DURING.w(e)
		if Once(e, "pop", e.dur - 0.2) then
			Remove(Step(e), "pop")
			Sound("vpop")
		end
	end
	function DURING.h(e)
		if not Once(e, "burst", e.dur * 0.6) then return end
		local step = Step(e)
		local eggs = {}
		for r = 1, REELS do
			for _, t in pairs(cells[r]) do
				if t.symbol == EGG then
					eggs[#eggs + 1] = t
					t.symbol, t.shake, t.born, t.lit = WILD, nil, clock, true
					local x, y = Spot(r, t.b)
					scene.Burst(x, y, 12, PITCH * s * 3, nil, PITCH * s * 0.26, "shell")
					scene.Burst(x, y, 16, PITCH * s * 2.6, COLORS[EGG], PITCH * s * 0.3)
				end
			end
		end
		for r = 1, REELS do
			for k, t in pairs(cells[r]) do
				if step.gone[r][k] then
					-- Kastas bort från det närmaste ägget
					local near, best = eggs[1], 99
					for _, egg in ipairs(eggs) do
						local far = math.abs(egg.reel - r) + math.abs(egg.b - t.b)
						if far < best then near, best = egg, far end
					end
					t.mode, t.t0, t.vx, t.vy = "blast", clock, (r - near.reel) * 5 + (math.random() - 0.5) * 2, (t.b - near.b) * 4 + 3 + math.random() * 2
				end
			end
		end
		scene.Shake(9)
		scene.Flash(0.28)
		scene.Strike(0.9)
		Sound("vhatch")
		if not m.quiet then
			scene.Mult(step.mult + step.eggs)
			scene.Tag("x" .. step.mult + step.eggs, 0.9, true)
			hooks.Hatch(step.eggs, step.mult + step.eggs)
		end
	end
	function DURING.m(e)
		-- Han går från vänster till höger och äter bokstäverna där han kommer.
		local step, x = Step(e), Art.Walk(clock - e.at)
		for r = 1, REELS do
			if x > r + 0.1 and Once(e, r, 0) then
				local ate = false
				for k, t in pairs(cells[r]) do
					if step.gone[r][k] then
						ate, t.mode, t.t0 = true, "eat", clock
						local px, py = Spot(r, t.b)
						scene.Burst(px, py, 7, PITCH * s * 1.6, COLORS[7], PITCH * s * 0.2)
					end
				end
				if ate then
					Sound("vchomp")
					scene.Shake(4)
				end
			end
		end
	end
	-- Var Mutanus är, i hjul, efter t sekunder
	function Art.Walk(t) return -1.2 + (REELS + 3.4) * Clamp((t - 0.45) / 1.5, 0, 1) end

	local function TickTile(t, dt)
		local x, y, scale, rot, alpha, sx, sy = X(t.reel), 0, 1, 0, 1, 1, 1
		local mode = t.mode
		if mode == "fall" then
			local k = (clock - t.t0) / t.len
			if k < 1 then
				k = math.max(0, k)
				t.b = t.b0 + (t.b1 - t.b0) * k * k
			else
				-- Landar tungt: trycks ihop och fjädrar tillbaka.
				t.b = t.b1
				local q = (clock - t.t0 - t.len) / 0.24
				if q >= 1 then
					t.mode = nil
				else
					local give = math.sin(q * math.pi) * (1 - q) * 0.13
					sx, sy = 1 + give * 0.6, 1 - give
					y = -give * 0.5 * GRID_H * s / rows
				end
			end
		elseif mode == "out" then
			local k = math.max(0, clock - t.t0)
			t.b = t.b0 - 34 * k * k
			if t.b < -1.6 then t.Show(false) return end
		elseif mode == "pop" or mode == "eat" then
			local k = (clock - t.t0) / (mode == "pop" and 0.2 or 0.16)
			if k >= 1 then t.Show(false) return end
			scale, alpha = mode == "pop" and 1 + 0.3 * k or 1 - k, 1 - k * k
			if mode == "eat" then rot = k * 0.8 end
		elseif mode == "blast" then
			local k = clock - t.t0
			if k > 0.42 then t.Show(false) return end
			x, y = x + t.vx * k * PITCH * s, (t.vy * k - 14 * k * k) * PITCH * s
			rot, scale, alpha = t.vx * k * 0.7, 1 - k * 0.8, 1 - Smooth((k - 0.15) / 0.27)
		end
		y = y + Y(t.b)
		local high = (GRID_H / rows - SEAM) * s
		local size = math.min(TILE * s, high)

		if t.shake then -- ägget skakar allt mer
			local k = clock - t.shake
			rot = rot + math.sin(k * 42) * 0.05 * (1 + k * 3.5)
			scale = scale * (1 + 0.12 * k)
		elseif t.born then
			local k = (clock - t.born) / 0.35
			scale = scale * (1 + 0.45 * (1 - Smooth(k)))
			if k >= 1 then t.born = nil end
		end
		local ease = 1 - math.exp(-dt * 14)
		t.hot = t.hot + ((t.lit and 1 or 0) - t.hot) * ease
		t.dim = t.dim + ((t.dimmed and m.spinning and 1 or 0) - t.dim) * ease
		local beat = math.sin(time * 10 - t.reel * 0.8)
		scale = scale * (1 + t.hot * (0.06 + 0.045 * beat))
		-- Allt lever lite: monstren andas och banret fladdrar.
		if t.symbol >= C.FIRST_HIGH then
			local wave = math.sin(time * (1.5 + t.symbol % 3 * 0.35) + t.reel * 1.3 + t.b1 * 2.1)
			sx, sy = sx * (1 + 0.008 * wave), sy * (1 + 0.018 * wave)
			if t.symbol == SCATTER then rot = rot + 0.022 * math.sin(time * 2.2 + t.reel) end
		end
		Art.Symbol(t.fig, t.symbol)
		Art.Symbol(t.slab, Slab(t.symbol))
		t.slab:SetSize(TILE * s, high)
		t.slab:SetPoint("CENTER", under, "CENTER", x, y)
		t.slab:SetAlpha(mode == "pop" and alpha * 0.6 or mode == "blast" and 0 or alpha)
		-- Rutan i bilden är 150 av 180 punkter.
		Gate.Pose(t.fig, under, x, y, size * 1.2, rot + t.hot * 0.03 * math.sin(time * 7 + t.reel), scale * sx, scale * sy)
		t.fig:SetAlpha(alpha)
		local shade = 1 - 0.6 * t.dim
		t.fig:SetVertexColor(shade, shade, shade)
		t.slab:SetVertexColor(shade, shade, shade)
		local light = t.hot * alpha
		t.glow:SetShown(light > 0.02)
		t.rim:SetShown(light > 0.02)
		if light > 0.02 then
			local c = COLORS[t.symbol]
			t.glow:SetSize(TILE * s * 1.7, high * 1.7)
			t.glow:SetPoint("CENTER", top, "CENTER", x, y)
			t.glow:SetVertexColor(c[1], c[2], c[3])
			t.glow:SetAlpha(light * (0.3 + 0.1 * beat))
			t.rim:SetSize(TILE * s * (1.05 + 0.02 * beat), high * (1.05 + 0.02 * beat))
			t.rim:SetPoint("CENTER", top, "CENTER", x, y)
			t.rim:SetVertexColor(1, 0.88, 0.4)
			t.rim:SetAlpha(light)
		end
	end

	local function TickMutanus()
		local e = m.spinning and plan[at]
		local t = e and e.kind == "m" and clock - e.at or -1
		local on = t > 0.4 and t < 1.98
		mutanus:SetShown(on)
		if not on then return end
		local size = GRID_H * s * 1.02
		local chomp = math.abs(math.sin(t * 9))
		Gate.Pose(mutanus, top, X(Art.Walk(t) - 0.4), -GRID_H * s * 0.03 + chomp * 0.05 * size, size, 0.07 * math.sin(t * 9), 1 + 0.04 * chomp, 1.02 - 0.07 * chomp)
		if math.random() < 0.7 then
			local x = scene.gx + X(Art.Walk(t) - 0.8)
			scene.Emit("glow", x, scene.gy - GRID_H * s * 0.45, (math.random() - 0.7) * 200, 120 + math.random() * 160, -400, 0.7, PITCH * s * 0.13, { 0.3, 0.9, 1 })
		end
	end

	function m.Tick(dt)
		time = time + dt
		if m.spinning then
			clock = clock + dt
			while m.spinning do
				local e = plan[at]
				if not e.begun and clock >= e.at then
					e.begun = true
					START[e.kind](e)
				end
				if e.begun and DURING[e.kind] then DURING[e.kind](e) end
				if clock < e.at + e.dur or at == #plan then break end
				e.begun, e.done, at = nil, nil, at + 1
			end
			if clock >= plan.ends then
				local e = plan[at]
				e.begun, e.done = nil, nil
				local quiet = m.quiet
				m.spinning = false
				for _, t in ipairs(tiles) do t.lit, t.dimmed = false, false end
				Status(1, C.ROWS, 0)
				if not quiet then
					scene.Free(false)
					hooks.Free(false) -- också när gratissnurren inte gav något
					hooks.Done()
				end
			end
		else
			clock = clock + dt
		end
		rows = Mix(rowsFrom, rowsTo, Smooth((clock - rowsAt) / 0.34))
		frame:SetPoint("CENTER", win, "CENTER", scene.gx + scene.x, scene.gy + scene.y)
		for _, t in ipairs(tiles) do if t.used then TickTile(t, dt) end end
		-- Hjulet som kan ge gratissnurr lyser medan det dröjer.
		local e = m.spinning and plan[at]
		for r, beam in ipairs(beams) do
			local waiting = e and e.kind == "deal" and e.tense[r] and clock >= e.at + e.stops[r - 1] and clock < e.at + e.stops[r]
			beam.on = Clamp(beam.on + (waiting and dt or -dt) * 6, 0, 1)
			beam:SetShown(beam.on > 0)
			if beam.on > 0 then
				beam:SetVertexColor(1, 0.35, 0.12)
				beam:SetAlpha(beam.on * (0.6 + 0.2 * math.sin(time * 16)))
			end
		end
		TickMutanus()
	end

	-- Något att titta på innan första snurret
	Set({ { 9, 1, 4 }, { 7, 12, 7 }, { 5, 6, 10 }, { 3, 10, 3 }, { 8, 9, 8 }, { 9, 2, 9 } }, C.ROWS)
	return m
end
