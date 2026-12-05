local wow = require("wow")
local DAY = wow.DAY

describe("Core", function()
	local ns

	before_each(function()
		ns = wow.load({ "Core.lua" })
	end)

	describe("saved data", function()
		it("fills the defaults on first load", function()
			assert.are.equal(ns.db, KoydasAHDB)
			assert.are.equal(5, ns.db.cut)
			assert.are.same({}, ns.db.recipes)
			assert.are.same({}, ns.db.sales)
		end)

		it("keeps existing data and cleans empty profession names", function()
			ns = wow.load({ "Core.lua" }, {
				cut = 15,
				recipes = { [10] = { prof = "", profs = { [""] = true, Tailoring = true }, made = 1, reagents = {} } },
			})
			assert.are.equal(15, ns.db.cut)
			assert.are.same({ Tailoring = true }, ns.db.recipes[10].profs)
			assert.are.equal("Tailoring", ns.db.recipes[10].prof)
			assert.are.same({}, ns.db.prices) -- missing keys added
		end)
	end)

	describe("ns.Money", function()
		it("splits copper into gold, silver and copper", function()
			assert.are.equal("1g 23s 45c", wow.plainMoney(ns.Money(12345)))
		end)

		it("leaves zero parts out", function()
			assert.are.equal("2g", wow.plainMoney(ns.Money(20000)))
			assert.are.equal("5s 1c", wow.plainMoney(ns.Money(501)))
			assert.are.equal("0c", wow.plainMoney(ns.Money(0)))
		end)

		it("rounds and signs", function()
			assert.are.equal("-1s", wow.plainMoney(ns.Money(-100)))
			assert.are.equal("+3c", wow.plainMoney(ns.Money(2.6, true)))
			assert.are.equal("0c", wow.plainMoney(ns.Money(0, true)))
		end)

		it("shows a grey ? for an unknown price", function()
			assert.are.equal("|cff888888?|r", ns.Money(nil))
		end)
	end)

	describe("ns.Age", function()
		it("formats elapsed time", function()
			assert.are.equal("just now", ns.Age(wow.now - 30))
			assert.are.equal("5m ago", ns.Age(wow.now - 5 * 60))
			assert.are.equal("3h ago", ns.Age(wow.now - 3 * 3600))
			assert.are.equal("2d ago", ns.Age(wow.now - 2 * DAY))
			assert.are.equal("", ns.Age(nil))
		end)
	end)

	it("ns.ItemIDFromLink reads the item ID", function()
		assert.are.equal(4366, ns.ItemIDFromLink("|cffffffff|Hitem:4366::::::::60:::::|h[Target Dummy]|h|r"))
		assert.is_nil(ns.ItemIDFromLink("|Henchant:7418|h[Enchant]|h"))
		assert.is_nil(ns.ItemIDFromLink(nil))
	end)

	describe("buy price (ADR 0004)", function()
		it("uses the built-in vendor price, flagged as estimated", function()
			local p, src = ns.BuyPrice(2320) -- Coarse Thread
			assert.are.equal(10, p)
			assert.are.equal("vendorEst", src)
		end)

		it("prefers a recorded merchant price", function()
			ns.db.vendor[2320] = 8
			local p, src = ns.BuyPrice(2320)
			assert.are.equal(8, p)
			assert.are.equal("vendor", src)
		end)

		it("uses the AH price when it is lower than the vendor", function()
			ns.db.prices[2320] = { p = 5, q = 100, t = wow.now }
			local p, src = ns.BuyPrice(2320)
			assert.are.equal(5, p)
			assert.are.equal("ah", src)
		end)

		it("tells a scanned item with no listing from a never scanned one", function()
			ns.db.prices[1] = { q = 0, t = wow.now }
			assert.are.equal("none", select(2, ns.BuyPrice(1)))
			assert.are.equal("unknown", select(2, ns.BuyPrice(2)))
		end)
	end)

	describe("price history and trend (ADR 0006)", function()
		it("merges scans less than an hour apart", function()
			ns.RecordHistory(1, 100)
			wow.now = wow.now + 1800
			ns.RecordHistory(1, 120)
			assert.are.equal(1, #ns.db.history[1])
			assert.are.equal(120, ns.db.history[1][1].p)
			wow.now = wow.now + 3600
			ns.RecordHistory(1, 130)
			assert.are.equal(2, #ns.db.history[1])
		end)

		it("keeps at most 90 entries", function()
			for i = 1, 100 do
				wow.now = wow.now + 3600
				ns.RecordHistory(1, i)
			end
			assert.are.equal(90, #ns.db.history[1])
			assert.are.equal(11, ns.db.history[1][1].p)
		end)

		it("compares the latest price with the average of the last 7 days", function()
			local t0 = wow.now
			ns.db.history[1] = {
				{ t = t0 - 10 * DAY, p = 1000 }, -- too old: ignored
				{ t = t0 - 3 * DAY, p = 100 },
				{ t = t0 - 2 * DAY, p = 300 },
				{ t = t0, p = 300 },
			}
			local pct, n = ns.Trend(1)
			assert.are.equal(50, pct)
			assert.are.equal(2, n)
		end)

		it("has no trend with a single price", function()
			ns.RecordHistory(1, 100)
			assert.is_nil(ns.Trend(1))
		end)
	end)

	describe("ns.Evaluate", function()
		local PRODUCT, ORE, BAR, THREAD = 100, 2770, 2840, 2320

		before_each(function()
			ns.db.recipes[PRODUCT] = { name = "Thing", made = 1, reagents = { { id = BAR, n = 2 }, { id = THREAD, n = 1 } } }
			ns.db.prices[BAR] = { p = 50, q = 10, t = wow.now }
			ns.db.prices[PRODUCT] = { p = 1000, q = 3, t = wow.now }
		end)

		it("computes cost, sale after the AH cut, profit and ROI", function()
			local e = ns.Evaluate(PRODUCT)
			assert.is_true(e.cost.complete)
			assert.are.equal(110, e.cost.total) -- 2 x 50 + 10 (thread at the vendor)
			assert.are.equal(950, e.net)        -- 1000 - 5 %
			assert.are.equal(840, e.profit)
			assert.are.near(763.6, e.pct, 0.1)
		end)

		it("follows /kah cut", function()
			SlashCmdList.KOYDASAH("cut 15")
			assert.are.equal(850, ns.Evaluate(PRODUCT).net)
		end)

		it("crafts a reagent when it is cheaper than buying it", function()
			ns.db.recipes[BAR] = { name = "Bar", made = 2, reagents = { { id = ORE, n = 1 } } }
			ns.db.prices[ORE] = { p = 20, q = 50, t = wow.now }
			local line = ns.Evaluate(PRODUCT).cost.lines[1]
			assert.are.equal("craft", line.src)
			assert.are.equal(10, line.unit) -- one ore makes two bars
		end)

		it("leaves the cost incomplete when a reagent has no price", function()
			ns.db.prices[BAR] = nil
			local e = ns.Evaluate(PRODUCT)
			assert.is_false(e.cost.complete)
			assert.is_nil(e.profit)
		end)

		it("survives recipes that need each other", function()
			ns.db.recipes[1] = { made = 1, reagents = { { id = 2, n = 1 } } }
			ns.db.recipes[2] = { made = 1, reagents = { { id = 1, n = 1 } } }
			local e = ns.Evaluate(1)
			assert.is_false(e.cost.complete)
		end)

		it("lists every item to scan for a recipe, once", function()
			ns.db.recipes[BAR] = { made = 1, reagents = { { id = ORE, n = 1 } } }
			assert.are.same({ PRODUCT, BAR, ORE, THREAD }, ns.ItemsForRecipe(PRODUCT))
		end)
	end)

	describe("/kah", function()
		it("is registered under its new name", function()
			assert.are.equal("/kah", SLASH_KOYDASAH1)
		end)

		it("rejects an invalid cut", function()
			SlashCmdList.KOYDASAH("cut 150")
			assert.are.equal(5, ns.db.cut)
			assert.matches("Usage: /kah cut", wow.chat[#wow.chat], 1, true)
		end)

		it("reset clears AH prices but keeps the history", function()
			ns.db.prices[1] = { p = 1 }
			ns.RecordHistory(1, 1)
			SlashCmdList.KOYDASAH("reset")
			assert.are.same({}, ns.db.prices)
			assert.are.equal(1, #ns.db.history[1])
		end)
	end)
end)
