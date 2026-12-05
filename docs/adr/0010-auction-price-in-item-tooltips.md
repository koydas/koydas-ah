# 0010. Auction price in item tooltips

Status: Accepted

## Context

The game's item tooltip shows the vendor "Sell price". The player wants the AH price right below it, without opening the panel.

ADR 0002 forbids showing, hiding or changing Blizzard frames, because tainted code that shows or hides them blocks gamepad actions.

## Decision

- `Tooltip.lua` adds one line, "Auction: <price>", to item tooltips. The price is the lowest unit buyout of the last scan (`prices[itemID].p`), times the stack size. The stack size is read, without changing anything, from the item button that owns the tooltip: its `count`, or else its bag slot, used only when that slot holds the same item. It is 1 when unknown, as for a chat link. There is no line for an item never scanned, or scanned with no auctions.
- The line is added only from a post-hook, after the game has filled the tooltip: `TooltipDataProcessor.AddTooltipPostCall` when the client has it, otherwise `HookScript("OnTooltipSetItem")` on `GameTooltip` and `ItemRefTooltip` (ADR 0001).
- The addon never calls `Show`, `Hide`, `SetOwner` or `SetPoint` on these tooltips. Adding a line is the only exception to ADR 0002, and it changes no secure state.

## Consequences

- The price is only as fresh as the last scan of the item. For a stack it assumes every item sells at the lowest unit buyout.
- If a gamepad action is ever blocked again with this file loaded, this hook is the first suspect: remove `Tooltip.lua` from the `.toc` to check.
