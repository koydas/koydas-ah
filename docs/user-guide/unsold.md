# Unsold tab

An auction that expires, or that you cancel, comes back by mail: you get the item back, but you lose the deposit. This tab shows one line per item:

| Column | Meaning |
|---|---|
| **Returned** | the quantity that came back |
| **Expired / Cancelled** | how many auctions |
| **Deposit lost** | the sum of their deposits |
| **Last** | when it last came back |

The deposit is recorded when you post an auction with the addon loaded ([ADR 0009](../adr/0009-deposits-from-post-hooks.md)). For an auction posted before, it shows "?".
