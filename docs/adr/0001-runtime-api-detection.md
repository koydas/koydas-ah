# 0001. Detect the game API at runtime

Status: Accepted

## Context

The `_forever_` client (Interface 16001) mixes old and modern APIs:

- it has the modern auction house (`C_AuctionHouse`);
- some classic functions are gone: `GetMerchantItemInfo` is replaced by `C_MerchantFrame.GetItemInfo`;
- others are still there (`GetInboxInvoiceInfo`).

Calling a missing function raised errors. A merchant visit broke this way in 0.9.2.

## Decision

Every API that may be missing is tested before use, and the addon falls back to the other API:

- AH: `C_AuctionHouse` or `QueryAuctionItems`;
- tradeskills: `C_TradeSkillUI` or `GetTradeSkill*` / `GetCraft*`;
- merchant: `C_MerchantFrame` or `GetMerchantItemInfo`.

Events are registered through `pcall`, because some do not exist on every client.

When a function's existence is in doubt, check the client binary for its name (`strings` on the executable). Do not assume.

## Consequences

- The addon works on several client versions.
- Each fallback is code that is rarely exercised and must be kept in mind when changing a flow.
