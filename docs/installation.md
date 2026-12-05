# Installation

1. Copy the `koydas-ah` folder into `Interface/AddOns/`.
2. Restart the game. A `/reload` does not load files that are new to the addon.
3. On the character screen, under **AddOns**, check that **Koydas - AH** is enabled.

Client: `_forever_` (Interface 16001, version 1.60.1), English locale. Addon version: 0.15.0.

The addon stores its data in one account-wide saved variable, `KoydasAHDB` (see [Saved data](saved-data.md)). A recipe recorded on one character can be priced on any other.

## Updating

Replace the folder and restart the game. The saved data is kept.

## Uninstalling

Delete the `koydas-ah` folder. To also delete the data, delete `KoydasAHDB` from `WTF/Account/<account>/SavedVariables/koydas-ah.lua`.

Next: [User guide](user-guide/README.md).
