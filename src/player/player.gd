class_name Player
extends CharacterBody2D
## The miner. Owns the shared movement helpers (Soft Momentum Preservation, gravity,
## corner correction), environment queries (walls, ledges, floors), feel timers and
## component references. Per-state behaviour lives in res://src/player/states/.
##
## Frame order (_physics_process):
##   read input -> buffer presses -> [stop here during hitstop] -> tick buffers/heat/timers
##   -> state.physics_update -> pickaxe -> move_and_slide -> state.post_move_update

const S_IDLE: StringName = &"Idle"
const S_RUN: StringName = &"Run"
const S_SLIDE: StringName = &"Slide"
const S_JUMP: StringName = &"Jump"
const S_FALL: StringName = &"Fall"
const S_WALL_BITE: StringName = &"WallBite"
const S_WALL_SLIDE: StringName = &"WallSlide"
const S_LEDGE_GRAB: StringName = &"LedgeGrab"
const S_DRILL_THRUST: StringName = &"DrillThrust"
const S_DRILL_DASH: StringName = &"DrillDash"
const S_DRILL_DIVE: StringName = &"DrillDive"
const S_HURT: StringName = &"Hurt"

const BUF_JUMP: StringName = &"jump"
const BUF_DASH: StringName = &"dash"
const BUF_DIVE: StringName = &"dive"
const BUF_ATTACK: StringName = &"attack"
const BUF_SLIDE: StringName = &"slide"
const BUF_DRILL: StringName = &"drill"

enum PickaxeDir { SIDE, UP, DOWN }

@export_group("Data")
@export var stats: PlayerStats
@export var weapon_stats: WeaponStats
@export var abilities: AbilityFlags

@export_group("Components")
@export var state_machine: StateMachine
@export var health: HealthComponent
@export var heat: HeatComponent
@export var input_buffer: InputBufferComponent
@export var hurtbox: Hurtbox
@export var visuals: PlayerVisuals
@export var stand_collision: CollisionShape2D
@export var slide_collision: CollisionShape2D
@export var dust_burst: GPUParticles2D
@export var steam_vent: GPUParticles2D

@export_group("Rays")
@export var ceil_outer_left: RayCast2D
@export var ceil_inner_left: RayCast2D
@export var ceil_inner_right: RayCast2D
@export var ceil_outer_right: RayCast2D
@export var wall_left_high: RayCast2D
@export var wall_left_low: RayCast2D
@export var wall_right_high: RayCast2D
@export var wall_right_low: RayCast2D
@export var ledge_upper: RayCast2D
@export var ledge_lower: RayCast2D
@export var ledge_down: RayCast2D
@export var lip_lower: RayCast2D
@export var lip_upper: RayCast2D

@export_group("Hitboxes")
@export var pickaxe_side_hitbox: Hitbox
@export var pickaxe_up_hitbox: Hitbox
@export var pickaxe_down_hitbox: Hitbox
@export var drill_thrust_hitbox: Hitbox
@export var drill_dash_hitbox: Hitbox
@export var drill_dive_hitbox: Hitbox

# --- Input (sampled once per physics frame) ---------------------------------
var input_dir: float = 0.0
var input_up: bool = false
var input_down: bool = false

# --- Facing -----------------------------------------------------------------
var facing: int = 1
## Non-zero overrides the side pickaxe direction (WallSlide slashes away from the wall).
var attack_facing_override: int = 0

# --- Feel timers ------------------------------------------------------------
var coyote_timer: float = 0.0
var wall_coyote_timer: float = 0.0
var wall_coyote_normal: float = 0.0
var wall_coyote_from_bite: bool = false
var wall_kick_lock_timer: float = 0.0
var wall_kick_lock_normal: float = 0.0
var drop_through_timer: float = 0.0
var dash_cooldown_timer: float = 0.0
var invuln_timer: float = 0.0
var air_dash_available: bool = true

# --- Pickaxe ----------------------------------------------------------------
var pickaxe_cooldown_timer: float = 0.0
var pickaxe_active_timer: float = 0.0
var active_pickaxe: Hitbox = null

# --- Floor info (refreshed after every move) --------------------------------
var on_goop: bool = false
var floor_collider: Object = null
var just_landed: bool = false
var is_slide_shape: bool = false
var spawn_position: Vector2 = Vector2.ZERO

var _pending_stand: bool = false
var _stand_query_shape: RectangleShape2D
var _stand_half_width: float = 7.0
var _stand_height: float = 26.0
var _hitbox_base_offsets: Dictionary[Hitbox, Vector2] = {}


func _ready() -> void:
	if not _validate_references():
		set_physics_process(false)
		return
	var stand_rect: RectangleShape2D = stand_collision.shape as RectangleShape2D
	_stand_half_width = stand_rect.size.x * 0.5
	_stand_height = stand_rect.size.y
	_stand_query_shape = RectangleShape2D.new()
	_stand_query_shape.size = stand_rect.size - Vector2(2.0, 2.0)

	health.max_health = stats.max_health
	health.reset()
	heat.configure(stats)
	input_buffer.register(BUF_JUMP, stats.jump_buffer_time)
	for action: StringName in [BUF_DASH, BUF_DIVE, BUF_ATTACK, BUF_SLIDE, BUF_DRILL]:
		input_buffer.register(action, stats.action_buffer_time)

	hurtbox.auto_apply_damage = false
	hurtbox.hit_received.connect(_on_hurtbox_hit)
	health.died.connect(_on_died)
	heat.overheated.connect(_on_overheated)
	heat.recovered.connect(_on_heat_recovered)
	pickaxe_down_hitbox.hit_landed.connect(_on_pickaxe_down_hit)
	_configure_hitboxes()
	_layout_ceiling_rays()

	slide_collision.disabled = true
	stand_collision.disabled = false
	spawn_position = global_position

	for state: Node in state_machine.get_children():
		var player_state: PlayerState = state as PlayerState
		if player_state != null:
			player_state.player = self
	state_machine.state_changed.connect(_on_state_changed)
	state_machine.setup()
	set_facing(facing)


func _physics_process(delta: float) -> void:
	_read_input()
	_capture_buffered_inputs()
	if GameJuice.is_frozen():
		# GUARDRAIL: buffers do not decay during hitstop; presses captured above fire on
		# the first frame after resume.
		return
	input_buffer.tick(delta)
	heat.tick(delta)
	_tick_timers(delta)
	state_machine.physics_update(delta)
	_update_pickaxe(delta)
	_update_hitbox_facing()
	move()
	state_machine.post_move_update(delta)
	visuals.set_heat(heat.get_ratio(), heat.is_overheated)
	visuals.update_animation(self)


# =============================================================================
# Input
# =============================================================================

func _read_input() -> void:
	# Digital horizontal input keeps keyboard and stick feel identical.
	input_dir = signf(Input.get_axis(&"move_left", &"move_right"))
	input_up = Input.is_action_pressed(&"move_up")
	input_down = Input.is_action_pressed(&"move_down")


func _capture_buffered_inputs() -> void:
	if Input.is_action_just_pressed(&"jump"):
		input_buffer.press(BUF_JUMP)
	if Input.is_action_just_pressed(&"dash"):
		input_buffer.press(BUF_DASH)
	if Input.is_action_just_pressed(&"slide"):
		input_buffer.press(BUF_SLIDE)
	if Input.is_action_just_pressed(&"attack"):
		input_buffer.press(BUF_ATTACK)
	if Input.is_action_just_pressed(&"drill"):
		input_buffer.press(BUF_DRILL)
		if input_down:
			input_buffer.press(BUF_DIVE)
	elif Input.is_action_just_pressed(&"move_down") and Input.is_action_pressed(&"drill"):
		input_buffer.press(BUF_DIVE)


## Horizontal input after Wall-Kick Lock dampening (input back toward the wall you
## just kicked off is scaled by wall_kick_lock_input_mult).
func get_move_input() -> float:
	if wall_kick_lock_timer > 0.0 and input_dir != 0.0 and input_dir == -wall_kick_lock_normal:
		return input_dir * stats.wall_kick_lock_input_mult
	return input_dir


func wants_wall_bite() -> bool:
	return input_buffer.is_buffered(BUF_DRILL) or Input.is_action_pressed(&"drill")


# =============================================================================
# Movement helpers
# =============================================================================

## GUARDRAIL - Soft Momentum Preservation (MOVEMENT_SPEC §4.1). Never hard-clamps vx:
## below the cap we accelerate up to it; above the cap (while holding forward) excess
## speed bleeds toward the cap at over_drag. Releasing or reversing uses decel/turn accel.
func apply_horizontal(dir: float, max_speed: float, accel: float, turn_accel: float,
		decel: float, over_drag: float, delta: float) -> void:
	var vx: float = velocity.x
	if dir == 0.0:
		vx = move_toward(vx, 0.0, decel * delta)
	elif vx != 0.0 and signf(vx) != signf(dir):
		vx = move_toward(vx, dir * max_speed, turn_accel * delta)
	elif absf(vx) <= max_speed:
		vx = move_toward(vx, dir * max_speed, accel * delta)
	else:
		vx = move_toward(vx, dir * max_speed, over_drag * delta)
	velocity.x = vx


func apply_ground_movement(dir: float, delta: float, speed_mult: float = 1.0) -> void:
	apply_horizontal(dir, get_max_run_speed() * speed_mult, stats.ground_accel,
		stats.ground_turn_accel, stats.ground_friction, get_ground_over_speed_drag(), delta)


func apply_air_movement(dir: float, delta: float) -> void:
	apply_horizontal(dir, stats.max_run_speed, stats.air_accel, stats.air_turn_accel,
		stats.air_drag, stats.air_over_speed_drag, delta)


func apply_gravity(delta: float) -> void:
	var gravity: float = stats.rise_gravity if velocity.y < 0.0 else stats.fall_gravity
	if absf(velocity.y) < stats.apex_threshold:
		gravity *= stats.apex_gravity_mult
	velocity.y = minf(velocity.y + gravity * delta, stats.max_fall_speed)


func get_max_run_speed() -> float:
	return stats.max_run_speed * (stats.goop_speed_mult if on_goop else 1.0)


func get_ground_over_speed_drag() -> float:
	return stats.goop_over_speed_drag if on_goop else stats.over_speed_drag


func move() -> void:
	var was_on_floor: bool = is_on_floor()
	var impact_vy: float = velocity.y
	_update_one_way_mask()
	move_and_slide()
	_update_floor_info()
	just_landed = is_on_floor() and not was_on_floor
	if was_on_floor and not is_on_floor() and velocity.y >= 0.0 and drop_through_timer <= 0.0:
		coyote_timer = stats.coyote_time
	if just_landed:
		air_dash_available = true
		visuals.land_squash(impact_vy)
		if impact_vy >= stats.land_shake_min_speed:
			EventBus.screenshake_requested.emit(stats.land_shake_trauma)
	if _pending_stand and can_stand():
		_apply_stand_shape()


func set_facing(new_facing: int) -> void:
	if new_facing == 0:
		return
	facing = new_facing
	visuals.set_facing(facing)


func update_facing_from_input() -> void:
	if input_dir != 0.0:
		set_facing(int(input_dir))


# =============================================================================
# Feel timers & wall helpers
# =============================================================================

func _tick_timers(delta: float) -> void:
	coyote_timer = maxf(coyote_timer - delta, 0.0)
	wall_coyote_timer = maxf(wall_coyote_timer - delta, 0.0)
	wall_kick_lock_timer = maxf(wall_kick_lock_timer - delta, 0.0)
	drop_through_timer = maxf(drop_through_timer - delta, 0.0)
	dash_cooldown_timer = maxf(dash_cooldown_timer - delta, 0.0)
	pickaxe_cooldown_timer = maxf(pickaxe_cooldown_timer - delta, 0.0)
	if invuln_timer > 0.0:
		invuln_timer = maxf(invuln_timer - delta, 0.0)
		if invuln_timer <= 0.0:
			hurtbox.invulnerable = false
			visuals.set_blink(false)


## Wall Coyote Time: stores the wall normal and whether we left from a Bite, so a jump
## pressed a few frames after detaching still gets the (boosted) wall jump.
func start_wall_coyote(normal_x: float, from_bite: bool) -> void:
	wall_coyote_timer = stats.wall_coyote_time
	wall_coyote_normal = normal_x
	wall_coyote_from_bite = from_bite


func clear_wall_coyote() -> void:
	wall_coyote_timer = 0.0


## Wall-Kick Lock: briefly blocks re-entering WallBite/WallSlide on the wall we just
## jumped off and dampens input back toward it.
func start_wall_kick_lock(normal_x: float) -> void:
	wall_kick_lock_timer = stats.wall_kick_lock_time
	wall_kick_lock_normal = normal_x


func is_kick_locked_toward(dir: int) -> bool:
	return wall_kick_lock_timer > 0.0 and dir != 0 and float(dir) == -wall_kick_lock_normal


func start_invulnerability(duration: float) -> void:
	invuln_timer = maxf(invuln_timer, duration)
	hurtbox.invulnerable = true
	visuals.set_blink(true)


func can_drill_dash() -> bool:
	if not abilities.can_drill_dash or dash_cooldown_timer > 0.0 or not heat.can_use():
		return false
	if not is_on_floor() and (not air_dash_available or not abilities.can_air_dash):
		return false
	return true


func can_drill_dive() -> bool:
	return abilities.can_drill_dive and heat.can_use() and not is_on_floor()


func can_wall_bite() -> bool:
	return abilities.can_wall_bite and heat.can_use()


# =============================================================================
# Environment queries
# =============================================================================

func is_wall_on(dir: int) -> bool:
	if dir > 0:
		return _ray_hits(wall_right_high) or _ray_hits(wall_right_low)
	if dir < 0:
		return _ray_hits(wall_left_high) or _ray_hits(wall_left_low)
	return false


## Side with a wall within reach (-1, 0, 1). If walls are on both sides, prefer [param prefer].
func get_wall_dir(prefer: int = 0) -> int:
	var right: bool = is_wall_on(1)
	var left: bool = is_wall_on(-1)
	if right and left:
		return prefer if prefer != 0 else facing
	if right:
		return 1
	if left:
		return -1
	return 0


func is_on_one_way_floor() -> bool:
	var body: CollisionObject2D = floor_collider as CollisionObject2D
	return is_on_floor() and body != null and body.get_collision_layer_value(PhysicsLayers.ONE_WAY)


func is_floor_on_layer(layer: int) -> bool:
	var body: CollisionObject2D = floor_collider as CollisionObject2D
	return body != null and body.get_collision_layer_value(layer)


## Collider of the wall touched during the last move, if any.
func get_wall_collider() -> Object:
	for i: int in get_slide_collision_count():
		var collision: KinematicCollision2D = get_slide_collision(i)
		if absf(collision.get_normal().x) > 0.7:
			return collision.get_collider()
	return null


func can_stand() -> bool:
	return _is_stand_shape_clear(global_position)


## One-Way Drop-Through: ignore the OneWayPlatforms mask briefly and nudge down.
## Does not spend a jump and grants no coyote time.
func drop_through() -> void:
	drop_through_timer = stats.drop_through_time
	set_collision_mask_value(PhysicsLayers.ONE_WAY, false)
	position.y += stats.drop_through_nudge_px
	coyote_timer = 0.0


## GUARDRAIL - Ceiling Corner Correction (MOVEMENT_SPEC §4.2). Four upward rays: if only
## an outer ray hits within corner_correction_px while the inner rays are clear, slide
## sideways just enough to clear the corner without losing upward velocity.
func try_ceiling_corner_correction(delta: float) -> bool:
	if velocity.y >= 0.0:
		return false
	var reach: float = absf(velocity.y * delta) + stats.corner_ray_margin
	for ray: RayCast2D in [ceil_outer_left, ceil_inner_left, ceil_inner_right, ceil_outer_right]:
		ray.target_position = Vector2(0.0, -reach)
	var outer_left: bool = _ray_hits(ceil_outer_left)
	var inner_left: bool = _ray_hits(ceil_inner_left)
	var inner_right: bool = _ray_hits(ceil_inner_right)
	var outer_right: bool = _ray_hits(ceil_outer_right)
	if inner_left or inner_right or outer_left == outer_right:
		return false
	var dir: float = 1.0 if outer_left else -1.0
	var motion: Vector2 = Vector2(0.0, velocity.y * delta)
	for i: int in range(1, int(stats.corner_correction_px) + 1):
		var shift: Vector2 = Vector2(dir * i, 0.0)
		if test_move(global_transform, shift):
			return false
		if not test_move(global_transform.translated(shift), motion):
			global_position += shift
			return true
	return false


## GUARDRAIL - Ledge-Lip Correction during DrillDash (MOVEMENT_SPEC §4.2). If the bottom
## corner_correction_px of the body clips a ledge while the torso is clear, pop up onto it.
func try_ledge_lip_correction(dir: int, delta: float) -> bool:
	var reach: float = _stand_half_width + absf(velocity.x * delta) + 1.0
	lip_lower.position = Vector2(0.0, -1.5)
	lip_upper.position = Vector2(0.0, -(stats.corner_correction_px + 1.0))
	lip_lower.target_position = Vector2(dir * reach, 0.0)
	lip_upper.target_position = Vector2(dir * reach, 0.0)
	if not _ray_hits(lip_lower) or _ray_hits(lip_upper):
		return false
	if absf(lip_lower.get_collision_normal().x) < 0.7:
		return false
	var motion: Vector2 = Vector2(velocity.x * delta, 0.0)
	for i: int in range(1, int(stats.corner_correction_px) + 1):
		var lift: Vector2 = Vector2(0.0, -float(i))
		if test_move(global_transform, lift):
			return false
		if not test_move(global_transform.translated(lift), motion):
			global_position += lift
			return true
	return false


## Ledge detection: lower ray hits a wall, upper ray is clear, and a downward probe finds
## the ledge top. Returns {&"target": feet position on the ledge, &"dir": int} or {}.
func detect_ledge(dir: int) -> Dictionary:
	var reach: float = stats.ledge_ray_reach
	ledge_upper.position = Vector2(0.0, -stats.ledge_upper_ray_height)
	ledge_lower.position = Vector2(0.0, -stats.ledge_lower_ray_height)
	ledge_upper.target_position = Vector2(dir * reach, 0.0)
	ledge_lower.target_position = Vector2(dir * reach, 0.0)
	if not _ray_hits(ledge_lower) or _ray_hits(ledge_upper):
		return {}
	if absf(ledge_lower.get_collision_normal().x) < 0.7:
		return {}
	var wall_x: float = ledge_lower.get_collision_point().x
	var span: float = stats.ledge_upper_ray_height - stats.ledge_lower_ray_height
	ledge_down.position = Vector2(wall_x - global_position.x + dir * stats.ledge_probe_inset,
		-stats.ledge_upper_ray_height)
	ledge_down.target_position = Vector2(0.0, span + 1.0)
	if not _ray_hits(ledge_down) or ledge_down.get_collision_normal().y > -0.7:
		return {}
	var top_y: float = ledge_down.get_collision_point().y
	var target: Vector2 = Vector2(wall_x + dir * (_stand_half_width + stats.ledge_mantle_overlap), top_y)
	if not _is_stand_shape_clear(target):
		return {}
	return {&"target": target, &"dir": dir}


## Breaks BrittleTerrain the drill touched directly (body collision rather than hitbox
## overlap), if the attack carries the "brittle" tag.
func try_break_brittle(collider: Object, attack: Hitbox) -> bool:
	var block: BrittleBlock = collider as BrittleBlock
	if block == null or block.is_broken or not attack.has_tag(&"brittle"):
		return false
	block.break_block()
	return true


# =============================================================================
# Collision shape (slide)
# =============================================================================

func set_slide_shape(enabled: bool) -> void:
	if enabled:
		_pending_stand = false
		is_slide_shape = true
		stand_collision.disabled = true
		slide_collision.disabled = false
		visuals.set_crouched(true)
	elif is_slide_shape:
		# Stand up as soon as there is headroom (checked every move()).
		_pending_stand = true
		if can_stand():
			_apply_stand_shape()


func _apply_stand_shape() -> void:
	_pending_stand = false
	is_slide_shape = false
	stand_collision.disabled = false
	slide_collision.disabled = true
	visuals.set_crouched(false)


# =============================================================================
# Laser Pickaxe
# =============================================================================

func _update_pickaxe(delta: float) -> void:
	if pickaxe_active_timer > 0.0:
		pickaxe_active_timer -= delta
		if pickaxe_active_timer <= 0.0:
			# The hitbox is done; the sweep effect plays out and hides itself.
			cancel_pickaxe(false)
	if not abilities.can_pickaxe or pickaxe_cooldown_timer > 0.0 or active_pickaxe != null:
		return
	var state: PlayerState = state_machine.current_state as PlayerState
	if state == null or not state.allows_pickaxe:
		return
	if not input_buffer.consume(BUF_ATTACK):
		return
	var dir: PickaxeDir = PickaxeDir.SIDE
	if input_up:
		dir = PickaxeDir.UP
	elif input_down and not is_on_floor():
		dir = PickaxeDir.DOWN
	match dir:
		PickaxeDir.UP:
			active_pickaxe = pickaxe_up_hitbox
		PickaxeDir.DOWN:
			active_pickaxe = pickaxe_down_hitbox
		_:
			active_pickaxe = pickaxe_side_hitbox
	_update_hitbox_facing()
	active_pickaxe.activate()
	pickaxe_active_timer = stats.pickaxe_active_time
	pickaxe_cooldown_timer = stats.pickaxe_cooldown
	visuals.show_slash(dir, get_attack_facing() * facing)


## Ends the pickaxe hitbox. [param hide_effect] false leaves the sweep effect to finish
## (normal expiry); interruptions (hurt, respawn) hide it at once.
func cancel_pickaxe(hide_effect: bool = true) -> void:
	if active_pickaxe != null:
		active_pickaxe.deactivate()
	active_pickaxe = null
	pickaxe_active_timer = 0.0
	if hide_effect:
		visuals.hide_slash()


func get_attack_facing() -> int:
	return attack_facing_override if attack_facing_override != 0 else facing


func _on_pickaxe_down_hit(_hurtbox: Hurtbox) -> void:
	if is_on_floor():
		return
	velocity.y = minf(velocity.y, stats.pickaxe_pogo_velocity)
	if stats.pickaxe_pogo_resets_air_dash:
		air_dash_available = true


# =============================================================================
# Damage, death, respawn
# =============================================================================

func _on_hurtbox_hit(hitbox: Hitbox) -> void:
	if invuln_timer > 0.0 or health.is_dead():
		return
	health.damage(hitbox.damage, hitbox.source)
	EventBus.player_damaged.emit(hitbox.damage, hitbox.source)
	if health.is_dead():
		return
	state_machine.transition_to(S_HURT, {&"source_x": hitbox.global_position.x})


func _on_died() -> void:
	# TODO [Phase 2+]: drop the Assay/Salvage Pack with unbanked Ore and respawn at the
	# last Bio-Sync Pod. The gym simply resets to its origin.
	respawn.call_deferred(spawn_position)


func respawn(at: Vector2) -> void:
	global_position = at
	velocity = Vector2.ZERO
	health.reset()
	heat.reset()
	input_buffer.clear_all()
	coyote_timer = 0.0
	wall_coyote_timer = 0.0
	wall_kick_lock_timer = 0.0
	drop_through_timer = 0.0
	dash_cooldown_timer = 0.0
	pickaxe_cooldown_timer = 0.0
	invuln_timer = 0.0
	hurtbox.invulnerable = false
	visuals.set_blink(false)
	air_dash_available = true
	attack_facing_override = 0
	cancel_pickaxe()
	_apply_stand_shape()
	state_machine.transition_to(S_IDLE)
	EventBus.player_respawned.emit()


# =============================================================================
# Internals
# =============================================================================

func _update_one_way_mask() -> void:
	var state: PlayerState = state_machine.current_state as PlayerState
	var ignore: bool = state != null and state.ignores_one_way
	set_collision_mask_value(PhysicsLayers.ONE_WAY, drop_through_timer <= 0.0 and not ignore)


func _update_floor_info() -> void:
	on_goop = false
	floor_collider = null
	if not is_on_floor():
		return
	for i: int in get_slide_collision_count():
		var collision: KinematicCollision2D = get_slide_collision(i)
		if collision.get_normal().dot(up_direction) > 0.7:
			floor_collider = collision.get_collider()
			var body: CollisionObject2D = floor_collider as CollisionObject2D
			if body != null and body.get_collision_layer_value(PhysicsLayers.GOOP):
				on_goop = true


func _is_stand_shape_clear(feet_position: Vector2) -> bool:
	var params: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	params.shape = _stand_query_shape
	params.transform = Transform2D(0.0, feet_position + stand_collision.position)
	params.collision_mask = PhysicsLayers.SOLID_MASK
	return get_world_2d().direct_space_state.intersect_shape(params, 1).is_empty()


func _layout_ceiling_rays() -> void:
	var y: float = -(_stand_height - 2.0)
	var outer: float = _stand_half_width - 0.1
	var inner: float = _stand_half_width - stats.corner_correction_px - 0.1
	ceil_outer_left.position = Vector2(-outer, y)
	ceil_inner_left.position = Vector2(-inner, y)
	ceil_inner_right.position = Vector2(inner, y)
	ceil_outer_right.position = Vector2(outer, y)


func _configure_hitboxes() -> void:
	var w: WeaponStats = weapon_stats
	for hb: Hitbox in [pickaxe_side_hitbox, pickaxe_up_hitbox, pickaxe_down_hitbox]:
		_apply_attack(hb, w.pickaxe_damage, w.pickaxe_knockback, w.pickaxe_hitstop,
			w.pickaxe_screenshake, w.pickaxe_tags, 0.0)
	_apply_attack(drill_thrust_hitbox, w.drill_thrust_damage, w.drill_thrust_knockback,
		w.drill_thrust_hitstop, w.drill_thrust_screenshake, w.drill_thrust_tags,
		stats.drill_thrust_tick_rate)
	_apply_attack(drill_dash_hitbox, w.drill_dash_damage, w.drill_dash_knockback,
		w.drill_dash_hitstop, w.drill_dash_screenshake, w.drill_dash_tags, 0.0)
	_apply_attack(drill_dive_hitbox, w.drill_dive_damage, w.drill_dive_knockback,
		stats.drill_dive_hitstop, w.drill_dive_screenshake, w.drill_dive_tags, 0.0)
	for hb: Hitbox in [pickaxe_side_hitbox, pickaxe_up_hitbox, pickaxe_down_hitbox,
			drill_thrust_hitbox, drill_dash_hitbox, drill_dive_hitbox]:
		_hitbox_base_offsets[hb] = hb.position


func _apply_attack(hb: Hitbox, damage: float, knockback: Vector2, hitstop: float,
		shake: float, tags: Array[StringName], rehit: float) -> void:
	hb.team = &"player"
	hb.source = self
	hb.damage = damage
	hb.knockback = knockback
	hb.hitstop = hitstop
	hb.screenshake = shake
	hb.tags = tags.duplicate()
	hb.rehit_interval = rehit
	hb.deactivate()


func _update_hitbox_facing() -> void:
	for hb: Hitbox in _hitbox_base_offsets:
		var base: Vector2 = _hitbox_base_offsets[hb]
		var dir: int = get_attack_facing() if hb == pickaxe_side_hitbox else facing
		hb.position = Vector2(absf(base.x) * dir, base.y)


static func _ray_hits(ray: RayCast2D) -> bool:
	ray.force_raycast_update()
	return ray.is_colliding()


func _on_state_changed(previous: StringName, current: StringName) -> void:
	visuals.on_state_changed(previous, current)
	EventBus.player_state_changed.emit(previous, current)


func _on_overheated() -> void:
	steam_vent.emitting = true


func _on_heat_recovered() -> void:
	steam_vent.emitting = false


func _validate_references() -> bool:
	var required: Dictionary[String, Object] = {
		"stats": stats, "weapon_stats": weapon_stats, "abilities": abilities,
		"state_machine": state_machine, "health": health, "heat": heat,
		"input_buffer": input_buffer, "hurtbox": hurtbox, "visuals": visuals,
		"stand_collision": stand_collision, "slide_collision": slide_collision,
		"dust_burst": dust_burst, "steam_vent": steam_vent,
		"ceil_outer_left": ceil_outer_left, "ceil_inner_left": ceil_inner_left,
		"ceil_inner_right": ceil_inner_right, "ceil_outer_right": ceil_outer_right,
		"wall_left_high": wall_left_high, "wall_left_low": wall_left_low,
		"wall_right_high": wall_right_high, "wall_right_low": wall_right_low,
		"ledge_upper": ledge_upper, "ledge_lower": ledge_lower, "ledge_down": ledge_down,
		"lip_lower": lip_lower, "lip_upper": lip_upper,
		"pickaxe_side_hitbox": pickaxe_side_hitbox, "pickaxe_up_hitbox": pickaxe_up_hitbox,
		"pickaxe_down_hitbox": pickaxe_down_hitbox, "drill_thrust_hitbox": drill_thrust_hitbox,
		"drill_dash_hitbox": drill_dash_hitbox, "drill_dive_hitbox": drill_dive_hitbox,
	}
	var ok: bool = true
	for key: String in required:
		if required[key] == null:
			push_warning("Player: missing @export reference '%s'." % key)
			ok = false
	assert(ok, "Player: missing @export references (see warnings).")
	return ok
