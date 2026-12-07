# 0008. One panel with tabs

Status: Accepted

## Context

Version 0.10 showed sales in a second window. The player preferred tabs.

## Decision

- `KoydasAHPanel` is the container frame, with a tab bar.
- Each tab is a child frame registered with `ns.ui.AddTab(key, label, frame, pos)`, where `pos` is its place in the tab bar: Overview (`Overview.lua`), Sales (`Sales.lua`), Purchases (`Purchases.lua`), Unsold (`Unsold.lua`), Tradeskills (`UI.lua`).
- The panel opens on the tab used last (`ns.db.tab`), or on the Overview tab (`DEFAULT_TAB`) the first time. `ns.ShowTab(key)` opens it on tab `key`; `ns.ShowTab()` on the tab used last.
- Shared widgets (text, buttons, tooltip, search button) are exposed in `ns.ui`.
- The Sales, Purchases and Unsold tabs show one line per item (no duplicates). The Overview, Sales, Purchases and Unsold tabs share the periods of `ns.PERIODS` and one picked period (`ns.db.period`, kept between sessions): changing it on one tab changes it on the others.

## Consequences

- A new tab is a new file that calls `ns.ui.AddTab`.
- The tab used last is remembered between openings and sessions (account-wide).
- The panel opens next to the AH. The minimap button and `/kah` can also open it anywhere, centered.
