# 0005. Record sales and unsold items from AH mail

Status: Accepted

## Context

The player wants to know what they sold and for how much. Each sale sends an "auction successful" mail whose invoice gives the item, the quantity, the sale price and the AH cut. A mail has no ID, though, and it is listed again at every visit until it is collected.

Rejected options:

- **Chat messages ("A buyer has been found...")**: they give no price.
- **Hooking `TakeInboxMoney`**: it misses mails collected by other addons, and a failed collect would count twice.

## Decision

This is implemented in `Mail.lua`.


When `MAIL_INBOX_UPDATE` fires while the mailbox is open, every `seller` invoice is read. A mail is identified by its character, item, quantity, price and expiry time (now + days left).

Each saved sale matches at most one listed mail, the nearest by expiry. This way identical sales each count.

The expiry is allowed to drift by:
- 120 s;
- plus the time since the mailbox was opened, because the time left may be read from a stale list.

The sale date is the expiry minus 30 days. The quantity comes from the invoice, or from the subject "(20)" on older clients.

Expired and cancelled auctions are read the same way. Their subject ("Auction expired: %s", "Auction cancelled: %s", taken from the game's global strings) gives the kind, and the attached item (`GetInboxItem`) gives the item ID and quantity.

## Consequences

- No hook and no mail is touched (see ADR 0002).
- Mails collected before the addon sees them are not counted.
- Rare undercount: two identical sales with the same expiry (within the tolerance), where one is collected before the other is listed. This can happen with more than 50 mails waiting.
- Sales are stored by item name, because the invoice gives no item ID. The Tradeskills tab matches sales to recipes by name.
