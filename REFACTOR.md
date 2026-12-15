# Native Godot Refactor

Goal: remove hand-written code that duplicates features already provided by
Godot 4.8. The engine is the maintenance owner; the project should only keep
logic that is genuinely game-specific.

## Rules

- One focused step at a time. After every step: run the test suites, then add
  an entry to the log below with what changed and what is still open.
- Behaviour-preserving unless the entry says otherwise. Test counts must stay
  at or above the baseline.
- Deterministic simulation stays deterministic: engine RNG globals
  (`randf()`, `Array.pick_random()`, `shuffle()`) are not used inside the
  simulation; seeded `RandomNumberGenerator` streams are.
- Not every custom system is a duplicate. A system stays custom when the
  engine alternative would break determinism or the render/simulation split;
  those cases are recorded in "Deliberately kept" with the reason.

## Baseline (before any change)

Godot binary: `Godot_v4.8-stable_linux.x86_64`.

| Suite | Command | Result |
| --- | --- | --- |
| Animation / geometry | `--script res://tests/animation_tests.gd` | PASS, 441 checks |
| Game progression | `--script res://tests/run_game_tests.gd` | PASS, 279 checks |
| Developer mode | `--script res://tests/run_tests.gd` | PASS, 1520 checks |
| UI smoke | `--script res://tests/ui_smoke.gd` | PASS |
| Game smoke | `--script res://tests/game_smoke.gd` | PASS |

## Progress log

### Step 0 - Baseline

Read the whole `scripts/` tree and the Godot 4.8 docs (Vector2, Rect2i, Tween,
Array, ConfigFile, Timer, AStarGrid2D, AnimationLibrary). Recorded the initial
duplication report and confirmed all suites are green before touching code.

Open at this point: every item in "Remaining backlog".

### Step 1 - Rect2i in LayoutManager

`scripts/layout/LayoutManager.gd` now uses the engine rectangle type instead of
hand-written AABB math:

- `_footprints_overlap()` -> `Rect2i(a_cell, a_size).intersects(Rect2i(b_cell, b_size))`
- `_footprint_contains()` -> `Rect2i(cell, footprint).has_point(target)`
- `_footprint_in_bounds()` -> `Rect2i(Vector2i.ZERO, Vector2i(width, height)).encloses(Rect2i(cell, footprint))`
- `_ring_cells()` iterates `Rect2i(cell, footprint).grow(radius)` and skips the
  footprint with `has_point()` instead of rebuilding `cells()` for every cell.

Tests: developer suite 1520 checks PASS, animation suite 441 checks PASS.

Remaining from this area: nothing. `VenueObject.center_cells()` keeps the
half-cell centre on purpose (`Rect2i.get_center()` rounds odd sizes down).

### Step 2 - Vector2 helpers in movement and geometry

Replaced hand-written vector math with engine methods:

- `WaitressManager._move_along_path()` and `GuestBehaviorManager._move_group()`:
  `position += (target - position).normalized() * remaining` ->
  `position = position.move_toward(target, remaining)`.
- `GuestBehaviorManager._move_member()`: the interpolated candidate point is
  now `member.position.move_toward(target, step)`.
- `WaitressManager._idle_cell_for()`: `Vector2(cos(a), sin(a))` -> `Vector2.from_angle(a)`.
- `SeatingGeometry.table_slot_positions()` and both ellipse helpers:
  `Vector2(cos(a) * rx, sin(a) * ry)` -> `Vector2.from_angle(a) * Vector2(rx, ry)`.

Tests: animation 441 PASS, developer 1520 PASS, game 279 PASS.

Remaining from this area: nothing.

### Step 3 - Array.assign for path copies

Every "clear + loop append" path copy now uses the engine's typed-array copy:

- `PathfindingService.find_path()`: `result.assign(astar.get_id_path(...))`.
- `WaitressManager._route_to_cell()` / `_route_to_object()`: `w.path.assign(...)`.
- `GuestBehaviorManager._route_to_entrance()` and member exit routes:
  `path.assign(...)`.
- `SeatingManager._apply_assignment()` and member seat routes:
  `path.assign(...)`.
- `ArrivalManager._assign_entry_path()`: `group.path.assign(path.slice(0, count))`.

Tests: animation 441 PASS, developer 1520 PASS, game 279 PASS.

Remaining from this area: nothing.

### Step 4 - Timer nodes in UI panels

The five panels that re-rendered on a manual accumulator now use the engine
`Timer` node (`wait_time`, repeating `timeout`, `start()`):

- `StatsPanel`, `LogPanel`, `InspectorPanel`, `ShopPanel`, `UpgradesPanel`.
- The `_process(delta)` overrides and the float accumulators are gone; the
  `REFRESH_INTERVAL` constants are unchanged, so refresh rates are identical.

Tests: developer 1520 PASS, game 279 PASS, UI smoke PASS, game smoke PASS.

Remaining from this area: `LogPanel` still polls the log every 0.3 s even
though `DecisionLogger` emits `entry_added`. A signal-driven dirty flag would
let it render only when something changed. (Resolved later in Step 16.)

### Step 5 - randi_range and shared weighted pick

- `EmotionEngine`: `AMBIENT_CLIPS[randi() % n]`, `easings[randi() % n]` and
  `icons[randi() % n]` -> `randi_range(0, n - 1)` (no modulo bias, one draw).
- `EmotionEngine._pick_emotion()` duplicated the weighted-roll algorithm from
  `SimulationRng`. It now builds the weights and calls
  `SimulationRng.pick_weighted_index(weights, rng)` (same single RNG draw, same
  boundary rule).
- `GuestGenerator.roll_group_size()`: `3 + randi() % 2` -> `randi_range(3, 4)`.

Tests: animation 441 PASS, developer 1520 PASS, game 279 PASS.

Remaining from this area: `Array.pick_random()` and `shuffle()` are deliberately
not used in the simulation because they draw from the global RNG, not the seeded
streams.

### Step 6 - Engine hash for member variation

`GuestMember.hash01(a, b)` no longer carries a hand-written 32-bit mix. It is
now `hash(Vector2i(a, b)) & 0x7fffffff` normalized to `[0, 1]`, so the engine
owns the hash implementation. This is still deterministic and still does not
touch the simulation RNG streams.

This changes the concrete per-member values (cosmetic variation and the small
0.9-1.1 speed factor), not the algorithm. Tests: animation 441 PASS, developer
1520 PASS, game 279 PASS.

Remaining from this area: nothing.

### Step 7 - Easing on top of Tween transitions

`scripts/ui/animation/Easing.gd` no longer contains hand-written Penner
formulas. Each name maps to a `Tween` transition/ease pair and evaluates
through the engine's static `Tween.interpolate_value()`. `smoothstep` uses the
global `smoothstep()`. `names()` keeps the same public list, and the file drops
from 82 to ~48 lines.

Curve shapes are the engine's versions of the same curves, so animation timing
may differ by small amounts. Tests: animation 441 PASS, developer 1520 PASS,
game 279 PASS.

Remaining from this area: `MotionClip` and the `EmotionEngine` timeline still
sample poses by hand. They could be rebuilt on `Tween` / `AnimationLibrary`,
but that is a structural change, not a mechanical one.

### Step 8 - Native canvas drawing helpers

`scripts/ui/VenueCanvas.gd`:

- `_draw_grid()` collects all grid segments into one `PackedVector2Array` and
  issues a single `draw_multiline()` instead of ~110 `draw_line()` calls.
- `_draw_group_badge()` draws the label shadow with `draw_string_outline()`
  instead of a second offset `draw_string()`.
- `_draw_person_icon()` builds translucent colors with the
  `Color(from, alpha)` constructor instead of assembling RGBA by hand.

Tests: animation 441 PASS, developer 1520 PASS, game 279 PASS, UI smoke PASS,
game smoke PASS.

Remaining from this area: icon desaturation is still done on the CPU with
`Image.adjust_bcs()` at load time. A `ShaderMaterial` would do it on the GPU and
avoid keeping a second copy of every texture.

### Step 9 - Engine bounds and color parsing

- `VenueGrid.is_inside()` -> `Rect2i(0, 0, width, height).has_point(cell)` (same
  as `astar.region.has_point()` without depending on the A* instance).
- `ConfigManager._normalize_color()` uses `Color.html_is_valid()` instead of
  the string-side HTML check.
- `Color.from_string(value, fallback)` replaces the `Color(str)` constructor in
  `GuestSegment.from_dict()`, `VenueCanvas._refresh_colors()` and
  `SettingsPanel`'s color picker. Invalid colors now fall back instead of
  producing an error color.

Tests: animation 441 PASS, developer 1520 PASS, game 279 PASS, UI smoke PASS,
game smoke PASS.

Remaining from this area: nothing.

### Step 10 - Array helpers in the debug/state layer

- `TelemetryCollector._average()` uses `Array.reduce()` instead of a manual
  accumulator loop.
- `DecisionLogger.log()` trims with one `Array.slice()` + `assign()` instead of
  repeated `pop_front()` (which was O(n) per removed entry).
- `SimulationState.tick_markers()` ages and drops markers with
  `Array.filter()` + `assign()`.

Tests: animation 441 PASS, developer 1520 PASS, game 279 PASS, UI smoke PASS,
game smoke PASS.

Remaining from this area: nothing.

### Step 11 - Dictionary, DirAccess and JSON APIs

- `TelemetryCollector.record_departure()` and `VenueCanvas` table grouping use
  `Dictionary.get_or_add()` instead of a `has()` + insert pair. It is not used
  where the default has side effects (e.g. `EmotionEngine._states` must not
  consume RNG when the key already exists).
- `ConfigManager.ensure_profile_dir()` passes `user://` paths straight to
  `DirAccess.make_dir_recursive_absolute()` (documented to accept `res://` and
  `user://`), and `list_profiles()` uses `DirAccess.get_files_at()` instead of
  opening the directory manually.
- `ConfigManager` parses JSON with a `JSON` object and reports
  `get_error_line()` / `get_error_message()` for both the default config and
  loaded profiles, instead of the error-less `JSON.parse_string()`.

Tests: animation 441 PASS, developer 1520 PASS, game 279 PASS, UI smoke PASS,
game smoke PASS.

Remaining from this area: `String.is_valid_filename()` could replace part of
`sanitize_profile_name()` if the profile name policy changes.

### Step 12 - Vector2 rounding and clamping

- `Vector2i(floori(v.x), floori(v.y))` -> `Vector2i(v.floor())` in
  `WaitressManager`, `GuestBehaviorManager`, `SeatingManager` and
  `DeveloperModeController`.
- `Vector2i(roundi(v.x), roundi(v.y))` -> `Vector2i(v.round())` in
  seating origins.
- `VenueGrid.pixel_to_cell()` -> `Vector2i((pixel / cell_size).floor())`.
- Manual per-component `clampf` to a rectangle -> `Vector2.clamp(min, max)` in
  the waitress staff-spot helpers.

Tests: animation 441 PASS, developer 1520 PASS, game 279 PASS, UI smoke PASS,
game smoke PASS.

Remaining from this area: nothing.

### Step 13 - Typed dictionaries

Adopted Godot's typed dictionaries where the key/value types are fixed:

- `SimulationRng.streams` (`String -> RandomNumberGenerator`)
- `MotionLibrary._clips` (`String -> MotionClip`)
- `VenueCanvas` segment colors and icon caches
- `SimulationState.counters` (`String -> float`)
- `EmotionEngine._states` (`int -> Dictionary`)
- `WaitressManager._idle_cells` (`int -> Vector2i`)
- `TelemetryCollector.segment_history` (`String -> Dictionary`)
- `SettingsPanel.controls`, `ShopPanel.rows` / `category_buttons`,
  `UpgradesPanel.rows`

Two cases were reverted after the test run:

- `Dictionary[String, Variant]` on `ConfigManager.values` fails at runtime:
  `Variant` as a value type resolves to `Nil` ("Dictionary[String, Nil]").
- `GuestGroup.preferences` was reverted to an untyped Dictionary because
  callers assign plain dictionary literals to it, and assigning an untyped
  Dictionary to a typed one raises "Invalid assignment" (use `assign()` if this
  is ever revisited).

Tests: animation 441 PASS, developer 1520 PASS, game 279 PASS, UI smoke PASS,
game smoke PASS.

Remaining from this area: the untyped dictionaries that carry heterogeneous
payloads (layout snapshots, profile data, motion poses) stay untyped by design.

### Step 14 - Curve2D for the seating ellipse

`SeatingGeometry` no longer integrates the ellipse by hand. A cached
`Curve2D` (192 points, closed, `bake_interval = 0.05`) owns arc-length
parameterization:

- `_ellipse_perimeter()` -> `Curve2D.get_baked_length()`.
- `_ellipse_angle_at_arc()` -> `sample_baked(arc)` plus `Vector2.angle()`.
- The curve is cached per `(rx, ry)`, so the previous O(slots x samples) work
  on every seated group per frame becomes a one-time build per table shape.

Tests: animation 441 PASS, developer 1520 PASS, game 279 PASS.

Remaining from this area: nothing.

### Step 15 - Redraw only when something changed

`VenueCanvas._process()` used to call `queue_redraw()` unconditionally every
frame. Now:

- while the simulation runs, it still redraws every frame (positions and
  emotion poses animate);
- while paused it draws nothing;
- `SimulationController.tick_processed` is connected to one redraw, so single
  steps and the final tick of a pause still render;
- `reset_completed` also requests a redraw.

Tests: animation 441 PASS, developer 1520 PASS, game 279 PASS, UI smoke PASS,
game smoke PASS.

Remaining from this area: nothing.

### Step 16 - Signal-driven log panel

- `DecisionLogger` gained a `log_reset` signal (emitted by `reset()`).
- `LogPanel` connects `entry_added` and `log_reset` instead of polling. A
  one-shot `Timer` debounces bursts of entries into one render; filter controls
  render immediately; the autoscroll checkbox updates `RichTextLabel`
  directly.

Tests: developer 1520 PASS, game 279 PASS, UI smoke PASS.

Remaining from this area: nothing.

### Step 17 - Motion clips as engine Animation resources

The clip registry is now engine data instead of hardcoded shape functions:

- `assets/animations/motion_library.tres` is an `AnimationLibrary` with one
  `Animation` per clip (`walk_pulse`, `sway`, `bounce`, `shimmy`, `nod`).
  Each animation has four value tracks (`scale`, `offset`, `rotation`,
  `alpha`), 65 keyframes and the engine's loop metadata.
- The animations were baked once from the previous procedural shapes with a
  temporary generator script, which was deleted afterwards. The `.tres` is now
  the source of truth and is editable in the Godot animation editor.
- `MotionLibrary` preloads the `AnimationLibrary` and exposes the same
  `get_clip()` / `has_clip()` / `clip_ids()` API.
- `MotionClip` is now a thin sampler over one `Animation`:
  `duration` / `looping` read from the resource and `sample()` calls
  `Animation.value_track_interpolate()`. The easing override is applied to the
  normalized time before sampling.

The old `MotionClip` shape functions and the `MotionLibrary` clip table are
gone. Tests: animation 441 PASS, developer 1520 PASS, game 279 PASS, UI smoke
PASS, game smoke PASS.

Remaining from this area: `EmotionEngine` burst timelines and `RevenuePopup`
stay analytic - see "Deliberately kept".

### Step 18 - Deduplicate clock formatting and formation offsets

- `SimulationClock.format_clock()` is now the only mm:ss formatter.
  `DecisionLogger.format_time()` delegates to it, `GameHud` and
  `DeveloperModeController` call it directly, and the unused
  `SettingsPanel._format_seconds()` was removed. `StatsPanel` uses it too.
- `SeatingGeometry.formation_offsets()` gained a `row_offset` parameter and is
  now the only formation layout. `VenueCanvas` calls it with pixel spacing
  (`19.0`, `-6.0`) instead of keeping its own copy. Side effect: 1- and
  2-member formations are now centred (the old canvas copy assumed 3 columns).

Tests: animation 441 PASS, developer 1520 PASS, game 279 PASS, UI smoke PASS,
game smoke PASS.

Remaining from this area: nothing.

### Step 19 - Tween-driven revenue popup

`RevenuePopup` is now a stateful Tween player instead of analytic timeline
functions:

- The caller provides the Tween (`Node.create_tween()` in `VenueCanvas`,
  `SceneTree.create_tween()` in tests), so the class has no node dependency.
- The timeline is chained with the engine Tweeners: zoom in
  (`TRANS_CIRC`/`EASE_OUT`), `tween_interval()` for the hold, zoom out plus a
  parallel fade.
- The Tween is paused and advanced with `custom_step()` from simulation time,
  so pause and speed changes stay in sync with the venue instead of wall time.
- `restart()` uses `Tween.stop()` (resets to the initial state without losing
  the Tweeners); `kill()` releases it.
- `VenueCanvas` owns one popup per guest group, steps it in `_process`,
  restarts it when the marker lifetime is refreshed, and kills it when the
  marker disappears or the simulation resets.
- `animation_tests.gd` now drives the Tween and checks endpoints, monotonic
  zoom phases, the hold, the fade and restart. The suite is now 466 checks
  (was 441).

Tests: animation 466 PASS, developer 1520 PASS, game 279 PASS, UI smoke PASS,
game smoke PASS.

Remaining from this area: the `EmotionEngine` burst timeline still uses
analytic phases (they are deterministic and cheap). It can move to the same
pattern if it ever needs richer sequencing.

### Step 20 - String APIs and venue object indexes

- `ConfigManager.sanitize_profile_name()` uses `String.validate_filename()`
  instead of replacing `/`, `\` and `:` by hand.
- `String.is_valid_identifier()` was deprecated in Godot 4.8; segment ids now
  check `is_valid_ascii_identifier()`.
- Profile paths are built with `String.path_join()`.
- `LayoutManager` keeps `_objects_by_id` and `_objects_by_cell` indexes,
  rebuilt in `rebuild()`, so `find_object()` and `object_at()` are dictionary
  lookups. `rebuild()` also uses `Array.filter()` instead of removing entries
  while iterating, and `from_dict()` tracks used ids locally because the index
  is only rebuilt after the batch load.

Tests: animation 466 PASS, developer 1520 PASS, game 279 PASS, UI smoke PASS,
game smoke PASS.

Remaining from this area: nothing.

### Step 21 - Neon vignette shader for the venue canvas

- New `assets/shaders/neon_vignette.gdshader` (canvas_item): darkens the edges of
  the venue towards a configurable neon tint using `SCREEN_UV`.
- `VenueCanvas` assigns a `ShaderMaterial` in `_ready()` and updates the
  `canvas_rect` uniform from `get_global_rect()` only when the rect changes.
- The fragment only modifies `COLOR.rgb`; per the 4.8 canvas shader docs,
  `COLOR` in `fragment()` already contains the texture multiplied by the vertex
  and CanvasItem modulate, so icons, text and lines keep their output.

This adds a shader to the venue without splitting the canvas into layers.

Tests: animation 466 PASS, developer 1520 PASS, game 279 PASS, UI smoke PASS,
game smoke PASS.

Remaining from this area: per-icon desaturation via shader still needs one
CanvasItem per guest style (see backlog). The current `Image.adjust_bcs()` path
is one-time CPU work using the engine image API.

### Step 22 - Payment-only economy (no waitresses, no orders)

Design change: service staff and the order pipeline are gone. Every guest pays
independently once seated.

- Deleted `Order`, `Waitress`, `OrderManager`, `BarManager`, `WaitressManager`
  and `ServicePriorityCalculator`.
- `GuestMember` now owns `remaining_budget`, `paid_total` and `payment_timer`;
  the group budget is split per person when members are created.
- `EconomyManager` is the payment system: every seated person pays on
  `payment_interval_sec` (default 5 s, config-driven), staggered per person.
  The amount is `remaining_budget / payments_left * random * multiplier`, so a
  guest spreads their own budget over the rest of their stay: wealthier guests
  pay more, poorer guests pay less, and the venue budget fills gradually.
  Payments are aggregated per group per tick for one popup signal.
- `GuestBehaviorManager` only handles movement, waiting and departure; it
  initializes payment timers on seating.
- `SimulationController` wires no order/bar/waitress managers; `SimulationState`
  no longer stores orders or waitresses.
- `Metrics`, telemetry, stats, inspector, developer toolbar and venue canvas
  were pruned to the new model.
- Config schema: removed the priority/bar-preparation/waitress parameters and
  added `payment_interval_sec`, `payment_randomness_pct`,
  `payment_value_multiplier`. The default config was regenerated (82 params).
- Upgrade catalog: bar line reduced to capacity; service line is now
  `service_interval`, `service_value`, `service_regulars`. Several upgrades
  compose into the payment parameters through
  `GameProgression._recompute_payment_modifiers()`.

Tests were updated accordingly: developer 1283, game 239, animation 293.

### Step 23 - Floating payment text and FPS

- Payment popups are now plain `Label` nodes with no outline or background,
  animated by a `Tween`: pop to 1.4x with `TRANS_BACK/EASE_OUT`, settle, float
  up 40 px with `TRANS_CUBIC`, fade in the last third, then `queue_free()`.
  A cap of 24 live popups and a deterministic X jitter keep the screen
  readable. The custom `RevenuePopup` class was deleted.
- The `x2 x3 ...` group badge is gone; groups are read from the individual
  seated icons instead.
- FPS counters were added to the game HUD and the developer toolbar using
  `Engine.get_frames_per_second()`.

Tests: all suites green.

## Current status (2026-12-15)

- 23 refactor steps logged above; all suites green.
- Current counts: animation 293, developer 1283, game 239, UI smoke and game
  smoke PASS.
- Engine-owned areas: pathfinding (`AStarGrid2D`), RNG (`RandomNumberGenerator`),
  math (`Vector2`, `Rect2i`, `Curve2D`), animation (`AnimationLibrary`,
  `Animation`, `Tween`), UI (`Timer`, native controls), config/IO (`JSON`,
  `FileAccess`, `DirAccess`), drawing (`CanvasItem` + `ShaderMaterial`).
- Remaining custom systems are listed under "Deliberately kept" with a reason.
- The next phase is the visual redesign; its research and plan live in
  `REDESIGN.md` on the `redesign/visual-atmosphere` branch.

## Deliberately kept (engine alternative rejected)

The engine alternative exists but adopting it would lose determinism, the
render/simulation split or a tested behaviour. Each entry names the trigger
that should reopen the decision.

1. **Custom fixed-step `SimulationClock`** instead of `_physics_process` +
   `Engine.time_scale`. The sim must stay reproducible at 0.25x-8x speed,
   independent of frame rate, and must not tie guest logic to the physics
   server rate. Reopen if we ever move entities into the physics world.
2. **Seeded RNG streams** instead of global `randf()` / `Array.pick_random()` /
   `shuffle()`. The global RNG cannot be split per subsystem, so a fixed seed
   would no longer reproduce a run. Already followed everywhere.
3. **`AStarGrid2D` + custom movement** instead of `NavigationAgent2D` /
   `NavigationServer2D` avoidance. Avoidance is frame-dependent and not seeded;
   the grid A* gives exact, testable paths and member separation. Reopen if we
   add physics-driven movement or dynamic obstacles.
4. **JSON profiles** instead of `ConfigFile` / `Resource`. A profile is one
   document containing parameters, guest segments and the layout snapshot, and
   it is meant to be hand-edited and exported. `ConfigFile` is a good fit for
   simple editor settings, not for this interchange format.
5. **Immediate-mode `VenueCanvas`** instead of one `Node2D` per venue object.
   It already uses the native `draw_*` API and keeps rendering read-only over
   simulation state. Reopen if objects need individual input/animation nodes.
6. **Pure-function clip sampling** instead of `Tween` for motion clips.
   Clips are engine `Animation` resources (Step 17) and are sampled with
   `Animation.value_track_interpolate()` at a time derived from the simulation
   clock. `Tween` is used where it fits - the `RevenuePopup` timeline is a
   manually stepped Tween (Step 19) - but per-member clip poses are shared,
   phase-shifted samples, not per-node property animations. Reopen if the
   venue becomes node-driven.
7. **Pause via `SimulationClock.running`** instead of `SceneTree.paused`.
   Pausing the tree would also freeze the UI panels and the renderer that must
   keep showing the paused venue.
8. **CPU icon desaturation** (`Image.adjust_bcs`) instead of a shader. In
   immediate-mode drawing one material covers the whole canvas item, so a
   per-icon desaturation shader would need a node per icon - a bigger
   restructure than the CPU cost justifies today.

## Remaining backlog

- [ ] Shader-based icon desaturation if `VenueCanvas` is ever split into nodes.
- [ ] Optional: `Tween` drive for `EmotionEngine` bursts if they ever need
      richer sequencing than the analytic phases.
