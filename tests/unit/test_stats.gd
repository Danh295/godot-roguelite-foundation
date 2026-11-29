extends GutTest
## StatSheet maths: (base + flat) * (1 + percent), floored by StatIds.MINIMUMS.


func _sheet() -> StatSheet:
	var base: Dictionary[StringName, float] = {StatIds.DAMAGE: 2.0, StatIds.FIRE_RATE: 4.0, StatIds.DASH_COOLDOWN: 1.0}
	return StatSheet.new(base)


func _mod(stat: StringName, kind: StatModifier.Kind, value: float) -> StatModifier:
	return StatModifier.create(stat, kind, value)


func test_base_value_without_modifiers() -> void:
	assert_eq(_sheet().get_stat(StatIds.DAMAGE), 2.0)


func test_unknown_stat_uses_fallback() -> void:
	assert_eq(_sheet().get_stat(&"nonexistent", 7.0), 7.0)


func test_flat_is_added_before_percent() -> void:
	var sheet := _sheet()
	var mods: Array[StatModifier] = [
		_mod(StatIds.DAMAGE, StatModifier.Kind.FLAT, 1.0),
		_mod(StatIds.DAMAGE, StatModifier.Kind.PERCENT, 0.5),
	]
	sheet.set_modifiers(mods)
	assert_almost_eq(sheet.get_stat(StatIds.DAMAGE), 4.5, 0.0001, "(2 + 1) * 1.5")


func test_percentages_add_rather_than_compound() -> void:
	var sheet := _sheet()
	var mods: Array[StatModifier] = [
		_mod(StatIds.DAMAGE, StatModifier.Kind.PERCENT, 0.5),
		_mod(StatIds.DAMAGE, StatModifier.Kind.PERCENT, 0.5),
	]
	sheet.set_modifiers(mods)
	assert_almost_eq(sheet.get_stat(StatIds.DAMAGE), 4.0, 0.0001, "2 * (1 + 0.5 + 0.5), not 2 * 1.5 * 1.5")


func test_set_modifiers_replaces_rather_than_accumulates() -> void:
	var sheet := _sheet()
	var mods: Array[StatModifier] = [_mod(StatIds.DAMAGE, StatModifier.Kind.FLAT, 1.0)]
	sheet.set_modifiers(mods)
	sheet.set_modifiers(mods)
	assert_eq(sheet.get_stat(StatIds.DAMAGE), 3.0)
	var none: Array[StatModifier] = []
	sheet.set_modifiers(none)
	assert_eq(sheet.get_stat(StatIds.DAMAGE), 2.0)


func test_minimums_stop_negative_stacking_from_breaking_the_game() -> void:
	var sheet := _sheet()
	var mods: Array[StatModifier] = [
		_mod(StatIds.FIRE_RATE, StatModifier.Kind.PERCENT, -5.0),
		_mod(StatIds.DASH_COOLDOWN, StatModifier.Kind.PERCENT, -0.99),
	]
	sheet.set_modifiers(mods)
	assert_eq(sheet.get_stat(StatIds.FIRE_RATE), StatIds.MINIMUMS[StatIds.FIRE_RATE])
	assert_eq(sheet.get_stat(StatIds.DASH_COOLDOWN), StatIds.MINIMUMS[StatIds.DASH_COOLDOWN])


func test_changed_is_emitted() -> void:
	var sheet := _sheet()
	watch_signals(sheet)
	var mods: Array[StatModifier] = [_mod(StatIds.DAMAGE, StatModifier.Kind.FLAT, 1.0)]
	sheet.set_modifiers(mods)
	assert_signal_emitted(sheet, "changed")


func test_base_dictionary_is_copied_not_shared() -> void:
	var base: Dictionary[StringName, float] = {StatIds.DAMAGE: 2.0}
	var sheet := StatSheet.new(base)
	sheet.set_base(StatIds.DAMAGE, 9.0)
	assert_eq(base[StatIds.DAMAGE], 2.0, "editing a sheet must never edit the shared resource")


func test_player_base_stats_define_every_stat_id() -> void:
	var base: BaseStats = load("res://resources/player/player_base_stats.tres")
	var constants: Dictionary = (StatIds as Script).get_script_constant_map()
	for key: String in constants:
		if constants[key] is StringName:
			assert_true(base.values.has(constants[key]), "player_base_stats.tres is missing '%s'" % constants[key])
