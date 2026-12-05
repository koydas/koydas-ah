# 0002. Never show, hide or change Blizzard frames

Status: Accepted

## Context

The player uses a gamepad. When addon code shows, hides or opens a Blizzard window or tooltip, the secure UI becomes tainted and gamepad actions get blocked (`SetPreferredGamepadInteractTarget()` in `taint.log`). This rule already applies to the Koydas addon.

## Decision

- The panel, its tooltip and its menus are the addon's own frames.
- Clicks and hovers run one frame later (`C_Timer.After(0)`), outside the secure call chain.
- The AH is only queried through its API (`SendSearchQuery`, `SendBrowseQuery`). Its window is never touched: the Browse tab updates itself from the results event.
- Posting is observed through `hooksecurefunc` post-hooks on `C_AuctionHouse`. They run after the game's call and only read (see ADR 0009).
- Escape closes the panel through `UISpecialFrames`, the standard list of frames the game hides on Escape. Only the addon's own frame is added to it, as Mac-ever does with its window.
- Gamepad B (`PAD2`) closes the panel through the panel's own `OnGamePadButtonDown`. Keyboard/gamepad propagation is on, so every button still reaches the game. It is set once, out of combat, because it can't be changed in combat. Gamepad input is never swallowed.
- The mailbox is only read (`GetInboxInvoiceInfo`, `GetInboxHeaderInfo`). Mails are never opened, collected or deleted.

- Exception: one "Auction" line is added to item tooltips from a post-hook (see ADR 0010).

## Consequences

- The AH search box keeps its old text after a magnifier search.
- The panel can't use Blizzard templates that rely on secure frames, such as dropdowns and `GameTooltip`.
