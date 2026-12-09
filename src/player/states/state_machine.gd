class_name StateMachine
extends Node
## Node-based FSM. Child State nodes are addressed by node name (e.g. &"Jump").
## The owner calls setup() once, then physics_update() / post_move_update() each frame.

signal state_changed(previous: StringName, current: StringName)

@export var initial_state: State

var current_state: State
var previous_state_name: StringName = &""
var states: Dictionary[StringName, State] = {}


func setup() -> void:
	for child: Node in get_children():
		var state: State = child as State
		if state == null:
			continue
		state.machine = self
		states[StringName(child.name)] = state
	for state: State in states.values():
		state.setup()
	assert(initial_state != null, "StateMachine '%s': initial_state is not set." % name)
	if initial_state == null:
		push_warning("StateMachine '%s': initial_state missing; using first child." % name)
		initial_state = states.values()[0] if not states.is_empty() else null
	current_state = initial_state
	if current_state != null:
		current_state.enter(&"", {})


func transition_to(target: StringName, data: Dictionary = {}) -> void:
	if not states.has(target):
		push_warning("StateMachine '%s': unknown state '%s'." % [name, target])
		return
	var previous: State = current_state
	if previous != null:
		previous.exit()
		previous_state_name = StringName(previous.name)
	current_state = states[target]
	current_state.enter(previous_state_name, data)
	state_changed.emit(previous_state_name, target)


func physics_update(delta: float) -> void:
	if current_state != null:
		current_state.physics_update(delta)


func post_move_update(delta: float) -> void:
	if current_state != null:
		current_state.post_move_update(delta)


func get_current_name() -> StringName:
	return StringName(current_state.name) if current_state != null else &""
