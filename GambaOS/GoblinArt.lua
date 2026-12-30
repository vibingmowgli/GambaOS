-- Greedy Goblin: scenen och animationerna. Vet ingenting om reglerna.
local _, AB = ...

local Art = {}
AB.GoblinArt = Art

-- Mått i originalbilden. Allt i scenen placeras i de koordinaterna.
local SRC_W, SRC_TOP, SRC_BOTTOM, MID = 1611, 28, 976, 808
local HERO_BOTTOM = 435 -- skyltens underkant
local LAMPS = { 307, 1350 }

-- Rutor: åttkantig panel med guldkant.
function Art.Panel(frame, size, alpha)
	local panel = { fill = AB.Nine(frame, "BACKGROUND", "gpanel", 16 / 64, size, 0, 1),
		rim = AB.Nine(frame, "BACKGROUND", "gpanelrim", 16 / 64, size, 0, 2) }
	function panel.Color(r, g, b)
		for _, t in ipairs(panel.fill) do t:SetVertexColor(r, g, b, alpha) end
	end
	function panel.Rim(v)
		for _, t in ipairs(panel.rim) do t:SetVertexColor(v, v, v) end
	end
	return panel
end

-- Knappform med spetsiga sidor. Spetsarna följer höjden, mitten sträcks.
function Art.Hex(frame)
	local hex = { fill = {}, rim = {} }
	for kind, file in pairs({ fill = "gbutton", rim = "gbuttonrim" }) do
		for i, uv in ipairs({ { 0, 40 / 128 }, { 40 / 128, 88 / 128 }, { 88 / 128, 1 } }) do
			local t = AB.Tex(frame, "BACKGROUND", file, kind == "fill" and 1 or 2)
			t:SetTexCoord(uv[1], uv[2], 0, 1)
			hex[kind][i] = t
		end
		local left, mid, right = unpack(hex[kind])
		left:SetPoint("TOPLEFT")
		left:SetPoint("BOTTOMLEFT")
		right:SetPoint("TOPRIGHT")
		right:SetPoint("BOTTOMRIGHT")
		mid:SetPoint("TOPLEFT", left, "TOPRIGHT")
		mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
	end
	function hex.Size(w, h)
		frame:SetSize(w, h)
		local tip = math.min(h * 0.62, w / 3)
		for _, list in pairs({ hex.fill, hex.rim }) do
			list[1]:SetWidth(tip)
			list[3]:SetWidth(tip)
		end
	end
	function hex.Color(r, g, b) AB.Paint(hex.fill, r, g, b) end
	function hex.Rim(v) AB.Paint(hex.rim, v, v, v) end
	return hex
end

-- Knappraden längst ned, som spelen delar. Använder win.pad och win.barW.
-- Set(list): { text, color, off, func, pulse } per knapp.
function Art.Buttons(win, count)
	local bar, buttons = {}, {}
	local function Build()
		local b = CreateFrame("Button", nil, win)
		b:SetFrameLevel(win:GetFrameLevel() + 3)
		b.hex = Art.Hex(b)
		b.text = AB.Text(b, 17)
		b.text:SetShadowColor(0, 0, 0, 0.9)
		b.text:SetShadowOffset(1, -1.5)
		b.text:SetPoint("CENTER", 0, 1)
		local shine = CreateFrame("Frame", nil, b)
		shine:SetAllPoints()
		local light = Art.Hex(shine)
		for _, t in ipairs(light.fill) do t:SetBlendMode("ADD") end
		for _, t in ipairs(light.rim) do t:Hide() end
		shine:SetAlpha(0)
		local hover, time = 0, 0
		-- Ljusnar mjukt när musen är över, och pulserar när det är dags att klicka.
		function b.Tick(dt)
			time = time + dt
			local over = b.over and b:IsEnabled()
			hover = AB.Clamp(hover + (over and dt or -dt) * 6, 0, 1)
			local tip = b.hex.fill[1]:GetWidth()
			light.fill[1]:SetWidth(tip)
			light.fill[3]:SetWidth(tip)
			shine:SetAlpha(0.28 * hover + (b.pulse and 0.1 * (1 + math.sin(time * 4)) or 0))
		end
		b:SetScript("OnClick", function()
			win.Focus()
			if b.func then b.func() end
		end)
		b:SetScript("OnEnter", function() b.over = true end)
		b:SetScript("OnLeave", function() b.over = false end)
		b:SetScript("OnHide", function() b.over = false end)
		return b
	end
	for i = 1, count do buttons[i] = Build() end

	function bar.Set(list)
		for i, b in ipairs(buttons) do
			local o = list[i]
			b:SetShown(o ~= nil)
			if o then
				b.func = o.func
				b.text:SetText(o.text)
				b:SetEnabled(not o.off)
				b.pulse = o.pulse and not o.off
				if o.off then
					b.hex.Color(0.32, 0.28, 0.36)
					b.hex.Rim(0.5)
					b.text:SetTextColor(0.62, 0.6, 0.66)
				else
					b.hex.Color(unpack(o.color or { 0.55, 0.17, 0.78 }))
					b.hex.Rim(1)
					b.text:SetTextColor(1, 1, 1)
				end
				local gap = 6
				local width = (win.barW - gap * (#list - 1)) / #list
				b.hex.Size(width, 50)
				AB.Move(b, "BOTTOMLEFT", win.pad + (i - 1) * (width + gap), 14)
			end
		end
	end
	function bar.Font(size)
		for _, b in ipairs(buttons) do AB.Font(b.text, size) end
	end
	function bar.Tick(dt)
		for _, b in ipairs(buttons) do if b:IsShown() then b.Tick(dt) end end
	end
	return bar
end

-- Settings kan slå av och på alla på en gång. Då ritas knapparna om och ljuden rättas.
local switches = {}
function Art.RefreshSwitches()
	for _, update in ipairs(switches) do update() end
end

-- Av/på-knapp i hörnet, som spelen delar. key: inställning som är sann när det är avstängt.
function Art.Switch(win, key, on, off, label, func)
	local b = CreateFrame("Button", nil, win)
	b:SetSize(34, 34)
	b:SetFrameLevel(win:GetFrameLevel() + 10)
	local icon = AB.Tex(b, "ARTWORK")
	icon:SetPoint("CENTER")
	icon:SetSize(28, 28)
	local function Show() icon:SetTexture(AB.TEX .. (AB.db[key] and off or on) .. ".tga") end
	Show()
	local function Tip()
		GameTooltip:SetOwner(b, "ANCHOR_BOTTOMRIGHT")
		GameTooltip:SetText(label .. (AB.db[key] and ": off" or ": on"))
		GameTooltip:Show()
	end
	local function Hide()
		icon:SetSize(28, 28)
		if GameTooltip:IsOwned(b) then GameTooltip:Hide() end
	end
	b:SetScript("OnEnter", function()
		icon:SetSize(33, 33)
		Tip()
	end)
	b:SetScript("OnLeave", Hide)
	b:SetScript("OnHide", Hide)
	b:SetScript("OnClick", function()
		AB.db[key] = not AB.db[key] or nil
		Show()
		Tip()
		func()
	end)
	switches[#switches + 1] = function()
		Show()
		func()
	end
	return b
end

function Art.Build(win)
	local scene = {}
	local level = win:GetFrameLevel()
	local s, winW, winH = 0.7, 760, 660
	local time, laugh, rain = 0, 0, 0

	-- Allt som kan sticka ut ligger i en ram som klipper vid kanten.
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
	AB.Tex(back, "BACKGROUND", "gblur", -8):SetAllPoints()
	local picture = AB.Tex(back, "BACKGROUND", "gscene", -7)
	local lamps = {}
	for i = 1, 2 do
		lamps[i] = AB.Tex(back, "BACKGROUND", "glow", -6)
		lamps[i]:SetBlendMode("ADD")
		lamps[i]:SetVertexColor(1, 0.55, 0.15)
	end
	local aura = AB.Tex(back, "BACKGROUND", "glow", -5)
	aura:SetBlendMode("ADD")
	aura:SetVertexColor(1, 0.6, 0.1)
	local head = AB.Tex(back, "BACKGROUND", "ggoblin", -4)

	local border = CreateFrame("Frame", nil, win)
	border:SetAllPoints()
	border:SetFrameLevel(level + 7)
	AB.Nine(border, "ARTWORK", "gframe", 20 / 64, 20)

	-- Partiklar och flygande föremål, framför allt annat.
	local front = Clipped(9)
	local pool, flights = {}, {}
	for i = 1, 70 do
		pool[i] = { tex = AB.Tex(front, "ARTWORK", "gcoin"), life = 0 }
		pool[i].tex:Hide()
	end
	for i = 1, 6 do
		local icon = AB.Tex(front, "OVERLAY")
		icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		icon:Hide()
		flights[i] = { icon = icon }
	end

	-- x från mitten, y från överkanten (nedåt är negativt), precis som WoW.
	local function Emit(coin, x, y, vx, vy, gravity, life, size)
		for _, p in ipairs(pool) do
			if p.life <= 0 then
				p.coin, p.x, p.y, p.vx, p.vy, p.g, p.life, p.max, p.size = coin, x, y, vx, vy, gravity, life, life, size
				p.spin = math.random() * 6
				p.tex:SetTexture(AB.TEX .. (coin and "gcoin.tga" or "glow.tga"))
				p.tex:SetBlendMode(coin and "BLEND" or "ADD")
				p.tex:SetVertexColor(1, coin and 1 or 0.62, coin and 1 or 0.2)
				return
			end
		end
	end

	-- Mitten av en ram, i samma koordinater som partiklarna.
	local function Where(frame)
		local x, y = frame:GetCenter()
		local wx, wy = win:GetCenter()
		if not x or not wx then return 0, -winH / 2 end
		return x - wx, y - wy - winH / 2
	end

	function scene.Layout(w, h, scale)
		s, winW, winH = scale, w, h
		picture:SetSize(SRC_W * s, (SRC_BOTTOM - SRC_TOP) * s)
		AB.Move(picture, "TOP", (SRC_W / 2 - MID) * s, 0)
		for i, x in ipairs(LAMPS) do AB.Move(lamps[i], "CENTER", back, "TOP", (x - MID) * s, -(142 - SRC_TOP) * s) end
		AB.Move(aura, "CENTER", back, "TOP", 0, -(205 - SRC_TOP) * s)
		AB.Move(head, "BOTTOM", back, "TOP", (785 - MID) * s, -(222 - SRC_TOP) * s)
	end
	-- Hur hög säcken med skylten blir i en viss skala, och tvärtom.
	function scene.HeroHeight(scale) return (HERO_BOTTOM - SRC_TOP) * scale end
	function scene.ScaleFor(height) return height / (HERO_BOTTOM - SRC_TOP) end

	function scene.Laugh(seconds) laugh = math.max(laugh, seconds) end
	function scene.Rain(seconds) rain = math.max(rain, seconds) end

	function scene.Burst(frame, coin, count)
		local x, y = Where(frame)
		for _ = 1, count do
			local a, v = math.random() * 6.28, 60 + math.random() * 190
			Emit(coin, x, y, math.cos(a) * v, math.sin(a) * v + 60, coin and -420 or -120, 0.6 + math.random() * 0.5,
				coin and 12 + math.random(8) or 26 + math.random(34))
		end
	end

	-- Ett föremål flyger från säcken (eller en annan ram) till en ruta.
	function scene.Fly(texture, from, to, size, done)
		for _, f in ipairs(flights) do
			if not f.done then
				f.x0, f.y0 = 0, -(205 - SRC_TOP) * s
				if from then f.x0, f.y0 = Where(from) end
				f.x1, f.y1 = Where(to)
				f.t, f.size, f.done = 0, size, done
				f.icon:SetTexture(texture)
				return
			end
		end
		done()
	end

	-- När fönstret döljs: släpp allt som är på väg.
	function scene.Reset()
		laugh, rain = 0, 0
		for _, p in ipairs(pool) do
			p.life = 0
			p.tex:Hide()
		end
		for _, f in ipairs(flights) do
			local done = f.done
			f.done = nil
			f.icon:Hide()
			if done then done() end
		end
	end

	function scene.Tick(dt)
		time = time + dt
		laugh = math.max(0, laugh - dt)
		-- Goblinen andas lugnt, och skakar av skratt när någon åker dit.
		local stretch = 1 + 0.012 * math.sin(time * 1.9)
		if laugh > 0 then stretch = stretch + 0.045 * math.min(1, laugh * 2) * math.sin(time * 26) end
		head:SetSize(480 * s * (2 - stretch), 200 * s * stretch)
		aura:SetSize(760 * s, 330 * s)
		aura:SetAlpha(0.22 + 0.07 * math.sin(time * 1.4) + math.min(0.35, laugh * 0.3))
		for i, lamp in ipairs(lamps) do
			local f = math.sin(time * 7.3 + i * 2) * math.sin(time * 3.1 + i)
			lamp:SetAlpha(0.42 + 0.14 * f)
			lamp:SetSize((250 + 14 * f) * s, (250 + 14 * f) * s)
		end

		if math.random() < dt * 5 then -- glöd som stiger
			Emit(false, (math.random() - 0.5) * winW, -winH + 10, (math.random() - 0.5) * 16, 30 + math.random() * 35, 0, 4 + math.random() * 3, 5 + math.random(6))
		end
		if rain > 0 then
			rain = rain - dt
			for _ = 1, 2 do
				Emit(true, (math.random() - 0.5) * winW, 20, (math.random() - 0.5) * 40, -60 - math.random() * 120, -260, 2.4, 14 + math.random(14))
			end
		end
		for _, p in ipairs(pool) do
			if p.life > 0 then
				p.life = p.life - dt
				p.vy = p.vy + p.g * dt
				p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
				p.tex:SetShown(p.life > 0)
				if p.life > 0 then
					local turn = p.coin and math.max(0.12, math.abs(math.cos(p.spin + time * 7))) or 1
					p.tex:SetSize(p.size * turn, p.size)
					p.tex:SetAlpha(math.min(1, p.life / p.max * 2) * (p.coin and 1 or 0.75))
					p.tex:SetPoint("CENTER", front, "TOP", p.x, p.y)
				end
			end
		end
		for _, f in ipairs(flights) do
			if f.done then
				f.t = math.min(1, f.t + dt / 0.38)
				local k = 1 - (1 - f.t) * (1 - f.t)
				local size = f.size * (1.9 - 0.9 * k)
				f.icon:SetSize(size, size)
				f.icon:SetPoint("CENTER", front, "TOP", f.x0 + (f.x1 - f.x0) * k,
					f.y0 + (f.y1 - f.y0) * k + math.sin(f.t * math.pi) * 38)
				f.icon:Show()
				if f.t >= 1 then
					local done = f.done
					f.done = nil
					f.icon:Hide()
					done()
				end
			end
		end
	end
	return scene
end
