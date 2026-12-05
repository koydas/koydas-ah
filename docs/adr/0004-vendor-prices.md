# 0004. Vendor prices: built-in defaults, exact once seen

Status: Accepted

## Context

Many reagents (thread, dye, flux, vials, salt, spices, coal...) are sold by vendors with unlimited stock. Before this change, the addon only learned a vendor price at a merchant, so it priced these reagents at the AH, usually higher.

## Decision

- `Core.lua` holds a table of about thirty common trade supplies with their usual price (`VENDOR_DEFAULTS`).
- Opening a merchant records the exact price of every unlimited-stock item that costs only gold, in `vendor`.
- `ns.VendorPrice` returns the recorded price, or else the default flagged as estimated.
- The UI shows "Vendor*" for an estimate and "Vendor" for a recorded price.
- Vendor items are not scanned at the AH. A previously scanned AH price is still used when it is lower.

## Consequences

- Reagent costs are realistic without a visit to every vendor.
- The defaults come from Classic and may be wrong on this server until a merchant is opened.
- A missing vendor item has to be added to the table.
