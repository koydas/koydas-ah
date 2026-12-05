# Koydas - AH

A World of Warcraft addon for crafters who sell at the auction house. It answers two questions:

- **Should I craft this?** It compares an item's AH price with the cost of its reagents.
- **What did I sell, and for how much?** It keeps a log of your AH sales.
- **What didn't sell, and what did it cost me?** It lists the auctions that came back, with the deposit lost.
- **Overall, does the AH pay?** It compares what your sales brought in with the deposits lost, with charts.
- **What is it worth at the AH?** Item tooltips show an "Auction" line below the sell price.

Client: `_forever_` (Interface 16001, version 1.60.1), English locale. Version: 0.15.0.

## Installation

Copy the `koydas-ah` folder into `Interface/AddOns/` and restart the game. A `/reload` does not load files that are new to the addon.

## Usage

The panel opens next to the auction house, on the tab you used last (Overview the first time). `/kah` opens it anywhere. So does the round coin button on the edge of the minimap: click for the tab used last, right-click for Tradeskills, drag to move the button. Escape, or B on a gamepad, closes it. It has four tabs: Overview, Sales, Unsold and Tradeskills.

### Overview tab

For the period picked at the top left:

- **Received**, **Deposit lost** and **Net (delta)** = Received - Deposit lost, with the share of your income lost in deposits;
- a **Gold** donut chart: received vs deposit lost;
- an **Auctions** donut chart: sold, expired and cancelled auctions, with the share that sold in the centre;
- the **top earners** and the **biggest losses**, one bar per item; the magnifier searches the AH for the item;
- each figure vs the period before (green: good news, red: bad news).

### Sales tab

Open your mailbox: the addon reads the "auction successful" mails without opening or collecting them. The tab shows one line per item:

- **Sold**: the quantity;
- **Min / Avg / Max**: the price of one item;
- **Trend**: your average sale price vs the period before (today vs yesterday, the last 7 days vs the 7 days before...);
- **Received**: what you got after the AH cut.

The total at the bottom also compares what you received with the period before. The button at the top left picks the period (today, 7 days, 30 days, all time). The magnifier searches the AH for the item.

### Unsold tab

An auction that expires, or that you cancel, comes back by mail: you get the item back, but you lose the deposit. This tab shows one line per item:

- **Returned**: the quantity that came back;
- **Expired / Cancelled**: how many auctions;
- **Deposit lost**: the sum of their deposits;
- **Last**: when it last came back.

The deposit is recorded when you post an auction with the addon loaded. For an auction posted before, it shows "?".

### Item tooltips

Below the game's "Sell price", item tooltips show **Auction**: the lowest buyout at your last scan, for the whole stack when you hover a stack in your bags, bank or mailbox. No line until the item has been scanned, or when it had no auctions.

### Tradeskills tab

1. Open each profession window once. The addon records your recipes, on every character.
2. At the AH, click **Scan recipe**, **Scan &lt;profession&gt;** (pick the profession in the filter at the top right) or **Scan all**.
3. Each recipe in the list shows:
   - **Sold 30d**: how many of the item you sold in the last 30 days;
   - **Profit per craft**;
   - **ROI**;
   - **Trend**: the item's latest AH price vs its average over the last 7 days.
4. Select a recipe and type the number of **Crafts**. You get the financial summary and every reagent: what you need, what is in your bags and bank, what is left to buy, its cost and its source.

| Source | Meaning |
|---|---|
| AH | lowest AH buyout from the last scan |
| Vendor | price recorded at a merchant |
| Vendor* | usual vendor price; becomes exact once you open a merchant that sells it |
| Craft | cheaper to craft from its own reagents |
| none / ? | no auctions / not scanned yet |

The magnifier runs an AH search for the item. Its auctions show in the AH's Browse tab, where you buy them yourself.

## Commands

| Command | Effect |
|---|---|
| `/kah` | show or hide the panel anywhere, on the tab used last |
| `/kah sales` | same as `/kah` |
| `/kah minimap` | hide or show the minimap button |
| `/kah cut <n>` | AH cut in percent (5 by default, 15 for the neutral AH) |
| `/kah reset` | clear AH prices (the price history and sales stay) |
| `/kah forget` | forget the recorded recipes |

## Limits

- Prices come from your scans. A price is only as fresh as your last scan.
- The bank is only readable at the bank: counts come from the last time you opened it, per character.
- A sale or a returned item is counted only if its mail is still in the mailbox when you open it.
- Deposits are known only for auctions posted with version 0.12.0 or later loaded.
- The addon never buys anything and never opens or changes Blizzard windows (see [ADR 0002](docs/adr/0002-never-touch-blizzard-frames.md) and [ADR 0003](docs/adr/0003-no-automated-buying.md)). The only exception: the "Auction" line added to item tooltips ([ADR 0010](docs/adr/0010-auction-price-in-item-tooltips.md)).

## Tests

Unit tests run outside the game with [busted](https://lunarmodules.github.io/busted/), against a minimal fake WoW client (`spec/helpers/wow.lua`). They cover `Core.lua` (money format, vendor/AH prices, history and trend, cost evaluation, `/kah`) and `Mail.lua` (sales, posts, unsold items and their deposit).

```bash
brew install lua luarocks
luarocks install --local busted
eval "$(luarocks path)" && ~/.luarocks/bin/busted
```

Run the last line from the addon folder. The game only loads the files listed in the `.toc`, so `spec/` and `.busted` have no effect in game. The tests run on a recent Lua, not the game's Lua 5.1: avoid 5.2+ only features in the addon code.

## Documentation

- [Architecture](docs/architecture.md): files, data and flows.
- [Architecture decision records](docs/adr/README.md).

## License

MIT. See [LICENSE](LICENSE).
