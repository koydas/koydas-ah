# Architecture

- [Overview](#overview)
- [Files](#files)
- [Module dependencies](#module-dependencies)
- [Events](#events)
- [AH scan](#ah-scan)
- [Cost evaluation](#cost-evaluation)
- [Posts, sales, purchases and unsold items](#posts-sales-purchases-and-unsold-items)
- [UI refresh](#ui-refresh)

The saved data is described in [Saved data](saved-data.md), and the reasons behind these choices in the [decision records](adr/README.md).

## Overview

The addon only listens. Game windows the player opens (profession, merchant, bank, AH, mailbox) fire events; the addon reads what they show and stores it in `KoydasAHDB`. The panel tabs and the tooltip line are drawn from that data.

```mermaid
flowchart LR
    subgraph game["WoW client"]
        prof["Profession window"]
        merchant["Merchant"]
        bank["Bank"]
        ah["Auction house"]
        mailbox["Mailbox"]
        tip["Item tooltips"]
    end

    subgraph addon["koydas-ah"]
        core["Core.lua<br/>recipes, vendor, bank,<br/>history, cost, /kah"]
        scan["Scan.lua<br/>AH scanner, AH search"]
        mail["Mail.lua<br/>posts, sales, purchases, unsold"]
        tabs["UI.lua, Overview.lua,<br/>Sales.lua, Purchases.lua, Unsold.lua"]
        tooltip["Tooltip.lua"]
        minimap["MinimapButton.lua"]
    end

    db[("KoydasAHDB")]

    prof -->|"TRADE_SKILL_*, CRAFT_*"| core
    merchant -->|"MERCHANT_*"| core
    bank -->|"BANKFRAME_*"| core
    ah -->|"search results"| scan
    ah -->|"post hooks"| mail
    mailbox -->|"MAIL_INBOX_UPDATE"| mail

    core --> db
    scan --> db
    mail --> db
    db --> tabs
    db --> tooltip
    tooltip -->|"Auction line"| tip
    minimap -->|"ns.ShowTab"| tabs
    tabs -->|"Scan buttons"| scan
```

## Files

Loaded in this order (see `koydas-ah.toc`):

| # | File | Role |
|---|---|---|
| 1 | `Core.lua` | Saved data, recipe/merchant/bank recording, price history, cost evaluation, `/kah` |
| 2 | `Scan.lua` | AH scanner (queue, throttle, modern and legacy backends) and the manual AH search |
| 3 | `UI.lua` | The panel, its tabs, shared widgets (`ns.ui`) and the Tradeskills tab |
| 4 | `Mail.lua` | Records your posts (with their deposit), and reads AH mails into sales, purchases and unsold items; shared periods |
| 5 | `Sales.lua` | The Sales tab (per-item totals, min / avg / max, trend) |
| 6 | `Purchases.lua` | The Purchases tab (per-item totals, min / avg / max, trend, spent) |
| 7 | `Unsold.lua` | The Unsold tab (items that came back, deposit lost) |
| 8 | `Overview.lua` | The Overview tab (received vs spent and deposit lost, net, donut charts, top items) |
| 9 | `Tooltip.lua` | "Auction" line in item tooltips, for the whole stack (see [ADR 0010](adr/0010-auction-price-in-item-tooltips.md)) |
| 10 | `MinimapButton.lua` | Round button on the minimap edge that opens the panel |

The files share the addon namespace `ns`. Nothing is global except the panel frame `KoydasAHPanel`, the saved variable and the `/kah` slash command.

A file loaded early calls a later one only through `ns`, at run time, and checks it exists first (`if ns.RefreshUI then ns.RefreshUI() end`). APIs that differ between clients are detected at run time too ([ADR 0001](adr/0001-runtime-api-detection.md)).

## Module dependencies

An arrow means "calls functions of". Every module also reads `ns.db`.

```mermaid
flowchart TD
    subgraph tabs["Tab modules"]
        sales["Sales.lua"]
        purchases["Purchases.lua"]
        unsold["Unsold.lua"]
        overview["Overview.lua"]
    end

    core["Core.lua"]
    scan["Scan.lua"]
    ui["UI.lua<br/>panel, ns.ui, Tradeskills tab"]
    mail["Mail.lua"]
    tooltip["Tooltip.lua"]
    minimap["MinimapButton.lua"]

    core -->|"TogglePanel, OnAuctionHouseShow, StopScan"| ui
    scan -->|"RecordHistory, VendorPrice, ItemName"| core
    ui -->|"Evaluate, ItemsForRecipe, Trend, BankCount"| core
    ui -->|"StartScan, StopScan, ScanStatus, SearchAH"| scan
    ui -->|"SoldByName"| sales
    mail -->|"ItemName"| core
    mail -->|"RefreshSales, RefreshPurchases, RefreshUnsold, RefreshOverview"| tabs
    tabs -->|"Period, PeriodStart"| mail
    tabs -->|"ns.ui widgets"| ui
    overview -->|"SalesSummary"| sales
    overview -->|"PurchasesSummary"| purchases
    overview -->|"UnsoldSummary"| unsold
    tooltip -->|"ItemIDFromLink, Money"| core
    minimap -->|"ShowTab"| ui
```

## Events

Each module has its own event frame. Events that do not exist on a client are registered inside `pcall`.

| Module | Events | What happens |
|---|---|---|
| `Core.lua` | `ADDON_LOADED` | creates `KoydasAHDB` from `ns.DEFAULTS`, sets `ns.db` |
| `Core.lua` | `TRADE_SKILL_SHOW`, `TRADE_SKILL_UPDATE`, `TRADE_SKILL_LIST_UPDATE`, `TRADE_SKILL_DATA_SOURCE_CHANGED`, `CRAFT_SHOW`, `CRAFT_UPDATE` | records the recipes, after a 0.5 s debounce |
| `Core.lua` | `MERCHANT_SHOW`, `MERCHANT_UPDATE` | records vendor prices ([ADR 0004](adr/0004-vendor-prices.md)) |
| `Core.lua` | `BANKFRAME_OPENED`, `BANKFRAME_CLOSED`, `PLAYERBANKSLOTS_CHANGED`, `PLAYERREAGENTBANKSLOTS_CHANGED`, `BAG_UPDATE_DELAYED` | snapshots the bank of the character |
| `Core.lua` | `AUCTION_HOUSE_SHOW`, `AUCTION_HOUSE_CLOSED` | sets `ns.ahOpen`, shows or hides the panel, stops the scan |
| `Core.lua` | `GET_ITEM_INFO_RECEIVED` | redraws once item names arrive |
| `Scan.lua` | `COMMODITY_SEARCH_RESULTS_UPDATED`, `ITEM_SEARCH_RESULTS_UPDATED` (modern), `REPLICATE_ITEM_LIST_UPDATE`, `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED`, `AUCTION_HOUSE_BROWSE_RESULTS_ADDED` (modern), `AUCTION_ITEM_LIST_UPDATE` (legacy) | reads the scan results, and any other AH results while no scan runs |
| `Mail.lua` | `MAIL_SHOW`, `MAIL_CLOSED`, `MAIL_INBOX_UPDATE` | reads the inbox, after a 0.2 s debounce |
| `Mail.lua` | `AUCTION_HOUSE_SHOW`, `AUCTION_HOUSE_AUCTION_CREATED`, `PLAYER_MONEY` | confirms the last post |
| `UI.lua` | `BAG_UPDATE_DELAYED` | redraws the Tradeskills tab (bag counts) |
| `MinimapButton.lua` | `PLAYER_LOGIN` | places or hides the button |

## AH scan

`ns.StartScan(ids)` queues items: duplicates, items scanned recently and items sold by a vendor are skipped. A driver frame then sends one query per item, when the AH throttle allows it.

Two backends, chosen once at load:

- **modern** (`C_AuctionHouse`): one item search per item ID, read from the results event;
- **legacy** (`QueryAuctionItems`): exact-name search, up to 10 pages per item.

```mermaid
sequenceDiagram
    actor Player
    participant UI as UI.lua
    participant Scan as Scan.lua
    participant AH as Auction house API
    participant Core as Core.lua
    participant DB as KoydasAHDB

    Player->>UI: click Scan recipe, profession or all
    UI->>Core: ns.ItemsForRecipe(productID)
    Core-->>UI: product and reagent IDs
    UI->>Scan: ns.StartScan(ids)
    loop each queued item
        Scan->>AH: send query when not throttled
        AH-->>Scan: results event
        Scan->>DB: prices[id] = lowest unit buyout
        Scan->>Core: ns.RecordHistory(id, price)
        Core->>DB: history[id]
        Scan->>UI: ns.RefreshUI()
    end
    Scan-->>Player: Scan done, in the chat
```

The scanner state:

```mermaid
stateDiagram-v2
    [*] --> idle
    idle --> ready: StartScan
    ready --> waiting: query sent
    waiting --> ready: results read, next item or page
    waiting --> settling: legacy list event
    settling --> ready: next item or page
    waiting --> ready: timeout 8 s, retry once
    waiting --> idle: last item done
    settling --> idle: last item done
    ready --> idle: AH closed or StopScan
    waiting --> idle: AH closed or StopScan
```

**Full scan** (`ns.StartFullScan`, "Scan all"): one "get all" query for every auction of the AH, allowed once every 15 minutes (modern: `C_AuctionHouse.ReplicateItems`; legacy: `QueryAuctionItems` with `getAll`). The scanner is in the `full` state meanwhile: it waits for the list (90 s timeout), lets it settle for 1 s, then reads it 500 auctions per frame and saves the lowest unit buyout of each item. Items with no auction keep their old price.

**Passive prices**: while no scan runs, every AH result the game receives (Browse tab searches, the magnifier, the search run when posting) is read the same way and saves prices: exact when the results hold every auction of the item, otherwise only a cheaper or first price ([ADR 0011](adr/0011-passive-prices-from-ah-results.md)).

The manual search (magnifier, `ns.SearchAH`) only sends an AH query. The AH's own Browse tab shows the results ([ADR 0002](adr/0002-never-touch-blizzard-frames.md), [ADR 0003](adr/0003-no-automated-buying.md)).

## Cost evaluation

`ns.Evaluate(productID)` computes the cost of a recipe, the sale price after the AH cut, the profit and the ROI. The cost of each reagent is the cheapest way to get it, recursively:

```mermaid
flowchart TD
    start(["ns.UnitCost(id)"]) --> buy["ns.BuyPrice(id)<br/>cheapest of vendor and AH"]
    buy --> known{"Recipe known for id,<br/>depth below 4,<br/>id not being visited?"}
    known -- no --> ret_buy(["buy price"])
    known -- yes --> recipe["ns.RecipeCost(recipe)<br/>sum of ns.UnitCost(reagent) x n"]
    recipe --> complete{"Every reagent priced?"}
    complete -- no --> ret_buy
    complete -- yes --> cheaper{"cost / made<br/>below buy price?"}
    cheaper -- yes --> ret_craft(["craft cost, source Craft"])
    cheaper -- no --> ret_buy
```

Then:

| Figure | Formula |
|---|---|
| net sale | AH price x `made` x (1 - `cut` / 100) |
| profit | net sale - recipe cost (only when every reagent is priced) |
| ROI | profit / recipe cost |
| trend | latest AH price vs the average of the other prices of the last 7 days ([ADR 0006](adr/0006-price-history-and-trend.md)) |

## Posts, sales, purchases and unsold items

A mail has no ID and is listed at every visit until it is collected. `Mail.lua` therefore matches each listed mail against the saved entries, by character, item, quantity, price and expiry time ([ADR 0005](adr/0005-sales-from-mail-invoices.md), [ADR 0012](adr/0012-purchases-from-mail-invoices.md)). Deposits come from read-only hooks on the post functions ([ADR 0009](adr/0009-deposits-from-post-hooks.md)).

```mermaid
sequenceDiagram
    actor Player
    participant AH as C_AuctionHouse
    participant Mail as Mail.lua
    participant DB as KoydasAHDB
    participant Box as Mailbox

    Note over Player,Box: Posting
    Player->>AH: PostItem or PostCommodity
    AH-->>Mail: post hook, read only
    Mail->>Mail: compute the deposit, keep it as the last post
    AH-->>Mail: AUCTION_HOUSE_AUCTION_CREATED or money drop
    Mail->>DB: add to posts, with its deposit

    Note over Player,Box: Days later, at the mailbox
    Player->>Box: open the mailbox
    Box-->>Mail: MAIL_INBOX_UPDATE
    loop each mail not matched yet
        alt seller invoice
            Mail->>DB: add to sales
            Mail->>DB: take the quantity off the oldest posts
        else buyer invoice (auction won)
            Mail->>DB: add to purchases
        else Auction expired or cancelled
            Mail->>DB: add to unsold, with the deposit share of the oldest posts
        end
    end
    Mail->>Mail: RefreshSales, RefreshPurchases, RefreshUnsold, RefreshOverview
```

## UI refresh

`ns.RefreshUI()`, `ns.RefreshSales()`, `ns.RefreshPurchases()`, `ns.RefreshUnsold()` and `ns.RefreshOverview()` redraw the Tradeskills, Sales, Purchases, Unsold and Overview tabs. Each does nothing unless its tab is visible, so they can be called freely after any change.

The panel opens beside `AuctionHouseFrame` (or `AuctionFrame` on legacy clients) when the AH opens, and in the centre of the screen otherwise. It is anchored to the AH window but never changes it ([ADR 0002](adr/0002-never-touch-blizzard-frames.md), [ADR 0008](adr/0008-tabbed-panel.md)).

The Overview donut charts are drawn with horizontal strips of plain colour: no masks or rotated textures, so they work on every client.
