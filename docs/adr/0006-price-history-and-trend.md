# 0006. Keep a price history; trend against 7 days

Status: Accepted

## Context

A single AH price says nothing about whether the market is high or low right now. The player wants to spot trends.

## Decision

- Every scan appends the lowest price to `history[itemID]`.
- Scans less than an hour apart replace each other.
- At most 90 entries are kept per item.
- Trend = the latest price vs the average of the earlier entries of the last 7 days, shown as "+x%".

## Consequences

- The trend needs at least two scans more than an hour apart within the 7 days. Until then, it shows "-".
- The trend follows the sale price only. Reagent prices are in the history too, so a trend on cost or profit can be added later.
- `/kah reset` keeps the history.
