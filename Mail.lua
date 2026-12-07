-- Koydas - AH: what happens to your auctions.
--  * Posts: each auction you post is recorded with its deposit (hooks on the
--    AH post functions, read only).
--  * Mail: when the mailbox lists them, "auction successful" mails become
--    sales, "auction won" mails become purchases, "auction expired" /
--    "auction cancelled" mails become unsold items. The deposit of an unsold
--    item, lost, comes from its post.
-- The mails are only read, never opened, collected or deleted.
local _, ns = ...

local time, max, min, floor, abs = time, math.max, math.min, math.floor, math.abs
local DAY = 86400
local MAIL_DAYS = 30      -- an auction mail lasts 30 days: gives the event date
local KEEP_MAX = 3000     -- sales / purchases / unsold entries kept
local POSTS_KEEP = 40 * DAY
local EXPIRY_SLOP = 120   -- seconds between two readings of the same mail's expiry

local function CharKey()
	return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

local function Trim(list)
	while #list > KEEP_MAX do table.remove(list, 1) end
end

---------------------------------------------------------------------------
-- Posts and deposits
---------------------------------------------------------------------------
local lastPost -- post sent to the server, waiting for its confirmation

local function ItemIDOf(item)
	if type(item) == "number" then return item end
	local ok, id = pcall(C_Item.GetItemID, item)
	return ok and id or nil
end

local function OnPost(kind, item, duration, quantity)
	local id = ItemIDOf(item)
	if not id or not quantity or quantity <= 0 then return end
	local ok, deposit
	if kind == "commodity" then
		ok, deposit = pcall(C_AuctionHouse.CalculateCommodityDeposit, id, duration, quantity)
	else
		ok, deposit = pcall(C_AuctionHouse.CalculateItemDeposit, item, duration, quantity)
	end
	lastPost = {
		id = id, name = ns.ItemName(id), q = quantity, left = quantity,
		deposit = ok and deposit or nil, t = time(), char = CharKey(),
	}
end

local function CommitPost()
	local p = lastPost
	if not p or time() - p.t > 30 then lastPost = nil return end
	lastPost = nil
	local posts, now = ns.db.posts, time()
	posts[#posts + 1] = p
	while posts[1] and now - posts[1].t > POSTS_KEEP do table.remove(posts, 1) end
	Trim(posts)
end

if C_AuctionHouse and hooksecurefunc then
	-- Post hooks run after the call and only read: nothing changes for the AH.
	for fn, kind in pairs({
		PostCommodity = "commodity", ConfirmPostCommodity = "commodity",
		PostItem = "item", ConfirmPostItem = "item",
	}) do
		if C_AuctionHouse[fn] then
			hooksecurefunc(C_AuctionHouse, fn, function(item, duration, quantity)
				OnPost(kind, item, duration, quantity)
			end)
		end
	end
end

-- Takes `n` items of a post list (oldest first) for one item. Returns the
-- deposit they stood for, or nil when none of them was recorded.
local function TakeFromPosts(char, id, name, n)
	local lost, found = 0, false
	for _, p in ipairs(ns.db.posts) do
		if n <= 0 then break end
		if p.char == char and p.left > 0 and ((id and p.id == id) or (not id and p.name == name)) then
			local take = min(p.left, n)
			p.left, n = p.left - take, n - take
			if p.deposit then lost, found = lost + p.deposit * take / p.q, true end
		end
	end
	return found and floor(lost + 0.5) or nil
end

---------------------------------------------------------------------------
-- Mail
--
-- A mail has no ID, and is listed again at every visit until it is collected.
-- It is recognised by its character, kind, item, count, price and expiry
-- time. Each saved entry matches at most one listed mail, so identical
-- sales all count.
---------------------------------------------------------------------------
local openedAt

local function Pattern(fmt, fallback)
	fmt = type(fmt) == "string" and fmt or fallback
	fmt = fmt:gsub("%%s", "\001")                          -- the item name goes there
	fmt = fmt:gsub("([%%%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")  -- the rest is literal
	return "^" .. fmt:gsub("\001", "(.+)") .. "$"
end
local EXPIRED = Pattern(AUCTION_EXPIRED_MAIL_SUBJECT, "Auction expired: %s")
local CANCELLED = Pattern(AUCTION_REMOVED_MAIL_SUBJECT, "Auction cancelled: %s")
local OUTBID = Pattern(AUCTION_OUTBID_MAIL_SUBJECT, "Outbid on %s")

-- Finds the saved entry for a listed mail, or nil. `used` keeps each entry
-- to one mail per reading.
local function Match(list, used, char, exp, drift, same)
	local best, bestGap
	for _, s in ipairs(list) do
		if not used[s] and s.char == char and same(s)
			and exp >= s.exp - EXPIRY_SLOP - s.slack and exp <= s.exp + EXPIRY_SLOP + drift then
			local gap = abs(exp - s.exp)
			if not best or gap < bestGap then best, bestGap = s, gap end
		end
	end
	if best then
		used[best] = true
		if exp < best.exp then
			best.slack = max(0, best.slack - (best.exp - exp))
			best.exp = exp
		end
	end
	return best
end

local function EventTime(now, exp)
	return max(now - MAIL_DAYS * DAY, min(now, exp - MAIL_DAYS * DAY))
end

local function ReadInbox()
	if not openedAt or not ns.db then return end
	local now, char = time(), CharKey()
	local sales, unsold, purchases = ns.db.sales, ns.db.unsold, ns.db.purchases
	-- The time left may be as old as the list itself: allow for that drift.
	local drift = max(0, now - openedAt)
	local used, added = {}, 0
	for i = 1, GetInboxNumItems() or 0 do
		local _, _, _, subject, _, _, daysLeft = GetInboxHeaderInfo(i)
		local exp = daysLeft and floor(now + daysLeft * DAY)
		local kind, item, buyer, bid, _, _, cut, _, _, _, count = GetInboxInvoiceInfo(i)
		if not exp then
			-- header not loaded yet: read again at the next update
		elseif kind == "seller" and item and bid and bid > 0 then
			-- Older clients give no count: the subject ends with "(20)".
			local n = (count and count > 0) and count
				or tonumber((subject or ""):match("%((%d+)%)%s*$")) or 1
			if not Match(sales, used, char, exp, drift, function(s)
				return s.name == item and s.n == n and s.gross == bid
			end) then
				local s = {
					name = item, n = n, gross = bid, net = bid - (cut or 0), buyer = buyer, char = char,
					t = EventTime(now, exp), exp = exp, slack = drift,
				}
				sales[#sales + 1] = s
				used[s] = true
				TakeFromPosts(char, nil, item, n) -- sold: its deposit came back
				added = added + 1
			end
		elseif kind == "buyer" and item and bid and bid > 0 and not (subject or ""):match(OUTBID) then
			-- Auction won: the item is attached (until collected), the
			-- invoice gives the seller and what you paid.
			local _, id, _, attached = GetInboxItem(i, 1)
			local n = (count and count > 0) and count or attached
				or tonumber((subject or ""):match("%((%d+)%)%s*$")) or 1
			if not Match(purchases, used, char, exp, drift, function(p)
				return p.name == item and p.n == n and p.price == bid
			end) then
				local p = {
					id = id, name = item, n = n, price = bid, seller = buyer, char = char,
					t = EventTime(now, exp), exp = exp, slack = drift,
				}
				purchases[#purchases + 1] = p
				used[p] = true
				added = added + 1
			end
		elseif not kind and subject then
			local how = (subject:match(EXPIRED) and "expired") or (subject:match(CANCELLED) and "cancelled")
			local name, id, _, n = GetInboxItem(i, 1)
			if how and id and n and n > 0 then
				name = name or ns.ItemName(id) or subject:match(EXPIRED) or subject:match(CANCELLED)
				if not Match(unsold, used, char, exp, drift, function(s)
					return s.id == id and s.n == n and s.how == how
				end) then
					local u = {
						id = id, name = name, n = n, how = how, char = char,
						t = EventTime(now, exp), exp = exp, slack = drift,
						deposit = TakeFromPosts(char, id, name, n),
					}
					unsold[#unsold + 1] = u
					used[u] = true
					added = added + 1
				end
			end
		end
	end
	Trim(sales)
	Trim(unsold)
	Trim(purchases)
	if added > 0 then
		if ns.RefreshSales then ns.RefreshSales() end
		if ns.RefreshPurchases then ns.RefreshPurchases() end
		if ns.RefreshUnsold then ns.RefreshUnsold() end
		if ns.RefreshOverview then ns.RefreshOverview() end
		if ns.RefreshUI then ns.RefreshUI() end
	end
end
ns.ReadInbox = ReadInbox

local pending = false
local money
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event)
	if event == "MAIL_SHOW" then
		openedAt = time()
	elseif event == "MAIL_CLOSED" then
		openedAt = nil
	elseif event == "MAIL_INBOX_UPDATE" then
		if openedAt and not pending then
			pending = true
			C_Timer.After(0.2, function() pending = false ReadInbox() end)
		end
	elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
		CommitPost()
	elseif event == "PLAYER_MONEY" then
		-- The deposit leaving your money also confirms the post.
		local now = GetMoney()
		if lastPost and money and now < money then CommitPost() end
		money = now
	elseif event == "AUCTION_HOUSE_SHOW" then
		money = GetMoney()
	end
end)
for _, e in ipairs({
	"MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE",
	"AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_AUCTION_CREATED", "PLAYER_MONEY",
}) do
	pcall(ev.RegisterEvent, ev, e)
end

---------------------------------------------------------------------------
-- Periods shared by the Overview, Sales, Purchases and Unsold tabs
---------------------------------------------------------------------------
ns.PERIODS = { { "Today", 1, true }, { "Last 7 days", 7 }, { "Last 30 days", 30 }, { "All time" } }
local DEFAULT_PERIOD = 3 -- last 30 days

-- The period picked, one for all the tabs and kept between sessions
-- (ns.db.period).
function ns.Period()
	local i = ns.db and ns.db.period
	return ns.PERIODS[i or 0] and i or DEFAULT_PERIOD
end

-- Picks the next period (wraps around) for all the tabs.
function ns.NextPeriod()
	ns.db.period = ns.Period() % #ns.PERIODS + 1
end

-- Start of period i, and the start of the period of same length before it
-- (nil for "All time").
function ns.PeriodStart(i)
	local p = ns.PERIODS[i]
	if not p[2] then return 0, nil end
	local since
	if p[3] then
		local d = date("*t")
		since = time({ year = d.year, month = d.month, day = d.day, hour = 0 })
	else
		since = time() - p[2] * DAY
	end
	return since, since - p[2] * DAY
end
