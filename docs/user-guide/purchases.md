# Purchases tab

Open your mailbox: the addon reads the "auction won" mails without opening or collecting them ([ADR 0012](../adr/0012-purchases-from-mail-invoices.md)). The tab shows one line per item:

| Column | Meaning |
|---|---|
| **Bought** | the quantity |
| **Min / Avg / Max** | the price paid for one item; for ammo (marked /200), for 200 |
| **Trend** | your average purchase price vs the period before; red when you paid more, green when you paid less |
| **Spent** | what you paid, all purchases together |

The total at the bottom also compares what you spent with the period before. The magnifier searches the AH for the item.

A purchase is counted once, even if you open the mailbox many times before collecting the mail. It is dated from the mail's expiry, minus 30 days. "Outbid" mails are not purchases and are ignored.
