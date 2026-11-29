extends Node
## Versioned JSON save file with pluggable sections and forward migrations.
##
## The manager knows nothing about game data. Systems register a *section*:
##     SaveManager.register_section(&"run", _save_run, _load_run)
## saver:  Callable() -> Dictionary        (JSON-safe values only)
## loader: Callable(data: Dictionary) -> void
## so adding persistence to a new system never touches this file.
##
## File shape (version 2):
##     { "version": 2, "saved_at": "<ISO time>", "sections": { "<key>": {...} } }
##
## To change the format: bump SAVE_VERSION and add one function to
## _MIGRATIONS that upgrades the previous version's dictionary in place.

signal saved
signal loaded
signal load_failed(reason: String)

const SAVE_VERSION: int = 2

## Overridable so tests and the soak bot never touch the real save.
var save_path: String = "user://savegame.json"

# from-version -> function that returns the data upgraded by one version
var _migrations: Dictionary[int, Callable] = {
	1: _migrate_v1_to_v2,
}
var _savers: Dictionary[StringName, Callable] = {}
# Set when the file on disk is from a newer build and was refused.
var _refused_newer_save: bool = false
var _loaders: Dictionary[StringName, Callable] = {}


func register_section(key: StringName, saver: Callable, loader: Callable) -> void:
	_savers[key] = saver
	_loaders[key] = loader


func unregister_section(key: StringName) -> void:
	_savers.erase(key)
	_loaders.erase(key)


func has_save() -> bool:
	return FileAccess.file_exists(save_path)


## Collects every section and writes the file. Returns OK or an Error.
func save_game() -> Error:
	var sections := {}
	for key: StringName in _savers:
		sections[String(key)] = _savers[key].call()
	var data := {
		"version": SAVE_VERSION,
		"saved_at": Time.get_datetime_string_from_system(true),
		"sections": sections,
	}
	# A save from a newer build was refused, not understood. Keep a copy
	# before this (older) build writes over it.
	if _refused_newer_save and has_save():
		DirAccess.copy_absolute(save_path, save_path + ".newer.bak")
		_refused_newer_save = false
	# Write-then-rename: a crash mid-write must not destroy the previous save.
	var temp_path := save_path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: cannot write '%s' (error %d)" % [temp_path, FileAccess.get_open_error()])
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	var error := DirAccess.rename_absolute(temp_path, save_path)
	if error != OK:
		push_error("SaveManager: cannot replace '%s' (error %d)" % [save_path, error])
		return error
	saved.emit()
	return OK


## Reads the file, migrates it, and hands each section to its loader.
## Returns false (and emits [signal load_failed]) if nothing usable was found.
func load_game() -> bool:
	var data := read_save()
	if data.is_empty():
		return false
	var raw_sections: Variant = data.get("sections")
	# Valid JSON can still have the wrong shape (hand-edited file).
	var sections: Dictionary = raw_sections if raw_sections is Dictionary else {}
	for key: StringName in _loaders:
		var section: Variant = sections.get(String(key))
		# A section missing from the file is normal: the system was added
		# after the save was written. Its loader simply is not called.
		if section is Dictionary:
			_loaders[key].call(section)
	loaded.emit()
	return true


## Returns the parsed, migrated save data, or {} if the file is missing,
## unreadable or from a newer version of the game.
func read_save() -> Dictionary:
	if not has_save():
		load_failed.emit("no save file")
		return {}
	var text := FileAccess.get_file_as_string(save_path)
	var json := JSON.new()
	if json.parse(text) != OK or json.data is not Dictionary:
		# Keep the evidence instead of silently overwriting it on next save.
		DirAccess.copy_absolute(save_path, save_path + ".corrupt")
		push_warning("SaveManager: save file is not valid JSON; copied to '%s.corrupt'" % save_path)
		load_failed.emit("corrupt save file")
		return {}
	var data := migrate(json.data as Dictionary)
	if data.is_empty():
		load_failed.emit("unsupported save version")
	return data


## Upgrades [param data] step by step to [constant SAVE_VERSION].
## Returns {} for versions that cannot be handled: unknown, or *newer* than
## this build (which is refused rather than guessed at, so an old build can
## never mangle a newer save).
func migrate(data: Dictionary) -> Dictionary:
	var raw_version: Variant = data.get("version")
	var version := int(raw_version) if raw_version is float or raw_version is int else 0
	_refused_newer_save = version > SAVE_VERSION
	if version > SAVE_VERSION:
		push_warning("SaveManager: save is version %d but this build only understands up to %d" % [version, SAVE_VERSION])
		return {}
	while version < SAVE_VERSION:
		if not _migrations.has(version):
			push_warning("SaveManager: no migration from save version %d" % version)
			return {}
		data = _migrations[version].call(data)
		version += 1
		data["version"] = version
	return data


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(save_path)


# --- Migrations ------------------------------------------------------------

## v1 was a flat dictionary with upgrades as a list of repeated ids:
##     { "version": 1, "floor": 3, "seed": 42, "coins": 10,
##       "upgrades": ["sharp_rounds", "sharp_rounds"], "best_floor": 5 }
## v2 groups data into sections and stores upgrades as { id: count }.
func _migrate_v1_to_v2(old: Dictionary) -> Dictionary:
	var stacks := {}
	var upgrades: Variant = old.get("upgrades", [])
	if upgrades is Array:
		for id: Variant in upgrades:
			stacks[str(id)] = int(stacks.get(str(id), 0)) + 1
	return {
		"version": 2,
		"saved_at": str(old.get("saved_at", "")),
		"sections": {
			"run": {
				"active": true,
				"floor": int(old.get("floor", 0)),
				"seed": int(old.get("seed", 0)),
				"coins": int(old.get("coins", 0)),
				"kills": 0,
				"player_health": -1.0,
				"inventory": stacks,
			},
			"meta": {
				"best_floor": int(old.get("best_floor", 0)),
				"total_kills": 0,
				"deaths": 0,
			},
		},
	}
