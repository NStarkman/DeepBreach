extends PlayerState
## Grounded Drill Thrust: hold drill for a forward multi-hit cone (armor shred, brittle
## rock). Slow creep at drill_thrust_move_mult, facing locked, builds continuous heat.
## Cancels instantly into Jump, Slide or DrillDash.


func enter(_previous: StringName, _data: Dictionary) -> void:
	var p: Player = player
	p.input_buffer.clear(Player.BUF_DIVE)
	p.drill_thrust_hitbox.activate()
	p.visuals.set_drill_mode(PlayerVisuals.DrillMode.THRUST)


func exit() -> void:
	player.drill_thrust_hitbox.deactivate()
	player.visuals.set_drill_mode(PlayerVisuals.DrillMode.IDLE)


func physics_update(delta: float) -> void:
	var p: Player = player
	var buffer: InputBufferComponent = p.input_buffer
	p.heat.add_continuous(p.stats.drill_thrust_heat_rate, delta)

	if buffer.is_buffered(Player.BUF_JUMP):
		buffer.consume(Player.BUF_JUMP)
		if p.input_down and p.is_on_one_way_floor():
			p.drop_through()
			transition(Player.S_FALL)
		else:
			transition(Player.S_JUMP)
		return
	if buffer.is_buffered(Player.BUF_DASH):
		if p.input_down and p.abilities.can_slide:
			buffer.consume(Player.BUF_DASH)
			transition(Player.S_SLIDE)
			return
		if p.can_drill_dash():
			buffer.consume(Player.BUF_DASH)
			transition(Player.S_DRILL_DASH)
			return
	if buffer.is_buffered(Player.BUF_SLIDE) and p.abilities.can_slide:
		buffer.consume(Player.BUF_SLIDE)
		transition(Player.S_SLIDE)
		return
	if not Input.is_action_pressed(&"drill") or not p.heat.can_use():
		land()
		return

	var target: float = p.get_move_input() * p.get_max_run_speed() * p.stats.drill_thrust_move_mult
	p.velocity.x = move_toward(p.velocity.x, target, p.stats.ground_friction * delta)
	p.apply_gravity(delta)


func post_move_update(_delta: float) -> void:
	if not player.is_on_floor():
		transition(Player.S_FALL)
