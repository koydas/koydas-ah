-- Koydas - AH: the Purchases tab. One line per item bought, with the
-- price paid for one item (min / avg / max), its trend vs the previous period
-- and what you spent. Purchases are recorded in Mail.lua ("auction won" mails).
local _, ns = ...

local max, min, floor, abs = math.max, math.min, math.floor, math.abs

---------------------------------------------------------------------------
-- Totals
---------------------------------------------------------------------------
-- One line per item bought between `since` and `till` (default: now), most
-- spent first, and the totals. Prices are per item: min / max of the
-- purchases, avg = weighted by quantity.
function ns.PurchasesSummary(since, till)
	local out, index = {}, {}
	local count, items, spent = 0, 0, 0
	for _, p in ipairs(ns.db.purchases) do
		if p.t >= since and (not till or p.t < till) then
			count, items, spent = count + 1, items + p.n, spent + p.price
			local unit = p.price / p.n
			local g = index[p.name]
			if g then
				g.n, g.spent, g.buys = g.n + p.n, g.spent + p.price, g.buys + 1
				g.min, g.max, g.t = min(g.min, unit), max(g.max, unit), max(g.t, p.t)
				g.id = g.id or p.id
			else
				g = { id = p.id, name = p.name, n = p.n, spent = p.price, buys = 1, min = unit, max = unit, t = p.t }
				out[#out + 1] = g
				index[p.name] = g
			end
		end
	end
	table.sort(out, function(a, b)
		if a.spent ~= b.spent then return a.spent > b.spent end
		return a.name < b.name
	end)
	return out, count, items, spent
end

---------------------------------------------------------------------------
-- Purchases tab
---------------------------------------------------------------------------
local ui = ns.ui
local ROWS, ROW_H, TOP = 26, 18, -78
local ICON_W = 20
local COL = {
	name = { 12 + ICON_W, 128 }, n = { 164, 36 },
	min = { 202, 70 }, avg = { 274, 70 }, max = { 346, 70 }, trend = { 418, 44 }, spent = { 464, 90 },
}
local PERIODS = ns.PERIODS
local offset = 0

local B = CreateFrame("Frame", nil, ui.panel)
B:SetAllPoints()
ui.AddTab("purchases", "Purchases", B, 3)

local periodBtn = ui.Button("", 130, 22, function()
	ns.NextPeriod()
	offset = 0
	ns.RefreshPurchases()
end, B)
periodBtn:SetPoint("TOPLEFT", 10, -30)

local info = ui.InfoButton(B)
info:SetPoint("TOPRIGHT", -10, -33)
ui.SetInfo(info, table.concat({
	"|cffffd100How it works|r",
	"Purchases are read from the \"auction won\" mails when you open your mailbox, on each character. A mail collected before that (by you or another addon) cannot be counted.",
	"",
	"One line per item. Min / Avg / Max = price paid for one item (Avg is weighted by quantity); for ammo, of 200 (marked /200). Spent = all purchases together.",
	"",
	"Trend = your average purchase price of the item vs the period before (today vs yesterday, the last 7 days vs the 7 days before...): red when you paid more. \"-\" when you did not buy it in both periods. The total at the bottom compares what you spent.",
	"",
	"The button at the top left changes the period. The magnifier searches the AH for the item (at the AH). /kah opens the panel anywhere.",
}, "\n"))

local heads = {}
for col, label in pairs({ name = "Item", n = "Bought", min = "Min", avg = "Avg", max = "Max", trend = "Trend", spent = "Spent" }) do
	heads[col] = ui.Text(B, "GameFontNormalSmall")
	heads[col]:SetPoint("TOPLEFT", COL[col][1], TOP + 18)
	heads[col]:SetText(label)
end

local rows = {}
for i = 1, ROWS do
	local y = TOP - (i - 1) * ROW_H
	if i % 2 == 0 then
		local t = B:CreateTexture(nil, "BACKGROUND", nil, 1)
		t:SetColorTexture(1, 1, 1, 0.05)
		t:SetPoint("TOPLEFT", 8, y + 3)
		t:SetPoint("TOPRIGHT", -8, y + 3)
		t:SetHeight(ROW_H)
	end
	local row = { search = ui.SearchButton(y, B) }
	for col, c in pairs(COL) do
		local fs = ui.Text(B)
		fs:SetPoint("TOPLEFT", c[1], y)
		fs:SetWidth(c[2])
		row[col] = fs
	end
	rows[i] = row
end

local total = ui.Text(B, "GameFontNormal")
total:SetPoint("BOTTOMLEFT", 12, 10)
local pager = ui.Text(B, "GameFontDisableSmall")
pager:SetPoint("BOTTOMRIGHT", -12, 11)

B:EnableMouseWheel(true)
B:SetScript("OnMouseWheel", function(_, delta)
	offset = offset - delta * 3
	ns.RefreshPurchases()
end)

local function Price(c) return ns.Money(floor(c + 0.5)) end

-- Like ui.Pct, but for a cost: up is red, down is green.
local function CostPct(pct)
	if not pct then return "|cff888888-|r" end
	if abs(pct) < 0.5 then return "|cffaaaaaa0%|r" end
	return (pct > 0 and "|cffff5050" or "|cff40ff40") .. ("%+.0f%%"):format(pct) .. "|r"
end

function ns.RefreshPurchases()
	if not B:IsVisible() or not ns.db then return end
	local period = ns.Period()
	local since, before = ns.PeriodStart(period)
	local list, count, items, spent = ns.PurchasesSummary(since)
	local prev, prevSpent = {}, nil
	if before then
		local plist, pcount, _, pspent = ns.PurchasesSummary(before, since)
		for _, g in ipairs(plist) do prev[g.name] = g.spent / g.n end
		if pcount > 0 then prevSpent = pspent end
	end
	offset = max(0, min(offset, #list - ROWS))
	periodBtn:SetText(PERIODS[period][1])
	for i, row in ipairs(rows) do
		local g = list[offset + i]
		for col in pairs(COL) do row[col]:SetText("") end
		if g then
			-- Ammo is priced per 200 (its craft size), other items per item.
			local batch = ns.PriceBatch(g.id or g.name)
			row.name:SetText(g.name .. (batch > 1 and (" |cff888888/" .. batch .. "|r") or ""))
			row.n:SetText(g.n .. "x")
			row.min:SetText(Price(g.min * batch))
			row.avg:SetText(Price(g.spent / g.n * batch))
			row.max:SetText(Price(g.max * batch))
			local p = prev[g.name]
			row.trend:SetText(p and CostPct((g.spent / g.n - p) / p * 100) or "|cff888888-|r")
			row.spent:SetText(ns.Money(g.spent))
			row.search.id = g.id or g.name
			row.search:Show()
		else
			row.search.id = nil
			row.search:Hide()
		end
	end
	if count == 0 then
		rows[1].name:SetText("|cff888888No purchases in this period|r")
		total:SetText("Open your mailbox to record purchases.")
	else
		local trend = prevSpent and prevSpent > 0 and ("  " .. CostPct((spent - prevSpent) / prevSpent * 100) .. " |cff888888vs before|r") or ""
		total:SetText(("%d item(s) in %d purchase(s)   Spent: %s"):format(items, count, ns.Money(spent)) .. trend)
	end
	pager:SetText(#list > ROWS and ("%d-%d of %d"):format(offset + 1, min(#list, offset + ROWS), #list) or "")
end
B:SetScript("OnShow", function() ns.RefreshPurchases() end)
B:SetScript("OnHide", function() ui.HideTip(info) end)
