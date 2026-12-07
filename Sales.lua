-- Koydas - AH: the Sales tab. One line per item sold, with the
-- sale price of one item (min / avg / max), its trend vs the previous period
-- and what you received. Sales are recorded in Mail.lua.
local _, ns = ...

local time, max, min, floor = time, math.max, math.min, math.floor

---------------------------------------------------------------------------
-- Totals
---------------------------------------------------------------------------
-- One line per item sold between `since` and `till` (default: now), best
-- earning first, and the totals. Prices are per item: min / max of the
-- sales, avg = weighted by quantity.
function ns.SalesSummary(since, till)
	local out, index = {}, {}
	local count, items, net = 0, 0, 0
	for _, s in ipairs(ns.db.sales) do
		if s.t >= since and (not till or s.t < till) then
			count, items, net = count + 1, items + s.n, net + s.net
			local unit = s.gross / s.n
			local g = index[s.name]
			if g then
				g.n, g.gross, g.net, g.sales = g.n + s.n, g.gross + s.gross, g.net + s.net, g.sales + 1
				g.min, g.max, g.t = min(g.min, unit), max(g.max, unit), max(g.t, s.t)
			else
				g = { name = s.name, n = s.n, gross = s.gross, net = s.net, sales = 1, min = unit, max = unit, t = s.t }
				out[#out + 1] = g
				index[s.name] = g
			end
		end
	end
	table.sort(out, function(a, b)
		if a.net ~= b.net then return a.net > b.net end
		return a.name < b.name
	end)
	return out, count, items, net
end

-- [item name] = quantity sold since `since` (for the Tradeskills tab).
function ns.SoldByName(since)
	local out = {}
	for _, s in ipairs(ns.db.sales) do
		if s.t >= since then out[s.name] = (out[s.name] or 0) + s.n end
	end
	return out
end

---------------------------------------------------------------------------
-- Sales tab
---------------------------------------------------------------------------
local ui = ns.ui
local ROWS, ROW_H, TOP = 26, 18, -78
local ICON_W = 20
local COL = {
	name = { 12 + ICON_W, 128 }, n = { 164, 36 },
	min = { 202, 70 }, avg = { 274, 70 }, max = { 346, 70 }, trend = { 418, 44 }, net = { 464, 90 },
}
local PERIODS = ns.PERIODS
local offset = 0

local S = CreateFrame("Frame", nil, ui.panel)
S:SetAllPoints()
ui.AddTab("sales", "Sales", S, 2)

local periodBtn = ui.Button("", 130, 22, function()
	ns.NextPeriod()
	offset = 0
	ns.RefreshSales()
end, S)
periodBtn:SetPoint("TOPLEFT", 10, -30)

local info = ui.InfoButton(S)
info:SetPoint("TOPRIGHT", -10, -33)
ui.SetInfo(info, table.concat({
	"|cffffd100How it works|r",
	"Sales are read from the \"auction successful\" mails when you open your mailbox, on each character. A mail collected before that (by you or another addon) cannot be counted.",
	"",
	"One line per item. Min / Avg / Max = sale price of one item (Avg is weighted by quantity); for ammo, of 200 (marked /200), as it is crafted. Received = what is left after the AH cut, all sales together (the refunded deposit is not counted).",
	"",
	"Trend = your average sale price of the item vs the period before (today vs yesterday, the last 7 days vs the 7 days before...). \"-\" when you did not sell it in both periods. The total at the bottom compares what you received.",
	"",
	"The button at the top left changes the period. The magnifier searches the AH for the item (at the AH). /kah opens the panel anywhere.",
}, "\n"))

local heads = {}
for col, label in pairs({ name = "Item", n = "Sold", min = "Min", avg = "Avg", max = "Max", trend = "Trend", net = "Received" }) do
	heads[col] = ui.Text(S, "GameFontNormalSmall")
	heads[col]:SetPoint("TOPLEFT", COL[col][1], TOP + 18)
	heads[col]:SetText(label)
end

local rows = {}
for i = 1, ROWS do
	local y = TOP - (i - 1) * ROW_H
	if i % 2 == 0 then
		local t = S:CreateTexture(nil, "BACKGROUND", nil, 1)
		t:SetColorTexture(1, 1, 1, 0.05)
		t:SetPoint("TOPLEFT", 8, y + 3)
		t:SetPoint("TOPRIGHT", -8, y + 3)
		t:SetHeight(ROW_H)
	end
	local row = { search = ui.SearchButton(y, S) }
	for col, c in pairs(COL) do
		local fs = ui.Text(S)
		fs:SetPoint("TOPLEFT", c[1], y)
		fs:SetWidth(c[2])
		row[col] = fs
	end
	rows[i] = row
end

local total = ui.Text(S, "GameFontNormal")
total:SetPoint("BOTTOMLEFT", 12, 10)
local pager = ui.Text(S, "GameFontDisableSmall")
pager:SetPoint("BOTTOMRIGHT", -12, 11)

S:EnableMouseWheel(true)
S:SetScript("OnMouseWheel", function(_, delta)
	offset = offset - delta * 3
	ns.RefreshSales()
end)

local function Price(c) return ns.Money(floor(c + 0.5)) end

function ns.RefreshSales()
	if not S:IsVisible() or not ns.db then return end
	local period = ns.Period()
	local since, before = ns.PeriodStart(period)
	local list, count, items, net = ns.SalesSummary(since)
	local prev, prevNet = {}, nil
	if before then
		local plist, pcount, _, pnet = ns.SalesSummary(before, since)
		for _, g in ipairs(plist) do prev[g.name] = g.gross / g.n end
		if pcount > 0 then prevNet = pnet end
	end
	offset = max(0, min(offset, #list - ROWS))
	periodBtn:SetText(PERIODS[period][1])
	for i, row in ipairs(rows) do
		local g = list[offset + i]
		for col in pairs(COL) do row[col]:SetText("") end
		if g then
			-- Ammo is priced per 200 (its craft size), other items per item.
			local batch = ns.PriceBatch(g.name)
			row.name:SetText(g.name .. (batch > 1 and (" |cff888888/" .. batch .. "|r") or ""))
			row.n:SetText(g.n .. "x")
			row.min:SetText(Price(g.min * batch))
			row.avg:SetText(Price(g.gross / g.n * batch))
			row.max:SetText(Price(g.max * batch))
			local p = prev[g.name]
			row.trend:SetText(p and ui.Pct((g.gross / g.n - p) / p * 100) or "|cff888888-|r")
			row.net:SetText(ns.Money(g.net))
			row.search.id = g.name
			row.search:Show()
		else
			row.search.id = nil
			row.search:Hide()
		end
	end
	if count == 0 then
		rows[1].name:SetText("|cff888888No sales in this period|r")
		total:SetText("Open your mailbox to record sales.")
	else
		local trend = prevNet and prevNet > 0 and ("  " .. ui.Pct((net - prevNet) / prevNet * 100) .. " |cff888888vs before|r") or ""
		total:SetText(("%d item(s) in %d sale(s)   Received: %s"):format(items, count, ns.Money(net)) .. trend)
	end
	pager:SetText(#list > ROWS and ("%d-%d of %d"):format(offset + 1, min(#list, offset + ROWS), #list) or "")
end
S:SetScript("OnShow", function() ns.RefreshSales() end)
S:SetScript("OnHide", function() ui.HideTip(info) end)

-- /kah sales: opens the panel anywhere, on the tab used last, or closes it.
function ns.ToggleSales()
	if ui.panel:IsShown() then ui.panel:Hide() else ns.ShowTab() end
end
