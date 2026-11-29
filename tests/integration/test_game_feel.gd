extends GutTest
## Game feel: hit-stop, screen shake and effect spawning.

const BURST_SCENE: PackedScene = preload("res://scenes/fx/burst.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const CHASER_SCENE: PackedScene = preload("res://scenes/enemies/enemy_chaser.tscn")

var _original_shake: float


func before_all() -> void:
	_original_shake = Settings.screen_shake


func before_each() -> void:
	GameFeel.enabled = true
	Settings.screen_shake = 1.0


func after_each() -> void:
	# Never leave time slowed for the next test.
	await wait_until(func() -> bool: return not GameFeel.is_hit_stopped(), 2.0)
	Engine.time_scale = 1.0


func after_all() -> void:
	Settings.screen_shake = _original_shake
	GameFeel.enabled = true


func test_hit_stop_slows_time_then_restores_it() -> void:
	GameFeel.hit_stop(0.05)
	assert_true(GameFeel.is_hit_stopped())
	assert_eq(Engine.time_scale, GameFeel.HIT_STOP_TIME_SCALE)
	await wait_until(func() -> bool: return not GameFeel.is_hit_stopped(), 2.0)
	assert_eq(Engine.time_scale, 1.0)


func test_overlapping_hit_stops_extend_rather_than_stack() -> void:
	GameFeel.hit_stop(0.2)
	GameFeel.hit_stop(0.01)
	var started := Time.get_ticks_msec()
	await wait_until(func() -> bool: return not GameFeel.is_hit_stopped(), 3.0)
	var elapsed := Time.get_ticks_msec() - started
	assert_between(elapsed, 150, 600, "the longer request wins; they are not summed")


func test_disabled_game_feel_does_nothing() -> void:
	GameFeel.enabled = false
	watch_signals(GameFeel)
	GameFeel.hit_stop(1.0)
	GameFeel.shake(1.0)
	assert_eq(Engine.time_scale, 1.0)
	assert_signal_not_emitted(GameFeel, "shake_requested")


func test_shake_is_scaled_by_the_accessibility_setting() -> void:
	watch_signals(GameFeel)
	Settings.screen_shake = 0.5
	GameFeel.shake(0.4)
	assert_signal_emitted_with_parameters(GameFeel, "shake_requested", [0.2])
	Settings.screen_shake = 0.0
	GameFeel.shake(0.4)
	assert_signal_emit_count(GameFeel, "shake_requested", 1, "zero shake emits nothing")


func test_gameplay_events_trigger_feel() -> void:
	watch_signals(GameFeel)
	EventBus.player_damaged.emit(DamageInfo.new(1.0))
	assert_true(GameFeel.is_hit_stopped())
	assert_signal_emitted(GameFeel, "shake_requested")


func test_every_feel_entry_is_well_formed() -> void:
	for event: StringName in GameFeel.FEEL:
		var entry: Array = GameFeel.FEEL[event]
		assert_eq(entry.size(), 2, "%s needs [hit_stop, shake]" % event)
		assert_between(float(entry[0]), 0.0, 0.5, "%s hit-stop" % event)
		assert_between(float(entry[1]), 0.0, 1.0, "%s shake" % event)


func test_camera_takes_trauma_from_game_feel_and_decays() -> void:
	var camera := ShakeCamera.new()
	add_child_autofree(camera)
	GameFeel.shake(0.6)
	assert_almost_eq(camera.trauma, 0.6, 0.001)
	camera.add_trauma(5.0)
	assert_eq(camera.trauma, 1.0, "clamped")
	await wait_seconds(0.3)
	assert_lt(camera.trauma, 1.0)
	assert_ne(camera.offset, Vector2.ZERO, "the view is actually displaced while shaking")
	await wait_until(func() -> bool: return camera.trauma == 0.0, 2.0)
	await wait_process_frames(2)
	assert_eq(camera.offset, Vector2.ZERO)


func test_fx_director_spawns_and_cleans_up_effects() -> void:
	GameFeel.enabled = false
	var director := FxDirector.new()
	director.burst_scene = BURST_SCENE
	add_child_autofree(director)
	var enemy := CHASER_SCENE.instantiate() as Enemy
	add_child_autofree(enemy)
	var info := DamageInfo.new(2.0)
	info.position = Vector2(50, 60)
	EventBus.enemy_hit.emit(enemy, info)

	var bursts := director.find_children("*", "CPUParticles2D", true, false)
	var labels := director.find_children("*", "Label", true, false)
	assert_eq(bursts.size(), 1)
	assert_eq(labels.size(), 1)
	assert_eq((bursts[0] as BurstParticles).color, enemy.data.color, "sparks take the enemy's colour")
	assert_eq((bursts[0] as Node2D).global_position, Vector2(50, 60))
	assert_eq((labels[0] as Label).text, "2")
	await wait_seconds(1.0)
	assert_eq(director.get_child_count(), 0, "effects free themselves")


func test_fx_director_marks_crits() -> void:
	GameFeel.enabled = false
	var director := FxDirector.new()
	add_child_autofree(director)
	var enemy := Node2D.new()
	add_child_autofree(enemy)
	var info := DamageInfo.new(4.5)
	info.is_crit = true
	EventBus.enemy_hit.emit(enemy, info)
	var label := director.find_children("*", "Label", true, false)[0] as Label
	assert_eq(label.text, "4.5!")


func test_shooting_applies_recoil_against_the_aim() -> void:
	GameFeel.enabled = false
	var player := PLAYER_SCENE.instantiate() as Player
	var input := ScriptedPlayerInput.new()
	player.input = input
	player.add_child(input)
	add_child_autofree(player)
	await wait_physics_frames(1)
	input.aim = Vector2.RIGHT
	await wait_physics_frames(1)
	assert_true(player.try_shoot())
	assert_lt(player.velocity.x, 0.0)
	for node in get_tree().root.find_children("*", "Area2D", true, false):
		if node is Projectile:
			node.queue_free()
