extends GutTest
## Damage rules. HealthComponent has no physics dependency, so these are
## pure logic tests.

var _health: HealthComponent


func before_each() -> void:
	_health = HealthComponent.new()
	_health.max_health = 10.0
	add_child_autofree(_health)


func _hit(amount: float) -> float:
	return _health.apply_damage(DamageInfo.new(amount))


func test_starts_at_full_health() -> void:
	assert_eq(_health.current_health, 10.0)
	assert_false(_health.is_dead())
	assert_eq(_health.get_ratio(), 1.0)


func test_damage_reduces_health_and_reports_amount_dealt() -> void:
	watch_signals(_health)
	assert_eq(_hit(3.0), 3.0)
	assert_eq(_health.current_health, 7.0)
	assert_signal_emitted(_health, "damaged")
	assert_signal_emitted_with_parameters(_health, "health_changed", [7.0, 10.0])
	assert_signal_not_emitted(_health, "died")


func test_lethal_damage_kills_exactly_once() -> void:
	watch_signals(_health)
	_hit(10.0)
	_hit(5.0)
	assert_true(_health.is_dead())
	assert_signal_emit_count(_health, "died", 1)
	assert_signal_emit_count(_health, "damaged", 1, "a corpse takes no further damage")


func test_overkill_is_capped_at_remaining_health() -> void:
	assert_eq(_hit(999.0), 10.0)
	assert_eq(_health.current_health, 0.0)


func test_zero_negative_and_null_damage_are_ignored() -> void:
	watch_signals(_health)
	assert_eq(_hit(0.0), 0.0)
	assert_eq(_hit(-4.0), 0.0)
	assert_eq(_health.apply_damage(null), 0.0)
	assert_eq(_health.current_health, 10.0)
	assert_signal_not_emitted(_health, "damaged")


func test_invulnerable_flag_blocks_damage() -> void:
	_health.invulnerable = true
	assert_eq(_hit(5.0), 0.0)
	_health.invulnerable = false
	assert_eq(_hit(5.0), 5.0)


func test_invulnerability_frames_block_then_expire() -> void:
	_health.invulnerability_time = 0.5
	assert_eq(_hit(1.0), 1.0)
	assert_true(_health.is_invulnerable())
	assert_eq(_hit(1.0), 0.0, "second hit inside the window is ignored")
	_health.tick(0.3)
	assert_eq(_hit(1.0), 0.0)
	_health.tick(0.3)
	assert_false(_health.is_invulnerable())
	assert_eq(_hit(1.0), 1.0)
	assert_eq(_health.current_health, 8.0)


func test_damaged_listeners_can_tell_a_lethal_hit() -> void:
	var seen: Array[bool] = []
	_health.damaged.connect(func(_info: DamageInfo) -> void: seen.append(_health.is_dead()))
	_hit(4.0)
	_hit(6.0)
	assert_eq(seen, [false, true] as Array[bool])


func test_died_carries_the_killing_blow() -> void:
	var killer := Node.new()
	autofree(killer)
	watch_signals(_health)
	var info := DamageInfo.new(10.0, Vector2(5, 0), killer)
	_health.apply_damage(info)
	assert_signal_emitted_with_parameters(_health, "died", [info])
	assert_eq(info.source, killer)


func test_heal_is_capped_and_reports_amount() -> void:
	_hit(4.0)
	watch_signals(_health)
	assert_eq(_health.heal(10.0), 4.0)
	assert_eq(_health.current_health, 10.0)
	assert_signal_emitted_with_parameters(_health, "healed", [4.0])
	assert_eq(_health.heal(1.0), 0.0, "already full")


func test_dead_cannot_be_healed() -> void:
	_hit(10.0)
	assert_eq(_health.heal(5.0), 0.0)
	assert_true(_health.is_dead())


func test_raising_max_health_grants_the_difference() -> void:
	_hit(4.0)
	_health.set_max_health(14.0)
	assert_eq(_health.max_health, 14.0)
	assert_eq(_health.current_health, 10.0)


func test_lowering_max_health_clamps_current() -> void:
	_health.set_max_health(6.0)
	assert_eq(_health.current_health, 6.0)


func test_reset_revives_to_full() -> void:
	_hit(10.0)
	watch_signals(_health)
	_health.reset()
	assert_false(_health.is_dead())
	assert_eq(_health.current_health, 10.0)
	assert_signal_emitted(_health, "revived")


func test_set_current_health_never_loads_dead() -> void:
	_health.set_current_health(-3.0)
	assert_eq(_health.current_health, 1.0)
	_health.set_current_health(50.0)
	assert_eq(_health.current_health, 10.0)
