# Progress

**Project:** Nightclub Tycoon  
**Engine:** Godot 4.8 stable (`Godot_v4.8-stable_linux.x86_64`)  
**Status:** Developer Mode sandbox and playable prototype; payment-only economy (no waitresses/orders); every suite passing.  
**Last updated:** 2026-12-27

## Milestones

### Milestone 0 — Repository audit and technical base — DONE
- Repository started empty apart from the two design documents; a fresh Godot
  project was created without upgrading the engine.
- Typed GDScript project structure created (`scenes/`, `scripts/`, `config/`,
  `tests/`).
- Headless acceptance runner and UI smoke runner added under `tests/`.

### Milestone 1 — Config schema and Developer Mode shell — DONE
- `ConfigSchema.gd` defines 108 parameters across 13 categories plus editable
  guest segment keys.
- `ConfigManager.gd` loads the default JSON, validates/coerces values, clamps to
  schema ranges, emits live signals, manages segments and profiles.
- Developer Mode shell: toolbar, schema-generated settings with Reset Section /
  Reset All, profile save/load/import/export, status bar.
- Default config is never rewritten by profile operations.

### Milestone 2 — Venue layout editor and visualization — DONE
- Grid venue with configurable size, entrance and blocked cells.
- Place/Move/Delete for bar, table, VIP and DJ; footprint width/height and
  Resize Selected; overlap/bounds validation.
- Access points, navigation grid, blocked cells and route debug overlays.
- Bar placement gate before start; demo layout and clear layout actions.
- Guests render as coloured circles sized by wealth; waitresses as squares.

### Milestone 3 — Simulation core, RNG and guest flow — DONE
- Fixed-step clock with pause/resume/step/speed/reset.
- Named seeded RNG streams and reset/reseed behavior.
- Poisson-like arrivals, popularity-dependent visit chance, capacity gates.
- Data-driven segments, budgets, group sizes, stay, patience and preferences.
- Guest state machine with walking, waiting, seating, orders and departure.

### Milestone 4 — Seating, tables, VIP and waiting — DONE
- Weighted-random seating with wealth, size/fit, music quality and distance
  components plus configurable randomness.
- Bar standing spots, ordinary tables and VIP booths.
- Shared-table willingness rolled once per attempt; capacity never exceeded.
- VIP refusal, wait vs leave decisions, patience and satisfaction feedback.

### Milestone 5 — Orders, bar and economy — DONE
- Order states from request through payment; cancellation on departure.
- Bar queue with independent bartender count and parallel slots.
- Preparation duration with randomness and bar-speed upgrade effects.
- Budget-based order values, menu influence, single payment and revenue
  accounting; direct bar orders paid after the configured pickup delay.

### Milestone 6 — Waitress system and navigation — DONE
- A* grid pathfinding with access points, optional diagonals and clearance.
- Waitress state machine with task candidate scoring and configurable
  randomness; task scores logged and shown in the inspector.
- Independent pickup and delivery capacities.
- Service unlocks only with an ordinary table.
- Level 1 batch flow and Level 2 post-delivery collection; no new collection
  while undelivered orders remain.
- Remaining registered batch orders are collected (Level 1 regression fixed).
- Blocked tasks retry after `path_recalc_interval_sec` and increment counters.

### Milestone 7 — DJ, soundtrack simulation and upgrade tuning — DONE
- DJ purchased toggle; sound system, equipment and experience levels.
- Simulated track count and rotation timer (no audio playback).
- Music quality modifiers applied to visit chance, stay duration and seating.

### Milestone 8 — Telemetry, inspector and calibration — DONE
- Live statistics for visits, segments, seating, service, economy, popularity
  and DJ.
- Decision log with category/entity filters and capped formatting.
- Inspector for groups, tables, waitresses and orders, including last decision
  data and waitress task score breakdown.
- Orders can be selected through the inspector's `Inspect order` selector.
- All 20 plan scenarios covered by the headless acceptance suite.

### Milestone 9 — Documentation and handoff — DONE
- `README.md` with prerequisites, startup, controls, config locations and test
  commands.
- `docs/architecture.md` with module responsibilities, tick order, algorithms,
  state machines, profiles and test mapping.
- This `PROGRESS.md` and final report.

### Milestone 10 — First playable progression slice — DONE
- Startup changed from the demo layout to a new run with one **bar centered in
  the venue**; the bar is placed automatically.
- One waitress spawns at the bar from the start and idles there. The bar, not a
  table, now unlocks the service. After every delivery batch the waitress walks
  back to the bar before selecting new work; Level 2 only removes the idle
  recheck delay at the bar.
- New **Upgrades** tab, visible from the first start, with live cash, prices,
  owned levels and buy buttons for ordinary tables, VIP booths and the DJ booth.
  `ProgressionManager` handles pricing, caps and fixed static placement.
- **New Run** restores the bar-only start and clears purchases; **Reset** keeps
  the current layout and upgrades.
- Early flow tuned for an immediate start: higher arrival attempt rate and visit
  probability, a larger poor-client weight at low popularity, shorter first
  order delay and repeat interval, and a higher order spend fraction. A first
  table is typically affordable within a few simulated minutes.
- Newly accepted groups walk `entry_walk_cells` inside before looking for a
  seat. With no tables and a full bar they look around and leave instead of
  waiting for capacity that cannot appear.
- Access-point dots are off by default (debug toggle only).
- Schema grew to 114 parameters: `entry_walk_cells`, three upgrade base prices,
  two upgrade caps and the existing economy growth params are now live.

### Milestone 11 — Bar ambience and payment feedback — DONE
- Bar guests now reserve **distinct access points around the bar** instead of
  stacking on one cell. `GuestGroup.seat_access_point` keeps the spot reserved
  until the group leaves the venue, and the fallback shares the nearest point
  only if groups ever outnumber bar access points.
- Bar rendering stands each group on the side of the bar it walked up to and
  spreads its members along that edge, so several groups form a ring of people
  around the bar.
- Multi-person groups carry a small `xN` badge above the cluster, so a group is
  visually separate from a single guest.
- Every payment creates a floating `+$` amount above the payer. Revenue popups
  merge when the same group pays several orders quickly (e.g. one waitress
  delivery batch) and fade while rising.
- New acceptance tests: `test_bar_standing_positions` and
  `test_revenue_markers`.

### Milestone 12 — Playable game prototype — DONE
- New main menu (Play / Developer Mode / Quit) as the project entry scene;
  Developer Mode is still reachable and unchanged.
- New player-facing game mode: empty club, click to place the 5x2 bar,
  simulation opens immediately, HUD with cash, popularity, guests, clock,
  1x/2x/4x speed, pause and menu.
- `UpgradeCatalog` + `GameProgression`: a seven-category upgrade tree (Bar,
  Menu, Service, Tables, VIP, DJ, Promo) with per-level prices and effects
  written into the central `ConfigManager`.
- Unlock rules: first table unlocks service and hires the first waitress;
  DJ sub-line requires the DJ booth; VIP seating requires a VIP booth;
  purchases are refused before the bar exists.
- Furniture placement prefers the static slots and falls back to any free
  cell, so a player-placed bar cannot soft-lock a purchase.
- Neon-noir UI theme built in code, category shop with level/price/lock
  reasons, next-goal hint line.
- Game-mode balance baseline (starting cash, venue size, prep time, order
  spend, popularity feedback) and a measured one-hour progression probe.
- New game test suite (13 groups, 279 checks), game smoke test and balance
  probe; all existing Developer Mode tests still pass.

### Milestone 13 — Upgradable disco lights — DONE
- Replaced the reactor atom orbs with a reusable `DiscoLight` node and
  `DiscoLightRig`: 1..5 lights roam the entire venue frame and project soft
  blurred true RGB spotlights (red/green/blue, square/circle/triangle). The
  original 5 s normal / 1.5 s fast loop was superseded by Milestone 14.
- Added the Lights shop category and 5-level Disco Lights upgrade
  (`disco_lights_level` config parameter; 82 parameters total).
- Tests: developer 1283, game 274 (14 groups), animation 482, UI/game smoke
  pass. This file already exceeds the 100-line guideline from earlier
  milestones; flagged for manual review.

### Milestone 14 — Three-mode disco light show — DONE
- Added `DiscoLightTuning.gd` as the central tuning table for schedule,
  movement, colors, chases, pulses and palettes.
- `DiscoLight` now blends Flow/Groove/Peak motion through dual motion lanes,
  keeps separate color/shape/brightness timers, and stays inside bounds without
  teleporting or per-frame node allocation.
- `DiscoLightRig` runs the randomized Flow -> Groove -> Flow -> Peak -> Flow
  cycle with 1-1.5 s transitions, coordinated Groove group chases, Peak
  single-light chase, brightness pulses, white accents and arbitrary light
  counts.
- Animation tests expanded to 482 checks covering schedule ranges, holds,
  chases, transitions, 1/2/3/5/7/12 lights, bounds and delta-time independence.
- Still exceeds the 100-line guideline; historical milestones preserved for
  manual review.

## Tests

Environment: Godot 4.8 stable, headless.

```text
godot --headless --path . --script res://tests/run_tests.gd
Running 25 test groups.
ALL TESTS PASSED  (1283 checks)
```

```text
godot --headless --path . --script res://tests/run_game_tests.gd
Running 14 game test groups.
ALL GAME TESTS PASSED  (274 checks)
```

```text
godot --headless --path . --script res://tests/animation_tests.gd
ALL ANIMATION TESTS PASSED  (482 checks)
```

```text
godot --headless --path . --script res://tests/ui_smoke.gd
app ready: true
bar: true objects: 1 waitresses: 1
start: { "ok": true, "error": "" }
inspected order: 1
buy table: ok (cash deducted, table placed)
save/load/import: ok
dj active: true tracks: 1
after new run: objects=1 tables=0 waitresses=1 cash=0.0
UI smoke done
```

```text
godot --headless --path . --script res://tests/game_smoke.gd
...
after run: time=600.0s groups=7 revenue=74.53
ok   bar guests generate revenue
ok   the first table brings the first waitress
ok   the DJ booth unlocks DJ upgrades
GAME SMOKE PASSED
```

Additional headless checks performed:
- `godot --headless --editor --quit` imports the project without script errors.
- `godot --headless --path . --quit-after 120` runs the main scene without
  runtime errors.
- `godot --headless --path . --script res://tests/balance_probe.gd` prints the
  one-hour progression table documented in `docs/game_prototype.md`.
- `godot --path . --script res://tests/capture_screens.gd` renders the menu and
  the running game to PNGs for visual inspection.

## Fixes and decisions worth noting

- Popularity affects visit chance and segment mix only; stay duration is
  untouched (verified by tests).
- The old "service unlocks only with an ordinary table" rule was superseded in
  Developer Mode's first slice (the bar unlocks service and the waitress starts
  at the bar). The player-facing game mode follows the concept document again:
  the first ordinary table unlocks service and hires the first waitress.
- Progression ownership is derived from layout object counts, so developer edits
  and profile loads stay consistent without a separate save file.
- Special guest chance is capped at 20% per the plan; the test suite uses a
  forced special generation plus a 20% long run instead of an impossible 100%.
- Shared-table willingness is rolled once per seating attempt; capacity is a
  hard constraint.
- The plan lists distance/fit weights twice. The implementation keeps one
  canonical, actually-used set in the Seating category
  (`distance_influence_pct`, `group_size_influence_pct`); the dead duplicates
  (`seat_distance_influence_pct`, `group_size_fit_influence_pct`) were removed
  so no slider is inert.
- `revenue_display_interval_sec` throttles the displayed revenue/min cache.
- `path_recalc_interval_sec` controls the blocked-task retry interval.
- Loading a profile without a layout section clears the stale layout snapshot.
- Config limiter bug fixed in `_apply_data` version handling; layout snapshots
  reset correctly on defaults/profile import.
- The project is now named "Nightclub Tycoon" and starts at the main menu, so
  `user://` moved from `.../Nightclub Tycoon - Developer Mode/` to
  `.../Nightclub Tycoon/`. Old developer profiles stay in the old directory;
  copy them over if needed.

## Known limitations

- The game mode has no save game: every launch starts a new club. The bar
  cannot be moved once the club is open, and there is one venue with one bar.
- Upgrade balance is a prototype hypothesis tuned with one greedy probe, not a
  final economy curve.
- The developer sandbox remains developer-only; only tables, VIP booths and the
  DJ booth are purchasable there, while the game mode uses the full catalog.
- No real audio playback or final assets/animations.
- Venue size changes with guests inside are deferred until reset.
- DJ quality blend weights and venue-quality blend weights are model constants;
  their effects are configurable, the blend weights themselves are not.
- Layout editing is locked during a run, so path recalculation is exercised by
  blocked-task retries rather than moving obstacles mid-walk.
- Profile export defaults to `user://exports/`; importing uses the file dialog
  and accepts any readable JSON profile.

### Milestone 5 — Payment-only economy and animation polish (2026-12-15) — DONE
- Removed the waitress / order / bartender pipeline; seated people pay
  independently every `payment_interval_sec` (default 5 s, upgrade-driven).
- Each person owns a budget, a payment timer and paid total; richer guests pay
  more and the venue budget fills gradually over a guest's stay.
- Payment interval, value and randomness are config parameters changed by the
  service/menu upgrades.
- Cash popups are plain `Label` nodes animated with `Tween` (no outline or
  background); the `x2 x3 ...` group badge was removed.
- FPS counters added to the game HUD and the developer toolbar.
- Motion clips live in an engine `AnimationLibrary`; easing uses Tween
  transitions. Suites: developer 1283, game 239, animation 293 checks.

## Next steps (outside this deliverable)

1. Add save/load for the game mode (progression, cash, layout, clock).
2. Validate balance over longer multi-hour runs and build tuning presets.
3. Add automated soak tests for very long sessions (counters, memory, log cap).
4. Extend the player-facing layer: staff hiring, more upgrade lines, prestige
   and a long-term economy curve.
5. Add real audio and final art only after the simulation is locked.
6. Consider multiple venues and additional object types.
