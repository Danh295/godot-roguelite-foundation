class_name StatIds
extends RefCounted
## Names of every stat the game reads.
##
## StringNames rather than an enum: resources store the name, so adding or
## reordering stats can never silently remap saved data. To add a stat: add a
## constant here, a base value in resources/player/player_base_stats.tres, and
## read it where it matters (see Player._apply_stats).

const MAX_HEALTH := &"max_health"
const MOVE_SPEED := &"move_speed"
const DAMAGE := &"damage"
## Shots per second.
const FIRE_RATE := &"fire_rate"
const PROJECTILE_SPEED := &"projectile_speed"
const PROJECTILE_COUNT := &"projectile_count"
const PIERCE := &"pierce"
const KNOCKBACK := &"knockback"
const CRIT_CHANCE := &"crit_chance"
## Seconds between dashes.
const DASH_COOLDOWN := &"dash_cooldown"
const PICKUP_RADIUS := &"pickup_radius"
## Multiplier on coins collected.
const COIN_GAIN := &"coin_gain"

## Floors applied after modifiers, so no stack of items can produce a value
## that breaks the game (a zero fire rate, a negative cooldown...).
const MINIMUMS: Dictionary[StringName, float] = {
	MAX_HEALTH: 1.0,
	MOVE_SPEED: 40.0,
	FIRE_RATE: 0.5,
	PROJECTILE_SPEED: 100.0,
	PROJECTILE_COUNT: 1.0,
	DASH_COOLDOWN: 0.15,
}
