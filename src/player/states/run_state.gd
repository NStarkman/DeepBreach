extends PlayerState
## Grounded horizontal movement. Accelerates up to max_run_speed and, if already above
## it (slide / dash exit), bleeds the excess with over_speed_drag (Soft Momentum).


func enter(_previous: StringName, _data: Dictionary) -> void:
	player.visuals.set_drill_mode(PlayerVisuals.DrillMode.IDLE)


func physics_update(delta: float) -> void:
	if try_ground_actions():
		return
	var p: Player = player
	p.update_facing_from_input()
	p.apply_ground_movement(p.get_move_input(), delta)
	p.apply_gravity(delta)
	if p.input_dir == 0.0 and absf(p.velocity.x) < p.stats.idle_speed_threshold:
		transition(Player.S_IDLE)


func post_move_update(_delta: float) -> void:
	if not player.is_on_floor():
		transition(Player.S_FALL)
