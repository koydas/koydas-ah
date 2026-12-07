-- Koydas - AH: panel shown beside the auction house, with its
-- tabs: Tradeskills (this file), Sales (Sales.lua), Purchases (Purchases.lua).
--
-- Tradeskills tab. Top: known recipes (filter by name and profession) with profit and ROI per
-- craft. Bottom: the selected recipe for the number of crafts typed in the
-- box: financial summary, then a table of every reagent needed (bags, bank,
-- left to buy, cost) with an AH search button per item.
--
-- Same rule as Koydas: this panel never shows, hides or opens a Blizzard
-- window or tooltip (its tooltip and menu are its own frames), and clicks
-- and hovers run one frame later from our own timer.
local _, ns = ...

local GOLD = { r = 0.88, g = 0.72, b = 0.38 }
local WIDTH, HEIGHT = 560, 626
local ROWS, ROW_H = 9, 18
local REAGENT_ROWS = 8
local REAGENT_H = 16
local FRESH = 10 * 60 -- "Scan tradeskills", "Scan bank" and "Scan bags" skip prices younger than this
local ICON_W = 20      -- room for the search button left of an item line
local SEARCH_ICON = "Interface\\Common\\UI-Searchbox-Icon"
local OTHER_PROF = "Other"
local GetItemCount = GetItemCount or (C_Item and C_Item.GetItemCount)

local function Deferred(fn)
	return function(...)
		local n, args = select("#", ...), { ... }
		C_Timer.After(0, function() fn(unpack(args, 1, n)) end)
	end
end

local function Backdrop(f, r, g, b, a)
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetColorTexture(r, g, b, a)
	bg:SetAllPoints()
	for _, spec in ipairs({
		{ "TOPLEFT", "TOPRIGHT", false }, { "BOTTOMLEFT", "BOTTOMRIGHT", false },
		{ "TOPLEFT", "BOTTOMLEFT", true }, { "TOPRIGHT", "BOTTOMRIGHT", true },
	}) do
		local t = f:CreateTexture(nil, "BORDER")
		t:SetColorTexture(GOLD.r, GOLD.g, GOLD.b, 0.8)
		t:SetPoint(spec[1])
		t:SetPoint(spec[2])
		if spec[3] then t:SetWidth(1) else t:SetHeight(1) end
	end
end

local Panel = CreateFrame("Frame", "KoydasAHPanel", UIParent)
Panel:SetSize(WIDTH, HEIGHT)
-- Same layer as the bags and the AH (MEDIUM), and "toplevel" like them:
-- whichever window you click comes to the front.
Panel:SetFrameStrata("MEDIUM")
Panel:SetToplevel(true)
Panel:SetClampedToScreen(true)
Panel:EnableMouse(true)
Panel:Hide()
Backdrop(Panel, 0.06, 0.06, 0.07, 1) -- opaque
-- Escape closes the panel (instead of opening the game menu) while it is open.
-- The game itself hides the frames of this list; only our own frame is in it.
table.insert(UISpecialFrames, "KoydasAHPanel")

-- Gamepad: B (PAD2, "cancel") closes the panel too. Every button still goes
-- on to the game (propagation on), so nothing else changes on the gamepad.
-- Propagation can't be set in combat: it is set once, out of combat.
local CANCEL_BUTTON = "PAD2"
if Panel.EnableGamePadButton then
	local function AllowGamePad()
		Panel:SetPropagateKeyboardInput(true)
		Panel:EnableGamePadButton(true)
	end
	if InCombatLockdown() then
		local wait = CreateFrame("Frame")
		wait:RegisterEvent("PLAYER_REGEN_ENABLED")
		wait:SetScript("OnEvent", function(self)
			self:UnregisterAllEvents()
			AllowGamePad()
		end)
	else
		AllowGamePad()
	end
	Panel:SetScript("OnGamePadButtonDown", function(_, button)
		if button == CANCEL_BUTTON then C_Timer.After(0, function() Panel:Hide() end) end
	end)
end

-- Content of the Tradeskills tab.
local P = CreateFrame("Frame", nil, Panel)
P:SetAllPoints()

local function Text(parent, template)
	local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(false)
	return fs
end

local function Separator(y)
	local t = P:CreateTexture(nil, "ARTWORK")
	t:SetColorTexture(GOLD.r, GOLD.g, GOLD.b, 0.35)
	t:SetPoint("TOPLEFT", 8, y)
	t:SetPoint("TOPRIGHT", -8, y)
	t:SetHeight(1)
end

-- Shading behind every other row, across the panel.
local function Stripe(y, h)
	local t = P:CreateTexture(nil, "BACKGROUND", nil, 1)
	t:SetColorTexture(1, 1, 1, 0.05)
	t:SetPoint("TOPLEFT", 8, y)
	t:SetPoint("TOPRIGHT", -8, y)
	t:SetHeight(h)
	return t
end

local function Button(label, w, h, onClick, parent)
	local b = CreateFrame("Button", nil, parent or P, "UIPanelButtonTemplate")
	b:SetSize(w, h)
	b:SetText(label)
	b:SetScript("OnClick", Deferred(onClick))
	return b
end

---------------------------------------------------------------------------
-- Own tooltip
---------------------------------------------------------------------------
local tip = CreateFrame("Frame", nil, UIParent)
tip:SetFrameStrata("TOOLTIP")
tip:SetClampedToScreen(true)
tip:Hide()
Backdrop(tip, 0.03, 0.03, 0.04, 0.97)
tip.text = Text(tip)
tip.text:SetPoint("TOPLEFT", 8, -7)
tip.text:SetWidth(270)
tip.text:SetWordWrap(true)
tip.text:SetJustifyV("TOP")

local tipOwner
local function ShowTip(owner)
	if not owner.tipText or owner.tipText == "" or not owner:IsMouseOver() then return end
	tipOwner = owner
	tip.text:SetText(owner.tipText)
	tip:SetSize(286, tip.text:GetStringHeight() + 14)
	tip:ClearAllPoints()
	tip:SetPoint("BOTTOMLEFT", owner, "TOPRIGHT", 4, 2)
	tip:Show()
end
local function HideTip(owner)
	if tipOwner == owner then tip:Hide() tipOwner = nil end
end

-- Small "(?)" button whose tooltip holds the long explanations.
local function InfoButton(parent)
	local b = CreateFrame("Button", nil, parent or P)
	b:SetSize(22, 16)
	b.text = Text(b, "GameFontNormalSmall")
	b.text:SetPoint("CENTER")
	b.text:SetText("(?)")
	b:SetScript("OnEnter", Deferred(ShowTip))
	b:SetScript("OnLeave", Deferred(HideTip))
	return b
end

local function SetInfo(b, text, warn)
	b.tipText = text
	if warn then b.text:SetTextColor(1, 0.55, 0.2) else b.text:SetTextColor(0.6, 0.6, 0.6) end
	if tipOwner == b and tip:IsShown() then ShowTip(b) end
end

-- Shared with the Sales tab (Sales.lua).
ns.ui = {
	Backdrop = Backdrop, Text = Text, Button = Button, Deferred = Deferred,
	InfoButton = InfoButton, SetInfo = SetInfo, ShowTip = ShowTip, HideTip = HideTip,
}

-- Small magnifier button: searches the AH for the item in `self.id`.
local function SearchButton(y, parent)
	local b = CreateFrame("Button", nil, parent or P)
	b:SetSize(14, 14)
	b:SetPoint("TOPLEFT", 10, y + 1)
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(SEARCH_ICON)
	icon:SetAllPoints()
	icon:SetVertexColor(GOLD.r, GOLD.g, GOLD.b)
	b.icon = icon
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetColorTexture(1, 1, 1, 0.15)
	hl:SetPoint("TOPLEFT", -2, 2)
	hl:SetPoint("BOTTOMRIGHT", 2, -2)
	b:SetScript("OnEnter", function(self) self.icon:SetVertexColor(1, 1, 1) end)
	b:SetScript("OnLeave", function(self) self.icon:SetVertexColor(GOLD.r, GOLD.g, GOLD.b) end)
	b:SetScript("OnClick", Deferred(function(self)
		if self.id then ns.SearchAH(self.id) end
	end))
	b:Hide()
	return b
end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------
local tabs = {}
local DEFAULT_TAB = "overview" -- the tab the panel opens on the first time

local function SelectTab(key)
	if not tabs[key] then key = tabs[DEFAULT_TAB] and DEFAULT_TAB or "trade" end
	if ns.db then ns.db.tab = key end
	for k, t in pairs(tabs) do
		local on = k == key
		t.button.line:SetShown(on)
		t.button.text:SetTextColor(on and 1 or 0.6, on and 0.82 or 0.6, on and 0 or 0.6)
		t.frame:SetShown(on)
	end
end

-- pos: place of the tab in the tab bar, from the left (1 = first).
local function AddTab(key, label, frame, pos)
	local b = CreateFrame("Button", nil, Panel)
	b:SetSize(100, 20)
	b:SetPoint("TOPLEFT", 8 + (pos - 1) * 104, -5)
	b.text = Text(b, "GameFontNormal")
	b.text:SetPoint("CENTER")
	b.text:SetText(label)
	b.line = b:CreateTexture(nil, "ARTWORK")
	b.line:SetColorTexture(GOLD.r, GOLD.g, GOLD.b, 1)
	b.line:SetPoint("BOTTOMLEFT", 6, 0)
	b.line:SetPoint("BOTTOMRIGHT", -6, 0)
	b.line:SetHeight(2)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetColorTexture(1, 1, 1, 0.08)
	hl:SetAllPoints()
	b:SetScript("OnClick", Deferred(function() SelectTab(key) end))
	tabs[key] = { button = b, frame = frame }
	frame:Hide()
end
AddTab("trade", "Tradeskills", P, 5)

-- The panel opens on the tab used last (saved in ns.db.tab, kept between
-- sessions), the default tab the first time, or the tab ns.ShowTab asked for.
local openOn
Panel:SetScript("OnShow", function()
	Panel:Raise() -- opens in front, like any window
	SelectTab(openOn or (ns.db and ns.db.tab) or DEFAULT_TAB)
	openOn = nil
end)

ns.ui.panel, ns.ui.AddTab, ns.ui.SearchButton = Panel, AddTab, SearchButton
ns.ui.SelectTab = SelectTab
function ns.ui.ActiveTab() return ns.db and tabs[ns.db.tab or ""] and ns.db.tab or "trade" end

local close = CreateFrame("Button", nil, Panel)
close:SetSize(18, 18)
close:SetPoint("TOPRIGHT", -5, -5)
close.text = Text(close, "GameFontNormal")
close.text:SetPoint("CENTER")
close.text:SetText("x")
close:SetScript("OnEnter", function(b) b.text:SetTextColor(1, 1, 1) end)
close:SetScript("OnLeave", function(b) b.text:SetTextColor(1, 0.82, 0) end)
close:SetScript("OnClick", Deferred(function() Panel:Hide() end))


---------------------------------------------------------------------------
-- Filters: name + profession
---------------------------------------------------------------------------
local PROF_W = 160
local search = CreateFrame("EditBox", nil, P, "InputBoxTemplate")
search:SetSize(WIDTH - 40 - PROF_W, 20)
search:SetPoint("TOPLEFT", 16, -30)
search:SetAutoFocus(false)
search:SetMaxLetters(40)
local searchHint = Text(search, "GameFontDisable")
searchHint:SetPoint("LEFT", 2, 0)
searchHint:SetText("Filter recipes…")
search:SetScript("OnEscapePressed", search.ClearFocus)
search:SetScript("OnEnterPressed", search.ClearFocus)

local profBtn = Button("", PROF_W, 22, function() end)
profBtn:SetPoint("TOPRIGHT", -10, -29)

local menu = CreateFrame("Frame", nil, P)
menu:SetFrameStrata("DIALOG")
menu:SetWidth(PROF_W)
menu:SetPoint("TOPRIGHT", profBtn, "BOTTOMRIGHT", 0, -2)
menu:EnableMouse(true)
menu:Hide()
Backdrop(menu, 0.04, 0.04, 0.05, 1)
menu.items = {}

local offset = 0

local function Professions()
	local set, out = {}, {}
	for _, r in pairs(ns.db.recipes) do
		for _, p in ipairs(ns.RecipeProfs(r)) do set[p] = true end
	end
	for prof in pairs(set) do out[#out + 1] = prof end
	table.sort(out)
	return out
end

local function OpenMenu()
	if menu:IsShown() then menu:Hide() return end
	local choices = { false } -- false = all professions
	for _, prof in ipairs(Professions()) do choices[#choices + 1] = prof end
	for i, value in ipairs(choices) do
		local b = menu.items[i]
		if not b then
			b = CreateFrame("Button", nil, menu)
			b:SetHeight(18)
			b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 18)
			b:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * 18)
			local hl = b:CreateTexture(nil, "HIGHLIGHT")
			hl:SetColorTexture(1, 1, 1, 0.1)
			hl:SetAllPoints()
			b.text = Text(b)
			b.text:SetPoint("LEFT", 6, 0)
			b:SetScript("OnClick", Deferred(function(self)
				ns.db.profFilter = self.value or nil
				offset = 0
				menu:Hide()
				ns.RefreshUI()
			end))
			menu.items[i] = b
		end
		b.value = value
		local active = (ns.db.profFilter or false) == value
		b.text:SetText((active and "|cffffd100" or "") .. (value or "All professions") .. (active and "|r" or ""))
		b:Show()
	end
	for i = #choices + 1, #menu.items do menu.items[i]:Hide() end
	menu:SetHeight(#choices * 18 + 8)
	menu:Show()
end
profBtn:SetScript("OnClick", Deferred(OpenMenu))

---------------------------------------------------------------------------
-- Recipe list: Recipe | Profit | ROI | Trend
---------------------------------------------------------------------------
local LIST_COL = { name = 12, sold = 256, profit = 312, roi = 428, trend = 488 }
local function ListHeader(x, label)
	local h = Text(P, "GameFontNormalSmall")
	h:SetPoint("TOPLEFT", x, -60)
	h:SetText(label)
end
ListHeader(LIST_COL.name, "Recipe")
ListHeader(LIST_COL.sold, "Sold 30d")
ListHeader(LIST_COL.profit, "Profit per craft")
ListHeader(LIST_COL.roi, "ROI")
ListHeader(LIST_COL.trend, "Trend")

local LIST_TOP = -76
local rows, list, selected = {}, {}, nil
local quantities = {} -- [productID] = crafts typed for that recipe (this session)
local SelectRecipe

for i = 1, ROWS do
	local row = CreateFrame("Button", nil, P)
	row:SetHeight(ROW_H)
	row:SetPoint("TOPLEFT", 8, LIST_TOP - (i - 1) * ROW_H)
	row:SetPoint("TOPRIGHT", -8, LIST_TOP - (i - 1) * ROW_H)
	if i % 2 == 0 then
		local alt = row:CreateTexture(nil, "BACKGROUND", nil, 1)
		alt:SetColorTexture(1, 1, 1, 0.05)
		alt:SetAllPoints()
	end
	local hl = row:CreateTexture(nil, "HIGHLIGHT")
	hl:SetColorTexture(1, 1, 1, 0.08)
	hl:SetAllPoints()
	row.sel = row:CreateTexture(nil, "BACKGROUND", nil, 2)
	row.sel:SetColorTexture(GOLD.r, GOLD.g, GOLD.b, 0.25)
	row.sel:SetAllPoints()
	row.name = Text(row)
	row.name:SetPoint("LEFT", LIST_COL.name - 8, 0)
	row.name:SetWidth(LIST_COL.sold - LIST_COL.name - 10)
	row.sold = Text(row)
	row.sold:SetPoint("LEFT", LIST_COL.sold - 8, 0)
	row.sold:SetWidth(LIST_COL.profit - LIST_COL.sold - 6)
	row.profit = Text(row)
	row.profit:SetPoint("LEFT", LIST_COL.profit - 8, 0)
	row.profit:SetWidth(LIST_COL.roi - LIST_COL.profit - 6)
	row.roi = Text(row)
	row.roi:SetPoint("LEFT", LIST_COL.roi - 8, 0)
	row.roi:SetWidth(LIST_COL.trend - LIST_COL.roi - 6)
	row.trend = Text(row)
	row.trend:SetPoint("LEFT", LIST_COL.trend - 8, 0)
	row.trend:SetWidth(WIDTH - LIST_COL.trend - 12)
	row:SetScript("OnClick", Deferred(function(self)
		if self.id then SelectRecipe(self.id) end
	end))
	rows[i] = row
end

local pager = Text(P, "GameFontDisableSmall")
pager:SetPoint("TOP", 0, LIST_TOP - ROWS * ROW_H - 4)
pager:SetJustifyH("CENTER")

local function PageButton(label, delta, point, x)
	local b = Button(label, 26, 18, function()
		offset = math.max(0, math.min(offset + delta * ROWS, math.max(0, #list - ROWS)))
		ns.RefreshUI()
	end)
	b:SetPoint(point, pager, point == "RIGHT" and "LEFT" or "RIGHT", x, 0)
	return b
end
local prevBtn = PageButton("<", -1, "RIGHT", -8)
local nextBtn = PageButton(">", 1, "LEFT", 8)

P:EnableMouseWheel(true)
P:SetScript("OnMouseWheel", function(_, delta)
	offset = math.max(0, math.min(offset - delta * 3, math.max(0, #list - ROWS)))
	ns.RefreshUI()
end)

---------------------------------------------------------------------------
-- Detail
---------------------------------------------------------------------------
local DETAIL_TOP = LIST_TOP - ROWS * ROW_H - 26
Separator(DETAIL_TOP + 4)

-- Reagent table columns (x from the panel's left edge, width). Every cell is
-- left-aligned so quantities and prices line up from row to row.
local COL = {
	name = { 12 + ICON_W, 190 },
	need = { 226, 40 },
	bags = { 268, 36 },
	bank = { 306, 38 },
	buy  = { 348, 40 },
	cost = { 392, 100 },
	src  = { 496, 56 },
}

local function Cell(col, y, template, width)
	local fs = Text(P, template)
	fs:SetPoint("TOPLEFT", COL[col][1], y)
	fs:SetWidth(width or COL[col][2])
	return fs
end

local function Label(y, width, template)
	local l = Text(P, template)
	l:SetPoint("TOPLEFT", 12, y)
	l:SetWidth(width)
	return l
end

-- Name line.
local dSearch = SearchButton(DETAIL_TOP - 4)
local dName = Text(P, "GameFontNormal")
dName:SetPoint("TOPLEFT", 12 + ICON_W, DETAIL_TOP - 4)
dName:SetPoint("TOPRIGHT", -36, DETAIL_TOP - 4)
local dInfo = InfoButton()
dInfo:SetPoint("TOPRIGHT", -10, DETAIL_TOP - 3)

-- Sale price of one item, in the Cost column; age / listings after the label.
local SELL_Y = DETAIL_TOP - 24
local dSellL = Label(SELL_Y, COL.cost[1] - 18)
local dSellEach = Cell("cost", SELL_Y)

-- Quantity.
local QTY_Y = DETAIL_TOP - 44
local qtyLabel = Text(P, "GameFontNormalSmall")
qtyLabel:SetPoint("TOPLEFT", 12, QTY_Y - 3)
qtyLabel:SetText("Crafts:")
local qtyBox = CreateFrame("EditBox", nil, P, "InputBoxTemplate")
qtyBox:SetSize(46, 18)
qtyBox:SetPoint("LEFT", qtyLabel, "RIGHT", 10, 0)
qtyBox:SetAutoFocus(false)
qtyBox:SetNumeric(true)
qtyBox:SetMaxLetters(4)
qtyBox:SetJustifyH("CENTER")
qtyBox:SetScript("OnEscapePressed", qtyBox.ClearFocus)
qtyBox:SetScript("OnEnterPressed", qtyBox.ClearFocus)
local qtyMade = Text(P, "GameFontDisableSmall")
qtyMade:SetPoint("LEFT", qtyBox, "RIGHT", 8, 0)

-- Financial summary, right under the recipe: label, value in the Cost
-- column, extra (ROI, "incomplete") in the Source column.
local SUM_Y = DETAIL_TOP - 66
local SUM_H = 16
local summary = {}
for i, key in ipairs({ "net", "cost", "spend", "profit" }) do
	local y = SUM_Y - (i - 1) * SUM_H
	local template = key == "profit" and "GameFontNormal" or nil
	if i % 2 == 0 then Stripe(y + 2, SUM_H) end
	summary[key] = {
		l = Label(y, COL.cost[1] - 18, template),
		v = Cell("cost", y, template),
		x = Cell("src", y, template),
	}
end

-- Reagent table.
local REAG_TOP = SUM_Y - 4 * SUM_H - 10
Separator(REAG_TOP + 5)
local headers = {}
for col, label in pairs({
	name = "Reagent", need = "Need", bags = "Bags", bank = "Bank",
	buy = "Buy", cost = "Cost", src = "Source",
}) do
	local h = Cell(col, REAG_TOP, "GameFontNormalSmall")
	h:SetText(label)
	headers[#headers + 1] = h
end

local CELLS = { "name", "need", "bags", "bank", "buy", "cost", "src" }
local reagentLines = {}
for i = 1, REAGENT_ROWS do
	local y = REAG_TOP - i * REAGENT_H
	local w = { search = SearchButton(y) }
	if i % 2 == 0 then Stripe(y + 2, REAGENT_H) end
	for _, col in ipairs(CELLS) do w[col] = Cell(col, y) end
	reagentLines[i] = w
end

---------------------------------------------------------------------------
-- Footer: scan buttons (top row: recipes; bottom row: bags, bank, whole AH)
-- + status
---------------------------------------------------------------------------
local scanOne = Button("Scan recipe", 110, 22, function()
	if ns.scan.state ~= "idle" then ns.StopScan() return end
	if selected then ns.StartScan(ns.ItemsForRecipe(selected)) end
end)
scanOne:SetPoint("BOTTOMLEFT", 10, 52)

-- Scans every recipe of one profession (nil = all), skipping fresh prices.
local function ScanRecipes(prof)
	if ns.scan.state ~= "idle" then ns.StopScan() return end
	local ids, seen = {}, {}
	for productID, r in pairs(ns.db.recipes) do
		if ns.RecipeInProf(r, prof) then ns.ItemsForRecipe(productID, ids, seen) end
	end
	ns.StartScan(ids, FRESH)
end

-- Scans the profession picked in the filter menu.
local scanProf = Button("", 140, 22, function()
	if ns.db.profFilter or ns.scan.state ~= "idle" then ScanRecipes(ns.db.profFilter) end
end)
scanProf:SetPoint("LEFT", scanOne, "RIGHT", 6, 0)

local scanSkills = Button("Scan tradeskills", 120, 22, function() ScanRecipes(nil) end)
scanSkills:SetPoint("LEFT", scanProf, "RIGHT", 6, 0)

-- Scans every tradable item of this character's bank (last bank snapshot).
local scanBank = Button("Scan bank", 90, 22, function()
	if ns.scan.state ~= "idle" then ns.StopScan() return end
	if not ns.HasBankSnapshot() then ns.Print("Open your bank once on this character first.") return end
	local ids = ns.BankItems()
	if #ids == 0 then ns.Print("Your bank has nothing to sell at the AH.") return end
	ns.StartScan(ids, FRESH)
end)
scanBank:SetPoint("BOTTOMLEFT", 10, 26)

-- Scans every tradable item in the bags (read live).
local scanBags = Button("Scan bags", 90, 22, function()
	if ns.scan.state ~= "idle" then ns.StopScan() return end
	local ids = ns.BagItems()
	if #ids == 0 then ns.Print("Your bags have nothing to sell at the AH.") return end
	ns.StartScan(ids, FRESH)
end)
scanBags:SetPoint("LEFT", scanBank, "RIGHT", 6, 0)

-- Scans every auction of the AH in one query (allowed once every 15 minutes).
local scanAll = Button("Scan all", 90, 22, function()
	if ns.scan.state ~= "idle" then ns.StopScan() return end
	ns.StartFullScan()
end)
scanAll:SetPoint("LEFT", scanBags, "RIGHT", 6, 0)

local helpBtn = InfoButton()
helpBtn:SetPoint("BOTTOMRIGHT", -10, 56)
SetInfo(helpBtn, table.concat({
	"|cffffd100How it works|r",
	"Recipes are recorded when you open a profession window. Common trade supplies (thread, dye, flux, vials, salt, spices...) are priced at the vendor; the exact price is recorded when you open a merchant that sells them (Vendor* = usual price, not recorded yet). Vendor items are not scanned at the AH. Bank counts are recorded each time you open your bank, per character.",
	"",
	"\"Scan recipe\" looks up the AH price of the item and its reagents. \"Scan <profession>\" does it for every recipe of the profession picked in the filter at the top right, \"Scan tradeskills\" for every recipe, \"Scan bank\" for every item of your bank that is not soulbound (as of the last time you opened it) and \"Scan bags\" for every item of your bags that is not soulbound; these skip prices scanned in the last 10 minutes.",
	"",
	"\"Scan all\" reads every auction of the AH in one go and prices every item listed. The AH allows it once every 15 minutes; it can take a minute. Items with no auction keep their old price. Prices are saved between sessions.",
	"",
	"The magnifier runs an AH search for that item; its auctions show in the AH's Browse tab.",
	"",
	"Prices are also updated without a scan every time the AH shows results: your searches, the magnifier, the search when you put an item up for sale.",
	"",
	"Profit = what you get after the AH cut, minus every reagent at market value (even the ones you already have). ROI = profit / reagent cost.",
	"Trend = the item's latest AH price vs its average over the last 7 days of scans (green: it sells for more than usual). Every scan is kept in the price history, one entry per hour at most.",
	"A reagent you can craft for less than its AH price is counted at its craft cost (Source: Craft).",
	"",
	"/kah cut 15 for the neutral AH (default 5).",
}, "\n"))

local cutText = Text(P, "GameFontDisableSmall")
cutText:SetPoint("BOTTOMRIGHT", -12, 9) -- on the status line: the buttons need the room
cutText:SetJustifyH("RIGHT")

local status = Text(P, "GameFontHighlightSmall")
status:SetPoint("BOTTOMLEFT", 12, 9)
status:SetPoint("RIGHT", cutText, "LEFT", -8, 0)

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------
local SRC = {
	ah = "|cff9ad0ffAH|r",
	vendor = "|cffb0e090Vendor|r",
	vendorEst = "|cffb0e090Vendor*|r",
	craft = "|cffe0b860Craft|r",
	none = "|cffff7070none|r",
	unknown = "|cff888888?|r",
}

local function SignedMoney(c)
	if not c then return "|cff888888?|r" end
	return (c >= 0 and "|cff40ff40+|r" or "|cffff5050-|r") .. ns.Money(math.abs(c))
end

local function ROI(profit, cost)
	if not profit or not cost or cost <= 0 then return "|cff888888-|r" end
	local pct = profit / cost * 100
	return (pct >= 0 and "|cff40ff40" or "|cffff5050") .. ("%+.0f%%"):format(pct) .. "|r"
end

-- Sale price trend of an item: "+12%" (green: selling for more), "-5%".
-- "+12%" in green, "-5%" in red, "0%" in grey, "-" when unknown.
local function Pct(pct)
	if not pct then return "|cff888888-|r" end
	if math.abs(pct) < 0.5 then return "|cffaaaaaa0%|r" end
	return (pct > 0 and "|cff40ff40" or "|cffff5050") .. ("%+.0f%%"):format(pct) .. "|r"
end
ns.ui.Pct = Pct

local function Trend(id)
	return Pct(ns.Trend(id))
end

local function Qty(n, color)
	return (color or "") .. n .. "x" .. (color and "|r" or "")
end

local function Crafts()
	return math.max(1, tonumber(qtyBox:GetText()) or 1)
end

local function BuildList()
	wipe(list)
	local filter = (search:GetText() or ""):lower()
	local prof = ns.db.profFilter
	for id, r in pairs(ns.db.recipes) do
		local name = ns.ItemName(id) or r.name or ("#" .. id)
		if ns.RecipeInProf(r, prof)
			and (filter == "" or name:lower():find(filter, 1, true)) then
			list[#list + 1] = { id = id, name = name, e = ns.Evaluate(id) }
		end
	end
	table.sort(list, function(a, b)
		local pa, pb = a.e and a.e.profit, b.e and b.e.profit
		if pa and pb and pa ~= pb then return pa > pb end
		if (pa ~= nil) ~= (pb ~= nil) then return pa ~= nil end
		return a.name < b.name
	end)
	offset = math.max(0, math.min(offset, math.max(0, #list - ROWS)))
end

local function ShowDetail(e)
	local r = e.recipe
	local n = Crafts()
	quantities[e.id] = n
	local made = r.made * n

	dName:SetText((ns.ItemName(e.id) or r.name or "?") .. " |cff888888- " .. table.concat(ns.RecipeProfs(r), ", ") .. "|r")
	dSearch.id = e.id
	dSearch:Show()

	-- Ammo is priced per 200 (its craft size), other items per item.
	local batch = ns.PriceBatch(e.id)
	local per = batch == 1 and "1 item" or (batch .. " items")
	if e.sell then
		local q = e.sellQ and e.sellQ > 0 and (", %d listed"):format(e.sellQ) or ""
		local trend = ns.Trend(e.id) and ("|r  " .. Trend(e.id) .. " |cff888888vs 7 days") or ""
		dSellL:SetText("AH sale price (" .. per .. ")  |cff888888" .. ns.Age(e.sellT) .. q .. trend .. "|r")
		dSellEach:SetText(ns.Money(e.sell * batch))
	else
		dSellL:SetText("AH sale price (" .. per .. ")  |cff888888" .. (e.scanned and "no auctions" or "not scanned") .. "|r")
		dSellEach:SetText(e.scanned and "|cffff7070none|r" or "|cff888888?|r")
	end
	qtyMade:SetText(("makes %gx"):format(made))

	-- Reagents for n crafts.
	local lines = {}
	local market, spend, spendKnown = 0, 0, true
	local atVendor, estimated = {}, false
	for i, base in ipairs(e.cost.lines) do
		local need = base.n * n
		local have = GetItemCount(base.id) or 0
		local bank = ns.BankCount(base.id)
		local toBuy = math.max(0, need - have - bank)
		local ln = {
			id = base.id, src = base.src, unit = base.unit, need = need, have = have, bank = bank, toBuy = toBuy,
			buyCost = base.unit and toBuy * base.unit,
		}
		lines[i] = ln
		if base.unit then market = market + base.unit * need end
		if toBuy > 0 then
			if ln.buyCost then spend = spend + ln.buyCost else spendKnown = false end
			if base.src == "vendor" or base.src == "vendorEst" then
				atVendor[#atVendor + 1] = ns.ItemName(base.id) or ("#" .. base.id)
				if base.src == "vendorEst" then estimated = true end
			end
		end
	end

	-- Summary.
	local incomplete = "|cffff7070incomplete|r"
	local profit = (e.net and e.cost.complete) and (e.net * n - market) or nil
	summary.net.l:SetText(("You get (after %g%% AH cut)"):format(ns.db.cut))
	summary.net.v:SetText(e.net and ns.Money(e.net * n) or "|cff888888?|r")
	summary.net.x:SetText("")
	summary.cost.l:SetText(("Reagent cost (market value, %dx craft)"):format(n))
	summary.cost.v:SetText(e.cost.complete and ns.Money(market) or (">= " .. ns.Money(market)))
	summary.cost.x:SetText(e.cost.complete and "" or incomplete)
	summary.spend.l:SetText("Gold to spend (not in bags or bank)")
	summary.spend.v:SetText(spendKnown and ns.Money(spend) or (">= " .. ns.Money(spend)))
	summary.spend.x:SetText(spendKnown and "" or incomplete)
	summary.profit.l:SetText("Estimated profit / ROI")
	summary.profit.v:SetText(SignedMoney(profit))
	summary.profit.x:SetText(ROI(profit, e.cost.complete and market))

	-- Table.
	local bankKnown = ns.HasBankSnapshot()
	for i, w in ipairs(reagentLines) do
		local ln = lines[i]
		for _, col in ipairs(CELLS) do w[col]:SetText("") end
		if ln and not (i == REAGENT_ROWS and #lines > REAGENT_ROWS) then
			w.name:SetText(ns.ItemName(ln.id) or ("#" .. ln.id))
			w.need:SetText(Qty(ln.need))
			w.bags:SetText(ln.have > 0 and ln.have or "|cff6666660|r")
			w.bank:SetText(not bankKnown and "|cff888888?|r" or (ln.bank > 0 and ln.bank or "|cff6666660|r"))
			if ln.toBuy > 0 then
				w.buy:SetText(Qty(ln.toBuy, "|cffffd100"))
				w.cost:SetText(ns.Money(ln.buyCost))
			else
				w.buy:SetText(Qty(0, "|cff40ff40"))
				w.cost:SetText(ln.have >= ln.need and "|cff40ff40have all|r" or "|cff9ad0fffrom bank|r")
			end
			w.src:SetText(SRC[ln.src] or "")
			w.search.id = ln.id
			w.search:Show()
		else
			if ln then w.name:SetText(("... and %d more"):format(#lines - REAGENT_ROWS + 1)) end
			w.search.id = nil
			w.search:Hide()
		end
	end

	-- Explanations go in the (?) tooltip, orange when something needs attention.
	local notes, warn = {}, false
	if not e.cost.complete then
		notes[#notes + 1] = "A reagent has no price: scan the recipe, or visit the vendor that sells it."
		warn = true
	end
	if not e.scanned then
		notes[#notes + 1] = "Not scanned yet: click \"Scan recipe\" to get current prices."
		warn = true
	elseif not e.sell then
		local vendor = (e.vendorSell and e.vendorSell > 0) and (" Vendor sell value: " .. ns.Money(e.vendorSell * made) .. ".") or ""
		notes[#notes + 1] = "No auctions for this item, so its sale price is unknown." .. vendor
		warn = true
	end
	if #atVendor > 0 then
		notes[#notes + 1] = "|cffb0e090Buy at a vendor (cheaper than the AH):|r " .. table.concat(atVendor, ", ") .. "."
	end
	if estimated then
		notes[#notes + 1] = "Vendor* = usual vendor price. Open a merchant that sells it to record the exact price."
	end
	if not bankKnown then notes[#notes + 1] = "Open your bank once on this character so bank counts are known." end
	if r.made ~= 1 then notes[#notes + 1] = ("This recipe makes %gx per craft on average."):format(r.made) end
	notes[#notes + 1] = "Profit counts every reagent at market value, even the ones you already have. ROI = profit / reagent cost."
	SetInfo(dInfo, table.concat(notes, "\n\n"), warn)
end

local function ClearDetail(msg, note)
	dName:SetText(msg or "")
	dSearch.id = nil
	dSearch:Hide()
	SetInfo(dInfo, note, false)
	dInfo:SetShown(note ~= nil)
	for _, fs in ipairs({ dSellL, dSellEach, qtyMade }) do fs:SetText("") end
	for _, s in pairs(summary) do s.l:SetText("") s.v:SetText("") s.x:SetText("") end
	for _, w in ipairs(reagentLines) do
		for _, col in ipairs(CELLS) do w[col]:SetText("") end
		w.search.id = nil
		w.search:Hide()
	end
	for _, h in ipairs(headers) do h:Hide() end
	qtyLabel:Hide()
	qtyBox:Hide()
end

function SelectRecipe(id)
	selected = id
	qtyBox:SetText(tostring(quantities[id] or 1))
	ns.RefreshUI()
end

function ns.RefreshUI()
	if not P:IsVisible() or not ns.db then return end
	searchHint:SetShown(search:GetText() == "" and not search:HasFocus())
	local prof = ns.db.profFilter
	if prof then
		local known = false
		for _, r in pairs(ns.db.recipes) do
			if ns.RecipeInProf(r, prof) then known = true break end
		end
		if not known then ns.db.profFilter, prof = nil, nil end
	end
	profBtn:SetText((prof or "All professions") .. " v")
	BuildList()

	local inList = false
	for _, item in ipairs(list) do
		if item.id == selected then inList = true break end
	end
	if not inList then
		selected = list[1] and list[1].id
		qtyBox:SetText(tostring(selected and quantities[selected] or 1))
	end
	local sold = ns.SoldByName and ns.SoldByName(time() - 30 * 86400) or {}
	for i, row in ipairs(rows) do
		local item = list[offset + i]
		if item then
			local e = item.e
			row.id = item.id
			row.name:SetText(item.name)
			local n = sold[item.name]
			row.sold:SetText(n and (n .. "x") or "|cff666666-|r")
			row.profit:SetText(SignedMoney(e and e.profit))
			row.roi:SetText(ROI(e and e.profit, e and e.cost.complete and e.cost.total))
			row.trend:SetText(Trend(item.id))
			row.sel:SetShown(item.id == selected)
			row:Show()
		else
			row.id = nil
			row:Hide()
		end
	end
	local pages = math.max(1, math.ceil(#list / ROWS))
	pager:SetText(("%d recipe(s) - page %d/%d"):format(#list, math.floor(offset / ROWS) + 1, pages))
	prevBtn:SetEnabled(offset > 0)
	nextBtn:SetEnabled(offset + ROWS < #list)

	if next(ns.db.recipes) == nil then
		ClearDetail("No known recipes.", "Open your profession window (Engineering, Blacksmithing...) once so the addon can record your recipes, then come back here.")
	elseif selected then
		for _, h in ipairs(headers) do h:Show() end
		qtyLabel:Show()
		qtyBox:Show()
		dInfo:Show()
		ShowDetail(ns.Evaluate(selected))
	else
		ClearDetail("No recipe matches the filters.")
	end

	-- Scanning needs the AH: the scan buttons are greyed out while it is closed.
	local busy, ah = ns.scan.state ~= "idle", ns.ahOpen and true or false
	scanOne:SetText(busy and "Stop" or "Scan recipe")
	scanOne:SetEnabled(busy or (ah and selected ~= nil))
	scanSkills:SetText(busy and "Stop" or "Scan tradeskills")
	scanSkills:SetEnabled(busy or ah)
	scanAll:SetText(busy and "Stop" or "Scan all")
	scanAll:SetEnabled(busy or ah)
	scanBank:SetText(busy and "Stop" or "Scan bank")
	scanBank:SetEnabled(busy or ah)
	scanBags:SetText(busy and "Stop" or "Scan bags")
	scanBags:SetEnabled(busy or ah)
	scanProf:SetText(busy and "Stop" or (prof and ("Scan " .. prof) or "Scan profession"))
	scanProf:SetEnabled(busy or (ah and prof ~= nil))
	cutText:SetText(("AH cut: %g%%"):format(ns.db.cut))
	status:SetText(ns.ScanStatus() or (ah and "" or "|cff888888Open the auction house to scan prices.|r"))
end

search:SetScript("OnTextChanged", function() offset = 0 ns.RefreshUI() end)
search:SetScript("OnEditFocusGained", function() searchHint:Hide() end)
search:SetScript("OnEditFocusLost", function() ns.RefreshUI() end)
qtyBox:SetScript("OnTextChanged", function(_, userInput) if userInput then ns.RefreshUI() end end)
qtyBox:SetScript("OnEditFocusLost", function(self)
	if (tonumber(self:GetText()) or 0) < 1 then self:SetText("1") end
	ns.RefreshUI()
end)
P:SetScript("OnShow", function() ns.RefreshUI() end)
P:SetScript("OnHide", function() menu:Hide() tip:Hide() tipOwner = nil end)

-- Bag counts change after a craft, a mail pickup or a vendor purchase.
P:RegisterEvent("BAG_UPDATE_DELAYED")
P:SetScript("OnEvent", function() ns.RefreshUI() end)

---------------------------------------------------------------------------
-- Show beside the AH
---------------------------------------------------------------------------
local function AHFrame()
	local f = AuctionHouseFrame or AuctionFrame
	return f and f:IsShown() and f or nil
end

local function Place()
	Panel:ClearAllPoints()
	local ah = AHFrame()
	if ah then
		Panel:SetPoint("TOPLEFT", ah, "TOPRIGHT", 4, 0)
	else
		Panel:SetPoint("CENTER", UIParent, "CENTER", 300, 0)
	end
end

function ns.OnAuctionHouseShow()
	-- The AH window may still be loading on the first frame: place it a bit later too.
	Place()
	Panel:Show()
	ns.RefreshUI() -- the panel may already be open (/kah): enable the scan buttons
	C_Timer.After(0.3, function() if ns.ahOpen then Place() end end)
end

function ns.OnAuctionHouseClosed()
	Panel:Hide()
end

-- /kah: shows the panel (beside the AH when it is open, else centered) on the
-- tab used last, or hides it.
function ns.TogglePanel()
	if Panel:IsShown() then Panel:Hide() else ns.ShowTab() end
end

-- Opens the panel anywhere (the AH tabs work away from the AH), on tab `key`
-- or, without one, on the tab used last.
function ns.ShowTab(key)
	if Panel:IsShown() then
		if key then SelectTab(key) end
		return
	end
	openOn = key
	Place()
	Panel:Show()
end
