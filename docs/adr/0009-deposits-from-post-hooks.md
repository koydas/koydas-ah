# 0009. Deposits from read-only post hooks

Status: Accepted

## Context

The Unsold tab shows what an auction that did not sell cost you: its deposit. The returned item comes back with the mail, but the "Auction expired" and "Auction cancelled" mails don't say what the deposit was. `C_AuctionHouse.GetOwnedAuctions` doesn't give it either.

Rejected options:

- **Estimating the deposit from the vendor price**: the duration and this server's rates are unknown.
- **Inferring it from the money drop alone**: you can't tell which item it was for.

## Decision

- `hooksecurefunc` post-hooks on `C_AuctionHouse.PostCommodity`, `PostItem`, `ConfirmPostCommodity` and `ConfirmPostItem`. Each hook computes the deposit with `CalculateCommodityDeposit` / `CalculateItemDeposit` and keeps it as the pending post.
- The pending post is saved when `AUCTION_HOUSE_AUCTION_CREATED` fires, or when your money drops. If neither happens within 30 s, it is dropped.
- Posts form a list per character with the quantity left: `{ id, name, q, left, deposit }`.
  - A sale takes its quantity off the oldest posts of that item, because its deposit came back.
  - An unsold item takes its quantity off them too, and its loss is `deposit × taken / posted`.
- Posts are kept 40 days.

## Consequences

- Deposits are exact for auctions posted with the addon loaded. Older auctions show "?".
- Matching by "oldest post first" can attribute a deposit to the wrong post of the same item, if two of them had different durations.
- The hooks never change arguments or results, and never touch a frame (ADR 0002). If the post functions are missing, nothing is hooked (ADR 0001).
