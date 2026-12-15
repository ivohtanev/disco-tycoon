# Playable Game Prototype

This document describes the player-facing prototype built on top of the
Developer Mode simulation core: the loop, controls, upgrade tree, unlock rules
and the measured starting balance. Code and identifiers are in English.

> **Current economy (2026-12-15):** guests are seated and every person pays
> their own tab on a timer. Waitresses, orders and bartender preparation have
> been removed; sections describing them are historical.

## 1. What the prototype is

The first playable version of **Nightclub Tycoon**: an incremental tycoon loop
where the player opens a club, serves guests at the bar, earns cash and buys
upgrades that feed back into the same simulation used by Developer Mode.

The simulation itself is unchanged: arrivals, segments, seating, orders,
bartenders, waitresses, DJ quality, popularity and economy all run through the
existing managers. The game layer only decides **what the player owns** and
writes those effects into the central `ConfigManager`.

```text
Player action (buy upgrade)
  -> GameProgression (level, price, unlock rules)
  -> ConfigManager value (bartender_count, pickup_capacity, ...)
  -> simulation reads it at the next decision
```

No game-only coefficients are hardcoded in the simulation.

## 2. Starting a game

1. Launch the game. The main menu offers **PLAY**, **DEVELOPER MODE** and
   **QUIT**.
2. PLAY opens an empty venue. Click anywhere inside the club to place the bar;
   the ghost outline shows the 5x2 footprint under the cursor.
3. The club opens immediately: guests arrive, stand at the bar and order.
4. Earn cash, open the shop on the right and buy upgrades.

The bar is the only required object. If it cannot fit where clicked (edge of the
venue or the entrance cell) the game explains why and waits for another click.

## 3. Controls and HUD

- **HUD:** club name, cash, popularity (`POP`), guests inside, simulated clock,
  speed (`1x` / `2x` / `4x`), pause/resume and the menu button.
- **Venue:** bar, tables, VIP booths and DJ zone as neon outlines; guests as
  coloured dots sized by wealth; waitresses as small squares; revenue popups
  (`+$`) float above paying groups.
- **Shop:** one tab per category, rows with level, price and effect. A locked
  row shows exactly what unlocks it; an unaffordable row shows how much cash is
  missing.
- **Hint bar:** the last action result plus the next suggested goal.

## 4. Upgrade tree

Every upgrade is global for its category (all waitresses share one level, all
tables share one capacity). Prices grow per level with the catalog growth
factor.

### Bar

| Upgrade | Effect per level | Max | Base cost |
|---|---|---:|---:|
| Bartenders | +1 bartender (parallel preparation) | 4 | $80 |
| Shaker Speed | +1 bar speed level (10% faster prep) | 8 | $60 |
| Bar Space | +4 standing spots at the bar | 5 | $100 |

### Menu

| Upgrade | Effect per level | Max | Base cost |
|---|---|---:|---:|
| Alcohol Menu | +5% order value | 5 | $150 |
| Food Menu | +1 menu level (richer guests, higher value) | 5 | $200 |
| Cocktails | +3% repeat order chance | 5 | $150 |

### Service (unlocked by the first ordinary table)

| Upgrade | Effect per level | Max | Base cost |
|---|---|---:|---:|
| Hire Waitress | +1 waitress | 4 | $250 |
| Order Pickup | +1 pickup capacity | 4 | $300 |
| Order Delivery | +1 delivery capacity | 4 | $300 |
| Service Experience | +1 experience level (Level 2 chaining) | 4 | $450 |
| Staff Speed | +25% waitress movement speed | 5 | $200 |

Buying the first table also hires the first waitress for free, so a table is
never a useless purchase.

### Tables and VIP

| Upgrade | Effect per level | Max | Base cost |
|---|---|---:|---:|
| Ordinary Table | +1 table | 6 | $60, growth 1.6 |
| Table Seats | +1 seat on every table | 3 | $300 |
| VIP Booth | +1 VIP booth | 4 | $300, growth 1.6 |
| VIP Seating | +2 seats on every VIP booth | 4 | $400 |

### DJ (the booth unlocks the sub-line)

| Upgrade | Effect per level | Max | Base cost |
|---|---|---:|---:|
| DJ Booth | Unlocks DJ upgrades | 1 | $400 |
| Sound System | +1 sound level | 6 | $300 |
| DJ Equipment | +1 equipment level | 6 | $350 |
| DJ Experience | +1 experience level | 6 | $400 |
| Soundtrack Library | +1 soundtrack | 6 | $250 |
| Track Rotation | -1.5 min rotation | 5 | $200 |

### Promo

| Upgrade | Effect per level | Max | Base cost |
|---|---|---:|---:|
| Street Flyers | +3% visit chance | 5 | $150 |
| Expand the Floor | +10 guest capacity | 4 | $250 |
| Invite Influencers | +1% special guest chance | 5 | $350 |

## 5. Unlock rules

- **Service line:** requires at least one ordinary table.
- **Table Seats:** requires at least one ordinary table.
- **VIP Seating:** requires at least one VIP booth.
- **DJ sub-line:** requires the DJ booth (`dj_purchased`).
- Furniture is placed automatically: the preferred static slot is used first,
  then any free cell, so a player-placed bar can never soft-lock a purchase.
- Every purchase is refused while the bar is not placed.

## 6. Game-mode starting balance

`GameProgression.start_new_game()` applies this baseline on top of the default
config, then the player's upgrades modify it:

| Setting | Game value | Why |
|---|---:|---|
| Starting cash | $25 | First upgrade within a few minutes |
| Venue | 26 x 16 cells | Intimate club, objects read clearly |
| Bartenders | 1 | First upgrade doubles throughput |
| Bar prep time | 12 s | Snappier opening than the developer default |
| Order spend fraction | 40% | Early orders are worth more |
| Bar speed per level | 10% | Each speed level is noticeable |
| Table seats | 3 | Room to grow to 6 |
| VIP seats | 6 | Room to grow to 14 |
| Waitresses | 0 | Unlocked with the first table |
| Table price | $60 | First unlock is reachable early |
| DJ booth | $400 | Mid-game category unlock |

## 7. Measured progression

`tests/balance_probe.gd` runs the progression headless with a greedy strategy
and prints cash, revenue, popularity and guest counts every five minutes.
With seed 12345 and the strategy in the probe, one simulated hour gives:

```text
t= 5 min  cash=43.76  revenue=18.76   pop=9.6  guests=10  purchases=0
t=15 min  cash=38.18  revenue=213.18  pop=10.0 guests=11  purchases=3
t=30 min  cash=3.96   revenue=379.96  pop=11.0 guests=13  purchases=5
t=45 min  cash=32.62  revenue=822.22  pop=12.2 guests=17  purchases=8
t=60 min  cash=3.49   revenue=1273.09 pop=14.3 guests=24  purchases=11
```

The curve is intentional: the first upgrade arrives after a few minutes, the
table and DJ follow, and both revenue and popularity compound. Popularity is
stable instead of collapsing, so the club does not enter a death spiral in the
opening hour.

## 8. Concept questions the prototype settles

- Wealth mix and visit chance react to popularity, while stay duration does
  not; the prototype keeps that separation intact through upgrades.
- Bar throughput (bartenders x speed) is the early bottleneck; tables add
  service but not preparation capacity, so the shop order matters.
- The shared-table chance (55%) stays inside the 40-70% tuning band.
- Capacity upgrades are separate from throughput upgrades on purpose: more
  seats do not speed up the bar.

## 9. Tests

```bash
# Developer Mode acceptance suite (25 groups, 1504 checks)
godot --headless --path . --script res://tests/run_tests.gd

# Game progression suite (13 groups, 279 checks)
godot --headless --path . --script res://tests/run_game_tests.gd

# Developer Mode UI/scene smoke test
godot --headless --path . --script res://tests/ui_smoke.gd

# Game-mode scene smoke test
godot --headless --path . --script res://tests/game_smoke.gd

# Balance probe (prints a one-hour progression table)
godot --headless --path . --script res://tests/balance_probe.gd

# Visual capture (needs a display; writes PNGs to /tmp/opencode)
godot --path . --script res://tests/capture_screens.gd
```

## 10. Known limitations

- No save game: every launch starts a new club.
- One venue, one bar; the bar cannot be moved after the club opens.
- No real audio; the DJ is simulated.
- No tutorial or onboarding beyond the hint bar and shop lock reasons.
- The balance is a prototype hypothesis, not a tuned economy.
