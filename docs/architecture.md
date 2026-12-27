# Architecture

Current runtime structure of the Nightclub Tycoon prototype: simulation
algorithms, data flow and the boundaries between simulation, rendering and UI.
Code and identifiers are in English; simulation logic stays out of scenes and UI
scripts.

Engine: **Godot 4.8** (`Godot_v4.8-stable_linux.x86_64`), GL Compatibility
renderer.

## 1. High-level structure

```text
MainMenuController (Control)
├── Play -> GameModeController
└── Developer Mode -> DeveloperModeController

GameModeController (Control)
├── ConfigManager (RefCounted)
├── LayoutManager (RefCounted) ── VenueGrid ── PathfindingService (AStarGrid2D)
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
│   ├── PopularityManager
│   ├── EconomyManager
│   ├── DJManager
│   ├── ProgressionManager
│   ├── TelemetryCollector
│   └── DecisionLogger
└── UI panels (canvas, settings, upgrades, stats, inspector, log)
```

- **ConfigManager** is the single source of balance values and guest segments.
  It validates/coerces values against `ConfigSchema`, emits live change signals
  and persists profiles plus layout snapshots.
- **Simulation managers** are `RefCounted` classes. They read config through
  `ConfigManager` and mutate `SimulationState`; they never touch UI nodes.
- **UI scripts** render state, generate controls from the schema and forward
  actions. The mode controllers only wire them together.
- **Scenes** provide containers; most control trees are built in code so the
  schema stays the single source of truth for settings.

## 2. Tick pipeline

`SimulationClock` runs a fixed-step simulation (`sim_tick`, default 0.25 s)
decoupled from frame rate. The mode controller calls
`SimulationController.advance(real_delta)`, which executes zero or more ticks
according to `sim_speed` (0.25x-8x), capped at 240 ticks per advance to avoid a
spiral of death. Pause, single-step and reset are explicit commands.
`progress_alpha()` exposes the partial tick for render interpolation.

Order inside one tick (`SimulationController._on_tick`):

1. `state.tick_markers` - age feedback markers first.
2. `arrival_manager.tick` - potential groups, visit decision, door gates and a
   short walk-in path.
3. `seating_manager.process_pending_groups` - seat groups that finished walking in.
4. `guest_behavior.tick` - walking, waiting, staying and leaving.
5. `seating_manager.process_waiting_groups` - periodic retry for waiting groups.
6. `economy_manager.tick` - per-person payments for seated guests.
7. `dj_manager.tick` - soundtrack rotation.
8. `telemetry.update` - throttled statistics snapshot.

`tick_processed` is emitted at the end for renderers and UI.

## 3. Configuration and live tuning

`ConfigSchema.gd` defines **82 parameters in 10 categories**:

`simulation`, `popularity`, `segments`, `groups`, `stay`, `seating`, `dj`,
`economy`, `navigation`, `debug`.

Each parameter carries an ID, category, display name, description, type
(`float`/`int`/`bool`/`enum`), default, min, max, step, unit and a scope hint
(`instant`, `new_group`, `reset`). `SettingsPanel` generates a slider, spin box,
checkbox or enum control from that metadata and writes through
`ConfigManager.set_value`.

Live effects handled by `SimulationController._on_config_value_changed`:

- `sim_tick` and `sim_speed` update the clock immediately;
- `popularity` is applied as a developer override;
- bar/table/VIP capacities refresh the current layout;
- venue size, grid size, diagonal mode and clearance rebuild navigation only
  when no guests are inside, otherwise the change is deferred and logged;
- DJ and menu parameters refresh music quality;
- `random_seed` is stored and takes effect on Reset (the UI states this).

Payment parameters are read at payment time, so interval/value/randomness
changes apply without a restart.

## 4. Randomness and repeatability

`SimulationRng` owns named streams: `arrivals`, `guests`, `seating`, `economy`,
`dj`. Each stream is a `RandomNumberGenerator` seeded from
`hash("<base_seed>:<stream>")`, so one subsystem's consumption does not perturb
another. Global engine RNG helpers (`randf()`, `Array.pick_random()`, `shuffle()`)
are not used inside the simulation.

`SimulationController.reset()` pauses the clock, resets time and counters,
re-seeds all streams from `random_seed`, resets managers and rebuilds navigation.
The same seed, config and action sequence reproduce the same counters and
revenue (verified by the acceptance suite).

## 5. Guest flow

### 5.1 Arrivals

`ArrivalManager` uses a Poisson-like inter-arrival time:

```text
lambda = base_arrival_attempt_rate / 60
interval = -ln(1 - U) / lambda
```

Each attempt increments potential groups, then computes a visit chance from
`base_visit_probability_pct`, a popularity factor and a music-quality bonus:

```text
popularity_factor = pow(0.2 + 1.6 * popularity_norm, popularity_impact_visit)
chance = base_probability * popularity_factor * music_bonus
chance = chance * (1 + arrival_randomness * (2U - 1))
```

A failed roll is counted before entry and produces no group. Accepted attempts
optionally force the special/VIP segment, then apply the hard capacity gates
(`max_active_groups`, `max_active_persons`). An accepted group receives a short
entry path of `entry_walk_cells` toward the bar and only looks for seating after
it completes, so a full venue visibly walks in, looks around and leaves. On the
first tick of a run with a positive arrival rate one guaranteed solo guest
enters before the Poisson attempts. Special guests can refuse entry based on
venue quality:

```text
quality = 0.4 * popularity_norm + 0.4 * music_quality + 0.2 * menu_level_norm
refusal = special_guest_refusal_chance_pct * (1 - quality)
```

### 5.2 Segments, budgets and attributes

Guest segments are a data array in config: budget mean, low/high-popularity
weights, stay and patience ranges, bar/table/VIP preferences and a `special`
flag. `GuestGenerator`:

- interpolates segment weights between low and high popularity (compressed by
  `popularity_impact_wealth_mix_pct`) and picks a segment by weighted random;
- rolls group size from configured probabilities;
- rolls per-person budget within `budget_variation_pct`;
- rolls patience with `waiting_time_randomness_pct`;
- rolls stay with `stay_randomness_pct`, the music-quality stay multiplier and
  the segment's `stay_multiplier`.

Popularity never changes an existing group's stay duration.

### 5.3 Guest state machine

`GuestBehaviorManager` handles:

- `WALKING_IN` - follows the entry path, then hands over to seating;
- `WALKING_TO_SEAT` - the group anchor follows the A* path to the object's
  access point while every member walks its own path to its own slot; the group
  settles only when all members arrive;
- `WAITING_FOR_SEAT` - patience drains, satisfaction falls, retries every 3 s
  and may leave after the patience threshold;
- `SEATED` / `STANDING_AT_BAR` - stay countdown, payments handled by
  `EconomyManager`, departure at the end;
- `LEAVING` - anchor routes to the entrance, members leave for nearby entrance
  cells, then the group finalizes departure.

`GuestMember` entities have their own people type, position, path, seat slot,
budget, payment timer and paid total. The group shares patience and decisions,
but people are pathfound, seated and paid individually. Start delays plus a
small separation rule keep icons from stacking while walking.

On departure the group is removed from state; happy/unhappy counters and
popularity feedback are applied. If no exit path exists the guest is removed
immediately, a blocked-path counter increments and the simulation never stalls.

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
`music_quality_influence_pct` and `distance_influence_pct`, normalized. Shared
tables get a penalty from `prefer_separate_table_pct`. Seating randomness is a
noise multiplier (`seating_randomness_pct`) and the winner is chosen by weighted
random, so the nearest table does not automatically win.

Shared-table willingness is rolled once per attempt. If no option remains, a
weighted decision chooses between waiting and leaving
(`stay_at_bar_when_no_preferred_pct`, `leave_when_no_acceptable_pct`). A venue
with no tables/VIP forces full-bar arrivals to leave instead of waiting forever.
VIP refusal depends on VIP preference, wealth and
`refuse_vip_if_low_preference_pct`.

Bar seating: each group reserves a free access point on the bar ring, spread
away from already used spots, then every person receives an individual slot
around the bar perimeter. Access points and slots stay reserved until the group
leaves.

Tables use the same per-person model. `SeatingGeometry.table_slot_positions`
distributes slots by equal arc length on an ellipse (a cached `Curve2D` owns the
arc-length parameterization), so neighbours are evenly spaced even on wide VIP
booths. Slot indices are allocated once per group and never reshuffled when
another group joins a shared table.

## 7. Economy and payments

`EconomyManager` owns all venue income. There are no orders, bartenders or
waitresses.

- When members are created, the group budget is split equally per person
  (`GuestMember.remaining_budget`).
- On seating, every member gets a staggered payment timer:
  `payment_interval_sec * hash01(group_id, member_index)`, so a full venue does
  not pay on the same frame.
- Every tick, seated members (`SEATED` or `STANDING_AT_BAR`) advance their
  timers. On expiry:

  ```text
  payments_left = max(1, ceil(group.stay_remaining / interval))
  amount = member.remaining_budget / payments_left
         * (1 + randomness * (2U - 1))
         * payment_value_multiplier
  amount = clamp(amount, 0, member.remaining_budget)
  ```

  The budget is spread over the payments the guest can still make, so richer
  guests (larger budgets) pay more per interval for longer and the venue budget
  fills gradually; poorer guests pay less and run out sooner.
- Payments update member and group paid totals, call `SimulationState.record_revenue`,
  increment `Metrics.PAYMENTS_MADE` / `PAYMENT_VALUE_SUM` and are aggregated per
  group per tick into one `payment_made(group_id, position, amount)` signal for
  the popup layer.
- `payment_interval_sec` is configuration, not a hardcoded five seconds, and is
  reduced by the `service_interval` upgrade. `service_value` and menu upgrades
  raise the multiplier; `service_regulars` and cocktails lower randomness.
- `SimulationState.revenue_events` is trimmed to a two-minute window because
  only the revenue-per-minute display queries it.

## 8. Navigation and layout

`LayoutManager` owns placed objects, the entrance, capacities and layout
snapshot serialization. Footprints are type-specific defaults (bar 5x2, table
2x2, VIP 3x2, DJ 2x2) and can be resized in the editor. Placement validates
venue bounds, overlap and required free access cells using `Rect2i`; only one
bar and one DJ zone are allowed. Object lookup uses id and cell indexes rebuilt
on every layout change.

`VenueGrid` tracks blocked cells and computes access points around each object.
`PathfindingService` wraps Godot's `AStarGrid2D`, supports optional diagonal
movement and obstacle clearance, and returns `{path, length, reachable}`.
Objects are never valid destinations; entities route to access points.

The grid is rebuilt when the layout changes or the simulation resets. While
guests are inside, venue-size changes are deferred and logged so existing paths
stay valid.

## 9. Progression

`ProgressionManager` is the Developer Mode furniture slice. A new run clears the
layout, restores the entrance and places one centered bar. The Upgrades tab
offers ordinary tables, VIP booths and the DJ booth at fixed design slots.
Prices are `base * multiplier * growth ^ owned`. Ownership is derived from
layout object counts, so manual edits and profile loads stay consistent.

`UpgradeCatalog` + `GameProgression` are the player-facing layer:

- `UpgradeCatalog` is pure static data: categories, names, descriptions, effect
  text, max level, base cost, growth and unlock requirements.
- `GameProgression` owns bought levels, prices, unlock/affordability answers and
  writes effects into `ConfigManager`.
- Buying furniture uses static slots first and falls back to a grid scan.
- Unlocks are derived: a table unlocks payment upgrades, a VIP booth unlocks
  VIP seating, the DJ booth sets `dj_purchased`.
- `start_new_game()` applies the game baseline (starting cash, venue size,
  payment defaults, popularity feedback) before the first reset.
- `_recompute_payment_modifiers()` composes interval, value and randomness from
  all relevant upgrade levels so one purchase does not overwrite another.

## 10. DJ and music

`DJManager` is simulation-only (no audio). When `dj_purchased` is off it exposes
zero tracks/quality and no rotation. When on:

- track count starts at `available_soundtrack_count` and grows with sound,
  equipment and experience levels;
- rotation interval starts from `track_rotation_interval_min` and shortens with
  upgrades;
- music quality is a normalized blend of the three upgrade levels.

Music quality feeds visit chance, stay duration and the seating quality
component.

## 11. Rendering and presentation

`VenueCanvas` is an immediate-mode `Control`: it draws the venue with the native
`draw_*` API and never mutates simulation state.

- The view fits the venue into the control with a scale and offset; entities
  interpolate between ticks with `SimulationClock.progress_alpha`.
- Objects are rectangles with type colors and labels; blocked cells, access
  points, guest routes, hover, selection and popularity markers are debug-aware.
- Guest icons are SVG textures drawn per member with their own pose, tint,
  desaturation and scale by wealth tier. Desaturation uses the engine
  `Image.adjust_bcs()` once at load time. Group size badges are not drawn.
- Payment popups are plain `Label` children animated by `Tween`: pop to 1.4x
  with `TRANS_BACK/EASE_OUT`, settle, float up 40 px with `TRANS_CUBIC`, fade in
  the last third, then `queue_free()`. X jitter avoids overlap and the number of
  live popups is capped.
- A `ShaderMaterial` with `assets/shaders/neon_vignette.gdshader` tints the venue
  edges; `canvas_rect` is updated only when the control rect changes.
- The animation layer lives in `scripts/ui/animation/`:
  - `Easing` maps names to engine `Tween` transitions and evaluates through
    `Tween.interpolate_value()` (plus `smoothstep`).
  - `MotionClip`/`MotionLibrary` are thin wrappers over an `AnimationLibrary`
    resource (`assets/animations/motion_library.tres`); poses are sampled with
    `Animation.value_track_interpolate()`.
  - `EmotionCatalog` and `EmotionEngine` schedule ambient poses and icon-swap
    emotion bursts for seated groups using their own seeded RNG; they never
    mutate simulation state.
- Disco lighting lives in `scripts/ui/visuals/`:
  - `DiscoLightTuning` is the single tuning table: mode schedule and duration
    ranges, transition window, movement/color/chase cadences, palettes and
    brightness pulse constants.
  - `DiscoLight` updates movement, color/shape and brightness independently.
    It keeps two `MotionLane` states to crossfade mode changes, clamps motion
    inside venue bounds and steers velocity so patterns change without
    teleporting.
  - `DiscoLightRig` reuses a pool of light nodes for any light count, runs the
    randomized five-step Flow/Groove/Peak cycle, broadcasts coordinated
    Groove/Peak motion patterns with parity phase offsets and drives the
    color chases, short brightness pulses and occasional white accents.

## 12. Telemetry, inspector and logging

- `DecisionLogger` stores capped entries with simulation timestamp, category,
  entity type/ID, message and data. It filters by category/entity, emits
  `entry_added` / `log_reset`, and never logs per render frame.
- `TelemetryCollector` aggregates visits, segments, departures, seating,
  payments, economy and DJ statistics. It refreshes on
  `telemetry_update_interval_sec`; revenue display values refresh on
  `revenue_display_interval_sec`. It keeps per-segment departure histories
  (budget, stay, wait) for averages and medians.
- `StatsPanel` renders telemetry snapshots, `LogPanel` renders the filtered log
  (signal-driven with a debounce timer), `InspectorPanel` shows the selected
  group or venue object including payment state and recent decisions.
- Both HUDs show a live FPS counter from `Engine.get_frames_per_second()`.

## 13. Profiles and layout snapshot

A profile payload contains `version`, `saved_at`, `parameters`, `segments` and
`layout`. Saving writes to
`user://developer_profiles/<name>.json` (via `DirAccess` static APIs and
`String.path_join`) and never modifies
`res://config/default_simulation_config.json`. Loading/importing:

1. parses JSON with a `JSON` object and reports line/message on error;
2. validates each parameter/segment and clamps numeric values to schema range;
3. substitutes schema defaults for invalid values and collects warnings;
4. replaces segments, layout snapshot and config values;
5. emits one refresh per parameter plus segment/config signals;
6. resets the simulation and reapplies the layout.

If a profile has no layout section the current snapshot is cleared rather than
silently retaining a stale venue. JSON stays the interchange format on purpose:
a profile is one hand-editable document containing parameters, segments and
layout. `ConfigFile` is not used for this.

## 14. Tests

Headless `SceneTree` runners with custom assertions:

| Suite | File | Current result |
| --- | --- | --- |
| Developer Mode acceptance | `tests/run_tests.gd` | 21 groups, 1283 checks |
| Game progression | `tests/run_game_tests.gd` | 14 groups, 274 checks |
| Animation / geometry / lights | `tests/animation_tests.gd` | 482 checks |
| UI smoke | `tests/ui_smoke.gd` | scene, toolbar, editor, profiles |
| Game smoke | `tests/game_smoke.gd` | scene, bar placement, payments, shop |
| Balance probe | `tests/balance_probe.gd` | one-hour progression curve |

```bash
GODOT=Godot_v4.8-stable_linux.x86_64
$GODOT --headless --path . --script res://tests/run_tests.gd
$GODOT --headless --path . --script res://tests/run_game_tests.gd
$GODOT --headless --path . --script res://tests/animation_tests.gd
$GODOT --headless --path . --script res://tests/ui_smoke.gd
$GODOT --headless --path . --script res://tests/game_smoke.gd
$GODOT --headless --path . --script res://tests/balance_probe.gd
```

## 15. Known limitations

- No save game for the game mode; one venue, one bar and one DJ zone.
- The economy balance is a prototype hypothesis, not a tuned curve.
- No real audio playback; the DJ system is simulated.
- Venue-size changes with guests inside are deferred to reset.
- Layout edits are locked during a run.
- Emotion bursts and the revenue popup are presentation-only and not part of
  the deterministic simulation; the emotion engine has its own seeded RNG.
