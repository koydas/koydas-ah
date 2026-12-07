# Testing

Unit tests run outside the game with [busted](https://lunarmodules.github.io/busted/), against a minimal fake WoW client (`spec/helpers/wow.lua`).

| Spec | Covers |
|---|---|
| `spec/core_spec.lua` | `Core.lua`: money format, vendor and AH prices, history and trend, cost evaluation, `/kah` |
| `spec/mail_spec.lua` | `Mail.lua`: sales, purchases, posts, unsold items and their deposit |
| `spec/purchases_spec.lua` | `Purchases.lua`: per-item totals of the Purchases tab (`ns.PurchasesSummary`) |
| `spec/overview_spec.lua` | `Overview.lua`: totals and net (`ns.OverviewTotals`), costs per item (`ns.CostsByItem`) |

## Running

```bash
brew install lua luarocks
luarocks install --local busted
```

Then, from the addon folder:

```bash
eval "$(luarocks path)" && ~/.luarocks/bin/busted
```

`.busted` points busted at `spec/` and adds `spec/helpers/` to the module path.

## Notes

- The game only loads the files listed in `koydas-ah.toc`, so `spec/` and `.busted` have no effect in game.
- The tests run on a recent Lua, not the game's Lua 5.1: avoid 5.2+ only features (`goto`, integer division `//`, bitwise operators, `table.unpack`...) in the addon code.
- `wow.load(files, savedDB, { ui = true })` gives the files a stub `ns.ui` and catch-all widgets, so a tab file loads without `UI.lua` and its data functions can be tested. The layout itself (`UI.lua`, the tabs' refresh, `Tooltip.lua`, `MinimapButton.lua`) is not covered: check it in game.
