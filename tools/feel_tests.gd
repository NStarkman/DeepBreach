extends Node
## Scripted feel checks for the Movement Gym. Injects inputs and asserts the guardrails.
## Run: Godot --headless --path <project> res://tools/feel_tests.tscn
## Exit code = number of failed checks.

const GYM_SCENE: PackedScene = preload("res://src/gym/movement_gym.tscn")
const T: float = 16.0

var player: Player
var _failures: int = 0
var _visited: Array[StringName] = []
var _actions: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down",
	&"jump", &"attack", &"drill", &"dash", &"slide"]


func _ready() -> void:
	var gym: Node = GYM_SCENE.instantiate()
	add_child(gym)
	player = gym.get(&"player") as Player
	EventBus.player_state_changed.connect(func(_prev: StringName, cur: StringName) -> void: _visited.append(cur))
	await _frames(10)
	await _run_all()
	print("\n==== %s: %d failure(s) ====" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(_failures)


func _run_all() -> void:
	await _test_idle_settle()
	await _test_run_cap()
	await _test_slide_jump_momentum()
	await _test_hitstop_buffer()
	await _test_corner_correction()
	await _test_drill_dash()
	await _test_wall_bite_boost()
	await _test_wall_coyote()
	await _test_dash_into_wall_bites()
	await _test_drop_through()
	await _test_dive_pass_through_bounce()
	await _test_ledge_grab()
	await _test_slide_tunnel()
	await _test_goop_slow()
	await _test_thrust_overheat()
	await _test_armor_shred()


# --- Tests -------------------------------------------------------------------

func _test_idle_settle() -> void:
	await _place(Vector2(2 * T, -1))
	await _frames(20)
	_check("idle settle", _state() == Player.S_IDLE and player.is_on_floor(), "state=%s" % _state())


func _test_run_cap() -> void:
	await _place(Vector2(2 * T, -1))
	_press(&"move_right")
	var peak: float = 0.0
	for i: int in 40:
		await _frames(1)
		peak = maxf(peak, player.velocity.x)
	_release_all()
	_check("run reaches max_run_speed without exceeding it",
		is_equal_approx(player.velocity.x, player.stats.max_run_speed) and peak <= player.stats.max_run_speed + 0.01,
		"vx=%.1f peak=%.1f" % [player.velocity.x, peak])


func _test_slide_jump_momentum() -> void:
	await _place(Vector2(2 * T, -1))
	_press(&"move_right")
	await _frames(20)
	await _tap(&"slide")
	await _frames(2)
	_check("slide bursts to slide_speed", _state() == Player.S_SLIDE and player.velocity.x >= player.stats.slide_speed - 5.0,
		"state=%s vx=%.1f" % [_state(), player.velocity.x])
	await _frames(4)
	_press(&"jump")
	await _frames(2)
	_check("slide-jump vx capped at slide_jump_vx_cap", _state() == Player.S_JUMP
		and absf(player.velocity.x - player.stats.slide_jump_vx_cap) < 3.0, "state=%s vx=%.1f" % [_state(), player.velocity.x])
	await _frames(20)
	_check("Soft Momentum: vx still above max_run_speed mid-air", player.velocity.x > player.stats.max_run_speed + 10.0,
		"vx=%.1f" % player.velocity.x)
	_release_all()


func _test_hitstop_buffer() -> void:
	await _place(Vector2(2 * T, -1))
	await _frames(10)
	GameJuice.hitstop(0.1)
	await _frames(2)
	await _tap(&"jump")
	await _frames(1)
	var during: StringName = _state()
	while GameJuice.is_frozen():
		await _frames(1)
	await _frames(1)
	_check("jump pressed during hitstop fires on resume", during == Player.S_IDLE and _state() == Player.S_JUMP,
		"during=%s after=%s" % [during, _state()])
	await _frames(40)


func _test_corner_correction() -> void:
	# Overhang at tiles x 20..23, bottom y = -80. Right body edge overlaps it by 3 px.
	var start_x: float = 20 * T - 7.0 + 3.0
	await _place(Vector2(start_x, -1))
	await _frames(5)
	_press(&"jump")
	var min_y: float = 0.0
	for i: int in 30:
		await _frames(1)
		min_y = minf(min_y, player.global_position.y)
	_release_all()
	_check("ceiling corner correction nudges past the overhang",
		player.global_position.x <= start_x - 3.0 and min_y < -56.0,
		"x %.1f -> %.1f, min_y=%.1f" % [start_x, player.global_position.x, min_y])
	await _frames(30)


func _test_drill_dash() -> void:
	await _place(Vector2(2 * T, -1))
	await _frames(5)
	await _tap(&"dash")
	await _frames(5)
	_check("drill dash bursts to drill_dash_speed", _state() == Player.S_DRILL_DASH
		and is_equal_approx(player.velocity.x, player.stats.drill_dash_speed), "state=%s vx=%.1f" % [_state(), player.velocity.x])
	await _frames(14)
	_check("dash exit keeps partial speed (soft momentum)", player.velocity.x > player.stats.max_run_speed,
		"state=%s vx=%.1f" % [_state(), player.velocity.x])
	await _frames(30)


func _test_wall_bite_boost() -> void:
	# Inside the shaft, against the right face of the left wall (x = 2144).
	await _place(Vector2(2144 + 8, -150))
	_press(&"move_left")
	await _tap(&"drill")
	await _frames(3)
	var bit: bool = _state() == Player.S_WALL_BITE
	_release(&"move_left")
	await _frames(5)
	_check("drill against wall = Wall Bite (anchored)", bit and _state() == Player.S_WALL_BITE and is_zero_approx(player.velocity.y),
		"bit=%s state=%s vy=%.1f" % [bit, _state(), player.velocity.y])
	await _tap(&"jump")
	await _frames(1)
	var expected_vx: float = player.stats.wall_jump_velocity.x * player.stats.wall_bite_jump_mult_x
	_check("jump during Bite = Boosted Wall Jump", _state() == Player.S_JUMP and absf(player.velocity.x - expected_vx) < 25.0,
		"state=%s vx=%.1f expected~%.1f" % [_state(), player.velocity.x, expected_vx])
	_check("wall jump starts kick lock", player.wall_kick_lock_timer > 0.0, "lock=%.2f" % player.wall_kick_lock_timer)
	_release_all()
	await _frames(60)


func _test_wall_coyote() -> void:
	await _place(Vector2(2144 + 8, -150))
	_press(&"move_left")
	await _tap(&"drill")
	await _frames(4)
	_release(&"move_left")
	_press(&"move_right")   # push away: detach, start wall coyote (from bite)
	await _frames(3)
	var detached: bool = _state() == Player.S_FALL and player.wall_coyote_timer > 0.0 and player.wall_coyote_from_bite
	await _tap(&"jump")
	await _frames(1)
	var expected_vx: float = player.stats.wall_jump_velocity.x * player.stats.wall_bite_jump_mult_x
	_check("late jump after detaching from Bite keeps boost (wall coyote)",
		detached and _state() == Player.S_JUMP and player.velocity.x > expected_vx - 25.0,
		"detached=%s state=%s vx=%.1f" % [detached, _state(), player.velocity.x])
	_release_all()
	await _frames(60)


func _test_dash_into_wall_bites() -> void:
	# Airborne, left of the shaft's left wall (left face x = 2112), dash right into it.
	await _place(Vector2(2112 - 40, -150))
	await _frames(1)
	await _tap(&"dash")
	await _frames(12)
	_check("drill dash into a wall (airborne) = Wall Bite", _state() == Player.S_WALL_BITE,
		"state=%s visited=%s" % [_state(), _visited.slice(-4)])
	_release_all()
	await _frames(60)


func _test_drop_through() -> void:
	# Catwalk at tiles x 116..124, y = -6 (-96 px).
	await _place(Vector2(1920, -100))
	await _frames(15)
	var on_platform: bool = player.is_on_floor() and player.is_on_one_way_floor()
	_press(&"move_down")
	await _tap(&"jump")
	await _frames(20)
	_check("Down+Jump drops through a one-way catwalk", on_platform and player.global_position.y > -80.0,
		"on_platform=%s y=%.1f state=%s" % [on_platform, player.global_position.y, _state()])
	_release_all()
	await _frames(40)


func _test_dive_pass_through_bounce() -> void:
	# Tower dummy at x = 1768 on the ground, two catwalks above it.
	var dummy: TestDummy = _find_dummy_near(Vector2(1768, 0))
	var hp_before: float = dummy.health.current if dummy else 0.0
	await _place(Vector2(1768, -180))
	await _frames(1)
	_visited.clear()
	_press(&"move_down")
	await _tap(&"drill")
	var bounce_vy: float = 0.0
	for i: int in 60:
		await _frames(1)
		if _state() == Player.S_JUMP and bounce_vy == 0.0:
			bounce_vy = player.velocity.y
	_release_all()
	_check("drill dive passes through catwalks and bounces off the dummy",
		_visited.has(Player.S_DRILL_DIVE) and _visited.has(Player.S_JUMP) and absf(bounce_vy - player.stats.drill_dive_bounce_vy) < 30.0,
		"visited=%s bounce_vy=%.1f" % [_visited, bounce_vy])
	_check("dive damaged the dummy", dummy != null and dummy.health.current < hp_before,
		"hp %.1f -> %.1f" % [hp_before, dummy.health.current if dummy else -1.0])
	await _frames(60)


func _test_ledge_grab() -> void:
	# Stand on Step3 (top y = -80) next to Step4a's wall (x = 2560, top y = -144).
	await _place(Vector2(2560 - 9, -81))
	await _frames(10)
	_visited.clear()
	_press(&"move_right")
	_press(&"jump")
	await _frames(10)       # partial jump: apex lands just under the lip
	_release(&"jump")
	await _frames(50)
	_release_all()
	_check("partial jump to a 4-tile step: ledge grab mantles onto the top", _visited.has(Player.S_LEDGE_GRAB)
		and absf(player.global_position.y - (-144.0)) < 2.0,
		"visited=%s y=%.1f" % [_visited, player.global_position.y])


func _test_slide_tunnel() -> void:
	await _place(Vector2(1150, -1))
	await _frames(5)
	_press(&"move_right")
	await _frames(15)
	await _tap(&"slide")
	var stayed_crouched: bool = false
	for i: int in 240:
		await _frames(1)
		if player.global_position.x > 1300 and player.global_position.x < 1400 and player.is_slide_shape:
			stayed_crouched = true
		if player.global_position.x > 1450:
			break
	_release_all()
	_check("long 1-tile tunnel: stays crouched and exits", stayed_crouched and player.global_position.x > 1450,
		"x=%.1f crouched_inside=%s state=%s" % [player.global_position.x, stayed_crouched, _state()])
	await _frames(20)
	_check("stands back up after the tunnel", not player.is_slide_shape, "slide_shape=%s" % player.is_slide_shape)


func _test_goop_slow() -> void:
	await _place(Vector2(4200, -1))
	_press(&"move_right")
	await _frames(40)
	_release_all()
	var expected: float = player.stats.max_run_speed * player.stats.goop_speed_mult
	_check("goop slows walking", player.on_goop and absf(player.velocity.x - expected) < 2.0,
		"on_goop=%s vx=%.1f expected=%.1f" % [player.on_goop, player.velocity.x, expected])


func _test_thrust_overheat() -> void:
	await _place(Vector2(2 * T, -1))
	await _frames(5)
	_press(&"drill")
	await _frames(3)
	var thrusting: bool = _state() == Player.S_DRILL_THRUST
	await _frames(230)
	_check("drill thrust builds heat to overheat and exits", thrusting and player.heat.is_overheated
		and _state() != Player.S_DRILL_THRUST, "thrusting=%s overheated=%s state=%s" % [thrusting, player.heat.is_overheated, _state()])
	_release_all()
	await _frames(int(player.stats.overheat_lockout * 60.0) + 10)
	_check("overheat lockout recovers to 0 heat", not player.heat.is_overheated and is_zero_approx(player.heat.heat),
		"heat=%.1f" % player.heat.heat)


func _test_armor_shred() -> void:
	var dummy: TestDummy = _find_dummy_near(Vector2(3720, 0))
	if dummy == null:
		_check("armored dummy exists", false, "")
		return
	await _place(Vector2(3720 - 20, -1))
	await _frames(5)
	await _tap(&"attack")
	await _frames(20)
	var armor_after_pickaxe: float = dummy.armor
	await _place(Vector2(dummy.global_position.x - 18, -1))
	await _frames(3)
	_press(&"drill")
	await _frames(60)
	_release_all()
	_check("pickaxe clinks armor; drill thrust shreds it", is_equal_approx(armor_after_pickaxe, dummy.max_armor)
		and dummy.armor < dummy.max_armor, "after pickaxe=%.1f after thrust=%.1f" % [armor_after_pickaxe, dummy.armor])


# --- Helpers -----------------------------------------------------------------

func _check(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("%s  %s   [%s]" % ["PASS" if ok else "FAIL", label, detail])


func _state() -> StringName:
	return player.state_machine.get_current_name()


func _place(pos: Vector2) -> void:
	_release_all()
	await _frames(1)
	player.respawn(pos)
	_visited.clear()


func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame


func _press(action: StringName) -> void:
	Input.action_press(action)


func _release(action: StringName) -> void:
	Input.action_release(action)


func _tap(action: StringName) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	Input.action_release(action)


func _release_all() -> void:
	for action: StringName in _actions:
		Input.action_release(action)


func _find_dummy_near(pos: Vector2) -> TestDummy:
	var best: TestDummy = null
	var best_dist: float = 64.0
	for node: Node in find_children("*", "CharacterBody2D", true, false):
		var dummy: TestDummy = node as TestDummy
		if dummy != null and dummy.global_position.distance_to(pos) < best_dist:
			best = dummy
			best_dist = dummy.global_position.distance_to(pos)
	return best
