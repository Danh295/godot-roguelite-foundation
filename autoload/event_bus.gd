extends Node
## Global signal hub for *cross-system* events.
##
## Gameplay emits semantic events here; audio, game feel, FX and UI subscribe.
## Rule: if the emitter and the listener live in the same scene, use a direct
## signal instead. Every bus signal is declared in this one file on purpose, so
## the full list of implicit couplings in the project can be read in one place.

# Signals are emitted by other scripts, which the analyzer cannot see.
@warning_ignore_start("unused_signal")

## --- Player ---
signal player_spawned(player: Node2D)
signal player_health_changed(current: float, maximum: float)
signal player_damaged(info: DamageInfo)
signal player_died
signal player_respawned
signal player_shot
signal player_dashed

## --- Enemies ---
signal enemy_hit(enemy: Node2D, info: DamageInfo)
## Emitted once, at the moment health reaches zero (the node is still valid).
signal enemy_died(enemy: Node2D)
signal enemy_attack_telegraphed(enemy: Node2D)
signal enemy_shot(enemy: Node2D)

## --- World ---
signal projectile_hit_world(at: Vector2, color: Color)
signal pickup_collected(kind: StringName, amount: int, at: Vector2)
signal level_started(floor_number: int, level_name: String)
signal level_cleared
signal exit_entered

## --- Progression ---
signal upgrade_acquired(upgrade: UpgradeData)

## --- Audio ---
## Ask for a music track by MusicData id. Emitted by whoever knows what scene
## is on screen (the game for levels, the main menu for itself).
signal music_requested(id: StringName)

## --- UI ---
## kind is one of &"click", &"hover", &"back", &"error".
signal ui_feedback(kind: StringName)

@warning_ignore_restore("unused_signal")
