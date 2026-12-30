-- Candy Slots: bakgrund, slotmaskin, spak och partiklar. Vet inget om spelets gång.
local _, AB = ...
local Clamp = AB.Clamp

local Art = {}
AB.CandyArt = Art

local COLORS = { { 1, 0.31, 0.55 }, { 1, 0.82, 0.25 }, { 0.31, 0.85, 1 }, { 0.71, 0.42, 1 }, { 0.38, 0.89, 0.42 } }
Art.COLORS = COLORS

function Art.Symbol(texture, i)
	local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
	texture:SetTexture(AB.TEX .. "csym.tga")
	texture:SetTexCoord(col / 4, (col + 1) / 4, row / 2, (row + 1) / 2)
end

-- Rundad, glansig ruta.
function Art.Panel(frame, size)
	local fill = AB.Nine(frame, "BACKGROUND", "cpanel", 22 / 64, size, 0, 1)
	AB.Nine(frame, "BACKGROUND", "cgloss", 22 / 64, size, 0, 2)
	return function(r, g, b) AB.Paint(fill, r, g, b) end
end

---------------------------------------------------------------------------
-- Bakgrund, rubrik och partiklar
---------------------------------------------------------------------------
function Art.Build(win)
	local scene = {}
	local level = win:GetFrameLevel()
	local time, winW, winH, titleSize, rain = 0, 700, 700, 40, 0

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
	AB.Tex(back, "BACKGROUND", "cback", -8):SetAllPoints()
	-- Solens strålar vrider sig sakta och lyser upp vid snurr och vinst.
	local rays, halo = {}, AB.Tex(back, "BACKGROUND", "glow", -5)
	for i = 1, 2 do
		rays[i] = AB.Tex(back, "BACKGROUND", "cray", -7 + i)
		rays[i]:SetBlendMode("ADD")
	end
	halo:SetBlendMode("ADD")
	local dusk = back:CreateTexture(nil, "BACKGROUND", nil, -4) -- kvällsljus vid skiljesnurr
	dusk:SetAllPoints()
	dusk:SetColorTexture(0.75, 0.15, 0.45)
	dusk:SetAlpha(0)
	local clouds, stars = {}, {}
	for i = 1, 4 do
		clouds[i] = { tex = AB.Tex(back, "BACKGROUND", "ccloud", -3), x = i / 4, y = ({ 0.05, 0.15, 0.09, 0.22 })[i], v = 0.008 + i * 0.003, size = 0.24 + (i % 3) * 0.07 }
		clouds[i].tex:SetAlpha(0.85)
	end
	for i = 1, 16 do
		stars[i] = { tex = AB.Tex(back, "BACKGROUND", "glow", -2), t = i / 16 }
		stars[i].tex:SetBlendMode("ADD")
	end
	local power, night, partyTime = 0.4, 0, 0
	local function Light(dt)
		partyTime = math.max(0, partyTime - dt)
		local goal = partyTime > 0 and 1 or scene.busy and 0.65 or 0.4
		power = power + (goal - power) * math.min(1, dt * 4)
		night = night + ((scene.dusk and 0.42 or 0) - night) * math.min(1, dt * 1.5)
		dusk:SetAlpha(night)
		local cr, cg, cb = 1, 0.86, 0.55
		if partyTime > 0 then -- vid storvinst går ljuset genom regnbågen
			cr, cg, cb = 0.7 + 0.3 * math.sin(time * 4), 0.7 + 0.3 * math.sin(time * 4 + 2.1), 0.7 + 0.3 * math.sin(time * 4 + 4.2)
		end
		local big = math.max(winW, winH) * 1.7
		for i, ray in ipairs(rays) do
			ray:SetSize(big, big)
			ray:SetPoint("CENTER", back, "TOP", 0, -winH * 0.4)
			ray:SetRotation((i == 1 and 0.06 or -0.04) * time * (1 + power))
			ray:SetVertexColor(cr, cg, cb)
			ray:SetAlpha(power * (0.5 + 0.12 * math.sin(time * 1.3 + i * 2)))
		end
		halo:SetSize(winW * 1.5, winH * 0.9)
		halo:SetPoint("CENTER", back, "TOP", 0, -winH * 0.4)
		halo:SetVertexColor(cr, cg, cb)
		halo:SetAlpha(power * (0.5 + 0.1 * math.sin(time * 2)))
		for _, c in ipairs(clouds) do
			c.x = c.x + c.v * dt
			if c.x > 1.25 then c.x = -0.25 end
			local s = winW * c.size
			c.tex:SetSize(s, s * 0.5)
			c.tex:SetPoint("CENTER", back, "TOPLEFT", c.x * winW, -c.y * winH - 4 * math.sin(time * 0.7 + c.size * 40))
		end
		for _, s in ipairs(stars) do
			s.t = s.t + dt * 0.45
			if s.t >= 1 or not s.x then s.t, s.x, s.y = s.t % 1, math.random(), math.random() * 0.75 end
			local k = math.sin(s.t * math.pi)
			s.tex:SetSize(26 * k + 4, 26 * k + 4)
			s.tex:SetAlpha(k * (0.4 + 0.6 * power))
			s.tex:SetPoint("CENTER", back, "TOPLEFT", s.x * winW, -s.y * winH - s.t * 14)
		end
	end
	function scene.Party(seconds) partyTime = seconds end

	local border = CreateFrame("Frame", nil, win)
	border:SetAllPoints()
	border:SetFrameLevel(level + 7)
	AB.Nine(border, "ARTWORK", "gframe", 20 / 64, 20)

	-- Rubriken: varje bokstav guppar för sig.
	local title = CreateFrame("Frame", nil, win)
	title:SetSize(10, 10)
	title:SetFrameLevel(level + 3)
	local letters, word = {}, "CANDY SLOTS"
	for i = 1, #word do
		local t = AB.Text(title, 40)
		t:SetText(word:sub(i, i))
		t:SetTextColor(unpack(COLORS[(i - 1) % #COLORS + 1]))
		t:SetShadowColor(0.3, 0, 0.25, 0.8)
		t:SetShadowOffset(2, -3)
		letters[i] = t
	end

	local front = Clipped(9)
	local pool, flights = {}, {}
	for i = 1, 80 do
		pool[i] = { tex = AB.Tex(front, "ARTWORK"), life = 0 }
		pool[i].tex:Hide()
	end
	for i = 1, 24 do
		flights[i] = { tex = AB.Tex(front, "OVERLAY", "cchip") }
		flights[i].tex:SetSize(24, 24)
		flights[i].tex:Hide()
	end
	local float = AB.Text(front, 40)
	float:SetShadowColor(0.3, 0, 0.25, 0.9)
	float:SetShadowOffset(2, -3)
	float:Hide()
	local floatLife, floatX, floatY = 0, 0, 0

	local function Where(frame)
		local x, y = frame:GetCenter()
		local wx, wy = win:GetCenter()
		if not x or not wx then return 0, -winH / 2 end
		return x - wx, y - wy - winH / 2
	end

	local function Emit(x, y, vx, vy, gravity, life, size, symbol)
		for _, p in ipairs(pool) do
			if p.life <= 0 then
				p.x, p.y, p.vx, p.vy, p.g, p.life, p.max = x, y, vx, vy, gravity, life, life
				p.tex:SetSize(size, size)
				if symbol then
					Art.Symbol(p.tex, symbol)
					p.tex:SetVertexColor(1, 1, 1)
				else
					p.tex:SetTexture(AB.TEX .. "dot.tga")
					p.tex:SetTexCoord(0, 1, 0, 1)
					p.tex:SetVertexColor(unpack(COLORS[math.random(#COLORS)]))
				end
				return
			end
		end
	end

	function scene.Layout(w, h, titleH)
		winW, winH = w, h
		local before = titleSize
		titleSize = math.min(titleH * 0.62, w / (w < 520 and 21.5 or 16))
		AB.Move(title, "CENTER", win, "TOP", w < 520 and 12 or 0, -titleH / 2 - 3) -- tre knappar till vänster, två till höger
		if titleSize == before and scene.ready then return end -- typsnitt är dyra att sätta om
		scene.ready = true
		for _, t in ipairs(letters) do
			t:SetFont(STANDARD_TEXT_FONT, math.floor(Clamp(titleSize, 12, 52)), "OUTLINE")
		end
		float:SetFont(STANDARD_TEXT_FONT, math.floor(Clamp(titleSize * 1.15, 24, 54)), "OUTLINE")
	end

	function scene.Burst(frame, count, symbol)
		local x, y = Where(frame)
		for i = 1, count do
			local a, v = math.random() * 6.28, 80 + math.random() * 260
			Emit(x, y, math.cos(a) * v, math.sin(a) * v + 90, -480, 0.8 + math.random() * 0.7,
				symbol and i % 2 == 0 and 30 + math.random(18) or 8 + math.random(8), symbol and i % 2 == 0 and symbol)
		end
	end

	function scene.Rain(seconds) rain = seconds end

	function scene.Float(frame, text, color)
		floatX, floatY = Where(frame)
		floatLife = 1.4
		float:SetText(text)
		float:SetTextColor(unpack(color))
		float:SetPoint("CENTER", front, "TOP", floatX, floatY)
		float:Show()
	end

	-- Marker flyger från en spelare till en annan.
	function scene.Pay(from, to, count)
		local x0, y0 = Where(from)
		local x1, y1 = Where(to)
		for _, f in ipairs(flights) do
			if count > 0 and not f.t then
				f.t, f.x0, f.y0, f.x1, f.y1 = -count * 0.07, x0, y0, x1, y1
				f.bend = 30 + math.random(50)
				count = count - 1
			end
		end
	end

	function scene.Reset()
		rain, floatLife, partyTime = 0, 0, 0
		float:Hide()
		for _, p in ipairs(pool) do
			p.life = 0
			p.tex:Hide()
		end
		for _, f in ipairs(flights) do
			f.t = nil
			f.tex:Hide()
		end
	end

	function scene.Tick(dt)
		time = time + dt
		Light(dt)
		local step = titleSize * 0.86
		for i, t in ipairs(letters) do
			t:SetPoint("CENTER", (i - (#letters + 1) / 2) * step, math.sin(time * 3 - i * 0.55) * titleSize * 0.09)
		end
		if rain > 0 then
			rain = rain - dt
			if math.random() < dt * 30 then
				Emit((math.random() - 0.5) * winW, 25, (math.random() - 0.5) * 40, -80 - math.random() * 120, -240, 2.4,
					24 + math.random(22), math.random(6))
			end
		end
		for _, p in ipairs(pool) do
			if p.life > 0 then
				p.life = p.life - dt
				p.vy = p.vy + p.g * dt
				p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
				p.tex:SetShown(p.life > 0)
				p.tex:SetAlpha(Clamp(p.life / p.max * 2, 0, 1))
				p.tex:SetPoint("CENTER", front, "TOP", p.x, p.y)
			end
		end
		for _, f in ipairs(flights) do
			if f.t then
				f.t = f.t + dt / 0.6
				f.tex:SetShown(f.t > 0 and f.t < 1)
				if f.t >= 1 then
					f.t = nil
				elseif f.t > 0 then
					local k = f.t * f.t * (3 - 2 * f.t)
					f.tex:SetPoint("CENTER", front, "TOP", f.x0 + (f.x1 - f.x0) * k + math.sin(k * math.pi) * f.bend,
						f.y0 + (f.y1 - f.y0) * k)
				end
			end
		end
		if floatLife > 0 then
			floatLife = floatLife - dt
			float:SetShown(floatLife > 0)
			float:SetAlpha(Clamp(floatLife * 2, 0, 1))
			float:SetPoint("CENTER", front, "TOP", floatX, floatY + (1.4 - floatLife) * 38)
		end
	end
	return scene
end

---------------------------------------------------------------------------
-- Slotmaskinen: 6 hjul x 3 rader. Rad 1 är överst. Det gamla godiset faller ut
-- nedåt och det nya faller in uppifrån, ett hjul i taget.
---------------------------------------------------------------------------
local BULBS, REELS, ROWS = 36, AB.Candy.REELS, AB.Candy.ROWS
local LINE, NEXT = 1, 0.55 -- varje vinstlinje syns 1 s, nästa börjar lite innan
local BEADS = 26
local POP, FALL, GAP = 0.8, 0.42, 0.08 -- när vinsten spricker, falltid, tid mellan raderna
local TUMBLE = 0.85 -- så länge faller nytt godis in i en kedja

-- När varje hjul stannar. Har en rad redan tre lika i följd dröjer nästa hjul.
function Art.Stops(board)
	local stops, tense, at = {}, {}, 0.7
	for r = 1, REELS do
		at = at + 0.22
		for row = 0, r > 3 and ROWS - 1 or -1 do
			local i = row * REELS + r
			if board[i - 1] == board[i - 2] and board[i - 2] == board[i - 3] then tense[r] = true end
		end
		if tense[r] then at = at + 0.75 end
		stops[r] = at
	end
	return stops, tense
end
-- Tidsplanen för ett snurr: när varje plans linjer börjar (at) och när nästa plan faller in (fall).
function Art.Plan(play)
	local plan, at = {}, Art.Stops(play.board)[REELS] + 0.35
	for i, step in ipairs(play.steps) do
		plan[i] = { step = step, at = at }
		if #step.wins > 0 then at = at + (#step.wins - 1) * NEXT + LINE end
		if step.pop then
			plan[i].fall = at
			at = at + TUMBLE
		end
	end
	return plan, at
end
function Art.Duration(play)
	local _, seconds = Art.Plan(play)
	return seconds
end

-- Hur varje godis rör sig. a är styrkan (0-1). Ger rotation, bredd, höjd,
-- lutning och om rörelsen utgår från foten (-0.5) eller mitten (0).
local POSES = {
	function(t, a) -- geléhallon: dallrar
		local s = math.sin(t * 15)
		return 0, 1 + 0.15 * a * s, 1 - 0.19 * a * s, 0.07 * a * math.sin(t * 11), -0.5
	end,
	function(t, a) -- kola: vrider sig i papperet
		return 0.3 * a * math.sin(t * 13), 1 + 0.1 * a * math.sin(t * 26), 1, 0, 0
	end,
	function(t, a) -- polkagriskäpp: gungar på foten
		return 0.26 * a * math.sin(t * 9), 1, 1 + 0.05 * a * math.sin(t * 18), 0, -0.5
	end,
	function(t, a) -- gelébjörn: hela kroppen gungar och studsar
		local s = math.sin(t * 12)
		return 0, 1 + 0.12 * a * math.sin(t * 24), 1 - 0.14 * a * math.sin(t * 24), 0.27 * a * s, -0.5
	end,
	function(t, a) -- munk: rullar fram och tillbaka
		return 0.55 * a * math.sin(t * 6), 1 + 0.07 * a * math.sin(t * 12), 1 - 0.07 * a * math.sin(t * 12), 0, 0
	end,
	function(t, a) -- klubba: svajar och pulserar
		local p = 1 + 0.09 * a * math.sin(t * 14)
		return 0.2 * a * math.sin(t * 7), p, p, 0.1 * a * math.sin(t * 10), -0.5
	end,
}

local CALM = 0.13 -- så mycket godiset rör sig i vila

-- Töjer bilden genom att flytta de fyra hörnen.
local CORNERS = { { -0.5, 0.5 }, { -0.5, -0.5 }, { 0.5, 0.5 }, { 0.5, -0.5 } } -- övre och nedre vänster, övre och nedre höger
local function Bend(t, size, rot, sx, sy, shear, pivot)
	if not t.SetVertexOffset then
		t:SetSize(size * sx, size * sy)
		return
	end
	if t.size ~= size then
		t.size = size
		t:SetSize(size, size)
	end
	local c, s = math.cos(rot), math.sin(rot)
	for i = 1, 4 do
		local x, y = CORNERS[i][1], CORNERS[i][2]
		local h = y - pivot
		local px, py = x * sx + shear * h, h * sy
		t:SetVertexOffset(i, (px * c - py * s - x) * size, (px * s + py * c + pivot - y) * size)
	end
end

-- Ritar ett godis. amp: hur mycket det rör sig. wide, tall: töjning från fall och landning,
-- alltid från foten. y: höjd över reel.clips mitt.
local function Place(t, clip, symbol, size, at, amp, grow, wide, tall, y)
	if t.symbol ~= symbol then -- byt bild bara när det behövs
		t.symbol = symbol
		Art.Symbol(t, symbol)
	end
	local rot, sx, sy, shear, pivot = POSES[symbol](at, amp)
	Bend(t, size, rot, sx * grow * wide, sy * grow * tall, shear, pivot)
	if pivot == 0 then y = y - size * 0.5 * (1 - tall) end
	t:SetPoint("CENTER", clip, "CENTER", 0, y)
end

-- hooks: CanPull(), Pull(), Stop(hjul, spänning), Line(nummer, vinst), Pop(vinst, plats),
-- Chain(nummer), Done()
function Art.Machine(win, hooks)
	local m = { spinning = false }
	local cab = CreateFrame("Frame", nil, win)
	cab:SetFrameLevel(win:GetFrameLevel() + 3)
	m.frame = cab
	local glass = cab:CreateTexture(nil, "BACKGROUND")
	glass:SetColorTexture(1, 0.97, 1, 0.76)
	-- Ramen: polkagrisstänger med en kula i varje hörn.
	local sides, corners = {}, {}
	for i = 1, 4 do
		local file = i <= 2 and "cstripeh" or "cstripev"
		sides[i] = AB.Tex(cab, "ARTWORK", file, 0)
		sides[i]:SetTexture(AB.TEX .. file .. ".tga", "REPEAT", "REPEAT")
		corners[i] = AB.Tex(cab, "ARTWORK", "cball", 3)
	end

	local bulbs = {}
	for i = 1, BULBS do
		bulbs[i] = AB.Tex(cab, "ARTWORK", "dot", 2)
		bulbs[i]:SetSize(9, 9)
	end

	local reels, time, clock, flash, size, step = {}, 0, 0, 0, 40, 44
	-- Hela spelplanen klipps som en yta, så att godis får bukta ut över grannhjulet.
	local field = CreateFrame("Frame", nil, cab)
	field:SetClipsChildren(true)
	local under = CreateFrame("Frame", nil, field)
	under:SetAllPoints()
	for r = 1, REELS do
		local clip = CreateFrame("Frame", nil, field)
		clip:SetFrameLevel(under:GetFrameLevel() + 1)
		local tint = under:CreateTexture(nil, "BACKGROUND")
		tint:SetAllPoints(clip)
		tint:SetColorTexture(1, 0.75, 0.92, r % 2 == 0 and 0.3 or 0.08)
		local heat = AB.Tex(under, "BACKGROUND", "glow", 1) -- lyser när hjulet kan ge fler i rad
		heat:SetVertexColor(1, 0.72, 0.15)
		heat:Hide()
		-- old faller ut, new faller in. hit: när rutan landade, pop: när den poppade.
		local reel = { clip = clip, heat = heat, old = {}, new = {}, hot = {}, hit = {}, pop = {}, drop = {}, burst = {}, amp = {}, grow = {}, fade = {}, oldAmp = {}, tex = {}, ring = {} }
		for row = 1, ROWS do
			reel.new[row] = (row * 2 + r) % 6 + 1
			reel.amp[row], reel.grow[row], reel.fade[row], reel.oldAmp[row] = CALM, 1, 1, CALM
			reel.tex[row] = { AB.Tex(clip, "ARTWORK", nil, 1), AB.Tex(clip, "ARTWORK", nil, 2) }
			reel.ring[row] = AB.Tex(clip, "OVERLAY", "cring")
			reel.ring[row]:SetBlendMode("ADD")
		end
		reels[r] = reel
	end

	-- Vinstlinjerna: ett band av rullande godispärlor med sken bakom.
	local fx = CreateFrame("Frame", nil, cab)
	fx:SetAllPoints()
	fx:SetFrameLevel(cab:GetFrameLevel() + 5)
	local beams = {}
	for i = 1, 3 do
		local beam = CreateFrame("Frame", nil, fx)
		beam:SetAllPoints()
		beam.spot = CreateFrame("Frame", nil, beam) -- mitten av linjen
		beam.spot:SetSize(4, 4)
		beam.glow = AB.Tex(beam, "ARTWORK", "glow", 1)
		beam.glow:SetBlendMode("ADD")
		beam.beads = {}
		for k = 1, BEADS do beam.beads[k] = AB.Tex(beam, "ARTWORK", "dot", 2) end
		beam.star = AB.Tex(beam, "ARTWORK", "glow", 3)
		beam.star:SetBlendMode("ADD")
		beam.text = AB.Text(beam, 20)
		beam.text:SetShadowColor(0.3, 0, 0.25, 1)
		beam.text:SetShadowOffset(2, -2)
		beam:Hide()
		beams[i] = beam
	end

	local lever = CreateFrame("Button", nil, win)
	lever:SetFrameLevel(win:GetFrameLevel() + 3)
	local base = CreateFrame("Frame", nil, lever)
	Art.Panel(base, 10)(1, 0.8, 0.28)
	local arm = CreateFrame("Frame", nil, lever)
	arm:SetAllPoints()
	arm:SetFrameLevel(lever:GetFrameLevel() + 2)
	local rod = AB.Tex(arm, "ARTWORK", "crod")
	local glow = AB.Tex(arm, "ARTWORK", "glow", 1)
	glow:SetBlendMode("ADD")
	glow:SetVertexColor(1, 0.8, 0.4)
	local ball = AB.Tex(arm, "ARTWORK", "clolly", 2) -- spakens kula är en klubba
	ball:SetTexCoord(0, 1, 0, 0.5)
	local pull, speed, kick, drag, travel, over = 0, 0, 0, nil, 100, false

	local function CursorY() local _, y = GetCursorPosition() return y / lever:GetEffectiveScale() end
	-- Dra ned spaken, eller klicka på den.
	lever:SetScript("OnMouseDown", function(_, button)
		if button == "LeftButton" and hooks.CanPull() then drag = CursorY() end
	end)
	lever:SetScript("OnMouseUp", function()
		if not drag then return end
		drag = nil
		if pull > 0.55 then
			hooks.Pull()
		elseif pull < 0.08 then
			kick = 0.22
			hooks.Pull()
		end
	end)
	lever:SetScript("OnEnter", function() over = true end)
	lever:SetScript("OnLeave", function() over = false end)
	lever:SetScript("OnHide", function() drag, over = nil, false end)

	-- Maskinen fyller rutan w x h så gott det går, med spaken till höger.
	local cabW, cabH = 1, 1
	function m.Layout(top, w, h, leverW)
		local edge, gap = Clamp(h * 0.06, 11, 22), 3
		local rw = math.min((w - leverW - edge * 2 - gap * (REELS - 1)) / REELS, (h - edge * 2) / ROWS * 1.15)
		step = math.min((h - edge * 2) / ROWS, rw * 1.15)
		size = math.min(rw, step) * 0.92
		cabW, cabH = rw * REELS + gap * (REELS - 1) + edge * 2, step * ROWS + edge * 2
		cab:SetSize(cabW, cabH)
		AB.Move(cab, "TOP", win, "TOP", -leverW / 2, top - (h - cabH) / 2)
		for r, reel in ipairs(reels) do
			reel.clip:SetSize(rw, cabH - edge * 2)
			reel.heat:SetSize(rw * 1.7, cabH * 1.3)
			reel.heat:SetPoint("CENTER", reel.clip)
			reel.x = edge + (r - 1) * (rw + gap)
			AB.Move(reel.clip, "TOPLEFT", field, "TOPLEFT", reel.x - edge, 0)
			reel.x = reel.x + rw / 2
		end
		for _, beam in ipairs(beams) do AB.Font(beam.text, Clamp(size * 0.5, 15, 34)) end
		field:SetSize(cabW - edge * 2, cabH - edge * 2)
		field:SetPoint("CENTER")
		glass:SetSize(cabW - edge, cabH - edge)
		glass:SetPoint("CENTER")
		for i, side in ipairs(sides) do
			local long = i <= 2 and cabW or cabH
			local tiles = long / edge / 2
			if i <= 2 then side:SetSize(long, edge) side:SetTexCoord(0, tiles, 0, 1)
			else side:SetSize(edge, long) side:SetTexCoord(0, 1, 0, tiles) end
			local point = ({ "TOP", "BOTTOM", "LEFT", "RIGHT" })[i]
			side:SetPoint(point, cab, point)
			point = ({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" })[i]
			corners[i]:SetSize(edge * 1.7, edge * 1.7)
			corners[i]:SetPoint("CENTER", cab, point, (i % 2 == 1 and 0.5 or -0.5) * edge, (i <= 2 and -0.5 or 0.5) * edge)
		end
		-- Lamporna jämnt fördelade längs kanten.
		local iw, ih = cabW - edge, cabH - edge
		for i, b in ipairs(bulbs) do
			local d = (i - 0.5) / BULBS * 2 * (iw + ih)
			local bx, by
			if d < iw then bx, by = d, 0
			elseif d < iw + ih then bx, by = iw, d - iw
			elseif d < 2 * iw + ih then bx, by = 2 * iw + ih - d, ih
			else bx, by = 0, 2 * (iw + ih) - d end
			AB.Move(b, "CENTER", cab, "TOPLEFT", edge / 2 + bx, -edge / 2 - by)
		end
		lever:SetSize(leverW, cabH)
		AB.Move(lever, "LEFT", cab, "RIGHT", 0, 0)
		base:SetSize(leverW * 0.84, math.max(40, cabH * 0.3))
		AB.Move(base, "LEFT", lever, "LEFT", -4, 0)
		travel = cabH * 0.36
	end

	local function ClearLines()
		m.shown = 0
		for _, beam in ipairs(beams) do
			beam.age = nil
			beam:Hide()
		end
	end

	-- play: snurret från AB.Candy.Play. quiet: maskinen lockar, utan ljud.
	function m.Spin(play, quiet)
		local board = play.board
		m.spinning, m.quiet, m.at, m.count, clock, flash = true, quiet, 1, 0, 0, 0
		m.plan, m.ends = Art.Plan(play)
		ClearLines()
		local stops, tense = Art.Stops(board)
		m.tense = tense
		if not quiet and pull < 0.5 and kick <= 0 then kick = 0.22 end
		for r, reel in ipairs(reels) do
			reel.old, reel.new = reel.new, {}
			reel.hot, reel.hit, reel.pop, reel.drop = {}, {}, {}, {}
			reel.stop, reel.moving = stops[r], true
			for row = 1, ROWS do
				reel.new[row] = board[(row - 1) * REELS + r]
				reel.oldAmp[row], reel.amp[row], reel.grow[row], reel.fade[row] = reel.amp[row], CALM, 1, 1
			end
		end
	end
	local function Heat(win1)
		for r = win1.from, win1.from + win1.len - 1 do reels[r].hot[win1.row] = true end
	end
	-- Hoppar till slutet, när fönstret döljs eller nästa snurr redan kommit.
	function m.Finish()
		if not m.spinning then return end
		m.spinning = false
		ClearLines()
		local last = m.plan[#m.plan].step
		for r, reel in ipairs(reels) do
			reel.moving, reel.hot, reel.pop, reel.drop, reel.hit = false, {}, {}, {}, { -9, -9, -9 }
			for row = 1, ROWS do reel.new[row] = last.board[(row - 1) * REELS + r] end
		end
		for _, w in ipairs(last.wins) do Heat(w) end
	end
	function m.Flash(seconds) flash = seconds end

	-- Nästa plan i kedjan: det som sprack är borta, resten faller.
	local function Tumble()
		m.at, m.shown = m.at + 1, 0
		local step = m.plan[m.at].step
		for r, reel in ipairs(reels) do
			reel.hot, reel.pop = {}, {}
			for row = ROWS, 1, -1 do -- nedifrån, så att det som faller tar med sig sin rörelse
				local i = (row - 1) * REELS + r
				local far = step.fall[i]
				reel.new[row] = step.board[i]
				if far > 0 then
					local from, seconds = row - far, 0.24 + far * 0.08
					reel.drop[row], reel.hit[row] = { far = far, at = clock + seconds, time = seconds }, nil
					reel.amp[row], reel.grow[row], reel.fade[row] = reel.amp[from] or CALM, reel.grow[from] or 1, reel.fade[from] or 1
				end
			end
		end
		if not m.quiet then hooks.Chain(m.at - 1) end
	end

	local function StartLine(w)
		m.count = m.count + 1
		local index = m.count
		local beam = beams[(index - 1) % #beams + 1]
		local first, last = reels[w.from], reels[w.from + w.len - 1]
		beam.age, beam.len, beam.win, beam.popped = 0, w.len, w, not m.plan[m.at].step.pop
		beam.x0, beam.x1 = first.x - size * 0.4, last.x + size * 0.4
		beam.y = -cabH / 2 + (2 - w.row) * step
		beam.color = COLORS[(index - 1) % #COLORS + 1]
		beam.glow:SetVertexColor(unpack(beam.color))
		beam.text:SetText("+" .. w.points)
		AB.Move(beam.spot, "CENTER", cab, "TOPLEFT", (beam.x0 + beam.x1) / 2, beam.y)
		beam:Show()
		Heat(w)
		if not m.quiet then hooks.Line(index, w) end
	end

	local function TickBeam(beam, dt)
		beam.age = beam.age + dt / LINE
		local a = beam.age
		if a >= POP and not beam.popped then
			beam.popped = true
			local w = beam.win
			for r = w.from, w.from + w.len - 1 do reels[r].pop[w.row], reels[r].burst[w.row] = time, time end
			if not m.quiet then hooks.Pop(w, beam.spot) end
		end
		if a >= 1 then
			beam.age = nil
			beam:Hide()
			return
		end
		-- Sveper in, rullar som en våg och tonar bort.
		local sweep = 1 - (1 - Clamp(a / 0.38, 0, 1)) ^ 3
		beam:SetAlpha(Clamp((1 - a) / 0.2, 0, 1))
		local width = beam.x1 - beam.x0
		local swing = step * 0.17 * (1 - 0.45 * a)
		local bead = Clamp(size * 0.15, 5, 14)
		local function Y(s) return beam.y + swing * math.sin(s * beam.len * 3.1 - a * 17) end
		for k, t in ipairs(beam.beads) do
			local s = (k - 0.5) / BEADS
			t:SetShown(s <= sweep)
			if s <= sweep then
				local c = COLORS[(k + math.floor(a * 18)) % #COLORS + 1]
				t:SetVertexColor(c[1], c[2], c[3])
				local grow = bead * (1 + 0.35 * math.sin(k * 0.9 - a * 24))
				t:SetSize(grow, grow)
				t:SetPoint("CENTER", cab, "TOPLEFT", beam.x0 + width * s, Y(s))
			end
		end
		local now = math.max(4, width * sweep)
		beam.glow:SetSize(now * 1.25, step * (0.95 + 0.15 * math.sin(a * 20)))
		beam.glow:SetPoint("CENTER", cab, "TOPLEFT", beam.x0 + now / 2, beam.y)
		beam.glow:SetAlpha(0.75)
		beam.star:SetSize(size * 0.9, size * 0.9)
		beam.star:SetAlpha(Clamp(1.6 - a * 3.2, 0, 1))
		beam.star:SetPoint("CENTER", cab, "TOPLEFT", beam.x0 + now, Y(sweep))
		beam.text:SetAlpha(Clamp(a * 6 - 0.8, 0, 1))
		beam.text:SetPoint("CENTER", cab, "TOPLEFT", (beam.x0 + beam.x1) / 2, beam.y + step * (0.12 + 0.2 * a))
	end

	-- Vinsten sväller och spricker. Ger storlek och synlighet.
	local function Popping(since)
		if since < 0.1 then return 1.1 + since * 4, 1 end
		if since < 0.2 then return 1.5, 1 - (since - 0.1) * 10 end
		return 0.01, 0
	end

	-- Allt som ändras här glider: inget värde får hoppa mellan två bildrutor.
	local function TickReels(dt)
		local dim = m.spinning and m.shown > 0
		local top = (ROWS + 1) / 2
		local ease = 1 - math.exp(-dt * 13)
		for r, reel in ipairs(reels) do
			local clip = reel.clip
			for row = 1, ROWS do
				local new, old = reel.tex[row][1], reel.tex[row][2]
				local ring, home = reel.ring[row], (top - row) * step
				local at = time + r * 0.37 + row * 0.61
				-- Det gamla hoppar till och faller ut, nedersta raden först.
				local gone = reel.moving and clock - (r - 1) * 0.03 - (ROWS - row) * 0.05 or 9
				old:SetShown(gone < 0.75)
				if gone < 0.75 then
					local g = math.max(0, gone)
					Place(old, clip, reel.old[row], size, at, reel.oldAmp[row], 1, 1 - g * 0.12, 1 + g * 0.2, home + step * (2.2 * g - 15 * g * g))
				end
				-- Det nya faller in, trycks ihop mot underlaget, studsar och dallrar ut.
				local left = reel.moving and reel.stop - (row - 1) * GAP - clock or 0
				new:SetShown(left <= FALL)
				if left <= FALL then
					local drop = reel.drop[row]
					if drop and clock >= drop.at then
						reel.hit[row] = time - (clock - drop.at)
						drop, reel.drop[row] = nil, nil
					end
					local u, y
					if drop then
						u = 1 - (drop.at - clock) / drop.time
						y = step * drop.far * (1 - u * u)
					elseif left > 0 then
						u = 1 - left / FALL
						y = step * (row + 0.4) * (1 - 0.35 * u - 0.65 * u * u)
					end
					local hot = reel.hot[row]
					local amp, wide, tall = CALM, 1, 1
					if u then
						wide, tall = 1 - 0.07 * u, 1 + 0.11 * u
					else
						reel.hit[row] = reel.hit[row] or time + left
						local since = time - reel.hit[row]
						amp = math.max(CALM, math.exp(-since * 2.3), hot and (m.spinning and 1 or 0.5) or 0)
						local press, rest = math.exp(-since * 6) * math.sin(since * 15), math.exp(-since * 16)
						wide, tall = 1 + 0.24 * press - 0.07 * rest, 1 - 0.3 * press + 0.11 * rest
						y = step * 0.13 * math.exp(-since * 6) * math.abs(math.sin(since * 10))
					end
					reel.amp[row] = reel.amp[row] + (amp - reel.amp[row]) * ease
					reel.grow[row] = reel.grow[row] + ((hot and m.spinning and 1.1 or 1) - reel.grow[row]) * ease
					reel.fade[row] = reel.fade[row] + ((dim and not hot and 0.45 or 1) - reel.fade[row]) * ease
					local grow, seen = reel.grow[row], reel.fade[row]
					if reel.pop[row] then grow, seen = Popping(time - reel.pop[row]) end
					Place(new, clip, reel.new[row], size, at, reel.amp[row], grow, wide, tall, home + y)
					new:SetAlpha(seen)
				end
				local wave = time - (reel.burst[row] or -9)
				ring:SetShown(wave < 0.45)
				if wave < 0.45 then
					ring:SetPoint("CENTER", reel.clip, "CENTER", 0, home)
					ring:SetSize(size * (0.5 + wave * 4), size * (0.5 + wave * 4))
					ring:SetAlpha(1 - wave / 0.45)
				end
			end
			local waiting = m.spinning and reel.moving and m.tense[r] and (r == 1 or not reels[r - 1].moving)
			reel.heat:SetShown(waiting or false)
			if waiting then reel.heat:SetAlpha(0.65 + 0.35 * math.sin(time * 18)) end
		end
	end

	function m.Tick(dt)
		time = time + dt
		if m.spinning then
			clock = clock + dt
			for r, reel in ipairs(reels) do
				if reel.moving and clock >= reel.stop then
					reel.moving = false
					if not m.quiet then hooks.Stop(r, m.tense[r + 1]) end
				end
			end
			local plan = m.plan[m.at]
			while m.shown < #plan.step.wins and clock >= plan.at + m.shown * NEXT do
				m.shown = m.shown + 1
				StartLine(plan.step.wins[m.shown])
			end
			if plan.fall and clock >= plan.fall then Tumble() end
			if clock >= m.ends then
				m.spinning = false
				if not m.quiet then hooks.Done() end
			end
		end
		for _, beam in ipairs(beams) do if beam.age then TickBeam(beam, dt) end end
		TickReels(dt)

		-- Löpande ljus, snabbare under snurr och blinkande vid vinst.
		flash = math.max(0, flash - dt)
		local chase = math.floor(time * (m.spinning and 14 or 4))
		for i, b in ipairs(bulbs) do
			local on = flash > 0 and math.floor(time * 10) % 2 == 0 or flash <= 0 and (i + chase) % 3 == 0
			if on then b:SetVertexColor(1, 1, 0.75) else b:SetVertexColor(0.85, 0.45, 0.2) end
		end

		-- Spaken: följer musen, annars fjädrar den tillbaka.
		if drag then
			pull, speed = Clamp((drag - CursorY()) / (travel * 1.7), 0, 1), 0
		elseif kick > 0 then
			kick = kick - dt
			pull = math.min(1, pull + dt * 6)
			speed = 0
		else
			speed = speed + (-pull * 160 - speed * 11) * dt
			pull = Clamp(pull + speed * dt, -0.12, 1)
		end
		local y = travel * (1 - 2 * pull)
		local lw = lever:GetWidth()
		local big = lw * (0.7 + 0.12 * math.sin(Clamp(pull, 0, 1) * math.pi))
		local x = lw * 0.12
		ball:SetSize(big, big)
		ball:SetPoint("CENTER", lever, "CENTER", x, y)
		rod:SetSize(lw * 0.18, math.max(4, math.abs(y)))
		rod:SetPoint("CENTER", lever, "CENTER", x, y / 2)
		glow:SetShown(hooks.CanPull())
		glow:SetPoint("CENTER", ball)
		glow:SetSize(big * 2.4, big * 2.4)
		glow:SetAlpha((over and 0.75 or 0.4) + 0.25 * math.sin(time * 5))
	end
	ClearLines()
	return m
end
