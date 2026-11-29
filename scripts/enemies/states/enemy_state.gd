class_name EnemyState
extends State
## Base for enemy states: only adds a typed accessor to the actor.

var enemy: Enemy


func setup() -> void:
	enemy = actor as Enemy
