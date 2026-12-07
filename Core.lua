-- Koydas - AH: core (saved data, recipe and vendor recording,
-- price evaluation, slash command).
--
-- Recipes are learned by opening a profession window once; vendor prices are
-- learned by opening a merchant; AH prices come from the scanner (Scan.lua).
-- Everything is account-wide, so an alt's recipes can be priced on any char.
local addonName, ns = ...

local floor, max, time = math.floor, math.max, time
local GetItemInfo = GetItemInfo or (C_Item and C_Item.GetItemInfo)

ns.DEFAULTS = {
	recipes = {}, -- [productItemID] = { name, prof, made, reagents = { { id, n }, ... } }
	prices = {},  -- [itemID] = { p = lowest unit buyout or nil, q = quantity listed, t = time() }
	vendor = {},  -- [itemID] = unit price at a merchant (unlimited stock only)
	names = {},   -- [itemID] = item name (fallback while the item cache is cold)
	bank = {},    -- ["Name-Realm"] = { [itemID] = count in that character's bank }
	history = {}, -- [itemID] = { { t = time(), p = lowest unit buyout }, ... } oldest first
	sales = {},   -- list of { name, n, gross, net, buyer, char, t, exp, slack } (Mail.lua)
	unsold = {},  -- list of { id, name, n, how, deposit, char, t, exp, slack } (Mail.lua)
	purchases = {}, -- list of { id, name, n, price, seller, char, t, exp, slack } (Mail.lua)
	posts = {},   -- list of { id, name, q, left, deposit, char, t }: your auctions (Mail.lua)
	cut = 5,      -- AH cut on sales, in percent
}

function ns.Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cffe0b860Koydas AH|r : " .. tostring(msg))
end

function ns.ItemIDFromLink(link)
	return link and tonumber(link:match("item:(%d+)"))
end

local function NameFromLink(link)
	return link and link:match("%[(.-)%]")
end

local function RequestItem(id)
	if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
end

function ns.ItemName(id)
	local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or GetItemInfo(id)
	if name then
		ns.db.names[id] = name
		return name
	end
	RequestItem(id)
	return ns.db.names[id]
end

local function RememberName(id, name)
	if id and name and name ~= "" then ns.db.names[id] = name end
end

-- How many items a price is shown for: ammo (arrows, bullets) is made and
-- sold by the 200, so its price per item is too small to compare.
local AMMO_BATCH = 200
local PROJECTILE = (Enum and Enum.ItemClass and Enum.ItemClass.Projectile) or 6
local GetItemInfoInstant = GetItemInfoInstant or (C_Item and C_Item.GetItemInfoInstant)

-- Item ID of an item known by name only (sales): from the names the addon
-- has saved. nil when the name was never seen.
local idByName = {}
local function ItemIDByName(name)
	if idByName[name] then return idByName[name] end
	for id, n in pairs(ns.db.names) do
		if n == name then
			idByName[name] = id
			return id
		end
	end
end

-- id: an item ID, or an item name (sales only know the name).
function ns.PriceBatch(id)
	if not id or not GetItemInfoInstant then return 1 end
	if type(id) == "string" then id = ItemIDByName(id) or id end -- the game also takes a name, if cached
	local ok, _, _, _, equipLoc, _, classID = pcall(GetItemInfoInstant, id)
	if not ok then return 1 end
	if classID == PROJECTILE or equipLoc == "INVTYPE_AMMO" then return AMMO_BATCH end
	return 1
end

---------------------------------------------------------------------------
-- Money / time formatting
---------------------------------------------------------------------------
-- "1[g] 2[s] 50[c]": numbers with the game's coin icons (like its own prices),
-- zero parts left out.
local GOLD_ICON = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
local SILVER_ICON = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
local COPPER_ICON = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t"

function ns.Money(c, signed)
	if not c then return "|cff888888?|r" end
	c = floor(c + 0.5)
	local sign = ""
	if c < 0 then sign, c = "-", -c elseif signed and c > 0 then sign = "+" end
	local g, s, cp = floor(c / 10000), floor(c / 100) % 100, c % 100
	local parts = {}
	if g > 0 then parts[#parts + 1] = g .. GOLD_ICON end
	if s > 0 then parts[#parts + 1] = s .. SILVER_ICON end
	if cp > 0 or (g == 0 and s == 0) then parts[#parts + 1] = cp .. COPPER_ICON end
	return sign .. table.concat(parts, " ")
end

function ns.Age(t)
	if not t then return "" end
	local d = max(0, time() - t)
	if d < 60 then return "just now" end
	if d < 3600 then return floor(d / 60) .. "m ago" end
	if d < 86400 then return floor(d / 3600) .. "h ago" end
	return floor(d / 86400) .. "d ago"
end

---------------------------------------------------------------------------
-- Recipe recording
---------------------------------------------------------------------------
local function StoreRecipe(productID, name, prof, lo, hi, reagents)
	if not productID or #reagents == 0 then return false end
	lo = (lo and lo > 0) and lo or 1
	hi = (hi and hi >= lo) and hi or lo
	-- One item can be made by several professions: keep all of them.
	local old = ns.db.recipes[productID]
	local profs = {}
	if prof == "" then prof = nil end -- the game can report an empty name while loading
	if old then
		prof = prof or old.prof
		if old.prof then profs[old.prof] = true end
		for p in pairs(old.profs or {}) do profs[p] = true end
	end
	if prof then profs[prof] = true end
	ns.db.recipes[productID] = { name = name, prof = prof, profs = profs, made = (lo + hi) / 2, reagents = reagents }
	RememberName(productID, name)
	return true
end

-- Professions that make a recipe's item ("Other" when unknown).
function ns.RecipeProfs(r)
	local out = {}
	for p in pairs(r.profs or {}) do out[#out + 1] = p end
	if #out == 0 then out[1] = r.prof or "Other" end
	table.sort(out)
	return out
end

function ns.RecipeInProf(r, prof)
	if not prof then return true end
	if r.profs and next(r.profs) then return r.profs[prof] == true end
	return (r.prof or "Other") == prof
end

-- Modern API (C_TradeSkillUI). Returns the number of recipes stored.
local function RecordModern()
	local ids = C_TradeSkillUI.GetAllRecipeIDs and C_TradeSkillUI.GetAllRecipeIDs()
	if not ids then return 0 end
	local prof
	if C_TradeSkillUI.GetBaseProfessionInfo then
		local info = C_TradeSkillUI.GetBaseProfessionInfo()
		prof = info and info.professionName
	end
	if not prof and GetTradeSkillLine then prof = GetTradeSkillLine() end
	local BASIC = (Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic) or 1
	local count = 0
	for _, recipeID in ipairs(ids) do
		local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
		if info and info.learned then
			local productID, lo, hi, reagents, ok = nil, 1, 1, {}, true
			local schematic = C_TradeSkillUI.GetRecipeSchematic and C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
			if schematic then
				productID = schematic.outputItemID
				lo, hi = schematic.quantityMin, schematic.quantityMax
				for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
					if slot.reagentType == BASIC then
						local r = slot.reagents and slot.reagents[1]
						if r and r.itemID then
							reagents[#reagents + 1] = { id = r.itemID, n = slot.quantityRequired or 1 }
							ns.ItemName(r.itemID)
						else
							ok = false
						end
					end
				end
			elseif C_TradeSkillUI.GetRecipeItemLink then
				productID = ns.ItemIDFromLink(C_TradeSkillUI.GetRecipeItemLink(recipeID))
				lo, hi = C_TradeSkillUI.GetRecipeNumItemsProduced(recipeID)
				for j = 1, C_TradeSkillUI.GetRecipeNumReagents(recipeID) or 0 do
					local rName, _, rCount = C_TradeSkillUI.GetRecipeReagentInfo(recipeID, j)
					local rID = ns.ItemIDFromLink(C_TradeSkillUI.GetRecipeReagentItemLink(recipeID, j))
					if rID and rCount then
						reagents[#reagents + 1] = { id = rID, n = rCount }
						RememberName(rID, rName)
					else
						ok = false
					end
				end
			end
			if ok and productID then
				local name = ns.ItemName(productID) or info.name
				if StoreRecipe(productID, name, prof, lo, hi, reagents) then count = count + 1 end
			end
		end
	end
	return count
end

-- Legacy API (GetTradeSkillInfo / GetCraftInfo).
local function RecordLegacy(kind)
	local api
	if kind == "craft" then
		if not GetNumCrafts then return 0 end
		api = {
			num = GetNumCrafts, info = function(i) local n, _, t = GetCraftInfo(i) return n, t end,
			link = GetCraftItemLink, nreag = GetCraftNumReagents, reag = GetCraftReagentInfo,
			rlink = GetCraftReagentItemLink, made = function() return 1, 1 end,
			line = function() return GetCraftDisplaySkillLine and GetCraftDisplaySkillLine() end,
		}
	else
		if not GetNumTradeSkills then return 0 end
		api = {
			num = GetNumTradeSkills, info = function(i) local n, t = GetTradeSkillInfo(i) return n, t end,
			link = GetTradeSkillItemLink, nreag = GetTradeSkillNumReagents, reag = GetTradeSkillReagentInfo,
			rlink = GetTradeSkillReagentItemLink, made = GetTradeSkillNumMade,
			line = function() return GetTradeSkillLine and GetTradeSkillLine() end,
		}
	end
	local prof = api.line()
	local count = 0
	for i = 1, api.num() or 0 do
		local name, skillType = api.info(i)
		if name and skillType ~= "header" then
			local link = api.link(i)
			local productID = ns.ItemIDFromLink(link) -- enchant links have no item: skipped
			if productID then
				local reagents, ok = {}, true
				for j = 1, api.nreag(i) or 0 do
					local rName, _, rCount = api.reag(i, j)
					local rLink = api.rlink(i, j)
					local rID = ns.ItemIDFromLink(rLink)
					if rID and rCount then
						reagents[#reagents + 1] = { id = rID, n = rCount }
						RememberName(rID, rName or NameFromLink(rLink))
					else
						ok = false -- item data not loaded yet; the next update fills it in
					end
				end
				local lo, hi = api.made(i)
				if ok and StoreRecipe(productID, NameFromLink(link) or name, prof, lo, hi, reagents) then
					count = count + 1
				end
			end
		end
	end
	return count
end

local recordPending = {}
local function ScheduleRecord(kind)
	if recordPending[kind] then return end
	recordPending[kind] = true
	C_Timer.After(0.5, function()
		recordPending[kind] = nil
		local n
		if kind == "trade" and C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs then
			n = RecordModern()
		else
			n = RecordLegacy(kind)
		end
		if n > 0 and ns.RefreshUI then ns.RefreshUI() end
	end)
end

---------------------------------------------------------------------------
-- Vendor prices
---------------------------------------------------------------------------
-- Price, stack size and stock of a merchant slot, and whether it also costs
-- something other than gold. Modern clients only have C_MerchantFrame.
local function MerchantItem(i)
	if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
		local info = C_MerchantFrame.GetItemInfo(i)
		if info then return info.price, info.stackCount, info.numAvailable, info.hasExtendedCost end
	elseif GetMerchantItemInfo then
		local _, _, price, quantity, numAvailable, _, _, extended = GetMerchantItemInfo(i)
		return price, quantity, numAvailable, extended
	end
end

local function RecordMerchant()
	if not GetMerchantNumItems then return end
	for i = 1, GetMerchantNumItems() or 0 do
		local price, quantity, numAvailable, extended = MerchantItem(i)
		local id = ns.ItemIDFromLink(GetMerchantItemLink(i))
		if id and price and price > 0 and numAvailable == -1 and not extended then
			ns.db.vendor[id] = price / max(1, quantity or 1)
		end
	end
end

-- Reagents sold by trade supply vendors everywhere, with their usual price
-- in copper. Used until a merchant selling the item is opened, which records
-- the exact price (ns.db.vendor). Shown as "Vendor*" while estimated.
local VENDOR_DEFAULTS = {
	[2320] = 10,     -- Coarse Thread
	[2321] = 100,    -- Fine Thread
	[4291] = 500,    -- Silken Thread
	[8343] = 2000,   -- Heavy Silken Thread
	[14341] = 5000,  -- Rune Thread
	[2324] = 25,     -- Bleach
	[2604] = 50,     -- Red Dye
	[6260] = 50,     -- Blue Dye
	[2605] = 100,    -- Green Dye
	[4340] = 350,    -- Gray Dye
	[4341] = 500,    -- Yellow Dye
	[2325] = 1000,   -- Black Dye
	[6261] = 1000,   -- Orange Dye
	[4342] = 2500,   -- Purple Dye
	[10290] = 2500,  -- Pink Dye
	[4289] = 50,     -- Salt
	[2678] = 10,     -- Mild Spices
	[2692] = 40,     -- Hot Spices
	[3713] = 160,    -- Soothing Spices
	[159] = 25,      -- Refreshing Spring Water
	[2880] = 100,    -- Weak Flux
	[3466] = 2000,   -- Strong Flux
	[3857] = 500,    -- Coal
	[3371] = 4,      -- Empty Vial
	[3372] = 40,     -- Leaded Vial
	[8925] = 500,    -- Crystal Vial
	[18256] = 2000,  -- Imbued Vial
	[6217] = 124,    -- Copper Rod
	[4470] = 38,     -- Simple Wood
	[4399] = 200,    -- Wooden Stock
	[4400] = 2000,   -- Heavy Stock
}

-- Unit price at a vendor, and whether it is only the usual price (estimated).
function ns.VendorPrice(id)
	local v = ns.db.vendor[id]
	if v then return v, false end
	v = VENDOR_DEFAULTS[id]
	if v then return v, true end
end

---------------------------------------------------------------------------
-- Bank counts. The game only knows the bank's content while it is open, so
-- a per-character snapshot of the recipe items is saved each time it is.
---------------------------------------------------------------------------
local GetItemCount = GetItemCount or (C_Item and C_Item.GetItemCount)
local bankOpen = false

local function CharKey()
	return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

local function LiveBankCount(id)
	local all = GetItemCount(id, true, false, true) or 0
	return max(0, all - (GetItemCount(id) or 0))
end

local C = C_Container or {}
local GetNumSlots = C.GetContainerNumSlots or GetContainerNumSlots
local GetSlotItemID = C.GetContainerItemID or GetContainerItemID
local GetSlotInfo = C.GetContainerItemInfo

-- Bank containers: the main bank, its bag slots and the reagent bank (if any).
local function BankContainers()
	local list = { BANK_CONTAINER or -1 }
	local first = (NUM_BAG_SLOTS or 4) + 1
	for bag = first, first + (NUM_BANKBAGSLOTS or 6) - 1 do list[#list + 1] = bag end
	if REAGENTBANK_CONTAINER then list[#list + 1] = REAGENTBANK_CONTAINER end
	return list
end

-- Bag containers: the backpack and the bag slots.
local function BagContainers()
	local list = {}
	for bag = 0, NUM_BAG_SLOTS or 4 do list[#list + 1] = bag end
	return list
end

-- Calls fn(itemID) for every item of these containers that is not soulbound
-- (bound items cannot be sold at the AH).
local function ForEachItem(containers, fn)
	if not GetNumSlots or not GetSlotItemID then return end
	for _, bag in ipairs(containers) do
		local ok, slots = pcall(GetNumSlots, bag)
		for slot = 1, (ok and slots) or 0 do
			local id = GetSlotItemID(bag, slot)
			local info = id and GetSlotInfo and GetSlotInfo(bag, slot)
			if id and not (type(info) == "table" and info.isBound) then fn(id) end
		end
	end
end

local function SnapshotBank()
	if not bankOpen then return end
	local snap = {}
	local function Add(id)
		if snap[id] == nil then
			local n = LiveBankCount(id)
			snap[id] = n > 0 and n or false
		end
	end
	for productID, r in pairs(ns.db.recipes) do
		Add(productID)
		for _, rg in ipairs(r.reagents) do Add(rg.id) end
	end
	ForEachItem(BankContainers(), Add) -- every other tradable item, for "Scan bank"
	for id, n in pairs(snap) do if not n then snap[id] = nil end end
	ns.db.bank[CharKey()] = snap
	if ns.RefreshUI then ns.RefreshUI() end
end

function ns.BankCount(id)
	if bankOpen then return LiveBankCount(id) end
	local snap = ns.db.bank[CharKey()]
	return snap and snap[id] or 0
end

-- Item IDs in this character's bank (last snapshot), for "Scan bank".
function ns.BankItems()
	local ids = {}
	for id in pairs(ns.db.bank[CharKey()] or {}) do ids[#ids + 1] = id end
	table.sort(ids)
	return ids
end

-- Item IDs in the bags right now (not soulbound), for "Scan bags".
function ns.BagItems()
	local ids, seen = {}, {}
	ForEachItem(BagContainers(), function(id)
		if not seen[id] then seen[id] = true ids[#ids + 1] = id end
	end)
	table.sort(ids)
	return ids
end

function ns.HasBankSnapshot()
	return bankOpen or ns.db.bank[CharKey()] ~= nil
end

---------------------------------------------------------------------------
-- Price history and trend
---------------------------------------------------------------------------
local HISTORY_MAX = 90           -- entries kept per item
local HISTORY_MERGE = 3600       -- scans less than 1 h apart replace each other
local TREND_WINDOW = 7 * 86400   -- trend compares against the last 7 days

function ns.RecordHistory(id, price)
	if not price then return end
	local h = ns.db.history[id]
	if not h then h = {} ns.db.history[id] = h end
	local now, last = time(), h[#h]
	if last and now - last.t < HISTORY_MERGE then
		last.t, last.p = now, price
	else
		h[#h + 1] = { t = now, p = price }
		while #h > HISTORY_MAX do table.remove(h, 1) end
	end
end

-- Latest price vs the average of the earlier prices of the last 7 days.
-- Returns the change in percent and how many earlier prices it is based on.
function ns.Trend(id)
	local h = ns.db.history[id]
	if not h or #h < 2 then return nil end
	local latest, since = h[#h], time() - TREND_WINDOW
	local sum, n = 0, 0
	for i = #h - 1, 1, -1 do
		if h[i].t < since then break end
		sum, n = sum + h[i].p, n + 1
	end
	if n == 0 or sum <= 0 then return nil end
	local avg = sum / n
	return (latest.p - avg) / avg * 100, n
end

---------------------------------------------------------------------------
-- Evaluation
---------------------------------------------------------------------------
-- Cheapest way to obtain one unit by buying it: merchant or AH.
function ns.BuyPrice(id)
	local v, est = ns.VendorPrice(id)
	local ah = ns.db.prices[id]
	local p = ah and ah.p
	if v and (not p or v <= p) then return v, est and "vendorEst" or "vendor" end
	if p then return p, "ah", ah.t end
	return nil, ah and "none" or "unknown", ah and ah.t
end

local MAX_DEPTH = 4

-- Cost of one unit: buy it, or craft it from its own reagents if that is
-- cheaper and the recipe is known. `visiting` guards against cycles.
function ns.UnitCost(id, depth, visiting)
	local price, src, t = ns.BuyPrice(id)
	local r = ns.db.recipes[id]
	if r and depth < MAX_DEPTH and not visiting[id] then
		visiting[id] = true
		local c = ns.RecipeCost(r, depth + 1, visiting)
		visiting[id] = nil
		if c.complete then
			local unit = c.total / r.made
			if not price or unit < price then return unit, "craft", nil end
		end
	end
	return price, src, t
end

function ns.RecipeCost(r, depth, visiting)
	local total, complete, lines = 0, true, {}
	for _, rg in ipairs(r.reagents) do
		local unit, src, t = ns.UnitCost(rg.id, depth, visiting)
		lines[#lines + 1] = { id = rg.id, n = rg.n, unit = unit, src = src, t = t, total = unit and unit * rg.n }
		if unit then total = total + unit * rg.n else complete = false end
	end
	return { total = total, complete = complete, lines = lines }
end

function ns.Evaluate(productID)
	local r = ns.db.recipes[productID]
	if not r then return end
	local cost = ns.RecipeCost(r, 0, { [productID] = true })
	local ah = ns.db.prices[productID]
	local sell = ah and ah.p
	local net = sell and floor(sell * r.made * (1 - ns.db.cut / 100))
	local profit = (net and cost.complete) and (net - cost.total) or nil
	return {
		id = productID, recipe = r, cost = cost,
		sell = sell, sellT = ah and ah.t, sellQ = ah and ah.q, scanned = ah ~= nil,
		net = net, profit = profit,
		pct = (profit and cost.total > 0) and (profit / cost.total * 100) or nil,
		vendorSell = select(11, GetItemInfo(productID)),
	}
end

-- Every item whose price matters for a recipe: product, reagents, and the
-- reagents of craftable reagents.
function ns.ItemsForRecipe(productID, out, seen, depth)
	out, seen, depth = out or {}, seen or {}, depth or 0
	if seen[productID] then return out end
	seen[productID] = true
	out[#out + 1] = productID
	local r = ns.db.recipes[productID]
	if r and depth < MAX_DEPTH then
		for _, rg in ipairs(r.reagents) do
			if ns.db.recipes[rg.id] then
				ns.ItemsForRecipe(rg.id, out, seen, depth + 1)
			elseif not seen[rg.id] then
				seen[rg.id] = true
				out[#out + 1] = rg.id
			end
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ns.eventFrame = ev
local namePending = false

ev:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 ~= addonName then return end
		KoydasAHDB = KoydasAHDB or {}
		for k, v in pairs(ns.DEFAULTS) do
			if KoydasAHDB[k] == nil then
				KoydasAHDB[k] = type(v) == "table" and {} or v
			end
		end
		ns.db = KoydasAHDB
		-- Clean up empty profession names saved by version 0.9.2 and earlier.
		for _, r in pairs(ns.db.recipes) do
			if r.profs then r.profs[""] = nil end
			if r.prof == "" then r.prof = r.profs and next(r.profs) or nil end
		end
		ev:UnregisterEvent("ADDON_LOADED")
	elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_UPDATE" or event == "TRADE_SKILL_LIST_UPDATE"
		or event == "TRADE_SKILL_DATA_SOURCE_CHANGED" then
		ScheduleRecord("trade")
	elseif event == "CRAFT_SHOW" or event == "CRAFT_UPDATE" then
		ScheduleRecord("craft")
	elseif event == "BANKFRAME_OPENED" then
		bankOpen = true
		C_Timer.After(0.5, SnapshotBank) -- bank content arrives right after opening
	elseif event == "PLAYERBANKSLOTS_CHANGED" or event == "PLAYERREAGENTBANKSLOTS_CHANGED"
		or (event == "BAG_UPDATE_DELAYED" and bankOpen) then
		SnapshotBank()
	elseif event == "BANKFRAME_CLOSED" then
		SnapshotBank()
		bankOpen = false
	elseif event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
		RecordMerchant()
	elseif event == "AUCTION_HOUSE_SHOW" then
		ns.ahOpen = true
		C_Timer.After(0, function() if ns.ahOpen and ns.OnAuctionHouseShow then ns.OnAuctionHouseShow() end end)
	elseif event == "AUCTION_HOUSE_CLOSED" then
		ns.ahOpen = false
		if ns.StopScan then ns.StopScan(true) end
		if ns.OnAuctionHouseClosed then ns.OnAuctionHouseClosed() end
	elseif event == "GET_ITEM_INFO_RECEIVED" then
		if not namePending and ns.ahOpen then
			namePending = true
			C_Timer.After(0.5, function()
				namePending = false
				if ns.RefreshUI then ns.RefreshUI() end
			end)
		end
	end
end)

for _, e in ipairs({
	"ADDON_LOADED", "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_LIST_UPDATE",
	"TRADE_SKILL_DATA_SOURCE_CHANGED", "CRAFT_SHOW", "CRAFT_UPDATE", "MERCHANT_SHOW", "MERCHANT_UPDATE",
	"AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "GET_ITEM_INFO_RECEIVED",
	"BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "PLAYERREAGENTBANKSLOTS_CHANGED",
	"BAG_UPDATE_DELAYED",
}) do
	pcall(ev.RegisterEvent, ev, e) -- some events do not exist on every client
end

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------
SLASH_KOYDASAH1 = "/kah"
SlashCmdList.KOYDASAH = function(msg)
	local cmd, arg = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	cmd = cmd:lower()
	if cmd == "cut" then
		local n = tonumber(arg)
		if n and n >= 0 and n < 100 then
			ns.db.cut = n
			ns.Print(("AH cut: %s%%"):format(n))
			if ns.RefreshUI then ns.RefreshUI() end
		else
			ns.Print("Usage: /kah cut 5   (5 = faction AH, 15 = neutral AH)")
		end
	elseif cmd == "reset" then
		wipe(ns.db.prices)
		ns.Print("AH prices cleared.")
		if ns.RefreshUI then ns.RefreshUI() end
	elseif cmd == "forget" then
		wipe(ns.db.recipes)
		ns.Print("Recipes forgotten. Open your profession windows again to record them.")
		if ns.RefreshUI then ns.RefreshUI() end
	elseif cmd == "minimap" then
		ns.db.minimapHidden = not ns.db.minimapHidden or nil
		ns.Print(ns.db.minimapHidden and "Minimap button hidden (/kah minimap to show it)." or "Minimap button shown.")
		if ns.RefreshMinimapButton then ns.RefreshMinimapButton() end
	elseif cmd == "sales" then
		if ns.ToggleSales then ns.ToggleSales() end
	elseif cmd == "" then
		if ns.TogglePanel then ns.TogglePanel() end
	else
		ns.Print("/kah: show/hide the panel")
		ns.Print("/kah sales: same as /kah")
		ns.Print("/kah minimap: show/hide the minimap button")
		ns.Print("/kah cut <n>: AH cut in percent (default 5)")
		ns.Print("/kah reset: clear AH prices")
		ns.Print("/kah forget: forget recorded recipes")
	end
end
