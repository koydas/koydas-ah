# Saved data

`KoydasAHDB` is the only saved variable. It is account-wide, so a recipe recorded on one character can be priced on any other. `Core.lua` creates the missing keys from `ns.DEFAULTS` on `ADDON_LOADED`, then exposes the table as `ns.db`.

## Keys

| Key | Content | Written by | Limit |
|---|---|---|---|
| `recipes[productID]` | `{ name, prof, profs = { [profession] = true }, made, reagents = { { id, n } } }` | `Core.lua` (profession windows) | — |
| `prices[itemID]` | `{ p = lowest unit buyout or nil, q = quantity listed, t = scan time }` | `Scan.lua` | — |
| `history[itemID]` | `{ { t, p }, ... }`, oldest first | `Core.lua` (`ns.RecordHistory`) | 90 entries, one per hour at most |
| `vendor[itemID]` | unit price recorded at a merchant (unlimited stock only) | `Core.lua` (merchant) | — |
| `names[itemID]` | item name, used while the item cache is cold | `Core.lua` | — |
| `bank["Name-Realm"]` | `{ [itemID] = count }` snapshot taken at the bank: recipe items plus every tradable bank item | `Core.lua` (bank) | one per character |
| `sales` | `{ { name, n, gross, net, buyer, char, t, exp, slack }, ... }` | `Mail.lua` | 3000 entries |
| `purchases` | `{ { id, name, n, price, seller, char, t, exp, slack }, ... }`: "auction won" mails | `Mail.lua` | 3000 entries |
| `unsold` | `{ { id, name, n, how = "expired" or "cancelled", deposit, char, t, exp, slack }, ... }` | `Mail.lua` | 3000 entries |
| `posts` | `{ { id, name, q, left, deposit, char, t }, ... }`: your auctions | `Mail.lua` (post hooks) | kept 40 days |

## Settings

| Key | Meaning | Default |
|---|---|---|
| `cut` | AH cut in percent (`/kah cut`) | 5 |
| `profFilter` | profession picked in the Tradeskills filter | all |
| `tab` | tab shown last | Overview |
| `minimapAngle` | position of the minimap button | — |
| `minimapHidden` | minimap button hidden (`/kah minimap`) | shown |

## Relations

```mermaid
erDiagram
    RECIPES ||--o{ REAGENT : "needs"
    RECIPES ||--o| PRICES : "product priced by"
    REAGENT }o--o| PRICES : "priced by"
    REAGENT }o--o| VENDOR : "or bought at"
    PRICES ||--o{ HISTORY : "logged into"
    POSTS ||--o{ SALES : "quantity taken by"
    POSTS ||--o{ UNSOLD : "deposit shared with"

    RECIPES {
        number productID PK
        string name
        string prof
        number made
    }
    REAGENT {
        number id
        number n
    }
    PRICES {
        number itemID PK
        number p
        number q
        number t
    }
    HISTORY {
        number t
        number p
    }
    VENDOR {
        number itemID PK
        number price
    }
    POSTS {
        number id
        number q
        number left
        number deposit
        string char
    }
    SALES {
        string name
        number n
        number net
        string char
        number t
    }
    PURCHASES {
        number id
        string name
        number n
        number price
        number t
    }
    UNSOLD {
        number id
        number n
        string how
        number deposit
        number t
    }
```
