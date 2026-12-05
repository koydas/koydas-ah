# Item tooltips

Below the game's "Sell price", item tooltips show **Auction**: the lowest buyout at your last scan.

- When you hover a stack in your bags, bank or mailbox, the price is for the whole stack.
- No line until the item has been scanned, or when it had no auctions.

This line is the only change the addon makes to a Blizzard frame. It is added from a post-hook, after the game has filled the tooltip ([ADR 0010](../adr/0010-auction-price-in-item-tooltips.md)).
