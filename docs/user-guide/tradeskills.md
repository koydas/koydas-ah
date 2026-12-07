# Tradeskills tab

## Getting prices

1. Open each profession window once. The addon records your recipes, on every character.
2. At the AH, click **Scan recipe**, **Scan &lt;profession&gt;** (pick the profession in the filter at the top right) or **Scan tradeskills** (every recipe).
3. **Scan bank** looks up every item of your bank that is not soulbound. Open your bank once on this character first: the list comes from the last time you opened it. **Scan bags** does the same for your bags.
4. **Scan all** reads every auction of the AH in one go and prices every item listed. The AH allows it once every 15 minutes, and it can take a minute. Items with no auction keep their old price.

Prices are also updated, without a scan, every time the AH shows results: your searches in the Browse tab, the magnifier, the search the AH runs when you put an item up for sale ([ADR 0011](../adr/0011-passive-prices-from-ah-results.md)).

Items sold by a vendor are not scanned: their vendor price is used.

## Reading the list

Each recipe shows:

| Column | Meaning |
|---|---|
| **Sold 30d** | how many of the item you sold in the last 30 days |
| **Profit per craft** | AH price after the cut, minus the reagent cost |
| **ROI** | profit / reagent cost |
| **Trend** | the item's latest AH price vs its average over the last 7 days ([ADR 0006](../adr/0006-price-history-and-trend.md)) |

## Planning crafts

Select a recipe and type the number of **Crafts**. You get the financial summary and every reagent: what you need, what is in your bags and bank, what is left to buy, its cost and its source.

The AH sale price is for 1 item, except for ammo (arrows, bullets): it is for 200, the number one craft makes, so it compares with the reagent cost.

| Source | Meaning |
|---|---|
| AH | lowest AH buyout from the last scan |
| Vendor | price recorded at a merchant |
| Vendor* | usual vendor price; becomes exact once you open a merchant that sells it ([ADR 0004](../adr/0004-vendor-prices.md)) |
| Craft | cheaper to craft from its own reagents |
| none / ? | no auctions / not scanned yet |

The cost of a reagent is the cheapest of buying it (vendor or AH) and crafting it, up to 4 levels deep. See [Architecture: cost evaluation](../architecture.md#cost-evaluation).
