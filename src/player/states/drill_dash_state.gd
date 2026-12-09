extends PlayerState
## Drill Dash: 2-frame windup, then a high-speed horizontal burst with vy = 0, an active
## damage hitbox and Ledge-Lip Correction. Exit keeps drill_dash_exit_mult of the speed
## (Soft Momentum then bleeds it). Grounded jump-cancel in the final 30%.
## Dashing into a wall while airborne drills straight into a Wall Bite.

var _dir: int = 1
var _windup: float = 0.0
var _timer: float = 0.0
var _speed: float = 0.0


func enter(_previous: StringName, data: Dictionary) -> void:
	var p: Player = player
	_dir = int(p.input_dir) if p.input_dir != 0.0 else p.facing
	if data.has(&"dir"):
		_dir = data[&"dir"]
	p.set_facing(_dir)
	var carried: float = absf(p.velocity.x) if signf(p.velocity.x) == float(_dir) else 0.0
	_speed = maxf(p.stats.drill_dash_speed, carried)
	_windup = p.stats.drill_dash_windup_time
	_timer = p.stats.drill_dash_duration
	if not p.is_on_floor():
		p.air_dash_available = false
	p.heat.add_burst(p.stats.drill_dash_heat)
	p.velocity = Vector2.ZERO
	p.drill_dash_hitbox.activate()
	p.visuals.set_drill_mode(PlayerVisuals.DrillMode.DASH)
	EventBus.screenshake_requested.emit(p.stats.dash_shake_trauma)


func exit() -> void:
	var p: Player = player
	p.dash_cooldown_timer = p.stats.drill_dash_cooldown
	p.drill_dash_hitbox.deactivate()
	p.visuals.set_drill_mode(PlayerVisuals.DrillMode.IDLE)


func physics_update(delta: float) -> void:
	var p: Player = player
	if _windup > 0.0:
		_windup -= delta
		p.velocity = Vector2.ZERO
		return

	_timer -= delta
	var progress: float = 1.0 - _timer / p.stats.drill_dash_duration
	var in_cancel_window: bool = progress >= 1.0 - p.stats.drill_dash_jump_cancel_window
	if in_cancel_window and p.input_buffer.is_buffered(Player.BUF_JUMP) \
			and (p.is_on_floor() or p.coyote_timer > 0.0):
		p.input_buffer.consume(Player.BUF_JUMP)
		p.velocity = Vector2(_dir * _speed, 0.0)
		transition(Player.S_JUMP)
		return

	if _timer <= 0.0:
		p.velocity = Vector2(_dir * _speed * p.stats.drill_dash_exit_mult, 0.0)
		if p.is_on_floor():
			land()
		else:
			transition(Player.S_FALL)
		return

	p.velocity = Vector2(_dir * _speed, 0.0)
	p.try_ledge_lip_correction(_dir, delta)


func post_move_update(_delta: float) -> void:
	var p: Player = player
	if _windup > 0.0 or not p.is_on_wall():
		return
	if signf(p.get_wall_normal().x) != float(-_dir):
		return
	if p.try_break_brittle(p.get_wall_collider(), p.drill_dash_hitbox):
		return
	if not p.is_on_floor() and p.can_wall_bite():
		transition(Player.S_WALL_BITE, {&"wall_dir": _dir, &"from_dash": true})
		return
	p.velocity.x = 0.0
	if p.is_on_floor():
		land()
	else:
		transition(Player.S_FALL)


func get_visual_phase() -> StringName:
	return &"windup" if _windup > 0.0 else &""
