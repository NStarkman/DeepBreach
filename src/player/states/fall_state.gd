extends PlayerState
## Airborne and not rising from a jump. Heavier fall gravity, ground coyote jumps,
## wall coyote jumps, ledge grabs and wall entries.


func enter(_previous: StringName, _data: Dictionary) -> void:
	player.visuals.set_drill_mode(PlayerVisuals.DrillMode.IDLE)


func physics_update(delta: float) -> void:
	if try_air_actions(true):
		return
	var p: Player = player
	p.update_facing_from_input()
	p.apply_air_movement(p.get_move_input(), delta)
	p.apply_gravity(delta)


func post_move_update(_delta: float) -> void:
	if player.is_on_floor():
		land()
