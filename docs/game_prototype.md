# Playable Game Prototype

The player-facing prototype built on the Developer Mode simulation core: the
loop, controls, upgrade tree, unlock rules and the measured starting balance.
Code and identifiers are in English.

## 1. What the prototype is

The first playable version of **Nightclub Tycoon**: an incremental tycoon loop
where the player opens a club, seats guests, collects their tabs and buys
upgrades that feed back into the same simulation used by Developer Mode.

Guests arrive, are seated at the bar, ordinary tables or VIP booths, and every
person pays their own share of the budget on a timer. The game layer only
decides **what the player owns** and writes those effects into the central
`ConfigManager`:

```text
Player action (buy upgrade)
  -> GameProgression (level, price, unlock rules)
  -> ConfigManager value (payment_interval_sec, table_capacity, ...)
  -> simulation reads it at the next decision
```

No game-only coefficients are hardcoded in the simulation.

## 2. Starting a game

1. Launch the game. The main menu offers **PLAY**, **DEVELOPER MODE** and
   **QUIT**.
2. PLAY opens an empty venue. Click anywhere inside the club to place the bar;
   the ghost outline shows the 5x2 footprint under the cursor.
3. The club opens immediately: guests arrive, take seats and start paying.
4. Earn cash, open the shop on the right and buy upgrades.

The bar is the only required object. If it cannot fit where clicked (edge of the
venue or the entrance cell) the game explains why and waits for another click.

## 3. Controls and HUD

- **HUD:** club name, cash, popularity (`POP`), guests inside, simulated clock,
  live FPS, speed (`1x` / `2x` / `4x`), pause/resume and the menu button.
- **Venue:** bar, tables, VIP booths and DJ zone as neon outlines; guests as
  icons sized by wealth; `+$` payment popups float above paying groups.
- **Shop:** one tab per category, rows with level, price and effect. A locked
  row shows exactly what unlocks it; an unaffordable row shows how much cash is
  missing.
- **Hint bar:** the last action result plus the next suggested goal.

## 4. Upgrade tree

Every upgrade is global for its category (all tables share one capacity). Prices
grow per level with the catalog growth factor.

### Bar

| Upgrade | Effect per level | Max | Base cost |
|---|---|---:|---:|
| Bar Space | +4 standing spots at the bar | 5 | $100 |

### Menu

| Upgrade | Effect per level | Max | Base cost |
|---|---|---:|---:|
| Alcohol Menu | +5% payment value | 5 | $150 |
| Food Menu | +1 menu level (venue quality) | 5 | $200 |
| Cocktails | -3% payment randomness | 5 | $150 |

### Service (unlocked by the first ordinary table)

| Upgrade | Effect per level | Max | Base cost |
|---|---|---:|---:|
| Faster Payments | -0.5 s payment interval | 8 | $250 |
| Bigger Tips | +10% payment value | 6 | $300 |
| Regulars | -5% payment randomness | 5 | $200 |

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

### Lights

| Upgrade | Effect per level | Max | Base cost |
|---|---|---:|---:|
| Disco Lights | +1 roaming disco light | 5 | $150 |

Lights drift across the whole venue frame as soft, dimmed true-RGB spotlight
projections (red, green or blue) and switch between square, circle and
triangle shapes. The show follows an automatic five-step cycle with randomized
durations: Flow (18-24 s) -> Groove (10-14 s) -> Flow (8-12 s) -> Peak (5-7 s)
-> Flow (15-22 s), then repeats. Mode changes blend smoothly over 1-1.5 s
without teleporting, and each light keeps its own phase offset.

- **Flow:** slow circular/elliptical paths, gentle horizontal or diagonal
  sweeps and occasional short stationary holds while colors keep crossfading.
  Colors change every 2-3 s and movement cycles last 5-7 s.
- **Groove:** 2-3 s movement cycles combining orbits, fast sweeps and brief
  holds; the movement pattern changes every 5-7 s. With two or more lights the
  rig splits them into two alternating groups that chase colors every
  0.3-0.5 s with 0.6-1.0 s crossfades.
- **Peak:** fast circular and diagonal paths alternating with short stops every
  1.5-2.5 s, a sharper single-light color chase every 0.2-0.35 s, a more
  saturated RGB palette, short brightness pulses and occasional white accents.

All timings, speeds, palettes and intensities are centralized in
`scripts/ui/visuals/DiscoLightTuning.gd`.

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
| Payment interval | 5 s | Frequent enough to feel alive |
| Payment randomness | 25% | Visible variation without chaos |
| Payment multiplier | 1.0x | Baseline before upgrades |
| Table seats | 3 | Room to grow to 6 |
| VIP seats | 6 | Room to grow to 14 |
| Table price | $60 | First unlock is reachable early |
| DJ booth | $400 | Mid-game category unlock |

## 7. Measured progression

`tests/balance_probe.gd` runs the progression headless with a greedy strategy
and prints cash, revenue, popularity, guests and purchases every five minutes.
With seed 12345 and the strategy in the probe, one simulated hour gives:

```text
t= 5 min  cash=   71.45  revenue=  202.45  pop= 10.2  guests=15  purchases=2
t=15 min  cash=  129.08  revenue=  993.68  pop= 11.5  guests=14  purchases=7
t=30 min  cash=    7.31  revenue= 2707.67  pop= 13.7  guests=21  purchases=15
t=45 min  cash=  276.31  revenue= 4539.89  pop= 16.8  guests=25  purchases=20
t=60 min  cash=   17.55  revenue= 7096.13  pop= 21.0  guests=24  purchases=28
```

The curve is intentional: the first upgrades arrive early, tables and VIP
booths expand capacity, payment upgrades accelerate income and popularity
compounds. Cash stays low because the probe spends it immediately.

## 8. Concept questions the prototype settles

- Wealth mix and visit chance react to popularity, while stay duration does
  not; upgrades keep that separation intact.
- Payment interval and payment value are the early income bottleneck; capacity
  upgrades decide how many people can pay at once, so the shop order matters.
- The shared-table chance (55%) stays inside the 40-70% tuning band.
- Capacity upgrades are separate from payment upgrades on purpose: more seats
  do not make each tab pay faster.

## 9. Tests

```bash
# Developer Mode acceptance suite (21 groups, 1283 checks)
godot --headless --path . --script res://tests/run_tests.gd

# Game progression suite (14 groups, 274 checks)
godot --headless --path . --script res://tests/run_game_tests.gd

# Animation and lighting suite (482 checks)
godot --headless --path . --script res://tests/animation_tests.gd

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
