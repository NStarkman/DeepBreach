class_name InputBufferComponent
extends Node
## Universal action buffering (jump, dash, dive, attack, ...).
## The owner calls press() when an action is pressed and tick() once per unfrozen
## physics frame. During hitstop the owner skips tick(), so a press made mid-freeze
## is still buffered on the first frame after the freeze and fires immediately.

var _durations: Dictionary[StringName, float] = {}
var _remaining: Dictionary[StringName, float] = {}


func register(action: StringName, duration: float) -> void:
	_durations[action] = duration
	_remaining[action] = 0.0


func press(action: StringName) -> void:
	if not _durations.has(action):
		push_warning("InputBufferComponent: unregistered action '%s'." % action)
		return
	_remaining[action] = _durations[action]


func tick(delta: float) -> void:
	for action: StringName in _remaining.keys():
		_remaining[action] = maxf(_remaining[action] - delta, 0.0)


func is_buffered(action: StringName) -> bool:
	return _remaining.get(action, 0.0) > 0.0


## Returns true and clears the buffer if the action was buffered.
func consume(action: StringName) -> bool:
	if not is_buffered(action):
		return false
	_remaining[action] = 0.0
	return true


func clear(action: StringName) -> void:
	if _remaining.has(action):
		_remaining[action] = 0.0


func clear_all() -> void:
	for action: StringName in _remaining.keys():
		_remaining[action] = 0.0


func get_remaining(action: StringName) -> float:
	return _remaining.get(action, 0.0)
