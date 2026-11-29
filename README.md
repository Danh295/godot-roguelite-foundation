# Roguelite Foundation

A top-down action roguelite prototype for **Godot 4.6**, written to be kept: every system lives in its
own scene/script, talks to the others through signals, and can be read, extended or deleted on its own.

Move, dash and shoot through a hand-built training room and then endless generated floors; clear a
floor, pick one of three upgrades, descend. Everything on screen is drawn in-engine and every sound is
synthesised at runtime — the repository contains no art or audio files.

![Combat in the training yard](docs/screenshots/combat.png)

| | |
|---|---|
| ![Main menu](docs/screenshots/main_menu.png) | ![Upgrade choice](docs/screenshots/upgrade_screen.png) |
| ![Generated floor](docs/screenshots/generated_floor.png) | ![Settings](docs/screenshots/settings.png) |

**Read next:** [DESIGN.md](DESIGN.md) records every significant decision, the alternatives, and why.

---

## Contents

- [Setup and running](#setup-and-running)
- [Controls](#controls)
- [What is in the box](#what-is-in-the-box)
- [Architecture](#architecture)
- [Guides](#guides): add an [enemy](#add-an-enemy), an [item](#add-an-item), a [level](#add-a-level),
  and [smaller things](#smaller-recipes)
- [Testing](#testing)
- [Known limitations](#known-limitations)
- [Ideas to extend this](#ideas-to-extend-this)

---

## Setup and running

**Requirement:** [Godot 4.6](https://godotengine.org/download) (standard build; no .NET needed).
Nothing else — the test framework is vendored in `addons/gut`.

### In the editor

1. Open Godot, **Import**, select this folder's `project.godot`.
2. Wait for the first import to finish, then press **F5**.

Every scene also runs on its own with **F6** (for example `scenes/player/player.tscn`,
`scenes/levels/level_hub.tscn`, `scenes/game/game.tscn`).

### From the command line

```bash
godot --headless --import
```

Run this once after cloning, and again after adding a script with a new `class_name` outside the
editor. It builds the class cache that scripts rely on.

```bash
godot
```

```bash
./run_tests.sh
```

```bash
godot --headless res://scenes/debug/soak_test.tscn -- --duration=60 --seed=7
```

The last one is a **soak test**: a bot plays the real game headless and prints how far it got. Any
engine error or warning during it is a bug. Set `GODOT=/path/to/godot` if the binary is not on `PATH`.

Saves and settings are written to Godot's `user://` folder (`savegame.json`, `settings.cfg`).

---

## Controls

| Action | Keyboard / mouse | Gamepad |
|---|---|---|
| Move | `W` `A` `S` `D` or arrows | Left stick |
| Aim | Mouse | Right stick |
| Shoot (hold) | Left mouse button | Right trigger |
| Dash (brief invulnerability) | `Space` | `A` / Cross |
| Use exit portal | `E` | `X` / Square |
| Pause | `Esc` | Back / Select |

Keyboard and mouse bindings can be changed in **Settings → Controls**. Gamepad bindings are fixed.

---

## What is in the box

| # | System | Where to look |
|---|---|---|
| 1 | Player controller: acceleration and friction, turn boost, dash with i-frames, input buffering, recoil, screen shake, hit-stop | `scripts/player/`, `scripts/fx/shake_camera.gd`, `autoload/game_feel.gd` |
| 2 | Enemies on a reusable state machine: **Chaser** (lunge), **Shooter** (kite and fire), **Brute** (data-only variant) | `scripts/state_machine/`, `scripts/enemies/`, `scenes/enemies/` |
| 3 | Combat loop: hitbox/hurtbox/health, projectiles, knockback, crits, death, respawn | `scripts/components/`, `scripts/combat/`, `scripts/game/game.gd` |
| 4 | Data-driven upgrades and inventory (13 items as `.tres`, no code per item) | `scripts/upgrades/`, `scripts/stats/`, `resources/upgrades/` |
| 5 | Versioned save/load with migrations | `autoload/save_manager.gd`, `autoload/run_state.gd` |
| 6 | A handcrafted level **and** a seeded procedural generator, with shader transitions | `scripts/levels/`, `scenes/levels/`, `autoload/scene_manager.gd` |
| 7 | UI: main menu, pause, HUD, upgrade choice, death screen, settings (volume buses, key remapping, fullscreen, screen-shake amount) | `ui/` |
| 8 | Audio manager with synthesised placeholder SFX/music and drop-in slots for real files | `autoload/audio_manager.gd`, `scripts/audio/`, `resources/audio/` |
| 9 | All art in-engine: `_draw()` primitives, 5 shaders, CPU particles | `scripts/fx/`, `shaders/`, `scenes/fx/` |

---

## Architecture

### The three rules

1. **Children are called, parents are signalled.** A node calls methods on nodes it owns and talks
   upward by emitting signals.
2. **Cross-system events go through `EventBus`.** Gameplay emits *what happened* (`enemy_died`,
   `player_damaged`). Audio, game feel, particles and HUD decide what to do about it. Gameplay code
   never calls `AudioManager`, `GameFeel` or `FxDirector`, so any of them can be deleted.
3. **Dependencies are injected.** `Player.setup(stats)`, `Player.set_input(input)`,
   `Enemy.path_provider`, `PauseMenu.can_pause` all have standalone defaults, which is why each scene
   runs alone and why tests need no mocks.

### Overview

```mermaid
flowchart TB
    subgraph AL["Autoloads - global services"]
        EB(["EventBus<br/>signal hub"])
        RS["RunState<br/>floor, coins, inventory, stats"]
        SM["SaveManager<br/>versioned JSON, sections"]
        ST["Settings<br/>volumes, keybinds, display"]
        AM["AudioManager"]
        GF["GameFeel<br/>hit-stop, shake"]
        SC["SceneManager<br/>transitions"]
    end

    subgraph GS["scenes/game/game.tscn"]
        G["Game<br/>composition root, run phases"]
        P["Player"]
        L["Level<br/>hub or procedural"]
        E["Enemies"]
        FX["FxDirector<br/>particles, damage numbers"]
        UI["GameUI<br/>HUD, pause, upgrade, death"]
    end

    MM["Main menu"]

    G -->|owns| P
    G -->|owns| L
    L -->|spawns, tracks| E
    G -. signals .-> UI
    UI -->|calls public API| G

    P -. emits .-> EB
    E -. emits .-> EB
    L -. emits .-> EB

    EB -. listens .-> AM
    EB -. listens .-> GF
    EB -. listens .-> FX
    EB -. listens .-> UI
    EB -. listens .-> RS

    GF -. shake_requested .-> P
    RS -->|stat sheet| P
    RS <-->|sections| SM
    G -->|checkpoint| SM
    G -->|level swap| SC
    MM -->|change scene| SC
    ST -->|buses, InputMap, window| AM
```

Solid arrows are direct calls or ownership; dotted arrows are signals.

### What one hit looks like

```mermaid
sequenceDiagram
    participant Pr as Projectile (Hitbox)
    participant Hu as Hurtbox
    participant He as HealthComponent
    participant En as Enemy
    participant EB as EventBus
    participant Li as Listeners

    Pr->>Hu: receive_hit(DamageInfo)
    Hu->>He: apply_damage(info)
    He-->>En: damaged(info)
    En->>En: knockback, flash, enter Stunned
    En-->>EB: enemy_hit(enemy, info)
    EB-->>Li: GameFeel: hit-stop + shake
    EB-->>Li: AudioManager: play "enemy_hit"
    EB-->>Li: FxDirector: sparks + damage number
    He-->>En: died(info)  (if lethal)
    En-->>EB: enemy_died(enemy)
    EB-->>Li: RunState: kills += 1
    Note over En,Li: Level hears Enemy.died directly: drops loot, unlocks the exit
```

### Building blocks

| Piece | Type | Job |
|---|---|---|
| `HealthComponent` | Node | Hit points, i-frames, death. No physics, so unit-testable |
| `Hurtbox` / `Hitbox` | Area2D | Receive / deal damage. Layers set from a `team`, never by hand |
| `Projectile` | Hitbox | A moving hitbox with pierce and lifetime |
| `Weapon` | Node2D | Fires projectiles; shared by the player and the Shooter |
| `StateMachine` / `State` | Node | Generic FSM; states are child nodes addressed by name |
| `StatSheet` | RefCounted | `(base + flat) x (1 + percent)` per stat id |
| `Inventory`, `UpgradeDatabase` | RefCounted | Stacks of `UpgradeData`; folder-scanned registry |
| `LevelGenerator` | static | Pure `(config, seed) -> LevelLayout` |
| `Level` | Node2D | Contract every level honours: spawn point, exit, enemy tracking, loot |
| `ShapeVisual` | Node2D | Draws an entity as a primitive; flash / punch / appear / collapse |

### Folder layout

```
addons/gut/      vendored test framework (the only third-party code)
autoload/        the seven global services
resources/       data (.tres): audio/ enemies/ levels/ player/ run/ upgrades/
scenes/          gameplay scenes: player/ enemies/ combat/ levels/ pickups/ fx/ game/ debug/
scripts/         gameplay code by system: core/ components/ state_machine/ stats/ upgrades/
                 player/ enemies/ combat/ levels/ pickups/ fx/ audio/ game/ debug/
shaders/         hit_flash, transition, portal, menu_background, damage_vignette
tests/           unit/ (no scene needed) and integration/ (real scenes, real physics)
ui/              one folder per screen, script beside its scene; theme/ and common/
```

---

## Guides

All guides use the Godot editor. Run `./run_tests.sh` afterwards: several tests validate the *data*
(every upgrade, every level definition, every mapped sound) and will tell you what you got wrong.

### Add an enemy

#### A. A variant of an existing behaviour (no code, no scene)

Example: a fast, fragile chaser called *Sprinter*.

1. In the FileSystem dock, duplicate `resources/enemies/chaser.tres` as `resources/enemies/sprinter.tres`.
2. Open it and edit: `Id` = `sprinter`, `Display Name`, lower `Max Health`, raise `Move Speed`, pick a
   `Color` and `Shape`.
3. Open a level definition, e.g. `resources/levels/caverns.tres`. Under **Enemies → Spawn Table**, add
   an element, choose **New SpawnEntry**, and set:
   - `Scene` = `scenes/enemies/enemy_chaser.tscn`
   - `Data` = `resources/enemies/sprinter.tres`
   - `Weight` (relative chance), `Cost` (how much of the floor's enemy budget it uses), `Min Floor`
4. Save. Sprinters now spawn on that level.

This is exactly how the shipped **Brute** exists: `brute.tres` plus one spawn-table line.

#### B. A new behaviour (new scene, optionally a new state)

Example: a *Turret* that never moves and fires bursts.

1. **Scene → New Inherited Scene…**, pick `scenes/enemies/enemy_base.tscn`, save as
   `scenes/enemies/enemy_turret.tscn`. The base already has the body, health, hurtbox, contact
   hitbox and the `Idle`, `Stunned` and `Dead` states, and starts in `Idle`.
2. Create its stats: duplicate an `EnemyData` (step A.1–2) as `resources/enemies/turret.tres`, set
   `Move Speed` to `0`, and assign it to the root node's **Data**.
3. Give it a gun: add a **Node2D** child of the root named exactly `Weapon`, attach
   `scripts/combat/weapon.gd`, set `Projectile Scene` = `scenes/combat/projectile.tscn` and
   `Team` = `Enemy`.
4. Add states. Under `StateMachine`, add a plain **Node** child per new state and attach a script.
   The **node name is the state name**:

   | Node name | Script | Set these exports |
   |---|---|---|
   | `Shoot` | `enemy_shoot_state.gd` | `Next State` = `Idle`, `Burst Count` = `3` |

5. Point the inherited states at it: select `Idle` and set `Wake State` = `Shoot`; select `Stunned`
   and set `Next State` = `Idle` (it defaults to `Chase`, which a turret does not have).
6. Add the scene to a spawn table as in step A.3 (leave `Data` empty to use the scene's own).

To start in a different state, select `StateMachine` and change **Initial State**.

States shipped in `scripts/enemies/states/`, all reusable:

| State script | Does | Hands over via |
|---|---|---|
| `enemy_idle_state.gd` | Waits for the target to be in range and in sight | `wake_state` |
| `enemy_chase_state.gd` | Paths to the target | `attack_state`, `idle_state` |
| `enemy_keep_distance_state.gd` | Holds a preferred range, strafes, backs off | `attack_state`, `idle_state` |
| `enemy_lunge_attack_state.gd` | Telegraph, dash at the target, recover | `next_state` |
| `enemy_shoot_state.gd` | Telegraph, fire the child `Weapon`, recover | `next_state` |
| `enemy_stunned_state.gd` | Hit-stun (entered automatically on damage) | `next_state` |
| `enemy_dead_state.gd` | Collapse and free | — |

**Writing a new state.** Create a script in `scripts/enemies/states/` and attach it to a node under
`StateMachine`:

```gdscript
extends EnemyState
## Wanders to random nearby points until the target comes close.

@export var wake_state: StringName = &"Chase"
@export var wander_radius: float = 120.0

var _destination: Vector2


func enter(_msg: Dictionary = {}) -> void:
	_destination = enemy.global_position + Vector2.from_angle(randf() * TAU) * wander_radius


func physics_update(delta: float) -> void:
	enemy.navigate_to(_destination, enemy.data.move_speed * 0.5, delta)
	enemy.face(enemy.velocity)
	enemy.move_and_slide()
	if enemy.distance_to_target() <= enemy.data.aggro_range and enemy.has_line_of_sight():
		transition_to(wake_state)
	elif enemy.global_position.distance_to(_destination) < 16.0 or enemy.is_on_wall():
		transition_to(StringName(name))  # re-enter to pick a new point
```

A state gets `enemy` (the typed actor) and `machine`. Useful helpers on `Enemy`: `has_target()`,
`distance_to_target()`, `direction_to_target()`, `has_line_of_sight()`, `navigate_to()`, `steer()`,
`brake()`, `face()`, `attack_cooldown_left`. End `physics_update` with `enemy.move_and_slide()`.

### Add an item

Example: *Adrenaline* — move faster and dash more often.

1. In the FileSystem dock, right-click `resources/upgrades/` → **Create New → Resource…** →
   `UpgradeData`. Save it as `resources/upgrades/adrenaline.tres` (file name = id).
2. Fill it in:
   - `Id` = `adrenaline` — unique and permanent, it is the key in save files
   - `Display Name`, optional `Description` (flavour only; the stat lines are generated)
   - `Color`, `Rarity`, `Max Stacks` (`0` = unlimited)
   - Optional `Heal On Pickup`
3. Under **Modifiers**, add elements, each a **New StatModifier**:

   | `Stat` | `Kind` | `Value` | Meaning |
   |---|---|---|---|
   | `move_speed` | `Percent` | `0.15` | +15% move speed |
   | `dash_cooldown` | `Percent` | `-0.25` | -25% dash cooldown |

4. Save. That is all: the database finds the file, the choice screen can offer it, the card text is
   generated from the modifiers, the inventory stacks it and the save file stores it.

Valid `Stat` values (from `scripts/stats/stat_ids.gd`): `max_health`, `move_speed`, `damage`,
`fire_rate`, `projectile_speed`, `projectile_count`, `pierce`, `knockback`, `crit_chance`,
`dash_cooldown`, `pickup_radius`, `coin_gain`.

`Flat` adds to the base value; `Percent` adds a fraction of it (`0.25` = +25%, percentages from
different items add together). `crit_chance` is a 0–1 fraction, so `Flat 0.1` is +10 points.

The same file as text, if you prefer:

```
[gd_resource type="Resource" script_class="UpgradeData" format=3]

[ext_resource type="Script" path="res://scripts/upgrades/upgrade_data.gd" id="1"]
[ext_resource type="Script" path="res://scripts/stats/stat_modifier.gd" id="2"]

[sub_resource type="Resource" id="mod_0"]
script = ExtResource("2")
stat = &"move_speed"
kind = 1
value = 0.15

[sub_resource type="Resource" id="mod_1"]
script = ExtResource("2")
stat = &"dash_cooldown"
kind = 1
value = -0.25

[resource]
script = ExtResource("1")
id = &"adrenaline"
display_name = "Adrenaline"
color = Color(1, 0.6, 0.2, 1)
rarity = 1
max_stacks = 3
modifiers = Array[ExtResource("2")]([SubResource("mod_0"), SubResource("mod_1")])
```

**An item that needs a new stat** (say `bullet_size`): add a constant to `StatIds`, a base value to
`resources/player/player_base_stats.tres`, a label in `UpgradeData._STAT_LABELS`, and read it where
it applies — for player stats that is one line in `Player._apply_stats()`.

**An item that needs new behaviour** (chain lightning, orbiting blades) needs code; see
[Ideas](#ideas-to-extend-this) for the intended extension point.

### Add a level

A run is described by `resources/run/default_run.tres` (`RunConfig`): `Intro Levels` are played once
in order, then `Loop Levels` cycle forever with rising difficulty. Each entry is a `LevelDefinition`.

#### A. A new generated biome (no code, no scene)

1. Duplicate `resources/levels/caverns.tres` as `resources/levels/frost.tres`.
2. Edit: `Id`, `Display Name`, the four colours under **Look**, and `Music`
   (an id from `resources/audio/music/`).
3. Expand `Gen Config` and click **Make Unique** (otherwise you are editing the caverns' config),
   then shape the layout: `Map Size`, `Room Count`, `Room Min/Max Size`, `Corridor Width`,
   `Extra Corridor Chance`.
4. Adjust **Enemies**: the `Spawn Table`, `Enemy Budget Base`, `Enemy Budget Per Floor`,
   `Health Growth Per Floor`.
5. Open `resources/run/default_run.tres` and add `frost.tres` to `Loop Levels`.

#### B. A handcrafted level

1. **Scene → New Inherited Scene…**, pick `scenes/levels/level_base.tscn`, save as
   `scenes/levels/level_arena.tscn`. You get the nodes the `Level` script expects: `Exit`,
   `PlayerSpawn`, `Pickups`, `Enemies`, `Projectiles`.
2. Build the room: instance `scenes/levels/wall.tscn` and set each wall's `Size` in the inspector
   (it draws itself and builds its own collider). Enclose the play area completely. Add a `Polygon2D`
   for the floor and move it above the other nodes in the tree so it draws underneath them.
3. Move `PlayerSpawn` and `Exit` to where you want them.
4. Drag enemy scenes (`scenes/enemies/*.tscn`) in **as children of `Enemies`**. They are registered
   automatically; the exit unlocks when they are all dead. A level with no enemies starts unlocked.
5. Create the definition: new `LevelDefinition` resource at `resources/levels/arena.tres` with
   `Id`, `Display Name`, `Scene` = your scene, and `Grants Upgrade` on or off.
6. Add it to `Intro Levels` or `Loop Levels` in `resources/run/default_run.tres`.

`scenes/levels/level_hub.tscn` is a complete worked example. Handcrafted levels have no navigation
grid, so enemies walk straight at the player and slide along walls: keep the geometry simple, or
override `find_path()` in a script that extends `Level`.

### Smaller recipes

- **Replace a placeholder sound.** Import an audio file, open the matching resource in
  `resources/audio/sfx/` (or `music/`) and assign it to `Stream`. The synth settings are then ignored.
- **Add a sound for an existing event.** Create an `SfxData` resource with the id the event asks
  for. Pickup kinds map to `pickup_<kind>` and UI cues to `ui_<kind>` automatically; everything else
  is listed in `AudioManager._connect_events()`.
- **Retune the game feel.** Edit the `FEEL` table in `autoload/game_feel.gd`
  (`event -> [hit-stop seconds, shake amount]`). Movement feel is in the `Player` node's exports.
- **Make a new action rebindable.** Add it in **Project Settings → Input Map**, then add its name to
  `Settings.REMAPPABLE_ACTIONS`. The settings screen and the config file pick it up.
- **Persist a new system.** In its `_ready()`:
  `SaveManager.register_section(&"my_key", _save, _load)` where `_save() -> Dictionary` returns
  JSON-safe values and `_load(data: Dictionary)` casts everything it reads.
- **Change the save format.** Bump `SaveManager.SAVE_VERSION` and add a `vN -> vN+1` function to
  `_migrations`. `_migrate_v1_to_v2` is a worked example with tests.
- **Add a pickup kind.** Spawn a `Pickup` with a new `kind` and listen for
  `EventBus.pickup_collected` wherever it should take effect.
- **Switch to permadeath.** In `Game.retry_floor()`, call `RunState.start_new_run()` before the
  transition.

---

## Testing

```bash
./run_tests.sh
```

Runs [GUT](https://github.com/bitwes/Gut) headless: 229 tests in about 25 seconds.

| File | Covers |
|---|---|
| `unit/test_health.gd` | **Damage**: intake, overkill, i-frames, healing, death, revive |
| `unit/test_stats.gd` | Stat formula, stacking, minimums |
| `unit/test_inventory.gd` | **Inventory**: stacking, limits, modifiers, serialisation |
| `unit/test_upgrade_database.gd` | Discovery, weighted offers, **validation of every shipped upgrade** |
| `unit/test_state_machine.gd` | **State transitions**, re-entry, unknown states |
| `unit/test_save.gd` | **Save/load**: round trip, v1 → v2 migration, corrupt / newer / missing files |
| `unit/test_run_state.gd` | Run lifecycle, coins, rerolls, full run through the save file |
| `unit/test_level_generator.gd` | Determinism, connectivity and sealed borders over many seeds |
| `unit/test_level_definition.gd` | Spawn budgeting, run sequencing, validation of shipped levels |
| `unit/test_settings.gd` | Volumes, rebinding, persistence |
| `unit/test_audio.gd` | Sound library completeness, synthesis, music switching |
| `integration/test_combat.gd` | Hitbox → hurtbox through real physics, projectiles, walls, pierce |
| `integration/test_player.gd` | Acceleration, dash, input buffering, death and revive |
| `integration/test_enemy.gd` | Enemy state transitions on the real scenes, damage to the real player |
| `integration/test_level.gd` | Generated geometry, pathfinding, loot, exit, the handcrafted hub |
| `integration/test_game_flow.gd` | The whole loop: clear, exit, upgrade, descend, save, die, retry, continue |
| `integration/test_game_feel.gd` | Hit-stop, shake, effect spawning and cleanup |
| `integration/test_ui.gd` | Every screen alone, then wired to the real game |

Useful flags: `./run_tests.sh -gtest=res://tests/unit/test_save.gd` (one file),
`-gunit_test_name=migrat` (tests whose name contains the text), `-glog=2` (verbose).

Tests never touch your real save or settings: each one points `SaveManager.save_path` /
`Settings.settings_path` at a temporary file and restores it afterwards.

A GitHub Actions workflow (`.github/workflows/tests.yml`) runs the suite and a soak test on push.

---

## Known limitations

Honest list; none of these are hidden behind passing tests.

- **How it feels in the hand is unverified.** This prototype was built and checked headless, plus
  screenshots under software rendering. Logic, flow and layout are tested; whether the dash distance,
  shake strength or enemy pacing *feel* right needs a human with a mouse. Treat all numbers as
  placeholders.
- **Audio has never been heard.** The synth output is checked for length, level and loop points, and
  playback is skipped entirely on the headless Dummy audio driver. The sounds are functional beeps.
- **Gamepad support is untested** (no device available), and gamepad bindings cannot be remapped.
- **Fullscreen toggling is untested** beyond the setting being stored; there is no window when headless.
- **Balance is untuned.** Difficulty scaling, upgrade values and coin economy are plausible, not designed.
- **Handcrafted levels have no pathfinding**; enemies walk straight and slide along walls.
- **Enemies can body-block each other in 2-tile corridors.** Acceptable for a prototype; a flow
  field or steering separation would fix it.
- **No export presets** are included, and no exported build has been tried. Folder scanning already
  handles the `.remap` suffix exported builds use, but that path has not been run.
- **Items are stat modifiers only.** Behavioural items need code.
- **Small known rough edges** (found in review, left alone): a health pickup is consumed even at
  full health; a hit flash replaces a running attack-telegraph flash on stun-immune enemies; hit-stop
  restores `Engine.time_scale` to exactly 1, so it would fight a future slow-motion effect;
  `StateMachine.transition_to` must not be called from inside `enter()`/`exit()`; a load failure is
  signalled (`SaveManager.load_failed`) but not yet shown on the main menu; the first play of each
  placeholder music track synthesises it on the main thread (about 0.2 s).
- The `.tscn` / `.tres` files were written by hand. They load and run cleanly; opening and saving
  them in the editor will reformat them (harmlessly) and add `uid`s.

---

## Ideas to extend this

Roughly ordered from "an afternoon" to "a project".

**Content (mostly data)**
- More upgrades, more `EnemyData` variants, more biomes — all possible today without code.
- A boss: one inherited enemy scene with a few new states and a handcrafted arena in `intro_levels`
  or every N floors.
- Elite enemies: a `SpawnEntry` flag that multiplies stats and tints the visual.

**Systems with a clear seam already cut**
- **Behavioural items.** Add `effects: Array[UpgradeEffect]` to `UpgradeData`, where `UpgradeEffect`
  is a Resource with virtual `on_acquired(player)`, `on_hit(info)`, `on_kill(enemy)`. A small
  `EffectRunner` node on the player forwards `EventBus` events to the effects of held items.
- **Meta-progression shop** in the hub, spending coins kept between runs. `RunState` already saves a
  `meta` section; add a second `Inventory` to it.
- **More weapons.** `Weapon` is already data-like; turn its exports into a `WeaponData` resource and
  let upgrades swap it.
- **Damage types and status effects.** Add a `type` to `DamageInfo` and resistances to `EnemyData`;
  statuses become components that listen to `HealthComponent`.
- **Room-based encounters.** `LevelLayout.rooms` is already there: lock doors and spawn waves when
  the player enters a room, instead of populating the whole floor up front.
- **A minimap** drawn from `LevelLayout.cells`.
- **Run seeds in the UI**: `RunState.start_new_run(seed)` already makes runs reproducible.
- **Object pooling** for projectiles and particles if profiling ever asks for it; `Weapon.fire()` and
  `FxDirector.burst()` are the only two spawn sites.

**Presentation**
- Swap `ShapeVisual` for sprites: anything exposing `flash()`, `punch()`, `appear()`, `collapse()`
  drops in.
- Swap `LevelRenderer` for a `TileMapLayer` filled from `LevelLayout`.
- Real audio through the `stream` slots; an adaptive music layer keyed to enemies alive.
- Localisation: UI strings are plain literals today; wrap them in `tr()` and add a CSV.

**Engineering**
- Export presets and a release workflow (web build to itch.io or GitHub Pages).
- A replay system: record `ScriptedPlayerInput` values per physics frame alongside the run seed.
- Performance budget tests using the soak bot (frame time over N floors).

---

## Credits

- Built with [Godot Engine](https://godotengine.org) 4.6.
- Tests use [GUT](https://github.com/bitwes/Gut) 9.6.1 (MIT), vendored under `addons/gut`. GUT ships
  its own fonts and icon; those are the only binary assets in the repository and are not used by the game.
