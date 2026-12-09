extends PlayerState
## Grounded with no input: ground friction settles vx to zero.


func enter(_previous: StringName, _data: Dictionary) -> void:
	player.visuals.set_drill_mode(PlayerVisuals.DrillMode.IDLE)


func physics_update(delta: float) -> void:
	if try_ground_actions():
		return
	player.update_facing_from_input()
	player.apply_ground_movement(player.get_move_input(), delta)
	player.apply_gravity(delta)
	if player.input_dir != 0.0:
		transition(Player.S_RUN)


func post_move_update(_delta: float) -> void:
	if not player.is_on_floor():
		transition(Player.S_FALL)
