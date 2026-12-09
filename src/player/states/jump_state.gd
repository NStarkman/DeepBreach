extends PlayerState
## Rising phase of every jump: ground jump, slide-jump, dash jump-cancel, wall jump
## (standard / boosted) and Drill Dive bounce (data &"bounce_vy").
## Early release cuts vy once; Ceiling Corner Correction runs every frame while rising.

var _can_cut: bool = true


func enter(previous: StringName, data: Dictionary) -> void:
	var p: Player = player
	p.coyote_timer = 0.0
	_can_cut = true
	p.visuals.set_drill_mode(PlayerVisuals.DrillMode.IDLE)

	if data.has(&"bounce_vy"):
		p.velocity.y = data[&"bounce_vy"]
		_can_cut = false
	elif data.has(&"wall_normal"):
		var normal: float = data[&"wall_normal"]
		var boosted: bool = data.get(&"boosted", false)
		var v: Vector2 = p.stats.wall_jump_velocity
		if boosted:
			v = Vector2(v.x * p.stats.wall_bite_jump_mult_x, v.y * p.stats.wall_bite_jump_mult_y)
		p.velocity = Vector2(normal * v.x, v.y)
		p.set_facing(int(normal))
		p.start_wall_kick_lock(normal)
		p.clear_wall_coyote()
		p.visuals.wall_kick(boosted)
		return
	else:
		p.velocity.y = p.stats.jump_velocity
		if previous == Player.S_SLIDE:
			# Slide-hop ceiling: preserves the boost but caps it.
			var cap: float = p.stats.slide_jump_vx_cap
			p.velocity.x = clampf(p.velocity.x, -cap, cap)
		elif previous == Player.S_DRILL_DASH:
			p.velocity.x *= p.stats.drill_dash_jump_vx_mult
	p.visuals.jump_stretch()


func physics_update(delta: float) -> void:
	var p: Player = player
	if _can_cut and p.velocity.y < 0.0 and not Input.is_action_pressed(&"jump"):
		p.velocity.y *= p.stats.jump_cut_multiplier
		_can_cut = false
	if try_air_actions(false):
		return
	p.update_facing_from_input()
	p.apply_air_movement(p.get_move_input(), delta)
	p.apply_gravity(delta)
	p.try_ceiling_corner_correction(delta)


func post_move_update(_delta: float) -> void:
	var p: Player = player
	if p.is_on_floor() and p.velocity.y >= 0.0:
		land()
	elif p.velocity.y >= 0.0:
		transition(Player.S_FALL)
