extends PlayerState
## Wall Bite: the drill anchors into the wall for wall_bite_duration (vy = 0, sparks,
## continuous heat). Jumping during the Bite gives the Boosted Wall Jump. Entered by
## pressing drill against a wall, or by Drill Dashing into one.
## Pushing away / pressing down / overheating detaches and starts Wall Coyote
## (which remembers the Bite so a late jump is still boosted).

var _wall_dir: int = 1
var _timer: float = 0.0


func enter(_previous: StringName, data: Dictionary) -> void:
	var p: Player = player
	_wall_dir = data.get(&"wall_dir", p.facing)
	_timer = p.stats.wall_bite_duration
	p.velocity = Vector2.ZERO
	p.set_facing(_wall_dir)
	p.air_dash_available = true
	p.clear_wall_coyote()
	p.visuals.set_drill_mode(PlayerVisuals.DrillMode.BITE)
	EventBus.screenshake_requested.emit(p.stats.wall_bite_shake_trauma)


func exit() -> void:
	player.visuals.set_drill_mode(PlayerVisuals.DrillMode.IDLE)


func physics_update(delta: float) -> void:
	var p: Player = player
	var buffer: InputBufferComponent = p.input_buffer
	_timer -= delta
	p.heat.add_continuous(p.stats.wall_bite_heat_rate, delta)

	if buffer.is_buffered(Player.BUF_JUMP) and p.abilities.can_wall_jump:
		buffer.consume(Player.BUF_JUMP)
		transition(Player.S_JUMP, {&"wall_normal": float(-_wall_dir), &"boosted": true})
		return
	if buffer.is_buffered(Player.BUF_DASH) and p.can_drill_dash():
		buffer.consume(Player.BUF_DASH)
		var dash_dir: int = -_wall_dir
		if p.input_dir != 0.0 and int(p.input_dir) != _wall_dir:
			dash_dir = int(p.input_dir)
		transition(Player.S_DRILL_DASH, {&"dir": dash_dir})
		return

	var released: bool = int(p.input_dir) == -_wall_dir or p.input_down
	if released or p.heat.is_overheated:
		p.start_wall_coyote(float(-_wall_dir), true)
		transition(Player.S_FALL)
		return
	if not p.is_wall_on(_wall_dir):
		transition(Player.S_FALL)
		return
	if _timer <= 0.0:
		if p.abilities.can_wall_slide:
			transition(Player.S_WALL_SLIDE, {&"wall_dir": _wall_dir})
		else:
			p.start_wall_coyote(float(-_wall_dir), true)
			transition(Player.S_FALL)
		return
	p.velocity = Vector2(_wall_dir * p.stats.wall_stick_push, 0.0)


func post_move_update(_delta: float) -> void:
	if player.is_on_floor():
		land()


func get_time_remaining() -> float:
	return maxf(_timer, 0.0) if is_active() else 0.0


func get_visual_phase() -> StringName:
	return &"start" if player != null and player.stats.wall_bite_duration - _timer < 0.08 else &""
