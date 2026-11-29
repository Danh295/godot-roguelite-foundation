# DESIGN.md

Design record for **Roguelite Foundation**, a Godot 4.6 prototype meant to be kept, extended and mined
for parts. Each entry states the decision, what else was considered, and why it went the way it did.
Section 12 lists what was deliberately cut.

---

## 1. Genre: top-down action roguelite

**Decision.** A twin-stick, room-clearing roguelite: move, dash, shoot; clear a floor, take one of three
upgrades, descend; die and retry the floor.

**Why.** The brief left the genre open and asked for one that exercises many systems. This genre needs
every system on the list for a real reason rather than as a checkbox:

| System | Why the genre needs it |
|---|---|
| Game-feel controller | The whole genre lives on movement and hit feedback |
| State-machine enemies | Telegraphed attacks are only readable with explicit states |
| Health / damage / death | Core loop |
| Data-driven upgrades | Run variety comes from stacking items |
| Save/load | Runs span sessions; checkpoints per floor |
| Procedural levels | Replayability; also exercises seeding and determinism |
| UI | Upgrade choice, HUD, pause, settings |

**Alternatives.** *Platformer* — good for controller feel (coyote time, jump buffering) but weak on
inventory and procedural generation. *Tower defence / survivors-like* — strong on data-driven content,
but enemy AI collapses to "walk at player", so the state machine would be decoration.
*Turn-based tactics* — no game feel to speak of.

**Consequence: no coyote time.** Coyote time is a ledge-forgiveness mechanic and has no meaning without
gravity. The brief says "if relevant"; it is not. The same *intent* (forgive near-miss inputs) is
delivered by input buffering on dash and shoot and by dash invulnerability frames.

---

## 2. Engine and tooling

- **Godot 4.6 stable**, GDScript, **Compatibility renderer** (runs on the widest hardware, and the
  game is flat-shaded 2D so Forward+ buys nothing).
- **GUT 9.6.1** vendored in `addons/gut` (the release matching Godot 4.6). Vendored rather than
  fetched so a fresh clone can run tests offline. It is the only third-party code in the repo.
- **Static typing is enforced, not just encouraged**: `untyped_declaration` is raised to an *error* in
  `project.godot`, so an untyped variable, parameter or return type fails to compile. It was first set
  to "warn", but GDScript warnings are only shown in the editor and never printed by a command-line
  run, so a warning enforced nothing outside the editor. (`addons/` is exempt by Godot's default.)

---

## 3. Architecture overview

Three layers, with dependencies pointing one way only:

```
 autoload/   global services (no gameplay knowledge beyond signals)
     ^
 scripts/    reusable components + gameplay entities built from them
     ^
 scenes/ ui/ composition: scenes wire components together
```

### 3.1 Communication rules

1. **Children are called, parents are signalled.** A node may call methods on nodes it owns; it talks
   upward or sideways only by emitting signals.
2. **Cross-system events go through `EventBus`.** Gameplay emits *semantic* events
   (`enemy_died`, `player_damaged`); audio, game feel, FX and HUD subscribe. Gameplay code never calls
   `AudioManager` or `GameFeel` directly, so deleting any of those autoloads breaks nothing.
3. **Dependencies are injected where a global would be convenient.** `Player.setup(stats)`,
   `Enemy.path_provider`, `Player.input` are all assignable, with standalone defaults. This is what
   lets each scene run alone in the editor (F6) and in tests.

**Alternative considered: no event bus, wire everything in scenes.** Purer, but a projectile hitting an
enemy would need a signal path through four owners to reach the camera. A bus with a small, documented
signal list is the pragmatic choice; the cost (implicit coupling to signal names) is contained by
keeping every signal declared in one file.

### 3.2 Autoloads (and why each one qualifies)

| Autoload | Global because… |
|---|---|
| `EventBus` | It *is* the decoupling mechanism |
| `Settings` | Must outlive scenes; applies to engine-wide state (buses, InputMap, window) |
| `SaveManager` | One save file, accessed from menu and game |
| `AudioManager` | Music must survive scene changes |
| `GameFeel` | Hit-stop manipulates `Engine.time_scale`, which is global by nature |
| `SceneManager` | The fade overlay has to live above whatever scene is being swapped |
| `RunState` | Run progress (floor, coins, inventory) must survive level and scene changes |

Things that are **not** autoloads on purpose: the upgrade database (owned by `RunState`), the level
generator (a pure static class), FX spawning (`FxDirector`, a node inside the game scene), the player.

### 3.3 Composition over inheritance

Entities are assembled from small nodes: `HealthComponent`, `Hurtbox`, `Hitbox`, `Weapon`,
`StateMachine`, `ShapeVisual`. Inheritance is used in exactly three shallow places, each one level deep:

- `Projectile extends Hitbox` — a projectile *is* a moving hitbox; composing two areas would double the
  physics cost per bullet for no gain.
- `EnemyState` / `PlayerState extends State` — only to give states a typed `enemy` / `player` accessor.
- Scene inheritance from `enemy_base.tscn` and `level_base.tscn` — so the shared node skeleton is
  defined once and a new enemy/level starts from "New Inherited Scene".

---

## 4. System decisions

### 4.1 Player controller and game feel

- **Velocity is steered with `move_toward`** using separate acceleration and friction values plus a
  turn boost when reversing. *Alternative:* lerp-based smoothing — frame-rate dependent and never
  quite reaches the target speed.
- **Input goes through a `PlayerInput` node**, not `Input` calls scattered in states. Tests and the
  soak-test bot replace it with a scripted subclass. *Alternative:* `Input.action_press()` from tests —
  works, but leaks global input state between tests.
- **Input buffering** (`InputBuffer`): a press is remembered for 0.12 s and consumed when the action
  becomes legal. Applied to dash and shoot.
- **Dash**: fixed-duration burst with i-frames, a cooldown driven by the `dash_cooldown` stat, and
  partial momentum carry on exit.
- **Hit-stop** uses `Engine.time_scale` and a *real-time* deadline polled each frame, so overlapping
  requests extend rather than stack and nothing can leave the game frozen. *Alternative:* pausing the
  tree — would also freeze the camera shake and UI tweens that sell the hit.
- **Screen shake** is trauma-based (shake = trauma², decaying linearly). Requests are additive and
  clamped, which keeps many small hits from producing a violent camera.
- **All feel tuning sits in `GameFeel`**, as a table from event to (hit-stop, shake). One file to tune,
  one file to delete. A `screen_shake` setting scales it for accessibility.

### 4.2 State machine

Node-based: `StateMachine` owns child `State` nodes and delegates `update` / `physics_update`.

- **Why nodes rather than an enum + match:** states become reusable, exportable and visible in the
  scene tree. `EnemyChaseState` is used by both enemy types with different exported parameters.
- **States name their successors via exported `StringName`s** (`attack_state`, `next_state`), so
  recombining them into a new enemy is scene editing, not code.
- **Alternative: behaviour trees.** More expressive, but far more machinery than two enemy archetypes
  justify. The state machine can be swapped out per enemy later since enemies only expose helpers.
- The same `StateMachine` drives the player (Move / Dash / Dead), which proves it is not enemy-specific.

### 4.3 Combat: hitbox / hurtbox / health

- `Hitbox` (deals) and `Hurtbox` (receives) are `Area2D`s; `HealthComponent` is a plain `Node` with no
  physics dependency so damage rules are unit-testable without a scene.
- **Teams configure collision layers in code** (`Layers.hitbox_mask(team)`), not by hand in each scene.
  Hand-set layer bits are the most common source of "why doesn't this hit" bugs.
- `DamageInfo` is a `RefCounted` value object passed along the chain. *Alternative:* a bare float —
  would have to grow parameters every time knockback, crits or sources are needed.
- A hit that deals zero damage (invulnerable target) does **not** emit `hit_landed`, so projectiles
  pass through a dashing player rather than being eaten.

### 4.4 Stats, upgrades and inventory

- **`StatSheet`** computes `(base + Σ flat) × (1 + Σ percent)` per stat id. Additive percentages keep
  stacking linear and predictable. *Alternative:* multiplicative stacking — runs away quickly and makes
  balance of a growing item pool harder.
- **`UpgradeData`** is a custom `Resource` holding an array of `StatModifier` sub-resources. A new item
  is a new `.tres`; `UpgradeDatabase` discovers it by scanning `resources/upgrades/`.
  *Alternative:* a registry array resource — one more place to forget to edit.
- **Stat ids are `StringName`s**, not an enum, so a new stat does not require recompiling an enum that
  every saved resource indexes into by integer.
- `Inventory` is a `RefCounted` model (stacks keyed by id). It knows nothing about nodes or UI.
- Honest limit: items are *stat modifiers*. An item with new **behaviour** (e.g. chain lightning)
  needs code. The README's "Ideas" section describes the effect-resource extension for that.

### 4.5 Save/load

- **JSON** in `user://savegame.json` with a top-level `version` and a `sections` dictionary.
  *Alternatives:* `ResourceSaver` — convenient, but loading a `.tres` from disk can execute embedded
  scripts, which is a known hazard for user-editable saves; `store_var` — binary, undiffable.
- **Section registry.** Systems call `SaveManager.register_section(key, saver, loader)`. The manager
  never learns what a "run" is; adding persistence to a new system touches only that system.
- **Migrations** are a chain of `vN -> vN+1` functions applied in order. A v1 -> v2 migration is
  included as a worked example and is covered by tests.
- **Safety:** writes go to a temp file then rename (no half-written saves); unparseable files are
  copied to `.corrupt` before being ignored; saves from a *newer* version are refused untouched.
- JSON turns ints into floats, so every loader casts explicitly, and seeds are kept below 2³¹.

### 4.6 Levels

- **Both** options from the brief: a handcrafted hub (`level_hub.tscn`) and a procedural generator.
  Doing both proves the `Level` contract is real, and gives the README two honest "add a level" paths.
- **Generator:** random non-overlapping rooms joined by L-shaped corridors, each room linked to its
  nearest already-connected room (guarantees connectivity, tested by flood fill).
  *Alternatives:* BSP — more uniform, less organic; cellular automata — caves need a connectivity
  repair pass; wave function collapse — far too large for its value here.
- `LevelGenerator` is a **pure static function** of `(config, seed) -> LevelLayout`. No nodes, so it is
  deterministic and testable; retrying a floor after death replays the same layout.
- **Navigation** uses `AStarGrid2D` built from the layout rather than `NavigationServer2D`: the map is
  already a grid, baking is instant, and it works identically headless.
- Geometry is drawn with `_draw()` and collides via merged row rectangles. *Alternative:* `TileMapLayer`
  — the idiomatic choice once there is real tile art, but it needs a texture atlas, and the brief
  forbids external assets.
- A run is described by a `RunConfig` resource: intro levels played once, then loop levels cycled with
  rising difficulty.

### 4.7 Death and respawn

Dying opens a death screen; **Retry** respawns at the floor start with the same seed, full health and
half the coins. *Alternative:* permadeath back to floor 1 — more "roguelike", but the brief asks for
respawn, and a checkpoint retry keeps the loop testable. Switching to permadeath is one line in
`Game.retry_floor()`.

**Save policy.** The run is written only at checkpoints: the start of each floor, and at the moment of
death (with the penalty already applied). Quitting mid-floor resumes from the floor's start.
*Alternative:* save on quit — would let a player quit to bank coins from a floor they are about to
lose, or dodge the death penalty from the death screen. Checkpoints close both without extra rules.

### 4.8 UI

- Scenes under `ui/`, one folder per screen; `SettingsMenu` is a single scene reused by main and pause
  menus. One `Theme` resource is set project-wide.
- **Screens are pure views and `Game` is UI-agnostic.** `Game` exposes signals (`upgrade_offered`,
  `phase_changed`) and public methods (`choose_upgrade`, `retry_floor`). `ui/game_ui/game_ui.gd` is
  the single file that connects the two. *Alternative:* screens that call `Game` directly — simpler
  to write, but then the loop cannot be driven without UI. The soak-test bot and the flow tests both
  rely on driving `Game` through that same public API.
- **Keybind rows are generated** from `Settings.REMAPPABLE_ACTIONS`, so a new action needs one array
  entry. Rebinding replaces only keyboard/mouse events and leaves gamepad bindings intact.
- Default bindings live in `project.godot` (visible in the editor's Input Map); user overrides live in
  `user://settings.cfg`. "Reset" is `InputMap.load_from_project_settings()`.

### 4.9 Audio

- Bus layout: `Master -> Music, SFX`.
- **Placeholder sounds are synthesised on first use** from `SfxData` / `MusicData` resources (waveform,
  frequency sweep, envelope). Every resource also has a `stream` slot: drop a real audio file in and it
  wins over the synth. That is the "hook".
- `AudioManager` maps `EventBus` signals to sound ids in one table. Pickup and UI sounds are derived
  from the event's `kind` (`pickup_<kind>`, `ui_<kind>`), so a new kind needs only a resource.
- Music is requested through `EventBus.music_requested(id)` by whoever knows what is on screen, so
  levels pick their track from data (`LevelDefinition.music`).
- Streams are synthesised lazily on first use and cached; a music loop is tens of thousands of
  samples in GDScript, which is not something to pay for at boot.
- **No playback on the Dummy audio driver** (headless, CI): see section 13.

### 4.10 Art

Everything is drawn in-engine: `_draw()` primitives via `ShapeVisual`, `CPUParticles2D`, and five small
shaders (hit flash, transition wipe, portal swirl, menu background, damage vignette).
`CPUParticles2D` rather than `GPUParticles2D` because the Compatibility renderer and headless runs
handle it uniformly.

All one-off effects (bursts, damage numbers) are spawned by a single `FxDirector` node that listens
to `EventBus`. Gameplay scripts contain no effect spawning, so the look can be restyled in one file.

---

## 5. Folder layout

```
.github/workflows/ CI: test suite + soak test
addons/gut/        vendored test framework
autoload/          global services (see 3.2)
resources/         data: .tres files and the Resource scripts' instances
  audio/  enemies/  levels/  player/  run/  upgrades/
scenes/            gameplay scenes (.tscn): player, enemies, levels, pickups, fx, game, debug
scripts/           all gameplay GDScript, grouped by system
  core/  components/  state_machine/  stats/  upgrades/  player/  enemies/
  combat/  levels/  pickups/  fx/  audio/  game/  debug/
shaders/           .gdshader files
tests/             GUT tests: unit/ and integration/
ui/                UI scenes + their scripts, one folder per screen, plus theme/ and common/
docs/              README screenshots (hidden from the engine by .gdignore)
```

Rule of thumb: **scripts that define a reusable type go in `scripts/`; UI scripts stay next to their
scene in `ui/`** because a UI script is rarely reused without its scene.

---

## 6. System boundaries (who may know about whom)

| System | May depend on | Must not depend on |
|---|---|---|
| components (`Health`, `Hitbox`, …) | `Layers`, `DamageInfo` | anything else |
| `StateMachine` / `State` | nothing | actors |
| stats / upgrades / inventory | each other | nodes, autoloads |
| `LevelGenerator` | `LevelGenConfig` | nodes, autoloads |
| Player / Enemy | components, `EventBus` (emit; the player also listens for `pickup_collected` and `upgrade_acquired` to heal) | `Level`, UI, audio |
| `Level` | enemies, pickups, `EventBus` | `Game`, UI |
| `Game` | everything below it | — (it is the composition root) |
| UI screens | `RunState`, `Settings`, `EventBus` | gameplay nodes (HUD holds one weak player ref) |
| `ui/game_ui` | `Game`'s signals and public methods, the screens | anything inside `Game` |

---

## 7. Testing strategy

- **Unit** (no scene tree needed): health/damage, stat maths, inventory, upgrade database, state
  machine, save migration and round-trip, settings, level generator determinism and connectivity.
- **Integration** (real scenes, physics frames): hitbox-to-hurtbox damage, projectile kills, enemy state
  transitions, level clear -> exit unlock, the game's floor loop.
- **Soak** (`scenes/debug/soak_test.tscn`): a bot plays real floors headless and reports; this is how
  "runs with zero errors" is checked beyond the main menu.
- What cannot be asserted headless (how things *look* and *sound*) is listed in the README under
  known limitations rather than pretended.

---

## 8. Conventions

- Typed everything; `class_name` for anything referenced from another file.
- Signals are past tense (`died`, `hit_landed`); methods that may fail return `bool`.
- Comments explain *why*. Doc comments (`##`) on every class and non-obvious export.
- No magic layer numbers — use `Layers`. No magic stat strings — use `StatIds`.

---

## 9. Decision log for ambiguities in the brief

| Ambiguity | Resolution |
|---|---|
| Genre left blank | Top-down action roguelite (section 1) |
| Repo name was a literal `[REPO-NAME]` placeholder | `godot-roguelite-foundation` |
| "Inventory **or** upgrade system" | Both in one: an `Inventory` of stackable `UpgradeData` |
| "2 handcrafted levels **or** procedural" | One handcrafted hub + procedural floors (section 4.6) |
| "Coyote time (if relevant)" | Not relevant top-down; replaced by buffering + i-frames |
| "Placeholder SFX/music hooks" | Synthesised tones behind replaceable `stream` slots |
| Godot minor version | 4.6 stable, the current release with a matching GUT |

---

## 10. Phases

1. Plan (this file) -> 2. Foundation -> 3. Core loop -> 4. Progression -> 5. UI and audio ->
6. Polish -> 7. Review. Each phase ends with a headless run, the test suite, and a commit.

---

## 11. Risks accepted

- **EventBus sprawl.** Mitigated by a single declaration file and a rule: only *cross-system* events.
- **Hand-authored `.tscn` / `.tres`.** This prototype was written without the editor UI, so files were
  validated by loading them headless. Opening and re-saving in the editor will reformat them harmlessly.
- **Balance** is untuned; numbers are placeholders chosen to make every system observable.

---

## 12. Cut list

Things that were planned or tempting, and were simplified or left out on purpose.

| Cut | Why | Where it would go |
|---|---|---|
| Coyote time | Meaningless without gravity (section 1) | — |
| `NavigationServer2D` / navmesh baking | The map is a grid; `AStarGrid2D` is simpler and identical headless | `ProceduralLevel._build_navigation` |
| Pathfinding in handcrafted levels | One small room does not need it; enemies walk straight and slide | Override `Level.find_path` |
| `TileMapLayer` rendering | Needs a texture atlas; no external assets allowed | Replace `LevelRenderer` |
| Behavioural upgrades (on-hit effects etc.) | Would need an effect system; stat modifiers already prove the data-driven pipeline | `UpgradeEffect` resources (README, Ideas) |
| Meta-progression shop | A second economy to balance; the `meta` save section is the hook | Hub level + `RunState` |
| Gamepad rebinding | Doubles the remap UI for an input device that could not be tested here | `Settings._is_rebindable` |
| Object pooling | No measured need; two spawn sites make it easy to add later | `Weapon.fire`, `FxDirector.burst` |
| Enemy separation steering / flow fields | Body collision is enough at prototype enemy counts | `Enemy.steer` |
| Room-by-room encounters with locking doors | Whole-floor population is simpler and exercises the same systems | `LevelLayout.rooms` |
| Mid-floor saving | Checkpoint saves avoid a class of exploits and of state to serialise (4.7) | `Game` |
| Export presets / release pipeline | Could not be verified in the build environment | — |
| A third enemy *scene* | The brief asks for two types; the third enemy (Brute) deliberately shows the data-only path instead | — |

---

## 13. What the engine taught us (verified on Godot 4.6)

Each of these was found by a test or by the soak bot, cost real time, and is easy to trip over again.
They are commented at the point of use as well.

1. **An `Area2D` with `monitorable = false` never reports static bodies.** Bullets flew through walls
   until `Projectile` turned `monitorable` back on (it sits on no layer, so nothing can detect it).
   Probe: identical area and wall, flag off -> no `body_entered`; flag on -> fires.
2. **`CharacterBody2D.wall_min_slide_angle` defaults to 15 degrees in floating mode.** A body pushing
   into a wall at a shallow angle does not slide at all; the bot was pinned against a pillar while
   holding a diagonal. Set to `0` on the player and on `enemy_base.tscn`.
3. **`tween_property(material, "shader_parameter/x", ...)` fails until the shader has been compiled**,
   which never happens headless. All shader tweens use `tween_method` + `set_shader_parameter`.
4. **A looping stream still playing at quit is reported as "ObjectDB instances leaked at exit"** on
   the Dummy audio driver. `AudioManager` therefore resolves and assigns streams but does not start
   playback when the driver is `Dummy`. Trade-off accepted: headless runs do not exercise playback.
5. **`get_overlapping_areas()` errors when `monitoring` is off.** A dying enemy disables its contact
   hitbox, whose lingering-damage tick must check `monitoring` first.
6. **Deferring `add_child` for loot leaked nodes** when the level was freed before the deferred call
   ran. Pickups have no physics object, so they are added immediately, even inside a physics callback.
7. **Engine timers can run ahead of the wall clock in the first frames after launch.** Anything
   throttled on `Time.get_ticks_msec()` must be tested against the real clock, not `create_timer`.
8. **A new `class_name` is invisible to command-line runs until `--import` rebuilds the class cache.**
   `run_tests.sh` always imports first.

---

## 14. How "done" was checked

- `godot --headless --quit-after 60` (main menu) and the soak test print no errors or warnings.
- The GUT suite passes with no orphaned nodes.
- Screens and gameplay were additionally rendered through software OpenGL under a virtual display
  and inspected as screenshots (the images in `docs/screenshots`). That confirms layout and drawing,
  not feel.
- The README's "add an enemy / item / level" guides were followed literally in a scratch copy
  (a data-only variant, a new enemy scene with the README's custom state, a new upgrade from the
  README's text block, a new biome, a new handcrafted level). The result imported, the bot played
  through all of it, and the test suite still passed.
- Not checked, and said so in the README: feel with real input, audible audio, gamepads, fullscreen
  switching and exported builds. (The CI workflow has since run on GitHub and passed: test suite and
  soak test on a clean Ubuntu runner with a freshly downloaded Godot 4.6.)
