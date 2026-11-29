class_name EnemyData
extends Resource
## Everything that distinguishes one enemy variant from another, as data.
##
## A new variant of an existing behaviour (a tougher chaser, a faster shooter)
## is a new .tres of this type plus a spawn-table entry: no scene, no code.

@export var id: StringName = &"enemy"
@export var display_name: String = "Enemy"

@export_group("Body")
@export var max_health: float = 3.0
@export var radius: float = 13.0
@export var shape: ShapeVisual.Shape = ShapeVisual.Shape.CIRCLE
@export var color: Color = Color(0.9, 0.3, 0.35)
## Multiplier on incoming knockback (0 = immovable).
@export var knockback_scale: float = 1.0
## Seconds stunned by each hit (0 = cannot be interrupted).
@export var stun_time: float = 0.18

@export_group("Movement")
@export var move_speed: float = 110.0
@export var acceleration: float = 900.0

@export_group("Combat")
## Damage for touching the enemy.
@export var contact_damage: float = 1.0
## Damage of its attack state (lunge or projectile).
@export var attack_damage: float = 1.0
## Distance at which it notices the player.
@export var aggro_range: float = 380.0
@export var projectile_speed: float = 260.0

@export_group("Rewards")
@export var coins_min: int = 1
@export var coins_max: int = 2
@export_range(0.0, 1.0) var heart_chance: float = 0.06

@export_group("Spawning")
## How much of a level's enemy budget one of these consumes.
@export var threat_cost: int = 1
