extends PlayerState
## Drill Dive (stall-and-fall pogo): brief stall, then a fast plunge with minor steering
## that passes through OneWayPlatforms. A hit on an enemy / goop / brittle target
## converts into a bounce (hitstop, heat refund, air-dash reset) keeping horizontal
## drift. Hitting plain solid floor costs a short recovery pause.

enum Phase { STALL, PLUNGE, RECOVER }

var _phase: Phase = Phase.STALL
var _timer: float = 0.0
var _stored_vx: float = 0.0
var _pending_bounce: StringName = &""


func setup() -> void:
	player.drill_dive_hitbox.hit_landed.connect(_on_dive_hit)


func enter(_previous: StringName, _data: Dictionary) -> void:
	var p: Player = player
	_phase = Phase.STALL
	_timer = p.stats.drill_dive_stall_time
	_stored_vx = p.velocity.x * p.stats.drill_dive_drift_keep
	_pending_bounce = &""
	p.velocity = Vector2.ZERO
	p.heat.add_burst(p.stats.drill_dive_heat)
	p.visuals.set_drill_mode(PlayerVisuals.DrillMode.DIVE)


func exit() -> void:
	player.drill_dive_hitbox.deactivate()
	player.visuals.set_drill_mode(PlayerVisuals.DrillMode.IDLE)


func physics_update(delta: float) -> void:
	var p: Player = player
	match _phase:
		Phase.STALL:
			_timer -= delta
			p.velocity = Vector2.ZERO
			if _timer <= 0.0:
				_phase = Phase.PLUNGE
				p.velocity = Vector2(_stored_vx, p.stats.drill_dive_speed)
				p.drill_dive_hitbox.activate()
				p.visuals.set_sparks(true)
		Phase.PLUNGE:
			if _pending_bounce != &"":
				_bounce(_pending_bounce, false)
				return
			p.apply_horizontal(p.input_dir, p.stats.drill_dive_steer_speed,
				p.stats.drill_dive_steer_accel, p.stats.drill_dive_steer_accel, 0.0,
				p.stats.air_over_speed_drag, delta)
			p.velocity.y = p.stats.drill_dive_speed
		Phase.RECOVER:
			_timer -= delta
			p.velocity.x = move_toward(p.velocity.x, 0.0, p.stats.ground_friction * delta)
			p.apply_gravity(delta)
			if _timer <= 0.0:
				land()


func post_move_update(_delta: float) -> void:
	var p: Player = player
	if _phase != Phase.PLUNGE or not p.is_on_floor():
		return
	if _pending_bounce != &"":
		return
	if p.try_break_brittle(p.floor_collider, p.drill_dive_hitbox):
		_bounce(&"brittle", true)
	elif p.is_floor_on_layer(PhysicsLayers.GOOP):
		_bounce(&"goop", true)
	else:
		_miss()


func _on_dive_hit(hurtbox: Hurtbox) -> void:
	if not is_active() or _phase != Phase.PLUNGE or not hurtbox.bounceable:
		return
	if _pending_bounce == &"goop":
		return
	_pending_bounce = hurtbox.surface_kind if hurtbox.surface_kind != &"" else &"flesh"


## [param request_hitstop] is true for floor contacts (goop floor, brittle crust); hitbox
## hits already requested their hitstop when they connected.
func _bounce(kind: StringName, request_hitstop: bool) -> void:
	var p: Player = player
	var vy: float = p.stats.drill_dive_goop_bounce_vy if kind == &"goop" else p.stats.drill_dive_bounce_vy
	p.heat.refund(p.stats.drill_dive_hit_refund)
	p.air_dash_available = true
	p.velocity.x = p.velocity.x if absf(p.velocity.x) > 0.0 else _stored_vx
	if request_hitstop:
		EventBus.hitstop_requested.emit(p.stats.drill_dive_hitstop)
	EventBus.screenshake_requested.emit(p.stats.dive_bounce_shake_trauma)
	transition(Player.S_JUMP, {&"bounce_vy": vy})


func _miss() -> void:
	var p: Player = player
	_phase = Phase.RECOVER
	_timer = p.stats.drill_dive_miss_lag
	p.velocity = Vector2.ZERO
	p.drill_dive_hitbox.deactivate()
	p.visuals.set_sparks(false)
	p.dust_burst.restart()
	EventBus.screenshake_requested.emit(p.stats.dive_miss_shake_trauma)


func get_visual_phase() -> StringName:
	match _phase:
		Phase.STALL:
			return &"stall"
		Phase.RECOVER:
			return &"recover"
	return &"plunge"
