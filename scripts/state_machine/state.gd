class_name State
extends Node
## One state of a [StateMachine]. Override the virtual methods you need.
##
## States are nodes so they can be exported, reused across actors and
## recombined in the scene tree without code changes.

## Set by the machine before [method setup].
var machine: StateMachine
## The thing being controlled (usually the scene root).
var actor: Node


## Called once, after [member machine] and [member actor] are assigned.
func setup() -> void:
	pass


## Called when the state becomes active. [param _msg] carries optional data
## from whoever requested the transition.
func enter(_msg: Dictionary = {}) -> void:
	pass


func exit() -> void:
	pass


func update(_delta: float) -> void:
	pass


func physics_update(_delta: float) -> void:
	pass


func handle_input(_event: InputEvent) -> void:
	pass


## Convenience so states do not reach through [member machine] everywhere.
func transition_to(state_name: StringName, msg: Dictionary = {}) -> bool:
	return machine.transition_to(state_name, msg)
