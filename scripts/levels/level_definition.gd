class_name LevelDefinition
extends Resource
## Describes one level of a run: which scene to load, how to populate it and
## how it looks. Works for handcrafted scenes and for the procedural one.

@export var id: StringName
@export var display_name: String = "Level"
## Scene whose root is a [Level] (inherits level_base.tscn).
@export var scene: PackedScene
## Generator settings. Only read by procedural levels.
@export var gen_config: LevelGenConfig
## Whether clearing this level offers an upgrade choice.
@export var grants_upgrade: bool = true
## Id of the MusicData to play (see resources/audio/music).
@export var music: StringName = &"dungeon"

@export_group("Enemies")
## Only read by procedural levels; handcrafted levels place enemies by hand.
@export var spawn_table: Array[SpawnEntry] = []
@export var enemy_budget_base: int = 6
@export var enemy_budget_per_floor: float = 2.0
## Hard cap so late floors cannot spawn an unplayable crowd.
@export var max_enemies: int = 36
## Enemy health gained per floor, as a fraction (0.12 = +12% per floor).
@export var health_growth_per_floor: float = 0.12
@export var damage_growth_per_floor: float = 0.0

@export_group("Look")
@export var floor_color: Color = Color(0.13, 0.15, 0.2)
@export var floor_accent_color: Color = Color(0.15, 0.17, 0.23)
@export var wall_color: Color = Color(0.3, 0.34, 0.45)
@export var wall_face_color: Color = Color(0.2, 0.23, 0.32)


func get_enemy_budget(floor_number: int) -> int:
	return enemy_budget_base + floori(enemy_budget_per_floor * floor_number)


func get_health_multiplier(floor_number: int) -> float:
	return 1.0 + health_growth_per_floor * floor_number


func get_damage_multiplier(floor_number: int) -> float:
	return 1.0 + damage_growth_per_floor * floor_number


## Spends this floor's budget on weighted random entries from the spawn
## table. Returns the chosen entries (one per enemy to spawn).
func roll_spawns(floor_number: int, rng: RandomNumberGenerator) -> Array[SpawnEntry]:
	var eligible: Array[SpawnEntry] = []
	for entry in spawn_table:
		if entry != null and entry.scene != null and entry.min_floor <= floor_number:
			eligible.append(entry)
	var result: Array[SpawnEntry] = []
	var budget := get_enemy_budget(floor_number)
	while result.size() < max_enemies:
		var affordable: Array[SpawnEntry] = []
		var weights := PackedFloat32Array()
		for entry in eligible:
			if maxi(1, entry.cost) <= budget:
				affordable.append(entry)
				weights.append(maxf(entry.weight, 0.0))
		if affordable.is_empty():
			break
		var index := rng.rand_weighted(weights)
		if index < 0:
			break
		result.append(affordable[index])
		budget -= maxi(1, affordable[index].cost)
	return result
