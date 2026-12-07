# 0012. Record purchases from AH mail

Status: Accepted

## Context

The player wants to see what they bought at the AH, and for how much, in a tab like the Sales tab. Each item won sends an "auction won" mail, with the item attached and an invoice of kind `buyer` that gives the item name, the seller and the price paid.

The addon never buys ([ADR 0003](0003-no-automated-buying.md)): purchases are only recorded, after the player made them in the AH window.

## Decision

This is implemented in `Mail.lua`, the same way as sales ([ADR 0005](0005-sales-from-mail-invoices.md)).

- When the mailbox lists them, every `buyer` invoice with a price becomes a purchase, saved in `purchases`. Mails whose subject matches the "Outbid on %s" global string are skipped.
- A mail is identified by its character, item name, quantity, price and expiry time, with the same matching and drift as sales: each saved purchase matches at most one listed mail.
- The item ID comes from the attached item (`GetInboxItem`), when it is there. The quantity comes from the invoice, else from the attached item, else from the subject "(20)", else 1.
- The purchase date is the expiry minus 30 days.
- `Purchases.lua` shows the Purchases tab, between Sales and Unsold, with the shared periods.

## Consequences

- No hook on the purchase functions, and no mail is touched ([ADR 0002](0002-never-touch-blizzard-frames.md)).
- Mails collected before the addon sees them are not counted, as for sales.
- The Overview tab counts purchases as gold out: Net = Received - Spent - Deposit lost. Purchases for personal use (not for crafting) lower the net too.
