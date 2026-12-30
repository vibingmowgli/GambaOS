-- Skulderna på skärmen: en liten ruta som ligger framme tills man tradeat klart,
-- och appen Debts med alla skulder. Själva boken finns i Debts.lua.
local _, AB = ...
local D, Clamp, Font, Paint = AB.Debts, AB.Clamp, AB.Font, AB.Paint
local Money = D.Money

local MAX_ROWS = 5
local ROW_H, HEAD, CARD_W = 68, 40, 372
local RED, GREEN = { 1, 0.45, 0.38 }, { 0.45, 0.92, 0.5 }

local card, win, summary, empty
local cardRows, winRows = {}, {}
local paid = {} -- [guid] = { name, text, title, gone } kvitto som visas en stund
local hidden = false -- rutan stängd med krysset, tills något ändras
local held, asked = false, false -- ett bord är igång, och rutan är framtagen ändå
local Refresh

local function InParty(p) return p.unit ~= nil and UnitIsConnected(p.unit) end

-- Rubrik, förklaring och färg för en skuld. Texten följer med medan man tradear.
local function Describe(p)
	local owe, amount = p.net < 0, math.abs(p.net)
	local title = owe and "You owe " .. p.name .. " " .. Money(amount) or p.name .. " owes you " .. Money(amount)
	local given, taken = D.Trading(p.guid)
	local info
	if given then
		local now = owe and given or taken
		if now >= amount then
			info = (owe and "Your " or "All ") .. Money(amount) .. " is in. Accept the trade!"
		elseif now > 0 then
			info = Money(now) .. " is in. " .. Money(amount - now) .. (owe and " more to go." or " still missing.")
		else
			info = owe and "Put " .. Money(amount) .. " in the trade window." or "Waiting for " .. p.name .. " to add " .. Money(amount) .. "."
		end
	elseif paid[p.guid] then
		info = paid[p.guid].text
	elseif not p.unit then
		info = "Not in your party right now."
	elseif not InParty(p) then
		info = "Offline right now."
	else
		info = owe and "You lost " .. p.app .. ". Pay up!" or "You won " .. p.app .. ". Time to collect!"
	end
	return title, info, owe and RED or GREEN
end

function D.OnPaid(guid, name, amount, sign, left)
	hidden = false
	local got = sign > 0
	local receipt = { name = name, gone = GetTime() + (left > 0 and 8 or 4),
		title = left == 0 and "Paid! You and " .. name .. " are even." or nil,
		text = left == 0 and (got and "You got " or "You paid ") .. Money(amount) .. "." or Money(amount) .. " paid, " .. Money(left) .. " to go." }
	paid[guid] = receipt
	C_Timer.After(receipt.gone - GetTime() + 0.05, function()
		if paid[guid] == receipt then
			paid[guid] = nil
			Refresh()
		end
	end)
end

-- all: även de som inte är här just nu.
local function Items(all)
	local list, has = {}, {}
	for _, p in ipairs(D.List()) do
		has[p.guid] = true
		if all or p.unit or D.fresh[p.guid] or paid[p.guid] then list[#list + 1] = p end
	end
	for guid, r in pairs(paid) do
		if not has[guid] and r.title then list[#list + 1] = { guid = guid, name = r.name, net = 0, receipt = r } end
	end
	return list
end

---------------------------------------------------------------------------
-- Rader
---------------------------------------------------------------------------
local function BuildButton(parent, label)
	local b = CreateFrame("Button", nil, parent)
	b.bg = AB.Nine(b, "BACKGROUND", "tile", 40 / 128, 13)
	b.text = AB.Text(b, 15)
	b.text:SetPoint("CENTER")
	b.text:SetText(label)
	function b.Paint() if b.over then Paint(b.bg, 0.24, 0.66, 0.4) else Paint(b.bg, 0.16, 0.52, 0.3) end end
	b:SetScript("OnEnter", function() b.over = true b.Paint() end)
	b:SetScript("OnLeave", function() b.over = false b.Paint() end)
	b.Paint()
	return b
end

-- Krymper texten tills den får plats, så att beloppet aldrig klipps bort.
local function Fit(text, value, size, room)
	text:SetWidth(0)
	text:SetText(value)
	Font(text, size)
	local width = text:GetStringWidth()
	if width > room then Font(text, math.max(9, math.floor(size * room / width))) end
	text:SetWidth(room)
end

local function BuildRow(parent, inApp)
	local row = CreateFrame("Frame", nil, parent)
	row.big, row.small = 17, 13
	row.bg = AB.Nine(row, "BACKGROUND", "tile", 40 / 128, 16)
	row.coin = AB.Tex(row, "ARTWORK", "gcoin")
	row.coin:SetSize(32, 32)
	row.coin:SetPoint("LEFT", 12, 0)
	row.title, row.info = AB.Text(row, 17), AB.Text(row, 13)
	row.info:SetTextColor(0.76, 0.75, 0.84)
	for _, text in ipairs({ row.title, row.info }) do
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false)
	end
	row.title:SetPoint("BOTTOMLEFT", row, "LEFT", 54, 1)
	row.info:SetPoint("TOPLEFT", row, "LEFT", 54, -4)

	row.trade = BuildButton(row, "Trade")
	row.trade:SetScript("OnClick", function()
		local p = row.item
		if p and p.unit and not D.IsTrading() then InitiateTrade(p.unit) end
	end)
	-- Bara i appen, och bara för den som ska ha pengarna. Två klick, så att det inte sker av misstag.
	if inApp then
		row.clear = BuildButton(row, "Mark paid")
		function row.clear.Paint() if row.clear.over then Paint(row.clear.bg, 0.42, 0.4, 0.54) else Paint(row.clear.bg, 0.28, 0.27, 0.38) end end
		row.clear.Paint()
		row.clear:SetScript("OnClick", function()
			local guid = row.item and row.item.guid
			if row.sure == guid then
				row.sure = nil
				D.Forgive(guid)
				return
			end
			row.sure = guid
			C_Timer.After(3, function()
				row.sure = nil
				Refresh()
			end)
			Refresh()
		end)
	end

	function row.Set(p, w)
		row.item = p
		row:SetShown(p ~= nil)
		if not p then return end
		local title, info, color
		if p.receipt then title, info, color = p.receipt.title, p.receipt.text, GREEN else title, info, color = Describe(p) end
		row.title:SetTextColor(unpack(color))
		if p.receipt then Paint(row.bg, 0.1, 0.26, 0.17) elseif p.net < 0 then Paint(row.bg, 0.25, 0.12, 0.17) else Paint(row.bg, 0.15, 0.16, 0.24) end
		local trade = not p.receipt and InParty(p) and not D.IsTrading()
		row.trade:SetShown(trade)
		local clear = inApp and not p.receipt and p.net > 0
		local both = trade and clear
		local stack = both and w < 460 -- trångt: knapparna under varandra
		local bh = stack and math.floor(row:GetHeight() / 2 - 5) or 32
		row.trade:SetSize(stack and 86 or 68, bh)
		AB.Move(row.trade, "RIGHT", -10, stack and bh / 2 + 1.5 or 0)
		local room = w - 54 - (stack and 104 or both and 180 or clear and 110 or trade and 86 or 14)
		if inApp then
			row.clear:SetShown(clear)
			row.clear.text:SetText(row.sure == p.guid and "Sure?" or "Mark paid")
			row.clear:SetSize(stack and 86 or 92, bh)
			AB.Move(row.clear, "RIGHT", both and not stack and -84 or -10, stack and -bh / 2 - 1.5 or 0)
		end
		Fit(row.title, title, row.big, room)
		Fit(row.info, info, row.small, room)
	end
	return row
end

---------------------------------------------------------------------------
-- Rutan. Ligger direkt på skärmen, så den syns även när datorn är stängd.
---------------------------------------------------------------------------
local function BuildCard()
	card = CreateFrame("Frame", nil, UIParent)
	card:SetFrameStrata("DIALOG") -- framför datorn
	card:SetSize(CARD_W, HEAD + ROW_H)
	card:SetClampedToScreen(true)
	card:SetMovable(true)
	card:EnableMouse(true)
	card:RegisterForDrag("LeftButton")
	card:Hide()
	local spot = AB.db.debtCard
	if spot then card:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", spot.x, spot.y) else card:SetPoint("TOP", 0, -90) end
	card:SetScript("OnDragStart", function() card:StartMoving() end)
	card:SetScript("OnDragStop", function()
		card:StopMovingOrSizing()
		AB.db.debtCard = { x = card:GetLeft(), y = card:GetTop() }
		AB.Move(card, "TOPLEFT", UIParent, "BOTTOMLEFT", AB.db.debtCard.x, AB.db.debtCard.y)
	end)
	AB.Nine(card, "BACKGROUND", "shadow", 0.45, 40, 16, -8)
	Paint(AB.Nine(card, "BACKGROUND", "tile", 40 / 128, 20, 0, -7), 0.08, 0.075, 0.14)
	local head = AB.Text(card, 16)
	head:SetPoint("TOPLEFT", 18, -13)
	head:SetText("Debts")
	head:SetTextColor(1, 0.85, 0.4)

	local close = CreateFrame("Button", nil, card)
	close:SetSize(34, 34)
	close:SetPoint("TOPRIGHT", -4, -3)
	local red = AB.Tex(close, "ARTWORK", "dot")
	red:SetSize(16, 16)
	red:SetPoint("CENTER")
	red:SetVertexColor(1, 0.37, 0.34)
	close:SetScript("OnEnter", function() red:SetSize(20, 20) end)
	close:SetScript("OnLeave", function() red:SetSize(16, 16) end)
	close:SetScript("OnClick", function()
		hidden = true
		Refresh()
	end)
	for i = 1, MAX_ROWS do
		cardRows[i] = BuildRow(card)
		cardRows[i]:SetSize(CARD_W - 20, ROW_H - 6)
		cardRows[i]:SetPoint("TOP", 0, -HEAD - (i - 1) * ROW_H)
	end

	-- Tonar in och ut, och glider till rätt höjd när en skuld försvinner.
	card.alpha, card.height, card.want = 0, HEAD + ROW_H, HEAD + ROW_H
	card:SetScript("OnUpdate", function(_, dt)
		dt = math.min(dt, 0.1)
		card.alpha = Clamp(card.alpha + (card.on and dt or -dt) * 5, 0, 1)
		card:SetAlpha(card.alpha)
		card.height = card.height + (card.want - card.height) * math.min(1, dt * 10)
		card:SetHeight(card.height)
		if card.alpha == 0 and not card.on then card:Hide() end
	end)
end

local function RefreshCard()
	local list = Items(false)
	local on = #list > 0 and not hidden and (not held or asked or D.IsTrading() or next(paid) ~= nil)
	if not card then
		if not on then return end
		BuildCard()
	end
	if on then
		local count = math.min(#list, MAX_ROWS)
		for i, row in ipairs(cardRows) do row.Set(list[i], CARD_W - 20) end
		card.want = HEAD + count * ROW_H + 6
		if not card:IsShown() then card.height = card.want end
		card:Show()
	end
	card.on = on
end

---------------------------------------------------------------------------
-- Appen
---------------------------------------------------------------------------
local function RefreshApp()
	if not win or not win:IsVisible() then return end
	win.Apply()
	local list, owe, owed = Items(true), 0, 0
	for i, row in ipairs(winRows) do row.Set(i <= win.fit and list[i] or nil, row:GetWidth()) end
	for _, p in ipairs(list) do
		if p.net < 0 then owe = owe - p.net else owed = owed + p.net end
	end
	empty:SetShown(#list == 0)
	summary:SetText(#list > 0 and "You owe " .. Money(owe) .. "   ·   Owed to you " .. Money(owed)
		.. (#list > win.fit and "   ·   " .. #list - win.fit .. " more" or "") or "")
end

function Refresh()
	RefreshCard()
	RefreshApp()
	AB.SetBadge("Debts", #D.List())
end

local count = 0
function D.OnChange()
	-- En ny skuld tar fram rutan igen även om man stängt den.
	local now = #D.List()
	if now > count then hidden = false end
	count = now
	Refresh()
end

-- Trade-fönstret ligger annars bakom appen, så det lyfts fram medan man tradear. Appen är kvar och spelet går vidare.
-- known: den jag tradear med finns i boken.
local strata -- lagret som trade-fönstret hade innan
function D.OnTrade(showing, known)
	if TradeFrame then
		if showing and not strata then
			strata = TradeFrame:GetFrameStrata()
			TradeFrame:SetFrameStrata("DIALOG")
		elseif not showing and strata then
			TradeFrame:SetFrameStrata(strata)
			strata = nil
		end
	elseif showing then
		AB.Close() -- okänt trade-fönster: hellre stängd app än ett dolt fönster
	end
	if known then hidden = false end
	Refresh()
end

-- Medan ett blackjackbord är igång ändras skulderna varje hand. Då visas rutan bara när man ber om den eller tradear.
function D.Hold(on)
	if held == on then return end
	held, asked = on, false
	Refresh()
end
function D.ToggleCard()
	asked = not (card and card.on)
	hidden = not asked
	Refresh()
end

local function Layout(w, h, head, compact)
	local foot = 46
	local rowW, pitch = w - (compact and 24 or 40), Clamp((h - head - foot) / 6, 58, 74)
	win.fit = math.min(#winRows, math.floor((h - head - foot) / pitch))
	for i, row in ipairs(winRows) do
		row:SetSize(rowW, pitch - 7)
		AB.Move(row, "TOP", 0, -head - (i - 1) * pitch)
		row.big, row.small = compact and 16 or 18, compact and 12 or 14
	end
	Font(empty, compact and 15 or 18)
	empty:SetWidth(w - 50)
	Font(summary, compact and 13 or 16)
	AB.Move(summary, "LEFT", win, "BOTTOMLEFT", compact and 18 or 26, foot / 2)
end

function AB.BuildDebts(d)
	win = AB.Window(d, {
		key = "debts", title = "Debts",
		x = 480, y = 160, w = 620, h = 480,
		minW = 380, maxW = 900, maxH = 620, phoneH = 560,
		MinH = function() return 300 end,
		Layout = Layout,
		Refresh = RefreshApp,
	})
	for i = 1, 8 do
		winRows[i] = BuildRow(win, true)
		win.AddDrag(winRows[i])
	end
	empty = AB.Text(win, 18)
	empty:SetPoint("CENTER")
	empty:SetTextColor(0.68, 0.68, 0.76)
	empty:SetSpacing(4)
	empty:SetText("All square. Nobody owes anything.\n\nLose a game with a buy in and it shows up here until you've traded.")
	summary = AB.Text(win, 16)
	summary:SetTextColor(0.68, 0.68, 0.76)
end

function AB.ToggleDebts() win.Toggle() end
