local wow = require("wow")
local DAY = wow.DAY

-- Purchases.lua: per-item totals of the Purchases tab (ADR 0012).
describe("Purchases", function()
	local ns
	local ORE, BAR = 2770, 2840

	before_each(function()
		ns = wow.load({ "Core.lua", "Mail.lua", "Purchases.lua" }, nil, { ui = true })
	end)

	local function buy(id, name, n, price, ago)
		local list = ns.db.purchases
		list[#list + 1] = { id = id, name = name, n = n, price = price, char = "Koydas-Realm", t = wow.now - (ago or 3600) }
	end

	it("has nothing to show without purchases", function()
		local list, count, items, spent = ns.PurchasesSummary(0)
		assert.are.same({}, list)
		assert.are.equal(0, count)
		assert.are.equal(0, items)
		assert.are.equal(0, spent)
	end)

	it("makes one line per item, with min / max unit price and totals", function()
		buy(ORE, "Copper Ore", 20, 4000) -- 200 each
		buy(ORE, "Copper Ore", 10, 3000) -- 300 each
		buy(BAR, "Copper Bar", 1, 100)
		local list, count, items, spent = ns.PurchasesSummary(0)
		assert.are.equal(2, #list)
		assert.are.equal(3, count)
		assert.are.equal(31, items)
		assert.are.equal(7100, spent)
		local ore = list[1]
		assert.are.equal("Copper Ore", ore.name)
		assert.are.equal(ORE, ore.id)
		assert.are.equal(30, ore.n)
		assert.are.equal(7000, ore.spent)
		assert.are.equal(2, ore.buys)
		assert.are.equal(200, ore.min)
		assert.are.equal(300, ore.max)
	end)

	it("sorts by gold spent, then by name", function()
		buy(BAR, "Copper Bar", 1, 500)
		buy(ORE, "Copper Ore", 1, 900)
		buy(3576, "Tin Bar", 1, 500)
		local list = ns.PurchasesSummary(0)
		assert.are.equal("Copper Ore", list[1].name)
		assert.are.equal("Copper Bar", list[2].name)
		assert.are.equal("Tin Bar", list[3].name)
	end)

	it("keeps only the purchases of the period [since, till)", function()
		buy(ORE, "Copper Ore", 1, 100, 10 * DAY) -- before
		buy(ORE, "Copper Ore", 1, 200, 3 * DAY)  -- in
		buy(ORE, "Copper Ore", 1, 400, 0)        -- at `till`: after
		local since, till = wow.now - 7 * DAY, wow.now
		local list, count, _, spent = ns.PurchasesSummary(since, till)
		assert.are.equal(1, #list)
		assert.are.equal(1, count)
		assert.are.equal(200, spent)
	end)

	it("keeps the item ID of an older purchase when a later one has none", function()
		buy(nil, "Copper Ore", 1, 100)
		buy(ORE, "Copper Ore", 1, 100)
		assert.are.equal(ORE, ns.PurchasesSummary(0)[1].id)
	end)
end)
