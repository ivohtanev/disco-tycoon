# Nightclub Tycoon

Icons Pack:
`https://allsvgicons.com/pack/emojione/`

UI font: **Chewy** (Apache License 2.0), see `assets/fonts/Chewy-LICENSE.txt`.

A Godot 4.8 prototype of **Nightclub Tycoon**: an incremental tycoon and
management simulation about running one nightclub. The repository contains two
front ends on top of the same simulation core:

- a **playable game prototype** with a bar-placement opening, cash economy and
  a full upgrade tree (bar, menu, service, tables, VIP, DJ, promo);
- a **Developer Mode** balance sandbox that exposes nearly every coefficient of
  the simulation as a live-tunable setting, plus layout editing, telemetry, a
  decision log and an object inspector.

Final art, audio playback and a release-grade UX are still out of scope.

## Requirements

- Godot **4.8** (tested with `Godot_v4.8-stable_linux.x86_64`).
- No external plugins or dependencies.
- Project is configured for the GL Compatibility renderer.

## Running

Open the project folder in the Godot editor and press **F5**, or:

```bash
godot --path .
```

The main scene is the main menu (`res://scenes/main/MainMenu.tscn`):

- **PLAY** opens `res://scenes/game/GameMain.tscn` - the playable prototype.
- **DEVELOPER MODE** opens `res://scenes/developer/DeveloperMain.tscn` - the
  balance sandbox.

### Playing

Click inside the empty club to place the bar; the simulation starts at once.
Guests are seated at the bar, tables or VIP booths and every person pays their
own tab on a timer, so the venue budget fills gradually. Earn cash and open the
shop on the right: bar space, table and VIP seats, a faster payment interval,
bigger tips, the DJ booth and promo upgrades. Payment speed and value come from
upgrades, never from hardcoded timers.

The HUD shows cash, popularity, guests, the clock and speed controls (1x, 2x,
4x), with pause and a menu button. Upgrade prices grow per level and locked rows
explain exactly what unlocks them.

The full game design note, upgrade table and measured balance are in
[`docs/game_prototype.md`](docs/game_prototype.md).

### Developer Mode

The toolbar offers Start/resume, Pause, Step one tick, Reset, New Run, speed,
seed and live counters. The layout editor places and moves bar, tables, VIP
booths and the DJ zone, sets footprints, moves the entrance and toggles the demo
and clear layouts. The right panel generates every setting from `ConfigSchema`;
the bottom tabs hold the upgrade slice, live statistics, the filtered decision
log and the object inspector. Profiles save to `user://developer_profiles/` and
export/import as JSON.

## Configuration

- Default balance values: `res://config/default_simulation_config.json`.
- Parameter metadata (category, control range, step, scope, description):
  `res://scripts/config/ConfigSchema.gd`.
- Saved profiles: `user://developer_profiles/<name>.json`.
- Exported profiles: any path chosen in the export dialog; the default is
  `user://exports/`.

`user://` resolves to the Godot user data directory for this project (on Linux
usually `~/.local/share/godot/app_userdata/Nightclub Tycoon/`).

The config holds 81 live parameters in 10 categories and five editable guest
segments. Saving a profile never modifies the default config file. Loading or
importing validates and clamps every value; invalid values fall back to schema
defaults with warnings.

In the game mode, the same central config is the only place where upgrade
effects land: `GameProgression` writes levels into it and the simulation reads
them at decision time.

## Tests

```bash
GODOT=godot

# Developer Mode acceptance suite (21 groups, 1283 checks)
$GODOT --headless --path . --script res://tests/run_tests.gd

# Game progression suite (13 groups, 239 checks)
$GODOT --headless --path . --script res://tests/run_game_tests.gd

# Animation and seating geometry suite (293 checks)
$GODOT --headless --path . --script res://tests/animation_tests.gd

# Developer Mode UI/scene smoke test
$GODOT --headless --path . --script res://tests/ui_smoke.gd

# Game-mode scene smoke test
$GODOT --headless --path . --script res://tests/game_smoke.gd
```

Additional developer tools:

```bash
# One-hour progression probe with a greedy strategy
$GODOT --headless --path . --script res://tests/balance_probe.gd

# Screenshots of the menu and the running game (needs a display)
$GODOT --path . --script res://tests/capture_screens.gd
```

## Project layout

```text
config/                     default balance JSON
scenes/main/                main menu
scenes/game/                playable game mode
scenes/developer/           Developer Mode
scenes/venue/               venue canvas
scenes/ui/                  developer panels
scripts/app/                GameModeController, DeveloperModeController, MainMenuController
scripts/game/               UpgradeCatalog + GameProgression (player progression)
scripts/config/             ConfigSchema + ConfigManager
scripts/models/             GuestGroup, GuestMember, GuestSegment, VenueObject
scripts/navigation/         VenueGrid + PathfindingService
scripts/layout/             LayoutManager (objects, entrance, snapshot I/O)
scripts/simulation/         Clock, RNG, state, all simulation managers
scripts/progression/        ProgressionManager (developer furniture upgrades)
scripts/debug/              DecisionLogger + TelemetryCollector
scripts/ui/                 Canvas, HUD, shop and developer panels
tests/                      Headless acceptance, game, smoke and probe runners
docs/architecture.md        Architecture, state machines and algorithms
docs/game_prototype.md      Playable prototype design, upgrades and balance
PROGRESS.md                 Milestone status and known limitations
```

## Scope notes

- No real audio: the DJ system only simulates track count, rotation and music
  quality modifiers.
- One venue, one bar. No save game, quests, staff hiring flow or multi-venue
  progression yet.
- The game prototype reuses the Developer Mode simulation unchanged; the
  developer sandbox remains available from the main menu for balancing.
