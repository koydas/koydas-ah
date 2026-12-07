# Limits

- **Prices come from your scans and searches.** A price is only as fresh as the last time the item was scanned or showed up in an AH search ([ADR 0011](adr/0011-passive-prices-from-ah-results.md)).
- **The bank is only readable at the bank.** Counts come from the last time you opened it, per character.
- **Mail must still be there.** A sale, a purchase or a returned item is counted only if its mail is still in the mailbox when you open it (see [ADR 0005](adr/0005-sales-from-mail-invoices.md)).
- **Deposits need the addon at post time.** They are known only for auctions posted with version 0.12.0 or later loaded (see [ADR 0009](adr/0009-deposits-from-post-hooks.md)).
- **No buying, no Blizzard windows.** The addon never buys anything and never opens or changes Blizzard windows (see [ADR 0002](adr/0002-never-touch-blizzard-frames.md) and [ADR 0003](adr/0003-no-automated-buying.md)). The only exception: the "Auction" line added to item tooltips ([ADR 0010](adr/0010-auction-price-in-item-tooltips.md)).
- **English locale.** Mail subjects are matched with the game's global strings, with English fallbacks.
