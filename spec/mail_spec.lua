local wow = require("wow")
local DAY = wow.DAY

-- ADR 0005 (sales from mail invoices) and ADR 0009 (deposits from post hooks).
describe("Mail", function()
	local ns
	local BAR = 2840

	before_each(function()
		ns = wow.load({ "Core.lua", "Mail.lua" })
		wow.itemNames[BAR] = "Copper Bar"
		wow.fire("MAIL_SHOW")
	end)

	local function sale(bid, count, daysLeft)
		return {
			subject = "Auction successful: Copper Bar (" .. count .. ")", daysLeft = daysLeft or 29,
			invoice = { kind = "seller", item = "Copper Bar", buyer = "Bob", bid = bid, cut = bid * 0.05, count = count },
		}
	end

	local function expired(n, daysLeft)
		return {
			subject = "Auction expired: Copper Bar", daysLeft = daysLeft or 29,
			item = { name = "Copper Bar", id = BAR, n = n },
		}
	end

	local function post(q, deposit)
		wow.deposit = deposit
		C_AuctionHouse.PostCommodity(BAR, 1, q)
		wow.fire("AUCTION_HOUSE_AUCTION_CREATED")
	end

	describe("sales", function()
		it("turns a seller invoice into a sale", function()
			wow.mail = { sale(10000, 20) }
			ns.ReadInbox()
			local s = ns.db.sales[1]
			assert.are.equal(1, #ns.db.sales)
			assert.are.equal("Copper Bar", s.name)
			assert.are.equal(20, s.n)
			assert.are.equal(10000, s.gross)
			assert.are.equal(9500, s.net)
			assert.are.equal("Koydas-Realm", s.char)
			assert.are.equal(wow.now - DAY, s.t) -- 29 days left of 30
		end)

		it("does not count the same mail twice", function()
			wow.mail = { sale(10000, 20) }
			ns.ReadInbox()
			wow.now = wow.now + 3600
			wow.mail[1].daysLeft = 29 - 1 / 24
			ns.ReadInbox()
			assert.are.equal(1, #ns.db.sales)
		end)

		it("counts identical sales separately", function()
			wow.mail = { sale(10000, 20), sale(10000, 20) }
			ns.ReadInbox()
			ns.ReadInbox()
			assert.are.equal(2, #ns.db.sales)
		end)

		it("reads the count from the subject on older clients", function()
			local m = sale(5000, 7)
			m.invoice.count = nil
			wow.mail = { m }
			ns.ReadInbox()
			assert.are.equal(7, ns.db.sales[1].n)
		end)

		it("ignores the mailbox while it is closed", function()
			wow.fire("MAIL_CLOSED")
			wow.mail = { sale(10000, 20) }
			ns.ReadInbox()
			assert.are.equal(0, #ns.db.sales)
		end)
	end)

	describe("posts and unsold items", function()
		it("records a post with its deposit once the AH confirms it", function()
			post(20, 300)
			local p = ns.db.posts[1]
			assert.are.equal(BAR, p.id)
			assert.are.equal(20, p.q)
			assert.are.equal(300, p.deposit)
		end)

		it("charges the lost deposit share to an expired auction", function()
			post(20, 300)
			wow.mail = { expired(10) }
			ns.ReadInbox()
			local u = ns.db.unsold[1]
			assert.are.equal("expired", u.how)
			assert.are.equal(10, u.n)
			assert.are.equal(150, u.deposit)
			assert.are.equal(10, ns.db.posts[1].left)
		end)

		it("takes sold items off the oldest posts", function()
			post(20, 300)
			wow.mail = { sale(10000, 20) }
			ns.ReadInbox()
			assert.are.equal(0, ns.db.posts[1].left)
		end)

		it("has no deposit for an auction posted before the addon", function()
			wow.mail = { expired(5) }
			ns.ReadInbox()
			assert.is_nil(ns.db.unsold[1].deposit)
		end)
	end)

	it("periods: 'Last 7 days' starts 7 days ago", function()
		local since, before = ns.PeriodStart(2)
		assert.are.equal(wow.now - 7 * DAY, since)
		assert.are.equal(wow.now - 14 * DAY, before)
		assert.are.equal(0, (ns.PeriodStart(4)))
	end)

	it("periods: one picked period, saved in the db, wraps around", function()
		assert.are.equal(3, ns.Period()) -- last 30 days the first time
		ns.NextPeriod()
		assert.are.equal(4, ns.db.period)
		ns.NextPeriod()
		assert.are.equal(1, ns.Period())
		ns.db.period = 99 -- unknown value from an older version
		assert.are.equal(3, ns.Period())
	end)
end)
