extends PlayerState
## Wall Slide: controlled descent capped at wall_slide_speed. Entered by holding toward
## a wall while falling, or when a Wall Bite expires. Jump = Standard Wall Jump.
## A fresh drill press re-Bites. The miner faces away from the wall (back to it, like
## Hollow Knight), so the pickaxe naturally slashes away from it.

var _wall_dir: int = 1


func enter(_previous: StringName, data: Dictionary) -> void:
	var p: Player = player
	_wall_dir = data.get(&"wall_dir", p.facing)
	p.set_facing(-_wall_dir)
	p.attack_facing_override = -_wall_dir
	p.air_dash_available = true
	p.velocity.x = 0.0
	p.visuals.set_drill_mode(PlayerVisuals.DrillMode.IDLE)
	p.visuals.set_sparks(true)


func exit() -> void:
	player.attack_facing_override = 0
	player.visuals.set_sparks(false)


func physics_update(delta: float) -> void:
	var p: Player = player
	var buffer: InputBufferComponent = p.input_buffer
	p.heat.add_continuous(p.stats.wall_slide_heat_rate, delta)

	if buffer.is_buffered(Player.BUF_JUMP) and p.abilities.can_wall_jump:
		buffer.consume(Player.BUF_JUMP)
		transition(Player.S_JUMP, {&"wall_normal": float(-_wall_dir), &"boosted": false})
		return
	if buffer.is_buffered(Player.BUF_DASH) and p.can_drill_dash():
		buffer.consume(Player.BUF_DASH)
		transition(Player.S_DRILL_DASH, {&"dir": -_wall_dir})
		return
	if buffer.is_buffered(Player.BUF_DRILL) and p.can_wall_bite():
		buffer.consume(Player.BUF_DRILL)
		transition(Player.S_WALL_BITE, {&"wall_dir": _wall_dir})
		return

	if int(p.input_dir) == _wall_dir and p.abilities.can_ledge_grab:
		var ledge: Dictionary = p.detect_ledge(_wall_dir)
		if not ledge.is_empty():
			transition(Player.S_LEDGE_GRAB, ledge)
			return

	var released: bool = int(p.input_dir) == -_wall_dir or p.input_down
	if released:
		p.start_wall_coyote(float(-_wall_dir), false)
		transition(Player.S_FALL)
		return
	if not p.is_wall_on(_wall_dir):
		transition(Player.S_FALL)
		return

	var grip: float = p.stats.wall_slide_grip_decel if p.velocity.y > p.stats.wall_slide_speed \
		else p.stats.fall_gravity
	p.velocity.y = move_toward(p.velocity.y, p.stats.wall_slide_speed, grip * delta)
	p.velocity.x = _wall_dir * p.stats.wall_stick_push


func post_move_update(_delta: float) -> void:
	if player.is_on_floor():
		land()
