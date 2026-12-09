extends PlayerState
## Hurt: knockback away from the damage source, hitstop, white flash and i-frames.
## Returns to Fall / Idle after hurt_stun_duration.

var _timer: float = 0.0


func enter(_previous: StringName, data: Dictionary) -> void:
	var p: Player = player
	var source_x: float = data.get(&"source_x", p.global_position.x - p.facing)
	var dir_x: float = signf(p.global_position.x - source_x)
	if dir_x == 0.0:
		dir_x = -float(p.facing)
	p.velocity = Vector2(dir_x * p.stats.hurt_knockback.x, p.stats.hurt_knockback.y)
	_timer = p.stats.hurt_stun_duration
	p.cancel_pickaxe()
	p.set_slide_shape(false)
	p.start_invulnerability(p.stats.hurt_iframes)
	p.visuals.set_drill_mode(PlayerVisuals.DrillMode.IDLE)
	p.visuals.flash()
	EventBus.hitstop_requested.emit(p.stats.hurt_hitstop)
	EventBus.screenshake_requested.emit(p.stats.hurt_screenshake)


func physics_update(delta: float) -> void:
	var p: Player = player
	_timer -= delta
	p.apply_horizontal(0.0, p.stats.max_run_speed, p.stats.air_accel, p.stats.air_turn_accel,
		p.stats.air_drag, p.stats.air_over_speed_drag, delta)
	p.apply_gravity(delta)
	if _timer <= 0.0:
		if p.is_on_floor():
			land()
		else:
			transition(Player.S_FALL)
