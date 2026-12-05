# 0003. No automated buying

Status: Accepted

## Context

An earlier version bought missing reagents: it asked for a quote, then confirmed (`StartCommoditiesPurchase` / `ConfirmCommoditiesPurchase`, `PlaceBid`). In practice the flow failed, and it was confusing. The player asked to remove it entirely.

## Decision

The addon never buys anything. It shows how many of each reagent are left to buy and what they cost. A magnifier runs the AH search, and the player buys in the AH window.

## Consequences

- There is no risk of an unwanted purchase, and no purchase code to maintain.
- Buying takes a few more clicks.
- Do not add buying again without an explicit request.
