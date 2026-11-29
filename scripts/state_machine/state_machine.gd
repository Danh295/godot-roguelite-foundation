class_name StateMachine
extends Node
## Generic finite state machine. Child [State] nodes are its states, addressed
## by node name.
##
## The machine knows nothing about what it drives: the same script runs the
## player and every enemy.

signal state_changed(previous: StringName, current: StringName)

## State entered on start. Defaults to the first child state.
@export var initial_state: State
## Disable to call [method start] manually (e.g. after injecting dependencies).
@export var auto_start: bool = true

## The node the states control. Defaults to the scene root that owns us.
var actor: Node
var current_state: State

var _states: Dictionary[StringName, State] = {}


func _ready() -> void:
	if actor == null:
		actor = owner if owner != null else get_parent()
	for child in get_children():
		if child is State:
			add_state(child as State)
	if auto_start:
		# Children are ready before their parents. States usually read the
		# actor's @onready vars in enter(), so wait for the actor first.
		if actor != null and not actor.is_node_ready():
			await actor.ready
		start()


## Registers [param state]; reparents nothing, so the caller decides ownership.
func add_state(state: State) -> void:
	_states[StringName(state.name)] = state
	state.machine = self
	state.actor = actor
	state.setup()


func start() -> void:
	if current_state != null:
		return
	if initial_state == null and not _states.is_empty():
		initial_state = _states.values()[0]
	if initial_state != null:
		transition_to(StringName(initial_state.name))


func has_state(state_name: StringName) -> bool:
	return _states.has(state_name)


func get_current_state_name() -> StringName:
	return StringName(current_state.name) if current_state != null else &""


## Switches state. Returns false (and logs) if the name is unknown, leaving the
## current state untouched. Re-entering the current state is allowed and runs
## exit() then enter() again, which is how e.g. a stun gets refreshed.
## Not re-entrant: do not call this from inside a state's enter() or exit();
## request the follow-up transition from update()/physics_update() instead.
func transition_to(state_name: StringName, msg: Dictionary = {}) -> bool:
	var next: State = _states.get(state_name)
	if next == null:
		push_error("StateMachine '%s': unknown state '%s'" % [get_path() if is_inside_tree() else name, state_name])
		return false
	var previous := get_current_state_name()
	if current_state != null:
		current_state.exit()
	current_state = next
	current_state.enter(msg)
	state_changed.emit(previous, state_name)
	return true


func _process(delta: float) -> void:
	if current_state != null:
		current_state.update(delta)


func _physics_process(delta: float) -> void:
	if current_state != null:
		current_state.physics_update(delta)


func _unhandled_input(event: InputEvent) -> void:
	if current_state != null:
		current_state.handle_input(event)
