# 0011. Passive prices from AH results

Status: Accepted

## Context

Prices come from scans, and the player has to scan again and again to keep them fresh. Yet the game already receives AH results all the time: searches in the Browse tab, the magnifier, the search the AH runs when an item is put up for sale. Those results hold the same data a scan would fetch.

## Decision

- `Scan.lua` reads every AH result the game receives while the addon's own scan is idle, and saves prices from it, as a scan would (`prices`, history).
- Modern AH: browse results (`AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` / `_ADDED`, lowest price per item), commodity and item searches (`COMMODITY_SEARCH_RESULTS_UPDATED`, `ITEM_SEARCH_RESULTS_UPDATED`).
- Legacy AH: the results page (`AUCTION_ITEM_LIST_UPDATE`), read once it has been quiet for 0.3 s.
- A price is saved as exact only when the results hold every auction of the item: a single-page legacy search, full modern results, or commodity results (sorted by price, so the first is the lowest). Otherwise a price is saved only if it is cheaper than the known one, or if none is known: the cheapest auction may be on a page not seen.
- While the addon's own scan runs, results are left to the scanner. Items sold by a vendor are skipped, as in a scan.
- Results are only read: no query is sent and no Blizzard frame is touched (ADR 0002).

## Consequences

- Prices of what the player looks at stay fresh without a scan.
- From a partial result, a first price may be higher than the real lowest one, until a scan or a complete search.
- A legacy search with the "usable items" filter can leave out auctions: it is still treated as complete when it fits on one page.
