class_name GameCamera
extends Camera2D
## Follow camera: velocity lookahead, vertical damping (does not bob with every jump)
## and trauma-based screenshake. Follow runs on the physics tick (so it freezes in
## hitstop); shake runs on real time so impacts keep rumbling during the freeze.

@export var target: Node2D

@export_group("Lookahead")
@export var lookahead_distance: float = 36.0
@export var lookahead_min_speed: float = 30.0
@export var lookahead_lerp_speed: float = 3.5

@export_group("Follow")
@export var horizontal_lerp_speed: float = 12.0
## Shifts the framing so the miner sits slightly below center.
@export var framing_offset_y: float = -24.0
@export var vertical_lerp_speed_grounded: float = 7.0
@export var vertical_lerp_speed_airborne: float = 5.0
## Airborne: how far above the anchor the target may rise before the camera follows.
@export var air_deadzone_up: float = 40.0
## Airborne: how far below the anchor the target may fall before the camera follows.
@export var air_deadzone_down: float = 8.0
@export var fall_lookahead: float = 28.0
@export var fall_lookahead_min_speed: float = 300.0

@export_group("Trauma Shake")
@export var max_shake_offset: Vector2 = Vector2(6.0, 5.0)
@export var trauma_decay: float = 1.8
@export var trauma_power: float = 2.0
@export var noise_speed: float = 60.0
@export var noise_frequency: float = 0.3

var trauma: float = 0.0
var _lookahead: float = 0.0
var _anchor_y: float = 0.0
var _noise: FastNoiseLite = FastNoiseLite.new()
var _noise_time: float = 0.0
var _last_usec: int = 0


func _ready() -> void:
	process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	position_smoothing_enabled = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_noise.seed = randi()
	_noise.frequency = noise_frequency
	EventBus.screenshake_requested.connect(add_trauma)
	EventBus.player_respawned.connect(snap_to_target)
	if target == null:
		push_warning("GameCamera: no target assigned.")
	snap_to_target()


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


func snap_to_target() -> void:
	if target == null:
		return
	_lookahead = 0.0
	_anchor_y = target.global_position.y + framing_offset_y
	global_position = Vector2(target.global_position.x, _anchor_y)
	reset_smoothing()


func _physics_process(delta: float) -> void:
	if target == null or delta <= 0.0:
		return
	var velocity: Vector2 = Vector2.ZERO
	var grounded: bool = true
	var body: CharacterBody2D = target as CharacterBody2D
	if body != null:
		velocity = body.velocity
		grounded = body.is_on_floor()

	var desired_look: float = 0.0
	if absf(velocity.x) > lookahead_min_speed:
		desired_look = signf(velocity.x) * lookahead_distance
	_lookahead = lerpf(_lookahead, desired_look, _blend(lookahead_lerp_speed, delta))

	var target_y: float = target.global_position.y + framing_offset_y
	if grounded:
		_anchor_y = lerpf(_anchor_y, target_y, _blend(vertical_lerp_speed_grounded, delta))
	else:
		if velocity.y > fall_lookahead_min_speed:
			target_y += fall_lookahead
		if target_y < _anchor_y - air_deadzone_up:
			_anchor_y = lerpf(_anchor_y, target_y + air_deadzone_up, _blend(vertical_lerp_speed_airborne, delta))
		elif target_y > _anchor_y + air_deadzone_down:
			_anchor_y = lerpf(_anchor_y, target_y - air_deadzone_down, _blend(vertical_lerp_speed_airborne, delta))

	var desired_x: float = target.global_position.x + _lookahead
	global_position = Vector2(lerpf(global_position.x, desired_x, _blend(horizontal_lerp_speed, delta)), _anchor_y)


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	var real_delta: float = 0.0 if _last_usec == 0 else minf(float(now - _last_usec) / 1_000_000.0, 0.1)
	_last_usec = now
	trauma = maxf(trauma - trauma_decay * real_delta, 0.0)
	_noise_time += real_delta * noise_speed
	var amount: float = pow(trauma, trauma_power)
	offset = Vector2(
		max_shake_offset.x * amount * _noise.get_noise_2d(_noise_time, 0.0),
		max_shake_offset.y * amount * _noise.get_noise_2d(0.0, _noise_time)
	).round()


static func _blend(speed: float, delta: float) -> float:
	return 1.0 - exp(-speed * delta)
