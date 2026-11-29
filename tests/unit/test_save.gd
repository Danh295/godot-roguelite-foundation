extends GutTest
## Save file: sections, round trip, migration, and every way a file can be bad.

const TEST_PATH := "user://test_save.json"

var _original_path: String
var _loaded: Dictionary = {}
var _payload: Dictionary = {}


func before_all() -> void:
	_original_path = SaveManager.save_path


func before_each() -> void:
	SaveManager.save_path = TEST_PATH
	_cleanup_files()
	_loaded = {}
	_payload = {"number": 7, "text": "hello", "nested": {"list": [1, 2, 3]}}
	SaveManager.register_section(&"test", func() -> Dictionary: return _payload,
			func(data: Dictionary) -> void: _loaded = data)


func after_each() -> void:
	SaveManager.unregister_section(&"test")
	_cleanup_files()


func after_all() -> void:
	SaveManager.save_path = _original_path


func _cleanup_files() -> void:
	for suffix: String in ["", ".tmp", ".corrupt"]:
		if FileAccess.file_exists(TEST_PATH + suffix):
			DirAccess.remove_absolute(TEST_PATH + suffix)


func _write_raw(text: String) -> void:
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_no_save_initially() -> void:
	assert_false(SaveManager.has_save())
	watch_signals(SaveManager)
	assert_false(SaveManager.load_game())
	assert_signal_emitted_with_parameters(SaveManager, "load_failed", ["no save file"])


func test_save_writes_versioned_file_and_leaves_no_temp_file() -> void:
	watch_signals(SaveManager)
	assert_eq(SaveManager.save_game(), OK)
	assert_signal_emitted(SaveManager, "saved")
	assert_true(SaveManager.has_save())
	assert_false(FileAccess.file_exists(TEST_PATH + ".tmp"))
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEST_PATH))
	assert_eq(int(raw["version"]), SaveManager.SAVE_VERSION)
	assert_true(raw["sections"].has("test"))
	assert_true(raw["sections"].has("run"), "RunState registers its own section")


func test_round_trip_restores_section_data() -> void:
	SaveManager.save_game()
	assert_true(SaveManager.load_game())
	assert_eq(int(_loaded["number"]), 7)
	assert_eq(_loaded["text"], "hello")
	assert_eq(_loaded["nested"]["list"].size(), 3)


func test_saving_twice_overwrites() -> void:
	SaveManager.save_game()
	_payload = {"number": 8}
	SaveManager.save_game()
	SaveManager.load_game()
	assert_eq(int(_loaded["number"]), 8)


func test_section_missing_from_file_does_not_call_its_loader() -> void:
	SaveManager.unregister_section(&"test")
	SaveManager.save_game()
	SaveManager.register_section(&"test", func() -> Dictionary: return {},
			func(data: Dictionary) -> void: _loaded = data.merged({"called": true}))
	assert_true(SaveManager.load_game())
	assert_false(_loaded.has("called"), "a system added after the save was written keeps its defaults")


func test_corrupt_file_is_rejected_and_preserved() -> void:
	_write_raw("{ this is not json")
	watch_signals(SaveManager)
	assert_false(SaveManager.load_game())
	assert_signal_emitted_with_parameters(SaveManager, "load_failed", ["corrupt save file"])
	assert_true(FileAccess.file_exists(TEST_PATH + ".corrupt"), "evidence is kept for debugging")
	assert_eq(_loaded, {})


func test_json_that_is_not_an_object_is_rejected() -> void:
	_write_raw("[1, 2, 3]")
	assert_false(SaveManager.load_game())


func test_newer_version_is_refused_and_left_untouched() -> void:
	var future := JSON.stringify({"version": SaveManager.SAVE_VERSION + 1, "sections": {"test": {"number": 1}}})
	_write_raw(future)
	watch_signals(SaveManager)
	assert_false(SaveManager.load_game())
	assert_signal_emitted_with_parameters(SaveManager, "load_failed", ["unsupported save version"])
	assert_eq(FileAccess.get_file_as_string(TEST_PATH), future, "an old build must not damage a newer save")


func test_unknown_old_version_is_refused() -> void:
	assert_eq(SaveManager.migrate({"version": 0}), {})
	assert_eq(SaveManager.migrate({}), {})


func test_current_version_passes_through_migration_unchanged() -> void:
	var data := {"version": SaveManager.SAVE_VERSION, "sections": {"a": {"b": 1}}}
	assert_eq(SaveManager.migrate(data.duplicate(true)), data)


func test_v1_save_migrates_to_current_format() -> void:
	var v1 := {
		"version": 1, "floor": 3, "seed": 42, "coins": 17, "best_floor": 5,
		"upgrades": ["sharp_rounds", "sharp_rounds", "vitality"],
	}
	var migrated := SaveManager.migrate(v1)
	assert_eq(migrated["version"], SaveManager.SAVE_VERSION)
	var run: Dictionary = migrated["sections"]["run"]
	assert_eq(run["floor"], 3)
	assert_eq(run["seed"], 42)
	assert_eq(run["coins"], 17)
	assert_eq(run["inventory"], {"sharp_rounds": 2, "vitality": 1})
	assert_true(run["active"])
	assert_eq(migrated["sections"]["meta"]["best_floor"], 5)


func test_v1_file_on_disk_loads_through_the_whole_pipeline() -> void:
	_write_raw(JSON.stringify({"version": 1, "floor": 2, "seed": 9, "coins": 4, "upgrades": ["vitality"]}))
	var run_data := [{}]
	SaveManager.register_section(&"test", func() -> Dictionary: return {},
			func(_data: Dictionary) -> void: pass)
	# Read the migrated data directly instead of disturbing RunState here.
	run_data[0] = SaveManager.read_save()
	assert_eq(int(run_data[0]["sections"]["run"]["floor"]), 2)
	assert_eq(run_data[0]["sections"]["run"]["inventory"], {"vitality": 1})


func test_delete_removes_the_file() -> void:
	SaveManager.save_game()
	SaveManager.delete_save()
	assert_false(SaveManager.has_save())
	SaveManager.delete_save()
	pass_test("deleting a missing save is harmless")


func test_wrongly_typed_fields_do_not_break_loading() -> void:
	_write_raw(JSON.stringify({"version": SaveManager.SAVE_VERSION, "sections": [1, 2]}))
	assert_true(SaveManager.load_game(), "a bad sections value is treated as empty")
	_write_raw(JSON.stringify({"version": null, "sections": {}}))
	assert_false(SaveManager.load_game(), "a missing version cannot be migrated")
	_write_raw(JSON.stringify({"version": SaveManager.SAVE_VERSION, "sections": {
		"run": {"active": "yes", "floor": null, "coins": [1], "inventory": {"sharp_rounds": "many"}},
		"meta": {"best_floor": "high"}}}))
	assert_true(SaveManager.load_game())
	assert_false(RunState.is_active, "only a real boolean true activates a run")
	assert_eq(RunState.coins, 0)
	assert_eq(RunState.floor_index, 0)
	assert_true(RunState.inventory.is_empty())
	assert_engine_error_count(0)


func test_newer_save_is_backed_up_before_being_overwritten() -> void:
	var future := JSON.stringify({"version": SaveManager.SAVE_VERSION + 1, "sections": {}})
	_write_raw(future)
	assert_false(SaveManager.load_game())
	assert_eq(SaveManager.save_game(), OK)
	assert_eq(FileAccess.get_file_as_string(TEST_PATH + ".newer.bak"), future)
	DirAccess.remove_absolute(TEST_PATH + ".newer.bak")
