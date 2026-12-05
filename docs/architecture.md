# Architecture

## Files

Loaded in this order (see `koydas-ah.toc`):

| File | Role |
|---|---|
| `Core.lua` | Saved data, recipe/merchant/bank recording, price history, cost evaluation, `/kah` |
| `Scan.lua` | AH scanner (queue, throttle, modern and legacy backends) and the manual AH search |
| `UI.lua` | The panel, its tabs, shared widgets (`ns.ui`) and the Tradeskills tab |
| `Mail.lua` | Records your posts (with their deposit), and reads AH mails into sales and unsold items; shared periods |
| `Sales.lua` | The Sales tab (per-item totals, min / avg / max, trend) |
| `Unsold.lua` | The Unsold tab (items that came back, deposit lost) |
| `Overview.lua` | The Overview tab (received vs deposit lost, net, donut charts, top items) |
| `Tooltip.lua` | "Auction" line in item tooltips, for the whole stack (see [ADR 0010](adr/0010-auction-price-in-item-tooltips.md)) |
| `MinimapButton.lua` | Round button on the minimap edge that opens the panel |

The files share the addon namespace `ns`. Nothing is global except the panel frame `KoydasAHPanel` and the saved variable.

## Saved data

`KoydasAHDB` is account-wide, so a recipe recorded on one character can be priced on any other.

| Key | Content |
|---|---|
| `recipes[productID]` | `{ name, prof, profs = { [profession] = true }, made, reagents = { { id, n } } }` |
| `prices[itemID]` | `{ p = lowest unit buyout or nil, q = quantity listed, t = scan time }` |
| `history[itemID]` | `{ { t, p }, ... }`, oldest first, at most 90 entries, one per hour at most |
| `vendor[itemID]` | unit price recorded at a merchant |
| `names[itemID]` | item name, used while the item cache is cold |
| `bank["Name-Realm"]` | `{ [itemID] = count }` snapshot taken at the bank |
| `sales` | `{ { name, n, gross, net, buyer, char, t, exp, slack }, ... }`, at most 3000 |
| `unsold` | `{ { id, name, n, how = "expired" or "cancelled", deposit, char, t, exp, slack }, ... }`, at most 3000 |
| `posts` | `{ { id, name, q, left, deposit, char, t }, ... }`: your auctions, kept 40 days |
| `cut`, `profFilter`, `minimapAngle`, `minimapHidden` | settings (`tab` = the tab shown) |

## Flows

**Recipes.** Opening a profession window fires `TRADE_SKILL_*` or `CRAFT_*` events. After a 0.5 s debounce, the recipes are read through `C_TradeSkillUI` or the legacy `GetTradeSkill*` / `GetCraft*` API.

**AH prices.** `ns.StartScan(ids)` queues items. On each frame, the driver sends one query when the AH throttle allows it, waits for the results event, then stores the lowest unit buyout in `prices` and `history`. Vendor items are skipped.

**Cost.** `ns.Evaluate(productID)` computes:
- the cost of each reagent: the cheapest of vendor, AH and crafting it, recursively (depth 4, with a cycle guard);
- the sale price after the AH cut;
- the profit and ROI.

**Posts.** Read-only hooks on `C_AuctionHouse.PostCommodity` / `PostItem` (and their `Confirm` variants) compute the deposit. The post is saved once `AUCTION_HOUSE_AUCTION_CREATED` fires, or once your money drops (see [ADR 0009](adr/0009-deposits-from-post-hooks.md)).

**Mail.** On `MAIL_INBOX_UPDATE` while the mailbox is open, every mail is matched against the saved entries (see [ADR 0005](adr/0005-sales-from-mail-invoices.md)):
- an unmatched `seller` invoice is a new sale, and takes its quantity off the oldest posts of that item;
- an unmatched "Auction expired: X" or "Auction cancelled: X" mail is a new unsold entry. Its deposit is its share of the oldest posts of that item.

**UI.** `ns.RefreshUI()`, `ns.RefreshSales()`, `ns.RefreshUnsold()` and `ns.RefreshOverview()` redraw the Tradeskills, Sales, Unsold and Overview tabs. The Overview donut charts are drawn with horizontal strips of plain colour (no masks or rotated textures, so they work on every client). Each does nothing unless its tab is visible.
