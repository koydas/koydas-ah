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
	scan.pos, scan.cur, scan.full, scan.state = 0, nil, nil, "idle"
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
	local full = scan.full
	if full then
		if full.phase == "reading" then
			return ("Full scan: reading %d/%d auctions"):format(full.idx, full.n)
		end
		return "Full scan: waiting for the auction house (this can take a minute)..."
	end
	local cur = scan.cur
	local name = cur and (ns.ItemName(cur.id) or ("#" .. cur.id)) or ""
	local page = (cur and cur.page > 0) and (" p." .. (cur.page + 1)) or ""
	return ("Scanning %d/%d: %s%s"):format(scan.pos, #scan.queue, name, page)
end

---------------------------------------------------------------------------
-- Passive prices: every AH result the game receives while our own scan is
-- not running (your searches in the Browse tab, the magnifier, the search
-- the AH runs when you put an item up for sale...) updates the prices too,
-- so a scan is needed less often.
-- complete: every auction of that item was in the results, so the lowest
-- price is exact. Otherwise only a cheaper price than the one known (or a
-- first price) is saved: the cheapest auction may be on a page not seen.
---------------------------------------------------------------------------
local passiveRefresh = false

local function Passive(id, price, qty, complete)
	if not id or ns.VendorPrice(id) then return end
	local old = ns.db.prices[id]
	if complete then
		Finish(id, price, qty)
	elseif price and (not old or not old.p or price < old.p) then
		Finish(id, price, qty)
	else
		return
	end
	if not passiveRefresh and ns.RefreshUI then
		passiveRefresh = true
		C_Timer.After(0.5, function()
			passiveRefresh = false
			ns.RefreshUI()
		end)
	end
end

-- Lowest unit buyout and quantity of each item in a list of auctions.
-- each(i) returns count, buyout, itemID of the i-th auction.
local function Lowest(n, each)
	local best, qty = {}, {}
	for i = 1, n do
		local count, buyout, itemID = each(i)
		if itemID and buyout and buyout > 0 then
			local unit = buyout / max(1, count or 1)
			best[itemID] = best[itemID] and min(best[itemID], unit) or unit
			qty[itemID] = (qty[itemID] or 0) + (count or 1)
		end
	end
	return best, qty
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
	local mine = scan.state == "waiting" and cur and cur.id == itemID
	if not mine and scan.state ~= "idle" then return end
	local best, qty
	for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0 do
		local r = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
		if r and r.unitPrice and r.unitPrice > 0 then
			best = best and min(best, r.unitPrice) or r.unitPrice
			qty = (qty or 0) + (r.quantity or 0)
		end
	end
	if not mine then
		-- Commodity results come sorted by unit price: the first is the lowest
		-- even when the list is not complete.
		local full = not C_AuctionHouse.HasFullCommoditySearchResults
			or C_AuctionHouse.HasFullCommoditySearchResults(itemID)
		Passive(itemID, best, qty, full or best ~= nil)
		return
	end
	Finish(cur.id, best, qty)
	Next()
end

local function ModernItem(itemKey)
	local cur = scan.cur
	if not itemKey then return end
	local mine = scan.state == "waiting" and cur and itemKey.itemID == cur.id
	if not mine and scan.state ~= "idle" then return end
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
	if not mine then
		local full = C_AuctionHouse.HasFullItemSearchResults and C_AuctionHouse.HasFullItemSearchResults(itemKey)
		Passive(itemKey.itemID, best, qty, full)
		return
	end
	Finish(cur.id, best, qty)
	Next()
end

-- Browse results (a search in the Browse tab): the lowest price of each item
-- found. Several results can be the same item (item levels): lowest wins.
local function ModernBrowse()
	if scan.state ~= "idle" or not C_AuctionHouse.GetBrowseResults then return end
	local full = C_AuctionHouse.HasFullBrowseResults and C_AuctionHouse.HasFullBrowseResults()
	local best, qty = {}, {}
	for _, r in ipairs(C_AuctionHouse.GetBrowseResults() or {}) do
		local id = r.itemKey and r.itemKey.itemID
		if id and r.minPrice and r.minPrice > 0 then
			best[id] = best[id] and min(best[id], r.minPrice) or r.minPrice
			qty[id] = (qty[id] or 0) + (r.totalQuantity or 0)
		end
	end
	for id, p in pairs(best) do Passive(id, p, qty[id], full) end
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

-- A results page the game received for someone else's query (Browse tab,
-- magnifier). One page holds every auction of its items only when the
-- search has a single page.
local passiveGen = 0
local function LegacyPassive()
	passiveGen = passiveGen + 1
	local gen = passiveGen
	-- The event fires several times while item data loads: read once quiet.
	C_Timer.After(0.3, function()
		if gen ~= passiveGen or scan.state ~= "idle" or not ns.ahOpen then return end
		local batch, total = GetNumAuctionItems("list")
		if not batch or batch == 0 then return end
		local best, qty = Lowest(batch, function(i)
			local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = GetAuctionItemInfo("list", i)
			return count, buyout, itemID
		end)
		local complete = (total or batch) <= batch
		for id, p in pairs(best) do Passive(id, p, qty[id], complete) end
	end)
end

---------------------------------------------------------------------------
-- Driver
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Full scan: every auction of the AH in one query ("get all"), which the
-- server allows once every 15 minutes. Modern AH: ReplicateItems; legacy AH:
-- QueryAuctionItems with getAll. Both answer with one big list read the same
-- way. The list is read a chunk per frame so the game does not freeze.
-- Items with no auction in the list keep their old price.
---------------------------------------------------------------------------
local FULL_TIMEOUT = 90
local FULL_SETTLE = 1
local FULL_CHUNK = 500

function ns.StartFullScan()
	if not ns.ahOpen then ns.Print("Open the auction house first.") return end
	if scan.state ~= "idle" then return end
	if MODERN then
		if not C_AuctionHouse.ReplicateItems then ns.Print("This client cannot scan the whole AH.") return end
		C_AuctionHouse.ReplicateItems()
	else
		local _, canAll = CanSendAuctionQuery()
		if not canAll then
			ns.Print("The AH allows a full scan once every 15 minutes: try again later.")
			return
		end
		QueryAuctionItems("", nil, nil, 0, false, nil, true, false)
	end
	scan.full = { phase = "waiting", deadline = GetTime() + FULL_TIMEOUT, best = {}, qty = {} }
	scan.state = "full"
	ns.Print("Full scan started.")
	if ns.RefreshUI then ns.RefreshUI() end
end

local function FullCount()
	if MODERN then return C_AuctionHouse.GetNumReplicateItems() or 0 end
	local n = GetNumAuctionItems("list")
	return n or 0
end

local function FullInfo(i)
	if MODERN then return C_AuctionHouse.GetReplicateItemInfo(i - 1) end -- 0-based
	return GetAuctionItemInfo("list", i)
end

local function FullUpdate(now)
	local full = scan.full
	if full.phase == "waiting" and now >= full.deadline then
		ns.Print("Full scan: no answer from the AH. It allows a full scan once every 15 minutes: try again later.")
		ns.StopScan(true)
	elseif full.phase == "settling" and now >= full.settleAt then
		full.phase, full.idx, full.n = "reading", 0, FullCount()
		if ns.RefreshUI then ns.RefreshUI() end
	elseif full.phase == "reading" then
		local last = min(full.n, full.idx + FULL_CHUNK)
		for i = full.idx + 1, last do
			local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = FullInfo(i)
			if itemID and buyout and buyout > 0 then
				local unit = buyout / max(1, count or 1)
				full.best[itemID] = full.best[itemID] and min(full.best[itemID], unit) or unit
				full.qty[itemID] = (full.qty[itemID] or 0) + (count or 1)
			end
		end
		full.idx = last
		if last >= full.n then
			local items = 0
			for id, price in pairs(full.best) do
				if not ns.VendorPrice(id) then
					Finish(id, price, full.qty[id])
					items = items + 1
				end
			end
			ns.Print(("Full scan done: %d auction(s), %d item(s) priced."):format(full.n, items))
			scan.full, scan.state = nil, "idle"
		end
		if ns.RefreshUI then ns.RefreshUI() end
	end
end

-- The list event can fire several times while the list fills: read it once
-- it has been quiet for a moment.
local function FullListUpdated()
	local full = scan.full
	if scan.state == "full" and full and full.phase ~= "reading" then
		full.phase, full.settleAt = "settling", GetTime() + FULL_SETTLE
	end
end

local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function()
	if scan.state == "full" then
		if not ns.ahOpen then ns.StopScan(true) return end
		FullUpdate(GetTime())
		return
	end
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
	elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
		ModernBrowse()
	elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
		FullListUpdated()
	elseif event == "AUCTION_ITEM_LIST_UPDATE" then
		-- The list event can fire several times while item data loads:
		-- read the page once it has been quiet for a moment.
		if scan.state == "full" then
			FullListUpdated()
		elseif scan.state == "idle" then
			LegacyPassive()
		elseif scan.state == "waiting" or scan.state == "settling" then
			scan.state, scan.settleAt = "settling", GetTime() + 0.3
		end
	end
end)

for _, e in ipairs(MODERN and { "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "REPLICATE_ITEM_LIST_UPDATE",
	"AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" }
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
