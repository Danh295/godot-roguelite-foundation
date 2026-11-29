class_name SpawnEntry
extends Resource
## One line of a level's enemy spawn table.

## An enemy scene (inherits enemy_base.tscn).
@export var scene: PackedScene
## Optional stats override: lets one scene serve several variants.
@export var data: EnemyData
## Relative chance of being picked.
@export var weight: float = 1.0
## Budget consumed per spawn. Tougher enemies should cost more.
@export var cost: int = 1
## First floor index on which this enemy may appear.
@export var min_floor: int = 0
