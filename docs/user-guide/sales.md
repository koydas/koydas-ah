# Sales tab

Open your mailbox: the addon reads the "auction successful" mails without opening or collecting them ([ADR 0005](../adr/0005-sales-from-mail-invoices.md)). The tab shows one line per item:

| Column | Meaning |
|---|---|
| **Sold** | the quantity |
| **Min / Avg / Max** | the price of one item; for ammo (marked /200), of 200, as one craft makes |
| **Trend** | your average sale price vs the period before (today vs yesterday, the last 7 days vs the 7 days before...) |
| **Received** | what you got after the AH cut |

The total at the bottom also compares what you received with the period before. The magnifier searches the AH for the item.

A sale is counted once, even if you open the mailbox many times before collecting the mail. It is dated from the mail's expiry, minus 30 days.
