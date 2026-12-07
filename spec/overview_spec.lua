local wow = require("wow")
local DAY = wow.DAY

-- Overview.lua: totals and costs per item (ADR 0012: purchases are gold out).
describe("Overview", function()
	local ns
	local ORE, BAR = 2770, 2840

	before_each(function()
		ns = wow.load({ "Core.lua", "Mail.lua", "Sales.lua", "Purchases.lua", "Unsold.lua", "Overview.lua" }, nil, { ui = true })
		wow.itemNames[BAR] = "Copper Bar"
		wow.itemNames[ORE] = "Copper Ore"
	end)

	local T = function(ago) return wow.now - (ago or 3600) end

	local function sell(name, n, gross, net, ago)
		table.insert(ns.db.sales, { name = name, n = n, gross = gross, net = net, t = T(ago) })
	end
	local function buy(id, name, n, price, ago)
		table.insert(ns.db.purchases, { id = id, name = name, n = n, price = price, t = T(ago) })
	end
	local function back(id, name, n, how, deposit, ago)
		table.insert(ns.db.unsold, { id = id, name = name, n = n, how = how, deposit = deposit, t = T(ago) })
	end

	describe("totals", function()
		it("nets received minus spent minus deposits lost", function()
			sell("Copper Bar", 10, 10000, 9500)
			buy(ORE, "Copper Ore", 20, 4000)
			buy(BAR, "Copper Bar", 1, 100)
			back(BAR, "Copper Bar", 5, "expired", 50)
			back(BAR, "Copper Bar", 5, "cancelled", nil) -- deposit unknown
			local t = ns.OverviewTotals(0)
			assert.are.equal(9500, t.received)
			assert.are.equal(4100, t.spent)
			assert.are.equal(50, t.lost)
			assert.are.equal(1, t.unknown)
			assert.are.equal(9500 - 4100 - 50, t.net)
			assert.are.equal(1, t.sold)
			assert.are.equal(2, t.bought)
			assert.are.equal(2, t.returned)
			assert.are.equal(1, t.expired)
			assert.are.equal(1, t.cancelled)
		end)

		it("goes negative when you spend more than you receive", function()
			sell("Copper Bar", 1, 1000, 950)
			buy(ORE, "Copper Ore", 20, 4000)
			assert.are.equal(950 - 4000, ns.OverviewTotals(0).net)
		end)

		it("splits the current period from the one before", function()
			buy(ORE, "Copper Ore", 1, 300, 2 * DAY)  -- this week
			buy(ORE, "Copper Ore", 1, 700, 10 * DAY) -- the week before
			local since, before = ns.PeriodStart(2)  -- last 7 days
			assert.are.equal(300, ns.OverviewTotals(since).spent)
			assert.are.equal(700, ns.OverviewTotals(before, since).spent)
		end)

		it("is all zero without data", function()
			local t = ns.OverviewTotals(0)
			assert.are.equal(0, t.net)
			assert.are.equal(0, t.bought)
		end)
	end)

	describe("costs per item", function()
		it("adds what an item cost to buy and the deposits it lost", function()
			buy(BAR, "Copper Bar", 1, 100)
			back(BAR, "Copper Bar", 5, "expired", 50)
			buy(ORE, "Copper Ore", 20, 4000)
			local costs = ns.CostsByItem(0)
			assert.are.equal(2, #costs)
			assert.are.same({ name = "Copper Ore", amount = 4000, id = ORE }, costs[1])
			assert.are.same({ name = "Copper Bar", amount = 150, id = BAR }, costs[2])
		end)

		it("leaves out returned items with no known deposit", function()
			back(BAR, "Copper Bar", 5, "expired", nil)
			assert.are.same({}, ns.CostsByItem(0))
		end)

		it("searches by name when the item ID is unknown", function()
			buy(nil, "Mystery Item", 1, 100)
			assert.are.equal("Mystery Item", ns.CostsByItem(0)[1].id)
		end)

		it("only counts the period", function()
			buy(ORE, "Copper Ore", 1, 100, 10 * DAY)
			assert.are.same({}, ns.CostsByItem(wow.now - 7 * DAY))
		end)
	end)
end)
