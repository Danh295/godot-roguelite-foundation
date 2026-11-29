extends GutTest
## State transitions: the contract every enemy and the player rely on.


class RecordingState:
	extends State
	var log: Array[String] = []
	var last_msg: Dictionary = {}
	var setup_calls: int = 0

	func setup() -> void:
		setup_calls += 1

	func enter(msg: Dictionary = {}) -> void:
		last_msg = msg
		log.append("enter")

	func exit() -> void:
		log.append("exit")

	func update(_delta: float) -> void:
		log.append("update")

	func physics_update(_delta: float) -> void:
		log.append("physics")


var _actor: Node
var _machine: StateMachine
var _idle: RecordingState
var _chase: RecordingState


func before_each() -> void:
	_actor = Node.new()
	add_child_autofree(_actor)
	_machine = StateMachine.new()
	_idle = _make_state("Idle")
	_chase = _make_state("Chase")
	_actor.add_child(_machine)


func _make_state(state_name: String) -> RecordingState:
	var state := RecordingState.new()
	state.name = state_name
	_machine.add_child(state)
	return state


func test_starts_in_first_child_when_no_initial_state_is_set() -> void:
	assert_eq(_machine.get_current_state_name(), &"Idle")
	assert_eq(_idle.log, ["enter"] as Array[String])


func test_states_receive_actor_and_machine_before_setup() -> void:
	assert_eq(_idle.actor, _actor)
	assert_eq(_idle.machine, _machine)
	assert_eq(_idle.setup_calls, 1)


func test_respects_explicit_initial_state() -> void:
	var machine := StateMachine.new()
	var a := RecordingState.new()
	a.name = "A"
	var b := RecordingState.new()
	b.name = "B"
	machine.add_child(a)
	machine.add_child(b)
	machine.initial_state = b
	_actor.add_child(machine)
	assert_eq(machine.get_current_state_name(), &"B")
	assert_eq(a.log.size(), 0, "non-initial state must not be entered")


func test_transition_calls_exit_then_enter_and_emits() -> void:
	watch_signals(_machine)
	assert_true(_machine.transition_to(&"Chase", {"reason": "spotted"}))
	assert_eq(_idle.log, ["enter", "exit"] as Array[String])
	assert_eq(_chase.log, ["enter"] as Array[String])
	assert_eq(_chase.last_msg, {"reason": "spotted"})
	assert_signal_emitted_with_parameters(_machine, "state_changed", [&"Idle", &"Chase"])


func test_unknown_state_is_rejected_and_current_state_kept() -> void:
	assert_false(_machine.transition_to(&"Nope"))
	assert_push_error("unknown state 'Nope'")
	assert_eq(_machine.get_current_state_name(), &"Idle")
	assert_eq(_idle.log, ["enter"] as Array[String], "current state must not be exited")


func test_reentering_current_state_runs_exit_and_enter() -> void:
	_machine.transition_to(&"Idle")
	assert_eq(_idle.log, ["enter", "exit", "enter"] as Array[String])


func test_only_the_active_state_is_ticked() -> void:
	_machine.transition_to(&"Chase")
	_chase.log.clear()
	_idle.log.clear()
	# Physics and idle frames tick independently, so wait for both.
	await wait_physics_frames(2)
	await wait_process_frames(2)
	assert_has(_chase.log, "physics")
	assert_has(_chase.log, "update")
	assert_eq(_idle.log.size(), 0)


func test_state_can_request_its_own_transition() -> void:
	assert_true(_idle.transition_to(&"Chase"))
	assert_eq(_machine.current_state, _chase)


func test_manual_start_when_auto_start_is_off() -> void:
	var machine := StateMachine.new()
	machine.auto_start = false
	var a := RecordingState.new()
	a.name = "A"
	machine.add_child(a)
	_actor.add_child(machine)
	assert_null(machine.current_state)
	machine.start()
	assert_eq(machine.get_current_state_name(), &"A")
