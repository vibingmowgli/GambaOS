-- Booty Bay Blackjack: krogen, piraten som slänger ut korten, bordet, platserna och knapparna. Vet inget om spelets gång.
-- Alla mått heter som i användarens bild (1672 x 941), och scene.At räknar om dem till fönstret.
local _, AB = ...
local C, Clamp = AB.Blackjack, AB.Clamp

local Art = {}
AB.BlackjackArt = Art

local IMG_W, IMG_Y, IMG_H = 1672, 34, 907 -- det av bilden som finns i bscene
local CARD_W, CARD_H = 92, 106 -- ett kort i bildens mått
-- Tidsplanen: mellan två kort, kortets flykt, vändningen och hur länge resultatet visas
local GAP, FLY, FLIP, SHOW = 0.27, 0.46, 0.5, 3.4
Art.COLORS = { { 1, 0.78, 0.22 }, { 0.3, 0.62, 1 }, { 1, 0.42, 0.72 }, { 0.42, 0.9, 0.32 }, { 0.72, 0.45, 1 } }

local function Smooth(k)
	k = Clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end
local function Mix(a, b, k) return a + (b - a) * k end

-- Så många kort som är nya mellan två lägen, och om huset vänt sitt kort.
local function Count(e)
	local n = #e.dealer
	for i = 2, #e.seats do for _, hand in ipairs(e.seats[i].hands) do n = n + #hand.cards end end
	return n
end
-- Hur lång tid det tar att visa ett nytt läge. Värden väntar så länge innan nästa steg.
function Art.Wait(old, new)
	local wait, before = 0.15, old and old.count == new.count and Count(old) or 0
	local cards = math.max(0, Count(new) - before)
	if cards > 0 then wait = wait + 0.2 + (cards - 1) * GAP + FLY end
	if old and old.hidden and not new.hidden and #new.dealer > 0 then wait = wait + FLIP end
	if new.phase == "e" then wait = wait + SHOW end
	return wait
end
Art.SHOW = SHOW

-- Lägger en bild som en fri fyrhörning: mitt, storlek, vinkel (radianer, moturs) och bredd i sidled (-1 till 1 när kortet vänds).
local QUAD = { { -0.5, 0.5 }, { -0.5, -0.5 }, { 0.5, 0.5 }, { 0.5, -0.5 } }
local function Pose(t, anchor, x, y, w, h, angle, squeeze)
	local c, s, q = math.cos(angle or 0), math.sin(angle or 0), squeeze or 1
	t:SetSize(w, h)
	t:SetPoint("CENTER", anchor, "TOPLEFT", x, y)
	for i, p in ipairs(QUAD) do
		local px, py = p[1] * w, p[2] * h
		t:SetVertexOffset(i, px * q * c - py * s - px, px * q * s + py * c - py)
	end
end

-- Kort ur leken: 0-51, 52 baksidan, 53 skuggan.
local function Face(t, card)
	if t.card == card then return end
	t.card = card
	local u, v = card % 8 * 128, math.floor(card / 8) * 146
	t:SetTexCoord((u + 1) / 1024, (u + 127) / 1024, (v + 1) / 1024, (v + 145) / 1024)
end

---------------------------------------------------------------------------
-- Scenen
---------------------------------------------------------------------------
-- Ljus i krogen: x, y i bilden, storlek, färg
local LAMPS = { { 98, 148, 170, 1, 0.6, 0.15 }, { 566, 98, 230, 1, 0.62, 0.15 }, { 1631, 672, 260, 1, 0.6, 0.2 }, { 1090, 168, 60, 1, 0.65, 0.2 }, { 1216, 178, 60, 1, 0.65, 0.2 }, { 1145, 234, 70, 1, 0.6, 0.2 } }
-- Piratens delar: bild, rutan i bilden, och punkten den vrids kring
local PARTS = {
	pirate = { "bpirate", 676, 38, 986, 348, 830, 348 },
	parrot = { "bparrot", 632, 72, 788, 228, 730, 188 },
	deck = { "bdeck", 960, 224, 1088, 352, 1040, 350 },
	arm = { "barm", 512, 206, 792, 410, 742, 240 },
}
local HAND_X, HAND_Y = 588, 384 -- fingertoppen, i bilden

function Art.Build(win)
	local scene = {}
	local level = win:GetFrameLevel()
	local winW, winH, time, shake, since, flash, rain = 900, 700, 0, 0, 0, 0, 0
	local slam -- { at = när handen träffar, func = då }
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
		return inner
	end
	scene.Clipped = Clipped
	local back, hero, front = Clipped(1), Clipped(3), Clipped(12)

	local room, lamps, part = {}, {}, {}
	for i = 1, 3 do room[i] = AB.Tex(back, "BACKGROUND", "bscene", -8) end
	for i, l in ipairs(LAMPS) do
		lamps[i] = AB.Tex(back, "BACKGROUND", "glow", -6)
		lamps[i]:SetBlendMode("ADD")
		lamps[i]:SetVertexColor(l[4], l[5], l[6])
	end
	local shade = AB.Tex(back, "BACKGROUND", "glow", -5) -- handens skugga på duken
	shade:SetVertexColor(0, 0, 0)
	for i, name in ipairs({ "pirate", "parrot", "deck", "arm" }) do part[name] = AB.Tex(hero, "ARTWORK", PARTS[name][1], i) end

	local border = CreateFrame("Frame", nil, win)
	border:SetAllPoints()
	border:SetFrameLevel(level + 11)
	AB.Paint(AB.Nine(border, "ARTWORK", "gframe", 20 / 64, 20), 0.72, 0.5, 0.28)
	local white = front:CreateTexture(nil, "BACKGROUND")
	white:SetAllPoints()
	white:SetTexture("Interface\\Buttons\\WHITE8X8")
	white:SetVertexColor(1, 0.8, 0.35)
	white:SetAlpha(0)

	-- Partiklar. Mått från fönstrets övre vänstra hörn, nedåt är negativt.
	local pool = {}
	for i = 1, 110 do
		pool[i] = { tex = AB.Tex(front, "ARTWORK", "glow", 1), life = 0 }
		pool[i].tex:SetBlendMode("ADD")
		pool[i].tex:Hide()
	end
	function scene.Emit(coin, x, y, vx, vy, gravity, life, size, color)
		for _, p in ipairs(pool) do
			if p.life <= 0 then
				p.x, p.y, p.vx, p.vy, p.g, p.life, p.max, p.size, p.spin = x, y, vx, vy, gravity, life, life, size, math.random() * 6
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
	function scene.Burst(x, y, count, speed, color, size, coins)
		for i = 1, count do
			local a, v = math.random() * 6.28, speed * (0.3 + math.random() * 0.8)
			local coin = coins and i % 2 == 0 or false
			scene.Emit(coin, x, y, math.cos(a) * v, math.sin(a) * v + (coin and speed * 0.5 or 0), -speed * (coin and 2.2 or 0.5), 0.5 + math.random() * 0.7, (size or 16) * (0.6 + math.random() * 0.8), color)
		end
	end
	function scene.Where(frame)
		local x, y = frame:GetCenter()
		local wx, wy = win:GetCenter()
		if not x or not wx then return winW / 2, -winH / 2 end
		return x - wx + winW / 2, y - wy - winH / 2
	end
	function scene.Shake(size) shake, since = math.max(shake, size), 0 end
	function scene.Flash(a) flash = math.max(flash, a) end
	function scene.Rain(seconds) rain = math.max(rain, seconds) end

	-- Från bildens mått till fönstrets.
	local o = { sx = 0.7, sy = 0.7, ox = 0, oy = 0 }
	function scene.At(ix, iy)
		local x = o.ox + ix * o.sx
		if o.tall and iy > 535 then
			if iy <= 804 then return x, -Mix(o.cut, o.wood, (iy - 535) / 269) end
			return x, -Mix(o.wood, winH, (iy - 804) / 137)
		end
		return x, -(o.oy + (iy - IMG_Y) * o.sy)
	end
	-- n: { tall, sx, sy, ox, oy, wood }. tall: hög och smal, då sträcks duken nedåt och kanten ligger underst.
	function scene.Layout(w, h, n)
		winW, winH, o = w, h, n
		scene.o = n
		n.cut = n.oy + (535 - IMG_Y) * n.sy
		local u0, u1 = -n.ox / n.sx / IMG_W, (w - n.ox) / n.sx / IMG_W
		local function Strip(t, y0, y1, v0, v1)
			t:Show()
			t:SetTexCoord(Clamp(u0, 0, 1), Clamp(u1, 0, 1), Clamp((v0 - IMG_Y) / IMG_H, 0, 1), Clamp((v1 - IMG_Y) / IMG_H, 0, 1))
			t:SetSize(w, math.max(1, y1 - y0))
			AB.Move(t, "TOPLEFT", 0, -y0)
		end
		if n.tall then
			local top = IMG_Y - n.oy / n.sy
			Strip(room[1], 0, n.cut, top, 535)
			Strip(room[2], n.cut, n.wood, 535, 804)
			Strip(room[3], n.wood, h, 804, 941)
		else
			local top = IMG_Y - n.oy / n.sy
			Strip(room[1], 0, h, top, top + h / n.sy)
			room[2]:Hide()
			room[3]:Hide()
		end
		for i, l in ipairs(LAMPS) do
			local x, y = scene.At(l[1], l[2])
			lamps[i].x, lamps[i].y, lamps[i].size = x, y, l[3] * n.sy * 1.5
			lamps[i]:SetShown(not (n.tall and l[2] > 535))
		end
	end

	function scene.Reset()
		rain, flash, shake = 0, 0, 0
		white:SetAlpha(0)
		scene.throws, scene.joy, scene.hop, slam = {}, 0, 0, nil
		for _, p in ipairs(pool) do
			p.life = 0
			p.tex:Hide()
		end
	end

	-----------------------------------------------------------------------
	-- Piraten. Varje kast: handen svänger in mot leken, tar ett kort och snärtar ut det.
	-----------------------------------------------------------------------
	scene.throws, scene.joy, scene.hop = {}, 0, 0
	scene.clock = 0
	-- at: tiden (scene.clock) då kortet släpps. aim: -1 vänster till 1 höger
	function scene.Throw(at, aim) scene.throws[#scene.throws + 1] = { at = at, aim = aim } end
	function scene.Laugh() scene.joy = 3 end
	-- Handen lyfts och slås i bordet. func anropas när den träffar.
	function scene.Slam(func) slam = { at = scene.clock + 0.42, func = func } end
	function scene.Squawk() scene.hop = 1 end

	local pose = { angle = 0, x = 0, y = 0, grow = 1, deck = 0, lean = 0 }
	local function Arm()
		local angle, lift, reach, deck, lean = 0, 0, 0, 0, 0
		local t = scene.clock
		for i = #scene.throws, 1, -1 do
			local throw = scene.throws[i]
			local u = t - throw.at
			if u > 0.5 then
				table.remove(scene.throws, i)
			elseif u > -0.24 then
				local inward = u < -0.08 and Smooth((u + 0.24) / 0.16) or u < 0.05 and 1 - Smooth((u + 0.08) / 0.13) or 0
				local out = u > -0.02 and Smooth((u + 0.02) / 0.09) * (1 - Smooth((u - 0.07) / 0.3)) or 0
				angle = angle + inward * 0.34 - out * (0.2 - 0.08 * throw.aim)
				lift, reach = math.max(lift, inward), math.max(reach, out)
				deck = math.max(deck, u < -0.02 and Smooth((u + 0.2) / 0.12) or 1 - Smooth((u + 0.02) / 0.16))
				lean = lean + (inward * 0.5 - out) * 0.6 + out * throw.aim * 0.4
			end
		end
		local up, press = 0, 0
		if slam then
			local u = t - slam.at
			up = u < 0 and (u < -0.09 and Smooth((u + 0.42) / 0.26) or (u / 0.09) ^ 2) or 0
			press = u >= 0 and math.exp(-u * 9) * math.cos(u * 24) or 0
			if u >= 0 and slam.func then
				local func = slam.func
				slam.func = nil
				func()
				scene.Shake(9)
				scene.hop = 1 -- papegojan hoppar till
				local x, y = scene.Hand()
				scene.Burst(x, y, 16, 150, { 0.85, 0.7, 0.5 }, 12)
			end
			if u > 0.6 then slam = nil end
		end
		pose.angle, pose.y, pose.x = Clamp(angle, -0.26, 0.38) - 0.24 * up, lift * 22 - reach * 5 + 30 * up - 6 * press, lift * 9 - reach * 8
		lean = lean - 0.7 * up
		pose.grow, pose.deck, pose.lean = 1 - lift * 0.05 + reach * 0.045, deck, Clamp(lean, -1, 1)
	end

	-- En del av piraten, vriden kring sin punkt. dx, dy i bildens mått, dy uppåt.
	local function Place(name, dx, dy, angle, grow)
		local p = PARTS[name]
		local cx, cy, px, py = (p[2] + p[4]) / 2, (p[3] + p[5]) / 2, p[6], p[7]
		local c, s = math.cos(angle), math.sin(angle)
		local ux, uy = (cx - px) * grow, (py - cy) * grow -- från punkten till mitten, uppåt är plus
		local x, y = scene.At(px, py)
		Pose(part[name], hero, x + (ux * c - uy * s + dx) * o.sx + (scene.sx or 0), y + (ux * s + uy * c + dy) * o.sy + (scene.sy or 0),
			(p[4] - p[2]) * o.sx * grow, (p[5] - p[3]) * o.sy * grow, angle)
	end

	-- Fingertoppen just nu, i fönstrets mått.
	function scene.Hand()
		local p = PARTS.arm
		local c, s = math.cos(pose.angle), math.sin(pose.angle)
		local ux, uy = HAND_X - p[6], p[7] - HAND_Y
		local x, y = scene.At(p[6], p[7])
		return x + (ux * c - uy * s + pose.x) * o.sx, y + (ux * s + uy * c + pose.y) * o.sy
	end
	function scene.Deck() return scene.At(1016, 262) end

	local motes = 0
	function scene.Tick(dt)
		time = time + dt
		scene.clock = scene.clock + dt
		scene.joy, scene.hop = math.max(0, scene.joy - dt), math.max(0, scene.hop - dt * 1.4)
		local jx, jy = 0, 0
		if shake > 0 then -- dämpad svängning, aldrig slumpvisa hopp
			since = since + dt
			local a = shake * math.exp(-since * 5)
			jx, jy = a * math.sin(since * 47), a * 0.8 * math.sin(since * 61)
			if a < 0.2 then shake = 0 end
		end
		scene.sx, scene.sy = jx, jy
		Arm()
		local laugh = scene.joy > 0 and math.sin(scene.joy * 26) * Smooth(scene.joy / 0.5) or 0
		local breath, sway = math.sin(time * 1.5), math.sin(time * 0.63)
		local bx, by, tilt = 1.6 * sway + 3 * pose.lean, 1.4 * breath + 3.2 * laugh, -0.006 * sway - 0.012 * pose.lean + 0.008 * laugh
		Place("pirate", bx * 0.4, 0, tilt, 1.006 + 0.004 * breath + 0.008 * laugh)
		Place("arm", bx + pose.x, by + pose.y, pose.angle + 0.008 * sway + 0.012 * laugh, pose.grow)
		Place("deck", bx * 0.6 - 3 * pose.deck, by * 0.7 + 5 * pose.deck, 0.02 * math.sin(time * 1.1) + 0.05 * pose.deck, 1)
		local hop = math.sin(scene.hop * math.pi)
		Place("parrot", bx * 0.9, by + 9 * hop, 0.022 * math.sin(time * 1.9) + 0.03 * math.sin(time * 0.7) ^ 5 + hop * 0.13 * math.sin(time * 27) - 0.02 * pose.lean, 1 + 0.03 * hop)
		local hx, hy = scene.Hand()
		shade:SetSize(150 * o.sx, 46 * o.sy)
		shade:SetPoint("CENTER", back, "TOPLEFT", hx - 8 * o.sx, hy - (4 + pose.y * 0.9) * o.sy)
		shade:SetAlpha(0.5 - pose.y * 0.015)
		for i, t in ipairs(lamps) do
			local f = math.sin(time * 7.3 + i * 2) * math.sin(time * 3.1 + i)
			t:SetSize(t.size * (1 + 0.06 * f), t.size * (1 + 0.06 * f))
			t:SetPoint("CENTER", back, "TOPLEFT", t.x, t.y)
			t:SetAlpha(0.3 + 0.1 * f)
		end
		if flash > 0 then
			flash = math.max(0, flash - dt * 0.9)
			white:SetAlpha(flash)
		end
		motes = motes + dt * 4 -- glöd från lyktorna
		while motes > 1 do
			motes = motes - 1
			local l = lamps[math.random(3)]
			scene.Emit(false, l.x + (math.random() - 0.5) * 40, l.y, (math.random() - 0.5) * 26, 12 + math.random() * 26, 6, 1.6 + math.random() * 1.6, 4 + math.random(5), { 1, 0.6, 0.2 })
		end
		if rain > 0 then
			rain = rain - dt
			if math.random() < dt * 60 then
				scene.Emit(true, math.random() * winW, 15, (math.random() - 0.5) * 40, -60 - math.random() * 120, -260, 2.6, 16 + math.random(14))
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
	end
	return scene
end

---------------------------------------------------------------------------
-- Korten och markerna på bordet
---------------------------------------------------------------------------
-- hooks: Sound(namn), Landed() när ett kort landat, Done() när allt i ett läge har visats
function Art.Table(win, scene, hooks)
	local m = { places = {}, busy = 0 }
	local low, air, total = scene.Clipped(6), scene.Clipped(8), 0
	local sprites, chips = {}, {} -- sprites[nyckel]
	local free, pile = {}, {}
	local shown, waiting = nil, false
	local last = 0 -- när det senaste kortet släpptes

	local function New()
		local s = table.remove(free)
		if not s then
			total = total + 1
			s = { shade = AB.Tex(low, "ARTWORK", "bcards"), face = AB.Tex(low, "ARTWORK", "bcards") }
			Face(s.shade, 53)
		end
		s.shade:Show()
		s.face:Show()
		s.fly, s.flip, s.gone, s.landed, s.back = nil, nil, nil, true, false
		return s
	end
	local function Free(s)
		s.shade:Hide()
		s.face:Hide()
		free[#free + 1] = s
	end
	local function Deep(s, i, up)
		local parent = up and air or low
		if s.parent ~= parent then
			s.parent = parent
			s.shade:SetParent(parent)
			s.face:SetParent(parent)
		end
		i = math.min(i, 8)
		s.shade:SetDrawLayer("ARTWORK", i * 2 - 10)
		s.face:SetDrawLayer("ARTWORK", i * 2 - 9)
	end

	-- places[plats] = { x, y, k }: mitten av korten. places[1] är huset.
	local function Spot(seat, hand, i, count, hands)
		local p = m.places[seat]
		if not p then return 0, 0, 1 end
		local k, room = p.k, seat == 1 and 330 or 206
		local x = p.x
		if hands == 2 then
			k, room = p.k * 0.8, 146
			x = x + (hand == 1 and -1 or 1) * 72 * p.k
		end
		local step = count > 1 and math.min(seat == 1 and 74 or 60, (room - CARD_W) / (count - 1)) or 0
		return x + (i - (count + 1) / 2) * step * k, p.y, k
	end

	local function Each(e, func)
		for i, card in ipairs(e.dealer) do func(1, 1, i, card, #e.dealer, 1) end
		for seat = 2, #e.seats do
			local hands = e.seats[seat].hands
			for h, hand in ipairs(hands) do for i, card in ipairs(hand.cards) do func(seat, h, i, card, #hand.cards, #hands) end end
		end
	end
	local function Key(seat, hand, i) return seat * 1000 + hand * 100 + i end

	-- Nytt läge. now: lägg allt på plats direkt.
	function m.Set(e, now)
		-- Efter en split byter det andra kortet hand och glider dit.
		for seat = 2, #e.seats do
			if #e.seats[seat].hands == 2 and not sprites[Key(seat, 2, 1)] and sprites[Key(seat, 1, 2)] then
				sprites[Key(seat, 2, 1)], sprites[Key(seat, 1, 2)] = sprites[Key(seat, 1, 2)], nil
				hooks.Sound("jflip")
			end
		end
		local wanted, new = {}, {}
		Each(e, function(seat, hand, i, card, count, hands)
			local key = Key(seat, hand, i)
			wanted[key] = true
			local s = sprites[key]
			if s and s.card ~= card and not (s.card == -1 and card >= 0) then
				Free(s)
				s, sprites[key] = nil, nil
			end
			if not s then
				s = New()
				s.card, s.back = card, card < 0
				sprites[key] = s
				new[#new + 1] = { s = s, order = i * 10 + (seat == 1 and 9 or seat), seat = seat }
			elseif s.card ~= card then
				s.card = card
				if now then s.back = false else s.flip = 0 end
			end
			s.seat, s.hand, s.i, s.count, s.hands = seat, hand, i, count, hands
			s.tx, s.ty, s.tk = Spot(seat, hand, i, count, hands)
			if now then s.x, s.y, s.k, s.fly, s.flip = s.tx, s.ty, s.tk, nil, nil end
		end)
		for key, s in pairs(sprites) do
			if not wanted[key] then
				sprites[key] = nil
				if now then Free(s) else
					s.gone = 0
					pile[#pile + 1] = s
				end
			end
		end
		shown = e
		if now then
			m.busy, waiting = 0, false
			for _, s in pairs(sprites) do s.landed = true end
			return
		end
		table.sort(new, function(a, b) return a.order < b.order end)
		local clock = scene.clock
		local at = math.max(clock + 0.3, last + GAP)
		for _, n in ipairs(new) do
			local s = n.s
			s.landed, s.fly, s.from = false, at, nil
			s.spin = (n.seat % 2 == 0 and 1 or -1) * (1.5 + math.random()) * math.pi
			s.face:Hide()
			s.shade:Hide()
			local p = m.places[n.seat]
			scene.Throw(at, p and Clamp((p.x - win:GetWidth() / 2) / (win:GetWidth() / 2), -1, 1) or 0)
			last = at
			at = at + GAP
		end
		local finish = clock + 0.12
		if #new > 0 then finish = last + FLY end
		for _, s in pairs(sprites) do if s.flip then finish = math.max(finish, clock + FLIP) end end
		m.busy, waiting = finish, true
	end

	function m.Busy() return scene.clock < m.busy end
	-- Summan av de kort som ligger på bordet.
	function m.Total(seat, hand)
		local cards, all = {}, true
		for _, s in pairs(sprites) do
			if s.seat == seat and s.hand == hand then
				if s.landed and not s.back then cards[#cards + 1] = s.card end
				all = all and s.landed
			end
		end
		if #cards == 0 then return nil end
		local value, soft = C.Value(cards)
		return value, soft, all, #cards
	end

	-- Marker som glider från en punkt till en annan.
	function m.Chips(x0, y0, x1, y1, count, delay)
		for i = 1, count do
			local c
			for _, o in ipairs(chips) do if not o.on then c = o break end end
			if not c then
				if #chips >= 40 then return end
				c = AB.Tex(air, "OVERLAY", "bchip")
				chips[#chips + 1] = c
			end
			c.on, c.t, c.x0, c.y0, c.x1, c.y1, c.high = true, -(delay or 0) - i * 0.05, x0, y0, x1, y1 + (i - 1) * 4, 30 + math.random() * 24
			c:Hide()
		end
	end

	function m.Arrange()
		for _, s in pairs(sprites) do
			s.tx, s.ty, s.tk = Spot(s.seat, s.hand, s.i, s.count, s.hands)
			if s.landed then s.x, s.y, s.k = s.tx, s.ty, s.tk end
		end
	end
	function m.Clear()
		for key, s in pairs(sprites) do
			Free(s)
			sprites[key] = nil
		end
		for _, s in ipairs(pile) do Free(s) end
		pile = {}
		for _, c in ipairs(chips) do
			c.on = false
			c:Hide()
		end
		shown, waiting, m.busy, last = nil, false, 0, 0
		scene.throws = {}
	end

	local function Draw(s, x, y, k, angle, squeeze, high, alpha)
		local w, h = CARD_W * 128 / 118 * k, CARD_H * 146 / 136 * k
		Face(s.face, s.back and 52 or s.card)
		Pose(s.shade, low, x + 3 * k + high * 0.35, y - 4 * k - high, w, h, angle, squeeze)
		Pose(s.face, low, x, y, w, h, angle, squeeze)
		s.shade:SetAlpha((0.9 - math.min(0.5, high / 120)) * alpha)
		s.face:SetAlpha(alpha)
	end

	function m.Tick(dt)
		local clock = scene.clock
		local ease = 1 - math.exp(-dt * 13)
		for _, s in pairs(sprites) do
			if s.fly then
				local u = clock - s.fly
				if u >= 0 then
					if not s.from then -- kortet lämnar handen
						local x, y = scene.Hand()
						s.from = { x, y }
						s.face:Show()
						s.shade:Show()
						hooks.Sound("jcard")
					end
					local q = Clamp(u / FLY, 0, 1)
					local e = 1 - (1 - q) ^ 2.4
					local x, y = Mix(s.from[1], s.tx, e), Mix(s.from[2], s.ty, e)
					local high = math.sin(q * math.pi) * 34 * s.tk
					Deep(s, s.i, true)
					Draw(s, x, y + high, s.tk * Mix(0.62, 1, e), s.spin * (1 - e) ^ 1.3, 1, high, 1)
					if q >= 1 then
						s.fly, s.landed, s.x, s.y, s.k = nil, true, s.tx, s.ty, s.tk
						hooks.Landed(s.seat)
					end
				end
			else
				s.x, s.y, s.k = s.x + (s.tx - s.x) * ease, s.y + (s.ty - s.y) * ease, s.k + (s.tk - s.k) * ease
				local squeeze, high = 1, 0
				if s.flip then
					if s.flip == 0 then hooks.Sound("jflip") end
					s.flip = s.flip + dt / FLIP
					if s.flip >= 0.5 then s.back = false end
					local q = Smooth(s.flip)
					squeeze, high = math.max(0.03, math.abs(math.cos(q * math.pi))), math.sin(q * math.pi) * 16 * s.k
					if s.flip >= 1 then
						s.flip = nil
						hooks.Landed(s.seat)
					end
				end
				Deep(s, s.i, false)
				Draw(s, s.x, s.y + high, s.k, 0, squeeze, high, 1)
			end
		end
		-- Gamla kort sopas ihop till leken.
		local dx, dy = scene.Deck()
		for i = #pile, 1, -1 do
			local s = pile[i]
			s.gone = s.gone + dt / 0.45
			local q = Smooth(s.gone)
			if s.gone >= 1 or not s.landed then
				table.remove(pile, i)
				Free(s)
			else
				Deep(s, 1, true)
				Draw(s, Mix(s.x, dx, q), Mix(s.y, dy, q) + math.sin(q * math.pi) * 26, s.k * Mix(1, 0.4, q), q * 2, 1, 10, 1 - Smooth((s.gone - 0.7) / 0.3))
			end
		end
		for _, c in ipairs(chips) do
			if c.on then
				c.t = c.t + dt / 0.55
				local q = Smooth(c.t)
				c:SetShown(c.t > 0)
				if c.t > 0 then
					local size = 74 * (m.chip or 0.7)
					c:SetSize(size, size / 2)
					c:SetPoint("CENTER", air, "TOPLEFT", Mix(c.x0, c.x1, q), Mix(c.y0, c.y1, q) + math.sin(q * math.pi) * c.high)
					c:SetAlpha(1 - Smooth((c.t - 1) / 0.35))
				end
				if c.t > 1.35 then
					c.on = false
					c:Hide()
				end
			end
		end
		if waiting and clock >= m.busy then
			waiting = false
			hooks.Done()
		end
	end
	return m
end

---------------------------------------------------------------------------
-- En plats: skylten med porträtt, ramen runt korten, summorna och högen med marker
---------------------------------------------------------------------------
local function Shadow(text)
	text:SetShadowColor(0, 0, 0, 1)
	text:SetShadowOffset(1, -1.5)
	return text
end
Art.Shadow = Shadow

-- Skylten: rak vänsterkant och hacket till höger behåller formen, mitten sträcks.
local function Plate(frame)
	local parts = {}
	for i, uv in ipairs({ { 0, 0.25 }, { 0.25, 0.75 }, { 0.75, 1 } }) do
		parts[i] = AB.Tex(frame, "BACKGROUND", "bplate", 1)
		parts[i]:SetTexCoord(uv[1], uv[2], 0, 1)
	end
	return function(x, w, h)
		local cap = math.min(h / 2, w / 3)
		for _, t in ipairs(parts) do t:SetHeight(h) end
		parts[1]:SetWidth(cap)
		parts[2]:SetWidth(math.max(1, w - cap * 2))
		parts[3]:SetWidth(cap)
		AB.Move(parts[1], "LEFT", x, 0)
		AB.Move(parts[2], "LEFT", parts[1], "RIGHT", 0, 0)
		AB.Move(parts[3], "LEFT", parts[2], "RIGHT", 0, 0)
	end
end

function Art.Box(parent, offset)
	local box = CreateFrame("Frame", nil, parent)
	box:SetFrameLevel(offset)
	box.back = AB.Nine(box, "BACKGROUND", "bbox", 18 / 64, 13)
	box.text = Shadow(AB.Text(box, 16))
	box.text:SetPoint("CENTER", 0, 0)
	box.text:SetTextColor(1, 0.95, 0.85)
	return box
end

function Art.Seat(win, scene)
	local level = win:GetFrameLevel()
	local seat = CreateFrame("Frame", nil, win)
	seat:SetFrameLevel(level + 5)
	seat.glow = CreateFrame("Frame", nil, seat)
	seat.glow:SetFrameLevel(level + 4)
	local gold = AB.Nine(seat.glow, "ARTWORK", "bglow", 0.45, 40, 13)
	seat.spot = CreateFrame("Frame", nil, seat)
	seat.spot:SetFrameLevel(level + 4)
	seat.spot:SetAllPoints(seat.glow)
	AB.Paint(AB.Nine(seat.spot, "BACKGROUND", "bglow", 0.45, 40, 13), 0.5, 0.5, 0.36)
	seat.spot:SetAlpha(0.2)
	seat.Plate = Plate(seat)
	seat.face, seat.ring = AB.Tex(seat, "ARTWORK", nil, 2), AB.Tex(seat, "ARTWORK", "bring", 3)
	seat.dot = AB.Tex(seat, "ARTWORK", "dot", 2)
	seat.name, seat.bet = Shadow(AB.Text(seat, 15)), Shadow(AB.Text(seat, 14))
	seat.name:SetWordWrap(false)
	seat.bet:SetWordWrap(false)
	seat.name:SetTextColor(1, 0.95, 0.85)
	seat.bet:SetTextColor(1, 0.9, 0.7)
	seat.boxes = { Art.Box(seat, level + 7), Art.Box(seat, level + 7) }
	seat.chips = {}
	for i = 1, 5 do seat.chips[i] = AB.Tex(seat, "ARTWORK", "bchip", i) end
	seat.tag = CreateFrame("Frame", nil, seat)
	seat.tag:SetFrameLevel(level + 9)
	local Fill, Rim = AB.GateArt.Panel(seat.tag, 10)
	seat.tag.text = Shadow(AB.Text(seat.tag, 16))
	seat.tag.text:SetPoint("CENTER")
	seat.tag.text:SetWordWrap(false)
	seat.tag:Hide()
	local lit, time, pop = 0, 0, 0

	-- x: mitten, y: skyltens överkant (nedåt minus), k: skalan. low: marken under korten, annars till höger om dem.
	function seat.Layout(x, y, k, low)
		seat.x, seat.y, seat.k = x, y, k
		seat:SetSize(230 * k, 66 * k)
		AB.Move(seat, "TOP", win, "TOPLEFT", x, y)
		seat.Plate(36 * k, 188 * k, 62 * k)
		seat.ring:SetSize(82 * k, 82 * k)
		seat.face:SetSize(68 * k, 68 * k)
		AB.Move(seat.ring, "CENTER", seat, "LEFT", 36 * k, 0)
		AB.Move(seat.face, "CENTER", seat.ring, "CENTER", 0, 0)
		seat.dot:SetSize(15 * k, 15 * k)
		AB.Move(seat.dot, "CENTER", seat, "TOPLEFT", 91 * k, -20 * k)
		AB.Move(seat.name, "CENTER", seat, "TOPLEFT", 156 * k, -19 * k)
		seat.name:SetWidth(112 * k)
		AB.Font(seat.name, Clamp(20 * k, 9, 23))
		AB.Move(seat.bet, "CENTER", seat, "TOPLEFT", 149 * k, -46 * k)
		seat.bet:SetWidth(140 * k)
		AB.Font(seat.bet, Clamp(20 * k, 9, 23))
		seat.glow:SetSize(256 * k, 218 * k)
		AB.Move(seat.glow, "TOP", seat, "TOP", 0, 9 * k)
		seat.cardY = y - (76 + CARD_H / 2) * k
		seat.low = low
		if low then seat.chipX, seat.chipY = x, y - 236 * k else seat.chipX, seat.chipY = x + 90 * k, y - 194 * k end
		for i, c in ipairs(seat.chips) do
			c:SetSize(82 * k, 41 * k)
			AB.Move(c, "CENTER", win, "TOPLEFT", seat.chipX, seat.chipY + (i - 1) * 8 * k)
		end
		AB.Font(seat.tag.text, Clamp(23 * k, 10, 26))
	end
	-- Summorna under korten.
	function seat.Totals(i, text, hands, active, color)
		local box, k = seat.boxes[i], seat.k
		box:SetShown(text ~= nil)
		if not text then return end
		local size = hands == 2 and 0.86 or 1
		box:SetSize(math.max(78 * k * size, (#text * 11 + 34) * k * size), 41 * k * size)
		AB.Move(box, "CENTER", win, "TOPLEFT", seat.x + (hands == 2 and (i == 1 and -72 or 72) * k or 0), seat.y - (76 + CARD_H * (hands == 2 and 0.92 or 1)) * k)
		AB.Font(box.text, Clamp(26 * k * size, 10, 28))
		box.text:SetText(text)
		box.text:SetTextColor(color[1], color[2], color[3])
		if active then AB.Paint(box.back, 1.6, 1.35, 0.6) else AB.Paint(box.back, 1, 1, 1) end
	end
	function seat.Tag(text, r, g, b)
		if not text then seat.tag:Hide() return end
		if seat.tag:IsShown() and seat.tag.shown == text then return end
		seat.tag.shown, pop = text, 1
		seat.tag.text:SetText(text)
		seat.tag.text:SetTextColor(1, 0.97, 0.88)
		Fill(r * 0.3, g * 0.3, b * 0.3, 0.95)
		Rim(r, g, b)
		seat.tag:SetSize((#text * 12.5 + 34) * seat.k, 44 * seat.k)
		AB.Move(seat.tag, "CENTER", win, "TOPLEFT", seat.x, seat.cardY)
		seat.tag:Show()
	end
	function seat.Tick(dt)
		time = time + dt
		lit = Clamp(lit + (seat.active and dt or -dt) * 5, 0, 1)
		seat.glow:SetAlpha(lit * (0.86 + 0.14 * math.sin(time * 4)))
		if pop > 0 then
			pop = math.max(0, pop - dt * 3)
			seat.tag:SetAlpha(Smooth((1 - pop) * 3))
			AB.Move(seat.tag, "CENTER", win, "TOPLEFT", seat.x, seat.cardY + math.sin((1 - pop) * math.pi) * 16 * seat.k)
		end
	end
	for _, t in ipairs(gold) do t:SetBlendMode("ADD") end
	return seat
end

---------------------------------------------------------------------------
-- Knapparna ur bilden: 1 grön, 2 röd, 3 guld, 4 lila
---------------------------------------------------------------------------
local CAP = 74 / 256
function Art.Buttons(win, count)
	local bar, buttons, box = {}, {}, nil
	for i = 1, count do
		local b = CreateFrame("Button", nil, win)
		b:SetFrameLevel(win:GetFrameLevel() + 10)
		local light = CreateFrame("Frame", nil, b)
		light:SetAllPoints()
		local function Skin(frame, sub)
			local parts = {}
			for k = 1, 3 do parts[k] = AB.Tex(frame, "BACKGROUND", "bbtn", sub) end
			function parts.Look(look)
				local u, v = (look - 1) % 2 / 2, math.floor((look - 1) / 2) / 2
				for k, c in ipairs({ { 0, CAP }, { CAP, 1 - CAP }, { 1 - CAP, 1 } }) do parts[k]:SetTexCoord(u + (c[1] * 254 + 1) / 512, u + (c[2] * 254 + 1) / 512, v + 1 / 256, v + 127 / 256) end
			end
			function parts.Size(w, h)
				local cap = math.min(h * 2 * CAP, w * 0.45)
				for _, t in ipairs({ parts[1], parts[2], parts[3] }) do t:SetHeight(h) end
				parts[1]:SetWidth(cap)
				parts[3]:SetWidth(cap)
				parts[2]:SetWidth(math.max(1, w - cap * 2))
				AB.Move(parts[1], "LEFT", frame, "LEFT", 0, 0)
				AB.Move(parts[2], "LEFT", parts[1], "RIGHT", 0, 0)
				AB.Move(parts[3], "LEFT", parts[2], "RIGHT", 0, 0)
			end
			return parts
		end
		b.skin, b.light = Skin(b, 1), Skin(light, 2)
		for k = 1, 3 do b.light[k]:SetBlendMode("ADD") end
		b.text = Shadow(AB.Text(b, 20))
		b.text:SetWordWrap(false)
		b.text:SetPoint("CENTER", 0, 1)
		local hover, time = 0, 0
		function b.Tick(dt)
			time = time + dt
			hover = Clamp(hover + (b.over and b:IsEnabled() and dt or -dt) * 6, 0, 1)
			light:SetAlpha(0.4 * hover + (b.pulse and 0.16 * (1 + math.sin(time * 4.5)) or 0))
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
	-- o: { x (mitten), w, y (nederkanten), h, font, gap }
	function bar.Layout(o) box = o end
	-- list: { text, look, off, pulse, func, weight }
	function bar.Set(list)
		local weight = 0
		for _, o in ipairs(list) do weight = weight + (o.weight or 1) end
		local unit = math.min((box.w - box.gap * (#list - 1)) / math.max(1, weight), box.h * 2.75)
		local x = box.x - (unit * weight + box.gap * (#list - 1)) / 2
		local size = box.font
		for _, o in ipairs(list) do size = math.min(size, (unit * (o.weight or 1) - box.h * 0.6) * 1.75 / #o.text) end
		for i, b in ipairs(buttons) do
			local o = list[i]
			b:SetShown(o ~= nil)
			if o then
				local w = unit * (o.weight or 1)
				b.func, b.pulse = o.func, o.pulse and not o.off
				b.text:SetText(o.text)
				AB.Font(b.text, math.max(9, size))
				b:SetEnabled(not o.off)
				b:SetSize(w, box.h)
				b.skin.Look(o.look or i)
				b.light.Look(o.look or i)
				b.skin.Size(w, box.h)
				b.light.Size(w, box.h)
				for k = 1, 3 do
					b.skin[k]:SetDesaturated(o.off and true or false)
					if o.off then b.skin[k]:SetVertexColor(0.5, 0.48, 0.45) else b.skin[k]:SetVertexColor(1, 1, 1) end
				end
				if o.off then b.text:SetTextColor(0.62, 0.58, 0.52) else b.text:SetTextColor(1, 0.96, 0.86) end
				AB.Move(b, "BOTTOMLEFT", win, "BOTTOMLEFT", x, box.y)
				x = x + w + box.gap
			end
		end
	end
	function bar.Tick(dt)
		for _, b in ipairs(buttons) do if b:IsShown() then b.Tick(dt) end end
	end
	return bar
end
