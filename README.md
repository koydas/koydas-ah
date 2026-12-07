# Koydas - AH

A World of Warcraft addon for crafters who sell at the auction house. It answers six questions:

- **Should I craft this?** It compares an item's AH price with the cost of its reagents.
- **What did I sell, and for how much?** It keeps a log of your AH sales.
- **What did I buy, and for how much?** It keeps a log of your AH purchases.
- **What didn't sell, and what did it cost me?** It lists the auctions that came back, with the deposit lost.
- **Overall, does the AH pay?** It compares what your sales brought in with what you spent buying and the deposits lost, with charts.
- **What is it worth at the AH?** Item tooltips show an "Auction" line below the sell price.

Client: `_forever_` (Interface 16001, version 1.60.1), English locale. Version: 0.17.0.

## Quick start

1. Copy the `koydas-ah` folder into `Interface/AddOns/` and restart the game ([Installation](docs/installation.md)).
2. Open each profession window once, so the addon records your recipes.
3. At the AH, the panel opens next to it. In the Tradeskills tab, click **Scan tradeskills**, or **Scan all** for the whole AH.
4. Open your mailbox from time to time: sales, purchases and returned auctions are read from it.

`/kah` opens the panel anywhere, and so does the coin button on the minimap.

## Documentation

All of it is in [`docs/`](docs/README.md).

| For players | For developers |
|---|---|
| [Installation](docs/installation.md) | [Architecture](docs/architecture.md) (with diagrams) |
| [User guide](docs/user-guide/README.md): [Overview](docs/user-guide/overview.md), [Sales](docs/user-guide/sales.md), [Purchases](docs/user-guide/purchases.md), [Unsold](docs/user-guide/unsold.md), [Tradeskills](docs/user-guide/tradeskills.md), [Tooltips](docs/user-guide/tooltips.md) | [Saved data](docs/saved-data.md) |
| [Commands](docs/commands.md) | [Testing](docs/testing.md) |
| [Limits](docs/limits.md) | [Decision records](docs/adr/README.md) |

## License

MIT. See [LICENSE](LICENSE).
