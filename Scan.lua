-- Koydas - AH: AH scanner. Looks up the lowest unit buyout of a
-- queue of items, one query at a time, respecting the AH throttle.
--
-- Two backends, chosen at runtime:
--  * modern AH (C_AuctionHouse): one item search per item ID;
--  * legacy AH (QueryAuctionItems): exact-name search, every page read.
local _, ns = ...

local GetTime, time, max, min = GetTime, time, math.max, math.min
local MODERN = C_AuctionHouse and C_AuctionHouse.SendSearchQuery and true or false
local QUERY_TIMEOUT = 8
local LEGACY_PAGE_SIZE = NUM_AUCTION_ITEMS_PER_PAGE or 50
local LEGACY_MAX_PAGES = 10

local scan = { queue = {}, pos = 0, state = "idle" }
ns.scan = scan

local function Finish(id, price, qty)
	ns.db.prices[id] = { p = price, q = qty or 0, t = time() }
	ns.RecordHistory(id, price)
end

local function Next()
	scan.pos = scan.pos + 1
	scan.cur = nil
	if scan.pos > #scan.queue then
		scan.state = "idle"
		ns.Print(("Scan done: %d item(s)."):format(#scan.queue))
		wipe(scan.queue)
		scan.pos = 0
	else
		scan.cur = { id = scan.queue[scan.pos], page = 0, retries = 0 }
		scan.state = "ready"
	end
	if ns.RefreshUI then ns.RefreshUI() end
end

function ns.StopScan(silent)
	if scan.state ~= "idle" and not silent then ns.Print("Scan stopped.") end
	wipe(scan.queue)
	scan.pos, scan.cur, scan.state = 0, nil, "idle"
	if ns.RefreshUI then ns.RefreshUI() end
end

-- ids: list of item IDs. skipFresh: seconds; items scanned more recently are skipped.
function ns.StartScan(ids, skipFresh)
	if not ns.ahOpen then ns.Print("Open the auction house first.") return end
	local now, seen = time(), {}
	wipe(scan.queue)
	for _, id in ipairs(ids) do
		local p = ns.db.prices[id]
		local fresh = skipFresh and p and (now - p.t) < skipFresh
		-- Items sold by a vendor are not looked up: the vendor price is used.
		if not seen[id] and not fresh and not ns.VendorPrice(id) then
			seen[id] = true
			scan.queue[#scan.queue + 1] = id
		end
	end
	scan.pos = 0
	if #scan.queue == 0 then
		ns.Print("Nothing to scan: prices are already up to date.")
		scan.state = "idle"
		if ns.RefreshUI then ns.RefreshUI() end
		return
	end
	Next()
end

function ns.ScanStatus()
	if scan.state == "idle" then return nil end
	local cur = scan.cur
	local name = cur and (ns.ItemName(cur.id) or ("#" .. cur.id)) or ""
	local page = (cur and cur.page > 0) and (" p." .. (cur.page + 1)) or ""
	return ("Scanning %d/%d: %s%s"):format(scan.pos, #scan.queue, name, page)
end

---------------------------------------------------------------------------
-- Modern backend
---------------------------------------------------------------------------
local function ModernReady()
	return not C_AuctionHouse.IsThrottledMessageSystemReady or C_AuctionHouse.IsThrottledMessageSystemReady()
end

local function ModernSend(cur)
	local key = C_AuctionHouse.MakeItemKey(cur.id)
	local sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
	C_AuctionHouse.SendSearchQuery(key, sorts, false)
end

local function ModernCommodity(itemID)
	local cur = scan.cur
	if scan.state ~= "waiting" or not cur or cur.id ~= itemID then return end
	local best, qty
	for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0 do
		local r = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
		if r and r.unitPrice and r.unitPrice > 0 then
			best = best and min(best, r.unitPrice) or r.unitPrice
			qty = (qty or 0) + (r.quantity or 0)
		end
	end
	Finish(cur.id, best, qty)
	Next()
end

local function ModernItem(itemKey)
	local cur = scan.cur
	if scan.state ~= "waiting" or not cur or not itemKey or itemKey.itemID ~= cur.id then return end
	local best, qty
	for i = 1, C_AuctionHouse.GetNumItemSearchResults(itemKey) or 0 do
		local r = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
		local q = (r and r.quantity and r.quantity > 0) and r.quantity or 1
		if r and r.buyoutAmount and r.buyoutAmount > 0 then
			local unit = r.buyoutAmount / q
			best = best and min(best, unit) or unit
			qty = (qty or 0) + q
		end
	end
	Finish(cur.id, best, qty)
	Next()
end

---------------------------------------------------------------------------
-- Legacy backend
---------------------------------------------------------------------------
local function LegacyReady()
	return CanSendAuctionQuery and CanSendAuctionQuery()
end

local function LegacySend(cur)
	local name = ns.ItemName(cur.id)
	if not name then return false end
	QueryAuctionItems(name, nil, nil, cur.page, false, nil, false, true)
	return true
end

local function LegacyRead()
	local cur = scan.cur
	local batch, total = GetNumAuctionItems("list")
	for i = 1, batch or 0 do
		local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = GetAuctionItemInfo("list", i)
		if itemID == cur.id and buyout and buyout > 0 then
			local unit = buyout / max(1, count or 1)
			cur.best = cur.best and min(cur.best, unit) or unit
			cur.qty = (cur.qty or 0) + (count or 1)
		end
	end
	if (cur.page + 1) * LEGACY_PAGE_SIZE < (total or 0) and cur.page + 1 < LEGACY_MAX_PAGES then
		cur.page = cur.page + 1
		cur.retries = 0
		scan.state = "ready"
		if ns.RefreshUI then ns.RefreshUI() end
	else
		Finish(cur.id, cur.best, cur.qty)
		Next()
	end
end

---------------------------------------------------------------------------
-- Driver
---------------------------------------------------------------------------
local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function()
	local cur = scan.cur
	if scan.state == "idle" or not cur then return end
	if not ns.ahOpen then ns.StopScan(true) return end
	local now = GetTime()
	if scan.state == "ready" then
		if MODERN then
			if ModernReady() then
				ModernSend(cur)
				scan.state, scan.deadline = "waiting", now + QUERY_TIMEOUT
			end
		elseif LegacyReady() then
			if LegacySend(cur) then
				scan.state, scan.deadline = "waiting", now + QUERY_TIMEOUT
			else
				Next() -- name unknown: cannot search by name
			end
		end
	elseif scan.state == "settling" and now >= scan.settleAt then
		LegacyRead()
	elseif scan.state == "waiting" and now >= scan.deadline then
		cur.retries = cur.retries + 1
		if cur.retries <= 1 then
			scan.state = "ready"
		else
			Next() -- no answer: keep the old price, if any
		end
	end
end)

driver:SetScript("OnEvent", function(_, event, arg1)
	if event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
		ModernCommodity(arg1)
	elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
		ModernItem(arg1)
	elseif event == "AUCTION_ITEM_LIST_UPDATE" then
		-- The list event can fire several times while item data loads:
		-- read the page once it has been quiet for a moment.
		if scan.state == "waiting" or scan.state == "settling" then
			scan.state, scan.settleAt = "settling", GetTime() + 0.3
		end
	end
end)

for _, e in ipairs(MODERN and { "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED" }
	or { "AUCTION_ITEM_LIST_UPDATE" }) do
	pcall(driver.RegisterEvent, driver, e)
end

---------------------------------------------------------------------------
-- Manual search: run a normal AH search for one item, so its auctions show
-- in the auction house's own results list (Browse tab) where they can be
-- bought. Only the AH query API is called; the Blizzard window is never
-- touched from our code: it updates itself from the results event. Its
-- search box therefore keeps its old text.
---------------------------------------------------------------------------
local SEARCH_WAIT = 3

local function SendSearch(name)
	if MODERN then
		C_AuctionHouse.SendBrowseQuery({
			searchString = name,
			sorts = {
				{ sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false },
				{ sortOrder = Enum.AuctionHouseSortOrder.Name, reverseSort = false },
			},
			filters = {},
			itemClassFilters = {},
		})
	else
		QueryAuctionItems(name, nil, nil, 0, false, nil, false, true)
	end
end

-- id: an item ID, or an item name (sales only know the name).
function ns.SearchAH(id)
	if not ns.ahOpen then ns.Print("Open the auction house first.") return end
	local name = type(id) == "string" and id or ns.ItemName(id)
	if not name then ns.Print("Item name not loaded yet, try again in a second.") return end
	if scan.state ~= "idle" then ns.StopScan() end
	local deadline = GetTime() + SEARCH_WAIT
	local function Try()
		if not ns.ahOpen then return end
		local ready = MODERN and ModernReady() or (not MODERN and LegacyReady())
		if ready then
			local ok, err = pcall(SendSearch, name)
			if ok then
				ns.Print(("Searching the AH for %s (results in the Browse tab)."):format(name))
			else
				ns.Print("AH search failed: " .. tostring(err))
			end
		elseif GetTime() < deadline then
			C_Timer.After(0.1, Try)
		else
			ns.Print("The AH is busy, try again in a moment.")
		end
	end
	Try()
end
