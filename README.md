# HGather

A gathering tracker for FFXI on Ashita v4 (compatible with Ashita 4.0–4.3+).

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
