class_name Projectile
extends Hitbox
## A moving [Hitbox]. Dies on world geometry, on timeout, or once its pierce
## budget is spent.
##
## Inherits Hitbox rather than owning one: a bullet *is* a hitbox, and a second
## Area2D per bullet would double the physics cost for nothing.

@export var color: Color = Color(1.0, 0.9, 0.4)
@export var radius: float = 5.0

var velocity: Vector2 = Vector2.ZERO
var lifetime: float = 1.5
## Extra targets this projectile may pass through.
var pierce: int = 0


func _ready() -> void:
	super()
	collision_mask |= Layers.WORLD
	# Engine quirk (verified on 4.6): an Area2D with monitorable off never
	# reports static bodies, so bullets would fly through walls. Being on no
	# layer, nothing can detect us anyway, so turning it on costs nothing.
	monitorable = true
	body_entered.connect(_on_body_entered)
	hit_landed.connect(_on_hit_landed)
	# Hitbox only ticks for lingering damage; a projectile always has to move.
	set_physics_process(true)
	rotation = velocity.angle()


func _physics_process(delta: float) -> void:
	position += velocity * delta
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()


func _draw() -> void:
	draw_line(Vector2(-radius * 3.0, 0.0), Vector2.ZERO, Color(color, 0.35), radius * 1.4)
	draw_circle(Vector2.ZERO, radius, color)
	draw_circle(Vector2.ZERO, radius * 0.5, Color.WHITE)


func _knockback_direction(_hurtbox: Hurtbox) -> Vector2:
	return velocity.normalized()


func _on_hit_landed(_hurtbox: Hurtbox, _info: DamageInfo) -> void:
	if pierce > 0:
		pierce -= 1
	else:
		queue_free()


func _on_body_entered(_body: Node2D) -> void:
	EventBus.projectile_hit_world.emit(global_position, color)
	queue_free()
