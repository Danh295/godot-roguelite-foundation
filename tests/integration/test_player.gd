extends GutTest
## Player controller feel: acceleration, dash, buffering, death and stats.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")

var _player: Player
var _input: ScriptedPlayerInput


func before_all() -> void:
	GameFeel.enabled = false


func after_all() -> void:
	GameFeel.enabled = true


func before_each() -> void:
	_player = PLAYER_SCENE.instantiate() as Player
	_input = ScriptedPlayerInput.new()
	_player.input = _input
	_player.add_child(_input)
	add_child_autofree(_player)
	await wait_physics_frames(1)


func test_starts_in_move_state_at_full_health() -> void:
	assert_eq(_player.state_machine.get_current_state_name(), &"Move")
	assert_eq(_player.health.current_health, 6.0)


func test_accelerates_instead_of_snapping_to_full_speed() -> void:
	_input.move = Vector2.RIGHT
	await wait_physics_frames(2)
	var early := _player.velocity.x
	assert_between(early, 1.0, _player.get_move_speed() - 1.0, "should still be ramping up")
	await wait_physics_frames(30)
	assert_almost_eq(_player.velocity.x, _player.get_move_speed(), 1.0)
	assert_gt(_player.global_position.x, 50.0)


func test_decelerates_to_a_stop_when_input_is_released() -> void:
	_input.move = Vector2.RIGHT
	await wait_physics_frames(30)
	_input.move = Vector2.ZERO
	await wait_physics_frames(2)
	assert_gt(_player.velocity.x, 0.0, "friction, not an instant stop")
	await wait_physics_frames(30)
	assert_eq(_player.velocity, Vector2.ZERO)


func test_diagonal_input_is_not_faster() -> void:
	_input.move = Vector2(1, 1)
	await wait_physics_frames(40)
	assert_almost_eq(_player.velocity.length(), _player.get_move_speed(), 1.0)


func test_dash_is_fast_invulnerable_and_returns_to_move() -> void:
	_input.move = Vector2.RIGHT
	_input.press(&"dash")
	await wait_physics_frames(2)
	assert_eq(_player.state_machine.get_current_state_name(), &"Dash")
	assert_true(_player.health.is_invulnerable())
	assert_almost_eq(_player.velocity.x, _player.dash_speed, 1.0)
	await wait_seconds(_player.dash_duration + 0.1)
	assert_eq(_player.state_machine.get_current_state_name(), &"Move")
	assert_false(_player.health.invulnerable)
	assert_gt(_player.dash_cooldown_left, 0.0)


func test_dash_without_direction_follows_aim() -> void:
	_input.aim = Vector2.UP
	await wait_physics_frames(1)
	_input.press(&"dash")
	await wait_physics_frames(2)
	assert_lt(_player.velocity.y, -100.0)


func test_dash_pressed_slightly_early_is_buffered() -> void:
	_player.dash_cooldown_left = 0.06
	_input.press(&"dash")
	watch_signals(_player.state_machine)
	await wait_seconds(0.2)
	assert_signal_emitted_with_parameters(_player.state_machine, "state_changed", [&"Move", &"Dash"], 0)


func test_dash_pressed_far_too_early_is_forgotten() -> void:
	_player.dash_cooldown_left = 0.4
	_input.press(&"dash")
	watch_signals(_player.state_machine)
	await wait_seconds(0.6)
	assert_signal_not_emitted(_player.state_machine, "state_changed")


func test_holding_shoot_fires_at_the_fire_rate() -> void:
	var shots := [0]
	EventBus.player_shot.connect(func() -> void: shots[0] += 1)
	_input.shoot_held = true
	await wait_seconds(1.0)
	_input.shoot_held = false
	# 4 shots/second base rate; allow for frame quantisation.
	assert_between(shots[0], 3, 6)


func test_buffered_tap_fires_once_weapon_is_ready() -> void:
	_input.shoot_held = true
	await wait_physics_frames(2)
	_input.shoot_held = false
	watch_signals(EventBus)
	# Weapon is now cooling down (0.25 s); tap shortly before it is ready.
	await wait_seconds(0.17)
	_input.press(&"shoot")
	await wait_seconds(0.15)
	assert_signal_emit_count(EventBus, "player_shot", 1)


func test_death_enters_dead_state_and_revive_restores() -> void:
	watch_signals(_player)
	_player.health.apply_damage(DamageInfo.new(99.0))
	assert_true(_player.is_dead())
	assert_eq(_player.state_machine.get_current_state_name(), &"Dead")
	assert_signal_emitted(_player, "died")
	assert_false(_player.can_dash())

	_player.revive(Vector2(300, 200))
	assert_false(_player.is_dead())
	assert_eq(_player.state_machine.get_current_state_name(), &"Move")
	assert_eq(_player.global_position, Vector2(300, 200))
	assert_eq(_player.health.current_health, _player.health.max_health)


func test_hit_grants_invulnerability_frames() -> void:
	assert_eq(_player.health.apply_damage(DamageInfo.new(1.0)), 1.0)
	assert_eq(_player.health.apply_damage(DamageInfo.new(1.0)), 0.0)


func test_stat_changes_reach_weapon_and_health() -> void:
	var modifiers: Array[StatModifier] = [
		StatModifier.create(StatIds.DAMAGE, StatModifier.Kind.FLAT, 2.0),
		StatModifier.create(StatIds.MAX_HEALTH, StatModifier.Kind.FLAT, 4.0),
		StatModifier.create(StatIds.PROJECTILE_COUNT, StatModifier.Kind.FLAT, 2.0),
	]
	_player.stats.set_modifiers(modifiers)
	assert_eq(_player.weapon.damage, 3.0)
	assert_eq(_player.weapon.projectile_count, 3)
	assert_eq(_player.health.max_health, 10.0)
	assert_eq(_player.health.current_health, 10.0)


func test_injected_stat_sheet_replaces_the_default() -> void:
	var base: Dictionary[StringName, float] = {StatIds.MOVE_SPEED: 400.0, StatIds.MAX_HEALTH: 3.0}
	_player.setup(StatSheet.new(base))
	assert_eq(_player.get_move_speed(), 400.0)
	assert_eq(_player.health.max_health, 3.0)


func test_health_pickup_event_heals() -> void:
	_player.health.apply_damage(DamageInfo.new(3.0))
	EventBus.pickup_collected.emit(&"health", 2, Vector2.ZERO)
	assert_eq(_player.health.current_health, 5.0)
