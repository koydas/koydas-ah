# 0007. Recipes keyed by the item they make

Status: Accepted

## Context

The cost of an item can include crafting its reagents, which needs a direct lookup from an item to its recipe. Some items can be made by more than one profession: on this server, for example, healing potions appeared under First Aid.

## Decision

- `recipes` is keyed by the product's item ID. When an item has several recipes, the last one recorded wins.
- Each recipe keeps the set of professions it was seen in (`profs`), and the profession filter matches any of them.
- Empty profession names, which the game reports while loading, are ignored.

## Consequences

- Cost lookups are simple and fast.
- Two different recipes for the same item can't coexist; the last one recorded is used.
