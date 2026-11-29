class_name PlayerState
extends State
## Base for player states: only adds a typed accessor to the actor.

var player: Player


func setup() -> void:
	player = actor as Player
