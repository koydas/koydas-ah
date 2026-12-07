-- Koydas - AH: the Unsold tab. One line per item that came back
-- from the AH (auction expired or cancelled), with the deposit lost. The item
-- itself comes back by mail: the deposit is what you lose. Recorded in Mail.lua.
local _, ns = ...

local max, min = math.max, math.min

-- One line per item between `since` and `till` (default: now), biggest loss
-- first, and the totals. lost = nil when no deposit is known.
function ns.UnsoldSummary(since, till)
	local out, index = {}, {}
	local times, items, lost, unknown = 0, 0, 0, 0
	for _, u in ipairs(ns.db.unsold) do
		if u.t >= since and (not till or u.t < till) then
			times, items = times + 1, items + u.n
			if u.deposit then lost = lost + u.deposit else unknown = unknown + 1 end
			local g = index[u.id]
			if not g then
				g = { id = u.id, name = u.name, n = 0, expired = 0, cancelled = 0, lost = 0, unknown = 0, t = 0 }
				out[#out + 1] = g
				index[u.id] = g
			end
			g.n, g.t = g.n + u.n, max(g.t, u.t)
			g[u.how] = g[u.how] + 1
			if u.deposit then g.lost = g.lost + u.deposit else g.unknown = g.unknown + 1 end
		end
	end
	table.sort(out, function(a, b)
		if a.lost ~= b.lost then return a.lost > b.lost end
		if a.n ~= b.n then return a.n > b.n end
		return a.name < b.name
	end)
	return out, times, items, lost, unknown
end

---------------------------------------------------------------------------
-- Unsold tab
---------------------------------------------------------------------------
local ui = ns.ui
local ROWS, ROW_H, TOP = 26, 18, -78
local ICON_W = 20
local COL = {
	name = { 12 + ICON_W, 176 }, n = { 212, 58 }, expired = { 274, 56 },
	cancelled = { 334, 64 }, lost = { 402, 100 }, t = { 504, 50 },
}
local PERIODS = ns.PERIODS
local offset = 0

local U = CreateFrame("Frame", nil, ui.panel)
U:SetAllPoints()
ui.AddTab("unsold", "Unsold", U, 4)

local periodBtn = ui.Button("", 130, 22, function()
	ns.NextPeriod()
	offset = 0
	ns.RefreshUnsold()
end, U)
periodBtn:SetPoint("TOPLEFT", 10, -30)

local info = ui.InfoButton(U)
info:SetPoint("TOPRIGHT", -10, -33)
ui.SetInfo(info, table.concat({
	"|cffffd100How it works|r",
	"An auction that expires, or that you cancel, comes back by mail. The item is yours again, but the deposit paid when you posted it is lost: that is the cost shown here.",
	"",
	"Items are read from the \"auction expired\" and \"auction cancelled\" mails when you open your mailbox. The deposit comes from the auction recorded when you posted it with this addon loaded; \"?\" when it was posted before.",
	"",
	"Returned = quantity that came back. Expired / Cancelled = number of auctions. The magnifier searches the AH for the item.",
}, "\n"))

local heads = {}
for col, label in pairs({
	name = "Item", n = "Returned", expired = "Expired", cancelled = "Cancelled", lost = "Deposit lost", t = "Last",
}) do
	heads[col] = ui.Text(U, "GameFontNormalSmall")
	heads[col]:SetPoint("TOPLEFT", COL[col][1], TOP + 18)
	heads[col]:SetText(label)
end

local rows = {}
for i = 1, ROWS do
	local y = TOP - (i - 1) * ROW_H
	if i % 2 == 0 then
		local t = U:CreateTexture(nil, "BACKGROUND", nil, 1)
		t:SetColorTexture(1, 1, 1, 0.05)
		t:SetPoint("TOPLEFT", 8, y + 3)
		t:SetPoint("TOPRIGHT", -8, y + 3)
		t:SetHeight(ROW_H)
	end
	local row = { search = ui.SearchButton(y, U) }
	for col, c in pairs(COL) do
		local fs = ui.Text(U)
		fs:SetPoint("TOPLEFT", c[1], y)
		fs:SetWidth(c[2])
		row[col] = fs
	end
	rows[i] = row
end

local total = ui.Text(U, "GameFontNormal")
total:SetPoint("BOTTOMLEFT", 12, 10)
local pager = ui.Text(U, "GameFontDisableSmall")
pager:SetPoint("BOTTOMRIGHT", -12, 11)

U:EnableMouseWheel(true)
U:SetScript("OnMouseWheel", function(_, delta)
	offset = offset - delta * 3
	ns.RefreshUnsold()
end)

local function Lost(lost, unknown)
	if unknown > 0 and lost == 0 then return "|cff888888?|r" end
	return "|cffff5050-|r" .. ns.Money(lost) .. (unknown > 0 and " |cff888888+ ?|r" or "")
end

local function Count(n)
	return n > 0 and tostring(n) or "|cff6666660|r"
end

function ns.RefreshUnsold()
	if not U:IsVisible() or not ns.db then return end
	local period = ns.Period()
	local list, times, items, lost, unknown = ns.UnsoldSummary((ns.PeriodStart(period)))
	offset = max(0, min(offset, #list - ROWS))
	periodBtn:SetText(PERIODS[period][1])
	for i, row in ipairs(rows) do
		local g = list[offset + i]
		for col in pairs(COL) do row[col]:SetText("") end
		if g then
			row.name:SetText(ns.ItemName(g.id) or g.name or ("#" .. g.id))
			row.n:SetText(g.n .. "x")
			row.expired:SetText(Count(g.expired))
			row.cancelled:SetText(Count(g.cancelled))
			row.lost:SetText(Lost(g.lost, g.unknown))
			row.t:SetText("|cff888888" .. ns.Age(g.t) .. "|r")
			row.search.id = g.id
			row.search:Show()
		else
			row.search.id = nil
			row.search:Hide()
		end
	end
	if times == 0 then
		rows[1].name:SetText("|cff888888Nothing came back in this period|r")
		total:SetText("Open your mailbox to record expired auctions.")
	else
		total:SetText(("%d item(s) back from %d auction(s)   Deposit lost: %s"):format(items, times, Lost(lost, unknown)))
	end
	pager:SetText(#list > ROWS and ("%d-%d of %d"):format(offset + 1, min(#list, offset + ROWS), #list) or "")
end
U:SetScript("OnShow", function() ns.RefreshUnsold() end)
U:SetScript("OnHide", function() ui.HideTip(info) end)
