# Architecture

This document describes the Developer Mode prototype's runtime structure,
simulation algorithms and data flow. Code and identifiers are in English; the
project deliberately keeps simulation logic out of scenes and UI scripts.

> **Current economy (2026-12-15):** the waitress/order pipeline has been
> removed. Seated people pay independently on a configurable interval
> (`payment_interval_sec`), driven by `EconomyManager`. Sections below that
> describe orders, waitresses or bartenders are historical and no longer match
> the code.

## 1. High-level structure

```text
MainMenuController (Control)
├── Play -> GameModeController
└── Developer Mode -> DeveloperModeController

GameModeController (Control)
├── ConfigManager (RefCounted)
├── LayoutManager (RefCounted) ── VenueGrid ── PathfindingService
├── SimulationController (RefCounted)
│   └── same managers as Developer Mode
├── GameProgression (RefCounted)
│   ├── UpgradeCatalog (static data)
│   └── ProgressionManager (furniture placement helper)
└── UI: GameHud, VenueCanvas, ShopPanel

DeveloperModeController (Control)
├── ConfigManager (RefCounted)
├── LayoutManager (RefCounted) ── VenueGrid ── PathfindingService
├── SimulationController (RefCounted)
│   ├── SimulationState
│   ├── SimulationRng
│   ├── SimulationClock
│   ├── GuestGenerator
│   ├── ArrivalManager
│   ├── SeatingManager
│   ├── GuestBehaviorManager
│   ├── OrderManager
│   ├── BarManager
│   ├── WaitressManager ── ServicePriorityCalculator
│   ├── PopularityManager
│   ├── EconomyManager
│   ├── DJManager
│   ├── ProgressionManager
│   ├── TelemetryCollector
│   └── DecisionLogger
└── UI panels (canvas, settings, upgrades, stats, inspector, log)
```

- **ConfigManager** is the single source of balance values and guest segments.
  It validates/coerces values against `ConfigSchema`, emits live change signals,
  and persists profiles and layout snapshots.
- **Simulation managers** are `RefCounted` classes that read config through
  `ConfigManager` and mutate `SimulationState`. They do not touch UI nodes.
- **UI scripts** render state, generate controls from the schema and forward
  actions. `DeveloperModeController` only wires them together.
- **Scenes** provide containers; most control trees are built in code so the
  schema remains the single source of truth for settings.

## 2. Tick pipeline

`SimulationClock` runs a fixed-step simulation (`sim_tick`, default 0.25 s)
decoupled from the frame rate. `DeveloperModeController._process` calls
`SimulationController.advance(real_delta)`, which executes zero or more ticks
according to `sim_speed`. Pause, single-step and reset are explicit commands.

Order inside one tick (`SimulationController._on_tick`):

1. `arrival_manager.tick` — possible guest groups, visit decision, door gates,
   and a short walk-in path.
2. `seating_manager.process_pending_groups` — seat groups that finished walking in.
3. `guest_behavior.tick` — walking, waiting, ordering, staying, leaving.
4. `seating_manager.process_waiting_groups` — periodic retry for waiting groups.
5. `bar_manager.tick` — bartender slots, preparation and direct bar pickups.
6. `waitress_manager.tick` — sync waitresses, task selection and service flow.
7. `dj_manager.tick` — soundtrack rotation.
8. markers tick, telemetry snapshot update.

This order guarantees that orders created during a tick can be picked up by the
bar and waitress systems in the same tick without duplicate processing.

## 3. Configuration and live tuning

`ConfigSchema.gd` defines 114 parameters in 13 categories:

`simulation`, `popularity`, `segments`, `groups`, `stay`, `seating`,
`priority`, `bar`, `waitresses`, `dj`, `economy`, `navigation`, `debug`.

Each parameter carries an ID, category, display name, description, type
(`float`/`int`/`bool`/`enum`), default, min, max, step, unit and a scope hint
(`instant`, `new_group`, `reset`). The settings panel generates a slider,
spin box, checkbox or enum control from that metadata, shows the control range
and emits the new value through `ConfigManager.set_value`.

Live effects are handled in `SimulationController._on_config_value_changed`:

- `sim_tick` and `sim_speed` update the clock immediately.
- `popularity` is applied as a developer override.
- capacities rebuild object capacity in the current layout.
- venue size/grid changes rebuild navigation only when no guests are inside;
  otherwise the change is deferred and logged.
- waitress count re-syncs the active staff.
- DJ and menu parameters refresh music quality modifiers.
- `random_seed` is stored and takes effect on Reset (the UI states this).

Other managers read config values at decision time, so most sliders apply on
the next relevant decision without a restart. `new_group`/`reset` scope hints
describe when a value naturally takes effect.

## 4. Randomness and repeatability

`SimulationRng` owns named streams (`arrivals`, `guests`, `seating`, `service`,
`orders`, `economy`, `dj`, `feedback`, `misc`). Each stream is seeded from
`hash("<base_seed>:<stream>")`, so changing one subsystem's consumption does not
perturb unrelated decisions. Every stochastic decision goes through a stream.

`SimulationController.reset()` pauses the clock, resets time and counters,
re-seeds all streams from `random_seed`, resets the managers, and rebuilds
navigation. Repeating the same seed, config and action sequence reproduces the
same counters and revenue; the acceptance suite verifies this.

## 5. Guest flow

### 5.1 Arrivals

`ArrivalManager` uses a Poisson-like inter-arrival time:

```text
λ = base_arrival_attempt_rate / 60
interval = -ln(1 - U) / λ
```

Each attempt increments potential groups, then computes a visit chance from
`base_visit_probability_pct`, a popularity factor and a music-quality bonus.
Popularity influence uses:

```text
popularity_factor = pow(0.2 + 1.6 * popularity_norm, popularity_impact_visit)
```

A failed visit roll is counted before entry and produces no group. Accepted
attempts optionally force the special/VIP segment, then apply the hard
capacity gates (`max_active_groups`, `max_active_persons`). Before joining the
simulation state, an accepted group receives a short entry path of
`entry_walk_cells` cells toward the bar. It only looks for seating after that
path completes, so a full venue visibly lets guests walk in, look around and
leave again. On the first tick of a run with a positive arrival rate, one
guaranteed solo guest enters before the Poisson attempts, so the venue never
opens empty and the player does not wait on arrival RNG. Special guests can
still refuse to enter based on venue quality:

```text
quality = 0.4 * popularity_norm + 0.4 * music_quality + 0.2 * menu_level_norm
refusal = special_guest_refusal_chance_pct * (1 - quality)
```

### 5.2 Segments, budgets and attributes

Guest segments are a data array in config. Each segment defines budget mean,
low/high-popularity weights, stay and patience ranges, bar/table/VIP
preferences and a `special` flag. The generator:

- interpolates each segment weight between low and high popularity, compressed
  by `popularity_impact_wealth_mix_pct`, then picks a segment by weighted random;
- rolls group size from normalized configured probabilities;
- rolls budget within `budget_variation_pct`;
- rolls patience inside the segment range with `waiting_time_randomness_pct`;
- rolls stay inside the segment range with `stay_randomness_pct`, applies the
  music-quality stay multiplier and the segment's `stay_multiplier` (0.4 for
  the poorest segment, 0.7 for the next one, 1.0 for richer guests).

Popularity never modifies an existing group's stay duration. The acceptance
suite asserts isolation explicitly.

### 5.3 Guest state machine

`GuestBehaviorManager` handles:

- `WALKING_IN` → walks the short entry path, then hands over to the seating
  manager;
- `WALKING_TO_SEAT` → the group anchor walks the A* path to the object's
  access point while every member walks its own A* path to its own assigned
  slot; the group settles only when all members have arrived;
- `WAITING_FOR_SEAT` → patience drains, satisfaction falls, retries every 3 s,
  then probabilistically leaves after the patience threshold;
- `SEATED` / `STANDING_AT_BAR` → stay countdown, repeat order timing, budget
  checks and satisfaction threshold;
- `LEAVING` → the anchor routes to the entrance while members leave for their
  own nearby entrance cells, then the group finalizes departure.

Members are real entities (`GuestMember`): each one has its own people type,
position, path and seat slot. A group shares budget, patience and decisions,
but its people are pathfound and drawn individually. Start delays and a small
separation rule keep icons from stacking while they walk.

On departure the group is removed from state and telemetry; happy/unhappy
counters and popularity feedback are applied. If no exit path exists, the guest
is removed immediately, the blocked-path counter increments, and the simulation
never stalls.

## 6. Seating

`SeatingManager` builds options from valid, reachable bar/table/VIP objects.
Capacity and reachability are the only hard constraints. Each option is scored:

```text
deterministic =
    (w_wealth * wealth * (0.5 + preference)
   + w_size   * size_fit
   + w_quality* music_quality_component
   + w_distance * (1 - normalized_path_length)) * (0.5 + preference)
```

Weights come from `wealth_influence_pct`, `group_size_influence_pct`,
`music_quality_influence_pct` and `distance_influence_pct` and are normalized.
Partially occupied tables receive a separate sharing penalty factor from
`prefer_separate_table_pct`. A configured noise multiplier
(`seating_randomness_pct`) is applied and the winner is chosen by weighted
random, so the nearest table does not automatically win.

Shared-table willingness is rolled once per seating attempt when a partially
occupied table is a candidate. Capacity is always checked before assignment and
is never exceeded. If no option remains, a separate weighted decision chooses
between waiting and leaving (`stay_at_bar_when_no_preferred_pct`,
`leave_when_no_acceptable_pct`). A venue with no ordinary table and no VIP booth
has no future seat capacity: full-bar arrivals are forced to leave instead of
waiting forever. VIP refusal is probabilistic and depends on VIP preference,
wealth and `refuse_vip_if_low_preference_pct`.

Bar seating works differently: each group reserves its own free access point on
the bar ring (`GuestGroup.seat_access_point`). Access points are spread around
the whole bar (farthest from the spots already taken, then shortest walk), so
groups do not pile up on the entrance side. Every person then receives an
individual bar slot from `SeatingGeometry.bar_slot_positions`
(`GuestGroup.bar_slot_indices`), evenly spaced around the bar perimeter. Both
the access point and the slots stay reserved until the group leaves the venue.

Tables use the same per-person model. `SeatingGeometry.table_slot_positions`
distributes slots around the table by equal arc length on an ellipse, so
neighbours are evenly spaced even on wide VIP booths. A group's slot indices
(`GuestGroup.table_slot_indices`) are allocated once and never reshuffled when
another group joins the same shared table. Slot reservations are kept while a
group is leaving, so a new group cannot take a spot a leaver still occupies.

## 7. Orders, bar and economy

- Table orders are created as `REQUESTED`; direct bar orders as `QUEUED` and are
  enqueued immediately.
- `OrderManager` owns creation, delivery marking and cancellation. Each group
  tracks its active orders.
- `BarManager` exposes `bartender_count * parallel_slots_per_bartender` slots.
  Each preparation duration is `base_preparation_time_sec * noise * speed_factor`,
  where bar speed upgrades reduce the factor.
- Direct bar orders are paid after `bar_pickup_delay_sec`; table orders are paid
  only when the waitress delivers them. EconomyManager guards against paying an
  order twice.
- Order value is derived from the guest's per-person budget, spend fraction,
  order multiplier, menu bonus and revenue randomness. Payment is capped by the
  group's remaining budget, adds satisfaction and books revenue once.

## 8. Waitress service

`WaitressManager` maintains a per-waitress state machine:

`IDLE/SELECT_TASK → WALK_TO_TABLE → TAKE_ORDER → WALK_TO_BAR →
REGISTER_ORDER → WAIT_FOR_READY → PICKUP_BATCH → DELIVER_BATCH`

Additional states cover returning home, blocked retries and batch delivery to
multiple tables.

- Service is unlocked by the **bar**. Waitresses spawn on distinct staff spots
  on the second ring around the bar and idle there; tables are not required to
  activate the service. Removing the bar deactivates the service.
- After a delivery batch the waitress walks back to her own staff spot (the home
  anchor). The bar is also where she registers orders and picks up ready
  batches. Staff spots are real walk targets, so returning never teleports her.
- `pickup_capacity` limits how many table orders are collected per trip;
  `delivery_capacity` limits how many picked-up orders can be carried. They are
  independent.
- Task selection scores every candidate through `ServicePriorityCalculator`:

  ```text
  deterministic = w_wealth * wealth
                + w_waiting * normalized_wait_compensation
                + w_distance * (1 - path_length / max_distance)
                + w_task * readiness
  final = lerp(deterministic, random, priority_randomness_influence)
        + task_jitter
  ```

  Wealth raises priority, waiting time compensates, distance lowers it, and
  readiness distinguishes ready deliveries from new order requests. Poor guests
  get a configurable waiting bonus. The final score also receives jitter from
  `service_task_randomness_pct`. Candidate scores are logged and exposed in the
  inspector.
- Level 1 delivers its registered batch, returns to the bar and waits before
  choosing the next task. If registered orders are still preparing, she returns
  to the bar for them.
- Level 2 and `enable_level2_post_delivery_collection` make her select the next
  task immediately after reaching the bar. She still returns to the bar after
  every delivery.
- Blocked tasks are retried after `path_recalc_interval_sec`; blocked counters
  and reasons are logged.

## 9. Progression slice

`ProgressionManager` implements the first playable slice. A new run clears the
layout, restores the default entrance and places a single **bar in the middle**
of the venue. The controller then resets the simulation, which spawns the
waitress at that bar.

The Upgrades tab shows the progression catalog from the same manager:

- ordinary tables (cap `max_ordinary_tables`, base price `upgrade_table_cost`);
- VIP booths (cap `max_vip_booths`, base price `upgrade_vip_cost`);
- the DJ booth (single purchase, `upgrade_dj_cost`, also sets `dj_purchased`).

Prices are `base cost * base_upgrade_cost_multiplier * growth ^ owned`, where
growth is `upgrade_cost_growth`. A purchase is only allowed when the player has
enough cash, the upgrade is below its cap, and a static slot is free. Ownership
is derived from the layout object counts, so manual Developer Mode edits and
profile loads remain consistent.

Table, VIP and DJ slots are fixed design positions derived from the venue size;
the player never places furniture manually. Purchases during a run rebuild
navigation immediately and are logged by `DecisionLogger`. **New Run** clears
the purchases and restores the centered bar; **Reset** keeps the current layout
and upgrades while resetting cash, time and agents.

### 9.1 Game mode: UpgradeCatalog and GameProgression

The player-facing mode keeps the same simulation but replaces the developer
furniture slice with a full progression layer:

- `UpgradeCatalog` is pure static data: seven categories, every upgrade's name,
  description, effect text, maximum level, base cost, growth factor and unlock
  requirement. It contains no state.
- `GameProgression` owns the bought levels (`levels: Dictionary`), computes the
  current price, answers unlock/affordability questions and applies effects to
  `ConfigManager`. Furniture levels are derived from the layout, exactly like
  `ProgressionManager`.
- Buying a stat upgrade deducts cash from `SimulationState` and writes one or
  more config values (`bartender_count`, `pickup_capacity`, `sound_system_level`,
  ...). The simulation then reads them at its next decision, so no simulation
  code knows about the shop.
- Buying furniture uses the static slots first and falls back to a grid scan,
  so a player-placed bar can never block all purchase locations.
- Unlocks are derived, not stored: the first ordinary table unlocks service and
  grants the first waitress, a VIP booth unlocks VIP seating, and the DJ booth
  sets `dj_purchased` which unlocks the DJ sub-line.
- `start_new_game()` applies the game baseline (starting cash, venue size, bar
  prep time, order spend fraction, popularity feedback) before the first
  simulation reset. Developer profiles are unaffected because the game mode
  owns a separate `ConfigManager` instance.

The UI split mirrors Developer Mode: `GameHud` and `ShopPanel` only display
state and forward clicks, while `GameModeController` wires them to the
simulation and progression.

## 10. DJ and music

`DJManager` is simulation-only (no audio). When `dj_purchased` is off it exposes
zero tracks/quality and no rotation. When on:

- track count starts at `available_soundtrack_count` (1) and grows with sound,
  equipment and experience levels;
- rotation interval starts from `track_rotation_interval_min` and shortens with
  upgrades;
- music quality is a normalized blend of the three upgrade levels.

Music quality feeds visit chance (`music_quality_influence_visit_pct`), stay
duration (`music_quality_influence_stay_pct`) and the seating quality component.

## 11. Layout and navigation

`LayoutManager` owns placed objects, the entrance, capacity refresh and layout
snapshot serialization. Object footprints are type-specific defaults (bar 5x2,
table 2x2, VIP 3x2, DJ 2x2) and can be resized in the editor. Placement
validates venue bounds, overlap and required free access cells. Only one bar and
one DJ zone are allowed.

`VenueGrid` tracks blocked cells and computes access points around each object.
`PathfindingService` wraps `AStarGrid2D`, supports optional diagonal movement
and obstacle clearance, and returns `{path, length, reachable}`. Objects are
never a valid destination; entities route to access points.

The grid is rebuilt when the layout changes or when the simulation resets. While
guests are inside, venue-size changes are deferred and logged so existing paths
stay valid.

## 12. Telemetry, inspector and logging

- `DecisionLogger` stores capped event entries with simulation timestamp,
  category, entity type/ID, message and a data dictionary. It filters by
  category/entity and never logs per render frame.
- `TelemetryCollector` aggregates visit, segment, seating, order, service,
  economy and DJ statistics. It updates on `telemetry_update_interval_sec`;
  revenue display values refresh on `revenue_display_interval_sec`. It also
  keeps per-segment departure histories (budget, stay, wait) for averages and
  medians.
- `StatsPanel` renders telemetry snapshots; `LogPanel` renders the filtered
  decision log; `InspectorPanel` shows the selected group/table/waitress/order,
  including last decisions, route/target state and waitress task scores.
- `VenueCanvas` interpolates entity positions between ticks using the clock's
  progress alpha, and draws objects, grid, blocked cells, routes, popularity
  markers and selection highlights. Guests are drawn per member with their own
  people icon; bar guests sit on their individual bar slots and table guests on
  their stable table slots. Icons are mipmapped SVG textures drawn with linear
  filtering, and their tint, desaturation and size follow the guest's wealth
  tier (grey and small for poor guests, gold and large for VIP). Multi-person
  groups get an `xN` badge. Payments create `style = "revenue"` markers that
  merge per group and pop above the payer's head: a 1.2 s `ease_out_circ` zoom
  in, a 0.5 s hold and a 0.8 s `ease_out_circ` zoom out. Marker age is
  interpolated between ticks with the clock's progress alpha, so the popup stays
  smooth at any frame rate. Access-point dots are a debug toggle and are off by
  default.
- The presentation animation layer lives in `scripts/ui/animation/`:
  `Easing` provides named curves, `MotionClip`/`MotionLibrary` reusable motion
  shapes, `EmotionCatalog` data-driven emotions and `EmotionEngine` schedules
  ambient poses plus icon-swap emotion bursts for seated groups. The engine has
  its own deterministic RNG and never mutates simulation state.

## 13. Profiles and layout snapshot

A profile payload contains `version`, `saved_at`, `parameters`, `segments` and
`layout`. Saving writes to `user://developer_profiles/<name>.json` and never
modifies `res://config/default_simulation_config.json`. Loading/importing:

1. parses JSON and validates each parameter/segment;
2. clamps numeric values to the schema range;
3. substitutes schema defaults for invalid values and collects warnings;
4. replaces segments, layout snapshot and config values;
5. emits one refresh per parameter plus segment/config signals;
6. resets the simulation and reapplies the layout.

If a profile has no layout section, the current layout snapshot is cleared
rather than silently retaining a stale venue.

## 14. Tests

`tests/run_tests.gd` is a headless `SceneTree` runner with custom assertions.
It covers the 20 plan scenarios plus config/schema completeness, bar overflow,
bar standing positions, revenue popups and progression upgrades:

1. bar-only start, bar overflow and progression upgrades
2. DJ unlock and upgrades
3. special guests and refusal
4. popularity isolation
5. budgets
6. shared tables
7. weighted seat selection
8. VIP refusal
9. service priority components
10. patience ranges
11. service unlock
12. Level 1 flow
13. Level 2 flow
14. pickup vs delivery capacity
15. multiple bartenders and bar speed
16. pathfinding, blocked paths and unreachable exits
17. popularity feedback
18. seed repeatability and reset
19. live tuning
20. profile save/load/import/export and invalid data handling

`tests/ui_smoke.gd` instantiates `DeveloperMain.tscn` headlessly and exercises
the toolbar, layout editor, upgrades purchase path, settings, profiles, DJ toggle
and order inspector.

`tests/run_game_tests.gd` covers the game layer: catalog integrity, the new-game
baseline, the bar start gate, table-to-service unlock, bar/menu/DJ/VIP/promo
effects on the config, furniture caps, insufficient funds, cost growth and a
full-catalog purchase pass. `tests/game_smoke.gd` instantiates `GameMain.tscn`,
places the bar, runs the club for ten simulated minutes, buys table, bar and DJ
upgrades and checks that they reach the simulation. `tests/balance_probe.gd`
prints the one-hour progression curve.

Run them with:

```bash
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/run_game_tests.gd
godot --headless --path . --script res://tests/ui_smoke.gd
godot --headless --path . --script res://tests/game_smoke.gd
godot --headless --path . --script res://tests/balance_probe.gd
```

## 15. Known limitations

- The game mode has no save game yet; the bar cannot be moved after opening.
- The game upgrade balance is a first hypothesis, not a tuned economy.
- Developer Mode remains a developer-only sandbox; only furniture is
  purchasable there.
- No real audio playback.
- One venue and one bar/DJ zone.
- Venue size changes while guests are inside are deferred to reset.
- The DJ quality and venue-quality blend weights are model constants, not
  exposed sliders (the plan specifies the effects, not these blend weights).
- Layout edits are locked during a run, so dynamic path recalculation is only
  exercised by blocked-task retries; static paths are computed once per task.
