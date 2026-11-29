extends GutTest
## Hitbox -> Hurtbox -> HealthComponent through the real physics server.

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/combat/projectile.tscn")

var _root: Node2D


func before_all() -> void:
	# Hit-stop would slow every awaited frame in this file.
	GameFeel.enabled = false


func after_all() -> void:
	GameFeel.enabled = true


func before_each() -> void:
	_root = Node2D.new()
	add_child_autofree(_root)


func _circle(radius: float) -> CollisionShape2D:
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius
	shape.shape = circle
	return shape


## A minimal damageable thing: a hurtbox wired to a health component.
func _make_target(team: Layers.Team, at: Vector2, max_health: float = 5.0) -> Hurtbox:
	var health := HealthComponent.new()
	health.max_health = max_health
	var hurtbox := Hurtbox.new()
	hurtbox.team = team
	hurtbox.health = health
	hurtbox.position = at
	hurtbox.add_child(_circle(12.0))
	hurtbox.add_child(health)
	_root.add_child(hurtbox)
	return hurtbox


func _make_hitbox(team: Layers.Team, at: Vector2) -> Hitbox:
	var hitbox := Hitbox.new()
	hitbox.team = team
	hitbox.damage = 2.0
	hitbox.position = at
	hitbox.add_child(_circle(12.0))
	_root.add_child(hitbox)
	return hitbox


func _make_weapon(at: Vector2) -> Weapon:
	var weapon := Weapon.new()
	weapon.projectile_scene = PROJECTILE_SCENE
	weapon.team = Layers.Team.PLAYER
	weapon.position = at
	weapon.projectile_parent = _root
	weapon.knockback = 100.0
	_root.add_child(weapon)
	return weapon


func test_hitbox_damages_overlapping_enemy_team_hurtbox() -> void:
	var target := _make_target(Layers.Team.ENEMY, Vector2.ZERO)
	var hitbox := _make_hitbox(Layers.Team.PLAYER, Vector2(5, 0))
	watch_signals(hitbox)
	await wait_physics_frames(3)
	assert_eq(target.health.current_health, 3.0)
	assert_signal_emit_count(hitbox, "hit_landed", 1, "one hit per overlap by default")


func test_hitbox_ignores_its_own_team() -> void:
	var target := _make_target(Layers.Team.PLAYER, Vector2.ZERO)
	_make_hitbox(Layers.Team.PLAYER, Vector2(5, 0))
	await wait_physics_frames(3)
	assert_eq(target.health.current_health, 5.0)


func test_knockback_points_away_from_the_hitbox() -> void:
	var target := _make_target(Layers.Team.ENEMY, Vector2(10, 0))
	var hitbox := _make_hitbox(Layers.Team.PLAYER, Vector2.ZERO)
	hitbox.knockback_force = 200.0
	var info := hitbox.make_damage_info(target)
	assert_almost_eq(info.knockback, Vector2(200, 0), Vector2(0.01, 0.01))
	assert_eq(info.source, hitbox, "source defaults to the hitbox itself")


func test_lingering_hitbox_rehits_on_its_interval() -> void:
	var target := _make_target(Layers.Team.ENEMY, Vector2.ZERO, 100.0)
	var hitbox := Hitbox.new()
	hitbox.team = Layers.Team.PLAYER
	hitbox.damage = 1.0
	hitbox.rehit_interval = 0.1
	hitbox.add_child(_circle(12.0))
	_root.add_child(hitbox)
	await wait_seconds(0.45)
	var hits := 100.0 - target.health.current_health
	assert_between(hits, 3.0, 6.0, "roughly one hit per 0.1 s")


func test_projectile_hits_target_and_is_consumed() -> void:
	var target := _make_target(Layers.Team.ENEMY, Vector2(120, 0))
	var weapon := _make_weapon(Vector2.ZERO)
	weapon.damage = 2.0
	assert_true(weapon.try_fire(Vector2.RIGHT))
	var projectile := _root.get_child(-1) as Projectile
	assert_not_null(projectile)
	await wait_until(func() -> bool: return target.health.current_health < 5.0, 1.0)
	assert_eq(target.health.current_health, 3.0)
	await wait_physics_frames(2)
	assert_freed(projectile, "projectile")


func test_piercing_projectile_hits_two_targets() -> void:
	var first := _make_target(Layers.Team.ENEMY, Vector2(80, 0))
	var second := _make_target(Layers.Team.ENEMY, Vector2(160, 0))
	var weapon := _make_weapon(Vector2.ZERO)
	weapon.pierce = 1
	weapon.try_fire(Vector2.RIGHT)
	await wait_until(func() -> bool: return second.health.current_health < 5.0, 1.0)
	assert_eq(first.health.current_health, 4.0)
	assert_eq(second.health.current_health, 4.0)


func test_projectile_passes_through_invulnerable_target() -> void:
	var shield := _make_target(Layers.Team.ENEMY, Vector2(80, 0))
	shield.health.invulnerable = true
	var behind := _make_target(Layers.Team.ENEMY, Vector2(160, 0))
	_make_weapon(Vector2.ZERO).try_fire(Vector2.RIGHT)
	await wait_until(func() -> bool: return behind.health.current_health < 5.0, 1.0)
	assert_eq(shield.health.current_health, 5.0)
	assert_eq(behind.health.current_health, 4.0, "a blocked hit must not eat the bullet")


func test_projectile_is_destroyed_by_world_geometry() -> void:
	var wall := StaticBody2D.new()
	wall.collision_layer = Layers.WORLD
	wall.position = Vector2(100, 0)
	wall.add_child(_circle(20.0))
	_root.add_child(wall)
	var behind := _make_target(Layers.Team.ENEMY, Vector2(200, 0))
	watch_signals(EventBus)
	_make_weapon(Vector2.ZERO).try_fire(Vector2.RIGHT)
	await wait_seconds(0.6)
	assert_eq(behind.health.current_health, 5.0)
	assert_signal_emitted(EventBus, "projectile_hit_world")


func test_weapon_respects_fire_rate() -> void:
	var weapon := _make_weapon(Vector2.ZERO)
	weapon.fire_rate = 5.0
	assert_true(weapon.try_fire(Vector2.RIGHT))
	assert_false(weapon.try_fire(Vector2.RIGHT), "still cooling down")
	await wait_seconds(0.25)
	assert_true(weapon.try_fire(Vector2.RIGHT))


func test_weapon_fires_a_spread_volley() -> void:
	var weapon := _make_weapon(Vector2.ZERO)
	weapon.projectile_count = 3
	weapon.spread_degrees = 20.0
	weapon.fire(Vector2.RIGHT)
	var shots: Array[Projectile] = []
	for child in _root.get_children():
		if child is Projectile:
			shots.append(child as Projectile)
	assert_eq(shots.size(), 3)
	assert_almost_eq(rad_to_deg(shots[0].velocity.angle()), -20.0, 0.01)
	assert_almost_eq(rad_to_deg(shots[1].velocity.angle()), 0.0, 0.01)
	assert_almost_eq(rad_to_deg(shots[2].velocity.angle()), 20.0, 0.01)


func test_crit_multiplies_damage() -> void:
	var target := _make_target(Layers.Team.ENEMY, Vector2(500, 500))
	var hitbox := _make_hitbox(Layers.Team.PLAYER, Vector2.ZERO)
	hitbox.crit_chance = 1.0
	hitbox.crit_multiplier = 3.0
	var info := hitbox.make_damage_info(target)
	assert_true(info.is_crit)
	assert_eq(info.amount, 6.0)
