-- Koydas - AH: the Overview tab. For one period: what your sales
-- brought in vs what you spent on purchases and the deposits lost on
-- auctions that came back, the net result, two donut charts (gold, auctions)
-- and the items that earned and cost the most. Reads the data of Sales.lua,
-- Purchases.lua and Unsold.lua, recorded in Mail.lua.
local _, ns = ...

local max, min, floor, sqrt, atan2, pi = math.max, math.min, math.floor, math.sqrt, math.atan2, math.pi

local ui = ns.ui
local PERIODS = ns.PERIODS

local C = {
	received = { 0.30, 0.78, 0.35 },
	lost = { 0.90, 0.30, 0.30 },
	spent = { 0.35, 0.55, 0.90 },
	sold = { 0.30, 0.78, 0.35 },
	expired = { 0.95, 0.60, 0.20 },
	cancelled = { 0.60, 0.60, 0.66 },
	empty = { 0.22, 0.22, 0.24 },
}

local O = CreateFrame("Frame", nil, ui.panel)
O:SetAllPoints()
ui.AddTab("overview", "Overview", O, 1)

local periodBtn = ui.Button("", 130, 22, function()
	ns.NextPeriod()
	ns.RefreshOverview()
end, O)
periodBtn:SetPoint("TOPLEFT", 10, -30)

local info = ui.InfoButton(O)
info:SetPoint("TOPRIGHT", -10, -33)
ui.SetInfo(info, table.concat({
	"|cffffd100How it works|r",
	"Received = what your sales brought in, after the AH cut (Sales tab).",
	"Spent = what you paid for the auctions you won (Purchases tab).",
	"Deposit lost = the deposits of the auctions that expired or that you cancelled (Unsold tab).",
	"Net = Received - Spent - Deposit lost: the gold the AH gave you minus the gold you left there in the period.",
	"",
	"Gold chart: how your AH gold splits between received, spent and lost. Auctions chart: how many auctions sold, expired or were cancelled; the centre shows the share that sold.",
	"",
	"\"vs before\" compares with the period of same length before (not for All time). Deposits are known only for auctions posted with the addon loaded: the others count as \"?\".",
}, "\n"))

local function Line(y)
	local t = O:CreateTexture(nil, "ARTWORK")
	t:SetColorTexture(0.88, 0.72, 0.38, 0.35)
	t:SetPoint("TOPLEFT", 8, y)
	t:SetPoint("TOPRIGHT", -8, y)
	t:SetHeight(1)
end

local function Title(x, y, label)
	local fs = ui.Text(O, "GameFontNormal")
	fs:SetPoint("TOPLEFT", x, y)
	fs:SetText(label)
	return fs
end

---------------------------------------------------------------------------
-- Key figures: Received / Spent / Deposit lost / Net
---------------------------------------------------------------------------
local KPI_X = { 14, 150, 286, 422 }
local KPI_W = 128 -- room for a value before it reaches the next column
-- Value fonts, biggest first: a value too wide for its column gets the next one.
local KPI_FONTS = { "GameFontHighlightLarge", "GameFontHighlight", "GameFontHighlightSmall" }
local kpi = {}
for i, label in ipairs({ "Received", "Spent", "Deposit lost", "Net (delta)" }) do
	local head = ui.Text(O, "GameFontNormalSmall")
	head:SetPoint("TOPLEFT", KPI_X[i], -62)
	head:SetText(label)
	local value = ui.Text(O, "GameFontHighlightLarge")
	value:SetPoint("TOPLEFT", KPI_X[i], -77)
	local sub = ui.Text(O, "GameFontDisableSmall")
	sub:SetPoint("TOPLEFT", KPI_X[i], -97)
	kpi[i] = { value = value, sub = sub }
end
Line(-114)

local function SetKpi(i, text, subText)
	local value = kpi[i].value
	value:SetText(text)
	for _, font in ipairs(KPI_FONTS) do
		value:SetFontObject(font)
		if value:GetStringWidth() <= KPI_W then break end
	end
	kpi[i].sub:SetText(subText)
end

---------------------------------------------------------------------------
-- Donut charts, drawn with horizontal strips of plain colour (works on every
-- client: no masks, no rotated textures). Angles start at 12 o'clock and go
-- clockwise.
---------------------------------------------------------------------------
local STRIP = 2 -- strip height, in pixels

local function Donut(x, y, R, r)
	local f = CreateFrame("Frame", nil, O)
	f:SetSize(2 * R, 2 * R)
	f:SetPoint("TOPLEFT", x, y)
	local d = { frame = f, R = R, r = r, tex = {} }
	d.big = ui.Text(f, "GameFontHighlightLarge")
	d.big:SetJustifyH("CENTER")
	d.big:SetPoint("CENTER", 0, 6)
	d.small = ui.Text(f, "GameFontDisableSmall")
	d.small:SetJustifyH("CENTER")
	d.small:SetPoint("CENTER", 0, -10)
	return d
end

-- slices = { { value, rgb }, ... }. Nothing to show: a grey ring.
local function DrawDonut(d, slices)
	local total = 0
	for _, s in ipairs(slices) do total = total + max(0, s[1]) end
	if total <= 0 then slices, total = { { 1, C.empty } }, 1 end
	local bounds, acc = {}, 0
	for i, s in ipairs(slices) do
		acc = acc + max(0, s[1]) / total
		bounds[i] = acc
	end
	bounds[#slices] = 1

	local R, r, used = d.R, d.r, 0
	local function Emit(rowTop, x0, x1, rgb)
		used = used + 1
		local t = d.tex[used]
		if not t then
			t = d.frame:CreateTexture(nil, "ARTWORK")
			d.tex[used] = t
		end
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", d.frame, "TOPLEFT", R + x0, -rowTop)
		t:SetSize(x1 - x0, STRIP)
		t:SetColorTexture(rgb[1], rgb[2], rgb[3], 1)
		t:Show()
	end

	for rowTop = 0, 2 * R - STRIP, STRIP do
		local yc = R - rowTop - STRIP / 2 -- up is positive
		local half = floor(sqrt(max(0, R * R - yc * yc)) + 0.5)
		local hole = (yc > -r and yc < r) and sqrt(r * r - yc * yc) or nil
		local runStart, runSlice
		for x = -half, half do
			local slice
			if x < half then
				local xc = x + 0.5
				if not (hole and xc > -hole and xc < hole) then
					local a = atan2(xc, yc) -- 0 at the top, clockwise
					if a < 0 then a = a + 2 * pi end
					local frac = a / (2 * pi)
					slice = 1
					while bounds[slice] < frac and slice < #slices do slice = slice + 1 end
				end
			end
			if slice ~= runSlice then
				if runSlice then Emit(rowTop, runStart, x, slices[runSlice][2]) end
				runStart, runSlice = x, slice
			end
		end
	end
	for i = used + 1, #d.tex do d.tex[i]:Hide() end
end

-- Legend: colour square, label, then the value on the line below.
local function Legend(x, y, n)
	local out = {}
	for i = 1, n do
		local ly = y - (i - 1) * 32
		local sw = O:CreateTexture(nil, "ARTWORK")
		sw:SetSize(10, 10)
		sw:SetPoint("TOPLEFT", x, ly - 1)
		local label = ui.Text(O, "GameFontNormalSmall")
		label:SetPoint("TOPLEFT", x + 15, ly)
		local value = ui.Text(O)
		value:SetPoint("TOPLEFT", x + 15, ly - 13)
		out[i] = { swatch = sw, label = label, value = value }
	end
	return out
end

local function SetLegend(item, rgb, label, value)
	item.swatch:SetColorTexture(rgb[1], rgb[2], rgb[3], 1)
	item.label:SetText(label)
	item.value:SetText(value)
end

local DONUT_Y, R, HOLE = -146, 58, 34
Title(14, -122, "Gold")
Title(290, -122, "Auctions")
local goldChart = Donut(14, DONUT_Y, R, HOLE)
local auctionChart = Donut(290, DONUT_Y, R, HOLE)
local goldLegend = Legend(14 + 2 * R + 14, DONUT_Y - 4, 3)
local auctionLegend = Legend(290 + 2 * R + 14, DONUT_Y - 4, 3)
Line(-270)

---------------------------------------------------------------------------
-- Top earners / biggest losses, with a bar per item and a magnifier that
-- searches the AH for it
---------------------------------------------------------------------------
local LIST_ROWS, LIST_H, LIST_TOP, LIST_W = 8, 18, -300, 262
local ICON_W = 18

local function BarList(x, rgb)
	local rows = {}
	for i = 1, LIST_ROWS do
		local y = LIST_TOP - (i - 1) * LIST_H
		local bar = O:CreateTexture(nil, "BACKGROUND", nil, 2)
		bar:SetPoint("TOPLEFT", x, y + 3)
		bar:SetHeight(LIST_H - 2)
		bar:SetColorTexture(rgb[1], rgb[2], rgb[3], 0.28)
		local search = ui.SearchButton(y, O)
		search:ClearAllPoints()
		search:SetPoint("TOPLEFT", x + 2, y + 1)
		local name = ui.Text(O)
		name:SetPoint("TOPLEFT", x + 2 + ICON_W, y)
		name:SetWidth(LIST_W - 96 - ICON_W)
		local value = ui.Text(O)
		value:SetPoint("TOPLEFT", x + LIST_W - 90, y)
		value:SetWidth(86)
		value:SetJustifyH("RIGHT")
		rows[i] = { bar = bar, name = name, value = value, search = search }
	end
	return rows
end

-- items = { { name, amount, text, search id }, ... }, biggest first.
local function FillBars(rows, items, empty)
	local top = items[1] and items[1][2] or 0
	for i, row in ipairs(rows) do
		local it = items[i]
		if it then
			row.name:SetText(it[1])
			row.value:SetText(it[3])
			local w = top > 0 and floor(LIST_W * it[2] / top + 0.5) or 0
			row.bar:SetWidth(max(1, w))
			row.bar:SetShown(w > 0)
			row.search.id = it[4]
			row.search:SetShown(it[4] ~= nil)
		else
			row.search.id = nil
			row.search:Hide()
			row.name:SetText(i == 1 and ("|cff888888" .. empty .. "|r") or "")
			row.value:SetText("")
			row.bar:Hide()
		end
	end
end

Title(14, -280, "Top earners")
Title(290, -280, "Biggest costs")
local earners = BarList(12, C.received)
local losers = BarList(288, C.lost)
Line(-450)

---------------------------------------------------------------------------
-- Comparison with the period before
---------------------------------------------------------------------------
Title(14, -460, "Vs the period before")
local cmp = {}
for i = 1, 4 do
	local label = ui.Text(O, "GameFontNormalSmall")
	label:SetPoint("TOPLEFT", 14, -462 - i * 18)
	local now = ui.Text(O)
	now:SetPoint("TOPLEFT", 120, -462 - i * 18)
	now:SetWidth(140)
	local before = ui.Text(O)
	before:SetPoint("TOPLEFT", 270, -462 - i * 18)
	before:SetWidth(170)
	local trend = ui.Text(O)
	trend:SetPoint("TOPLEFT", 450, -462 - i * 18)
	cmp[i] = { label = label, now = now, before = before, trend = trend }
end

local note = ui.Text(O, "GameFontDisableSmall")
note:SetPoint("BOTTOMLEFT", 12, 10)
note:SetPoint("BOTTOMRIGHT", -12, 10)

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------
-- Totals of the period between `since` and `till` (default: now).
-- net = received - spent - lost (deposits whose amount is unknown count 0).
function ns.OverviewTotals(since, till)
	local _, sold, _, received = ns.SalesSummary(since, till)
	local _, bought, _, spent = ns.PurchasesSummary(since, till)
	local list, returned, _, lost, unknown = ns.UnsoldSummary(since, till)
	local expired, cancelled = 0, 0
	for _, g in ipairs(list) do expired, cancelled = expired + g.expired, cancelled + g.cancelled end
	return { received = received, spent = spent, lost = lost, unknown = unknown, net = received - spent - lost,
		sold = sold, bought = bought, returned = returned, expired = expired, cancelled = cancelled }
end

-- What each item cost since `since`: spent buying it plus the deposits it
-- lost, one entry per item name, biggest first: { { name, amount, id }, ... }.
-- id is the item ID when known, else the name (for the AH search).
function ns.CostsByItem(since)
	local out, byName = {}, {}
	local function Add(name, amount, id)
		local it = byName[name]
		if not it then
			it = { name = name, amount = 0, id = id or name }
			byName[name] = it
			out[#out + 1] = it
		end
		it.amount = it.amount + amount
	end
	for _, g in ipairs((ns.PurchasesSummary(since))) do Add(g.name, g.spent, g.id) end
	for _, g in ipairs((ns.UnsoldSummary(since))) do
		if g.lost > 0 then Add(ns.ItemName(g.id) or g.name or ("#" .. g.id), g.lost, g.id) end
	end
	table.sort(out, function(a, b)
		if a.amount ~= b.amount then return a.amount > b.amount end
		return a.name < b.name
	end)
	return out
end

local function Lost(lost, unknown)
	if unknown > 0 and lost == 0 then return "|cff888888?|r" end
	return "|cffff5050-|r" .. ns.Money(lost) .. (unknown > 0 and " |cff888888+ ?|r" or "")
end

local function Spent(c)
	return c > 0 and ("|cffff5050-|r" .. ns.Money(c)) or ns.Money(0)
end

local function Net(c)
	return (c < 0 and "|cffff5050" or "|cff40ff40") .. (c < 0 and "-" or "+") .. "|r" .. ns.Money(math.abs(c))
end

local function Share(part, whole)
	if whole <= 0 then return "" end
	return (" |cff888888(%d%%)|r"):format(floor(part / whole * 100 + 0.5))
end

-- Change in percent, green when it is good news (for losses: when they go
-- down), "-" when there is nothing to compare with.
local function Change(now, before, lowerIsBetter)
	if not before or before == 0 then return "|cff888888-|r" end
	local pct = (now - before) / math.abs(before) * 100
	if math.abs(pct) < 0.5 then return "|cffaaaaaa0%|r" end
	local good = (pct > 0) ~= (lowerIsBetter == true)
	return (good and "|cff40ff40" or "|cffff5050") .. ("%+.0f%%"):format(pct) .. "|r"
end

function ns.RefreshOverview()
	if not O:IsVisible() or not ns.db then return end
	local period = ns.Period()
	local since, before = ns.PeriodStart(period)
	local cur = ns.OverviewTotals(since)
	local prev = before and ns.OverviewTotals(before, since)
	periodBtn:SetText(PERIODS[period][1])

	-- Key figures
	local auctions = cur.sold + cur.returned
	SetKpi(1, ns.Money(cur.received), ("%d auction(s) sold"):format(cur.sold))
	SetKpi(2, Spent(cur.spent), ("%d purchase(s)"):format(cur.bought))
	-- No "+ ?" here: the unknown deposits are told in the note at the bottom.
	SetKpi(3, Lost(cur.lost, cur.lost > 0 and 0 or cur.unknown),
		cur.received > 0 and ("%.1f%% of received"):format(cur.lost / cur.received * 100)
		or ("%d auction(s) returned"):format(cur.returned))
	SetKpi(4, Net(cur.net), prev and (Change(cur.net, prev.net) .. " vs before") or "")

	-- Gold chart
	local gold = cur.received + cur.spent + cur.lost
	DrawDonut(goldChart, { { cur.received, C.received }, { cur.spent, C.spent }, { cur.lost, C.lost } })
	if gold > 0 then
		goldChart.big:SetText(("%d%%"):format(floor(cur.received / gold * 100 + 0.5)))
		goldChart.small:SetText("in")
	else
		goldChart.big:SetText("|cff888888-|r")
		goldChart.small:SetText("no data")
	end
	SetLegend(goldLegend[1], C.received, "Received", ns.Money(cur.received) .. Share(cur.received, gold))
	SetLegend(goldLegend[2], C.spent, "Spent", Spent(cur.spent) .. Share(cur.spent, gold))
	SetLegend(goldLegend[3], C.lost, "Deposit lost", Lost(cur.lost, cur.unknown) .. Share(cur.lost, gold))

	-- Auctions chart
	DrawDonut(auctionChart, {
		{ cur.sold, C.sold }, { cur.expired, C.expired }, { cur.cancelled, C.cancelled },
	})
	if auctions > 0 then
		auctionChart.big:SetText(("%d%%"):format(floor(cur.sold / auctions * 100 + 0.5)))
		auctionChart.small:SetText("sold")
	else
		auctionChart.big:SetText("|cff888888-|r")
		auctionChart.small:SetText("no data")
	end
	SetLegend(auctionLegend[1], C.sold, "Sold", cur.sold .. Share(cur.sold, auctions))
	SetLegend(auctionLegend[2], C.expired, "Expired", cur.expired .. Share(cur.expired, auctions))
	SetLegend(auctionLegend[3], C.cancelled, "Cancelled", cur.cancelled .. Share(cur.cancelled, auctions))

	-- Top earners / biggest losses
	local items = {}
	for _, g in ipairs((ns.SalesSummary(since))) do
		items[#items + 1] = { g.name, g.net, ns.Money(g.net), g.name }
	end
	FillBars(earners, items, "No sales in this period")
	items = {}
	for _, c in ipairs(ns.CostsByItem(since)) do
		items[#items + 1] = { c.name, c.amount, "|cffff5050-|r" .. ns.Money(c.amount), c.id }
	end
	FillBars(losers, items, "No purchase or deposit lost in this period")

	-- Vs the period before
	local lines = {
		{ "Received", ns.Money(cur.received), prev and ns.Money(prev.received), prev and Change(cur.received, prev.received) },
		{ "Spent", Spent(cur.spent), prev and Spent(prev.spent), prev and Change(cur.spent, prev.spent, true) },
		{ "Deposit lost", Lost(cur.lost, cur.unknown), prev and Lost(prev.lost, prev.unknown), prev and Change(cur.lost, prev.lost, true) },
		{ "Net", Net(cur.net), prev and Net(prev.net), prev and Change(cur.net, prev.net) },
	}
	for i, c in ipairs(cmp) do
		local l = lines[i]
		c.label:SetText(l[1])
		c.now:SetText(l[2])
		c.before:SetText(prev and ("|cff888888before:|r " .. l[3]) or "|cff888888no period before|r")
		c.trend:SetText(l[4] or "")
	end

	if auctions == 0 and cur.bought == 0 then
		note:SetText("Open your mailbox to record sales, purchases and expired auctions.")
	elseif cur.unknown > 0 then
		note:SetText(("%d returned auction(s) with no known deposit (posted without the addon): not counted in Deposit lost."):format(cur.unknown))
	else
		note:SetText("")
	end
end

O:SetScript("OnShow", function() ns.RefreshOverview() end)
O:SetScript("OnHide", function() ui.HideTip(info) end)
