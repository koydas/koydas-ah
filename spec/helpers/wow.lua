-- Minimal fake WoW client for the specs: just the globals the tested files
-- touch at load time and in the tested functions. Each call to `wow.load`
-- starts from a fresh client, a fresh `ns` and no saved data.
local wow = {}

local ADDON = "koydas-ah"
local ROOT = (debug.getinfo(1, "S").source:match("^@(.*)spec/helpers/wow%.lua$") or "./")

-- Controllable clock: `time()` returns wow.now, `time(t)` / `date` are real.
wow.now = 1700000000
local function fakeTime(t)
	if t then return os.time(t) end
	return wow.now
end

-- Catch-all widget for the UI files: any method is a no-op that returns
-- another widget (CreateTexture, CreateFontString...). Enough to load the tab
-- files and test their data functions, not to check their layout.
local Widget
local widgetMeta = { __index = function() return function() return Widget() end end }
Widget = function() return setmetatable({}, widgetMeta) end
wow.Widget = Widget

local frames
local function CreateFrame(_, name)
	local f = setmetatable({ scripts = {}, events = {} }, widgetMeta)
	function f:SetScript(what, fn) self.scripts[what] = fn end
	function f:GetScript(what) return self.scripts[what] end
	function f:RegisterEvent(e) self.events[e] = true end
	function f:UnregisterEvent(e) self.events[e] = nil end
	frames[#frames + 1] = f
	if name then _G[name] = f end
	return f
end

-- Sends an event to every fake frame registered for it.
function wow.fire(event, ...)
	for _, f in ipairs(frames) do
		if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
	end
end

-- Fresh client. `opts.mail` is a list of fake mails (see Mail spec).
local function install()
	frames = {}
	wow.chat = {}
	wow.itemNames = {}
	wow.money = 100000
	wow.mail = {}
	wow.deposit = 0

	_G.time = fakeTime
	_G.date = os.date
	_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
	_G.CreateFrame = CreateFrame
	_G.UIParent = {}
	_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) wow.chat[#wow.chat + 1] = msg end }
	_G.SlashCmdList = {}
	_G.C_Timer = { After = function(_, fn) fn() end } -- timers run at once
	_G.UnitName = function() return "Koydas" end
	_G.GetRealmName = function() return "Realm" end
	_G.GetMoney = function() return wow.money end
	_G.GetItemInfo = function(id) return wow.itemNames[id] end
	_G.GetItemCount = function() return 0 end
	_G.C_Item = {
		GetItemNameByID = function(id) return wow.itemNames[id] end,
		RequestLoadItemDataByID = function() end,
		GetItemID = function(item) return item.id end,
	}
	_G.C_AuctionHouse = {
		PostCommodity = function() end,
		PostItem = function() end,
		CalculateCommodityDeposit = function() return wow.deposit end,
		CalculateItemDeposit = function() return wow.deposit end,
	}
	_G.hooksecurefunc = function(tbl, name, hook)
		local orig = tbl[name]
		tbl[name] = function(...)
			local r = { orig(...) }
			hook(...)
			return (table.unpack or unpack)(r)
		end
	end
	-- Mailbox, from wow.mail entries:
	-- { subject, daysLeft, invoice = { kind, item, buyer, bid, cut, count }, item = { name, id, n } }
	_G.GetInboxNumItems = function() return #wow.mail end
	_G.GetInboxHeaderInfo = function(i)
		local m = wow.mail[i]
		return nil, nil, nil, m.subject, nil, nil, m.daysLeft
	end
	_G.GetInboxInvoiceInfo = function(i)
		local v = wow.mail[i].invoice
		if not v then return nil end
		return v.kind, v.item, v.buyer, v.bid, nil, nil, v.cut, nil, nil, nil, v.count
	end
	_G.GetInboxItem = function(i)
		local it = wow.mail[i].item
		if not it then return nil end
		return it.name, it.id, nil, it.n
	end
	_G.KoydasAHDB = nil
end

-- Stand-in for the ns.ui that UI.lua builds: lets a tab file (Sales.lua,
-- Purchases.lua, Unsold.lua, Overview.lua) load without UI.lua.
local function StubUI()
	local ui = { panel = Widget(), AddTab = function() end, SetInfo = function() end, HideTip = function() end }
	for _, k in ipairs({ "Button", "InfoButton", "Text", "SearchButton" }) do ui[k] = Widget end
	ui.Pct = function(pct) return pct and ("%+.0f%%"):format(pct) or "-" end
	return ui
end

-- Loads the given addon files (in .toc order), then fires ADDON_LOADED so
-- that ns.db exists. `savedDB` plays the saved variable read from disk.
-- `opts.ui`: give the files a stub ns.ui, to load tab files without UI.lua.
function wow.load(files, savedDB, opts)
	install()
	_G.KoydasAHDB = savedDB
	local ns = {}
	if opts and opts.ui then ns.ui = StubUI() end
	for _, file in ipairs(files) do
		local chunk = assert(loadfile(ROOT .. file))
		chunk(ADDON, ns)
	end
	wow.fire("ADDON_LOADED", ADDON)
	return ns
end

-- "1g 23s 45c" for a ns.Money string (coin icons replaced by letters).
function wow.plainMoney(s)
	return (s:gsub("|TInterface\\MoneyFrame\\UI%-(%a+)Icon:[^|]*|t", { Gold = "g", Silver = "s", Copper = "c" }))
end

wow.DAY = 86400
return wow
