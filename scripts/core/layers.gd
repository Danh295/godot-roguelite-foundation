class_name Layers
extends RefCounted
## Single source of truth for 2D physics layer bits and team rules.
##
## Scenes never hard-code layer numbers: components derive their layer/mask from
## a [enum Team] in _ready(). Mismatched hand-set bits are the classic cause of
## "why doesn't this hit" bugs, so they are simply not hand-set.
## The names mirror `[layer_names]` in project.godot.

const WORLD: int = 1 << 0
const PLAYER_BODY: int = 1 << 1
const ENEMY_BODY: int = 1 << 2
const PLAYER_HURTBOX: int = 1 << 3
const ENEMY_HURTBOX: int = 1 << 4
const PICKUP: int = 1 << 5

enum Team { PLAYER, ENEMY }


## Layer a hurtbox of [param team] lives on.
static func hurtbox_layer(team: Team) -> int:
	return PLAYER_HURTBOX if team == Team.PLAYER else ENEMY_HURTBOX


## Mask a hitbox of [param team] scans: the *opposing* team's hurtboxes.
static func hitbox_mask(team: Team) -> int:
	return ENEMY_HURTBOX if team == Team.PLAYER else PLAYER_HURTBOX
