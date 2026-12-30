# HGather

A gathering tracker for FFXI on Ashita v4 (compatible with Ashita 4.0–4.3+).

## About This Fork

This is a maintained fork of the unmaintained [SlowedHaste/HGather](https://github.com/SlowedHaste/HGather) addon (originally by `Hastega`). It consolidates all unmerged upstream pull requests and resolves long-standing open issues:

- **Merged upstream PRs**:
  - Default item name fixes (`#7` by `italicninja`)
  - Subtract-greens crash fix (`#8` by `mrhappyasthma`)
  - Multi-tab H.E.L.M., Hunting, Fishing, inventory tracking, weather, ore eligibility, and fatigue tracking (`#9` by `samson-ffxi`)
  - Ashita 4.3 ImGui compatibility & fixes (`#13` by `XTayuun`)
- **Additional fixes & upgrades**:
  - Full Ashita 4.3+ rendering and font-scaling support (while remaining compatible with Ashita 4.0–4.2)
  - Fixed `<stnpc>` / `<lastst>` HELM macro detection and chat-spam interference (upstream `#10`)
  - Fixed item pricing for names containing colons such as Ninja Scrolls (upstream `#11`)
  - Fixed quest-item false positives like `"Obtained: purple ribbon."` (upstream `#2`)
  - Fixed outgoing `0x01A` dig packet offset, digging skill reset-to-zero bug, NaN DPM/GPH edge cases, and per-frame memory scanning

## Features

Supports:
- **Chocobo Digging** (dpm, accuracy actual vs. estimated, Gysahl Greens count & cost, items remaining to fatigue, moon phase/percent, zone weather, ore eligibility, zone empty detection, digging skill & skillups)
- **H.E.L.M.** — Mining, Excavating, Logging, and Harvesting (swings, tool breaks, remaining tools in inventory, accuracy, optional tool-break cost subtraction, `<t>` / `<stnpc>` / `<lastst>` macro support)
- **Hunting** *(experimental)* — mob kills, obtained/stolen items, steal accuracy, dropped/mugged/chest gil, optional weather display
- **Fishing** *(experimental)* — lines cast, items & monsters caught, fishing accuracy

## Commands

- `/hgather` or `/hgather edit` — Toggles the configuration window.
- `/hgather show` — Shows the HGather display window and resets the hide timeout.
- `/hgather hide` — Hides the HGather display window.
- `/hgather save` — Updates pricing and saves current settings to disk.
- `/hgather reload` — Reloads settings from disk.
- `/hgather update` — Re-parses item prices from your settings.
- `/hgather report [digg|mine|exca|harv|logg|hunt|fish]` — Prints the current (or specified) activity session to the chat log.
- `/hgather clear [digg|mine|exca|harv|logg|hunt|fish]` — Clears all session stats, or only the specified activity.

## HELM Macros

HGather reads the traded NPC target directly from outgoing trade packets (`0x036`) and falls back to your active display tab if unavailable, so both `<t>` and `<stnpc>` / `<lastst>` macros are tracked reliably:

```
/item "Pickaxe" <stnpc> <wait 5>
/item "Pickaxe" <lastst> <wait 5>
/item "Pickaxe" <lastst> <wait 5>
/item "Pickaxe" <lastst> <wait 5>
/item "Pickaxe" <lastst> <wait 5>
/item "Pickaxe" <lastst> <wait 5>
```

## Pricing

Item prices are configured in `/hgather` under the **Items** tab:

- **Format:** `item name:price`
- **Examples:**
  - `pebble:100`
  - `chunk of silver ore:500`
  - `scroll of utsusemi: ni:50000` *(items containing colons are supported)*

After editing prices in game, click **Update Pricing** (or **Save Settings**) or run `/hgather update`.

## Farm / Fish Modes

Enable **Hunting Display** or **Fishing Display** in `/hgather` under the **General** tab to show the **Hunt** and **Fish** tabs.
