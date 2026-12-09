class_name State
extends Node
## Base class for node-based finite state machine states. Generic on purpose so Phase 2
## enemies and bosses can reuse StateMachine with their own State subclasses.
##
## Per physics frame the owner runs: physics_update() -> move -> post_move_update().
## After calling transition(), return immediately: the old state is no longer active.

var machine: StateMachine


## Called once after the machine has collected its states.
func setup() -> void:
	pass


func enter(_previous: StringName, _data: Dictionary) -> void:
	pass


func exit() -> void:
	pass


## Set velocity and handle input-driven transitions (runs before moving).
func physics_update(_delta: float) -> void:
	pass


## React to collisions after moving (landing, walls, ceilings).
func post_move_update(_delta: float) -> void:
	pass


func transition(to: StringName, data: Dictionary = {}) -> void:
	machine.transition_to(to, data)


func is_active() -> bool:
	return machine != null and machine.current_state == self
