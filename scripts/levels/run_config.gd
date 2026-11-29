class_name RunConfig
extends Resource
## The sequence of levels in a run.

## Played once, in order, at the start of a run (tutorial / hub).
@export var intro_levels: Array[LevelDefinition] = []
## Cycled forever after the intro. Difficulty rises with the floor index.
@export var loop_levels: Array[LevelDefinition] = []


## Definition for the 0-based [param floor_index], or null if nothing is configured.
func get_level(floor_index: int) -> LevelDefinition:
	if floor_index < intro_levels.size():
		return intro_levels[floor_index]
	if loop_levels.is_empty():
		return intro_levels.back() if not intro_levels.is_empty() else null
	return loop_levels[(floor_index - intro_levels.size()) % loop_levels.size()]
