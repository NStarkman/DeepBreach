class_name PlayerVisuals
extends Node2D
## Drives the miner's pixel-art sprite (res://assets/sprites/player, rendered by
## res://tools/sprite_forge). Every physics frame update_animation() picks the
## animation from the state machine; one-shots (land, slash, wall kick, bounce, dash
## recovery) play over locomotion until they finish or the state no longer allows them.
## Side and up slashes pick a standing, running or airborne body each frame, so the legs
## keep moving when the miner slashes on the run, and the run resumes on the right foot.
## A glow overlay (same SpriteFrames, unshaded material) keeps the lamp, laser and the
## heated drill bright in dark caves, and the headlamp light and spark emitter follow
## per-frame anchors baked by the forge. Purely cosmetic, never gameplay.

enum DrillMode { IDLE, THRUST, DASH, DIVE, BITE }

const PICKAXE_STATES: Array[StringName] = [
	Player.S_IDLE, Player.S_RUN, Player.S_JUMP, Player.S_FALL, Player.S_WALL_SLIDE,
]
const GROUND_STATES: Array[StringName] = [Player.S_IDLE, Player.S_RUN]
const AIR_STATES: Array[StringName] = [Player.S_JUMP, Player.S_FALL]
## Drill Thrust bodies; all keep the drill spin phase in frame % 4.
const THRUST_ANIMS: Array[StringName] = [&"thrust", &"thrust_walk", &"thrust_back"]
## Frames in the run cycle; running slashes advance one run frame per slash frame.
const RUN_FRAMES: int = 8
const RUN_SLASH_FRAMES: int = 4
## Spark emission direction (sprite space, facing right) per animation.
const SPARK_DIRECTIONS: Dictionary[StringName, Vector3] = {
	&"wall_slide": Vector3(1.0, -0.8, 0.0),
	&"wall_slash": Vector3(1.0, -0.8, 0.0),
	&"dive": Vector3(0.0, -1.0, 0.0),
	&"dive_impact": Vector3(0.0, -1.0, 0.0),
}
const DEFAULT_SPARK_DIRECTION: Vector3 = Vector3(-1.0, -0.6, 0.0)
## Fraction of the spark emitter's amount used per animation (wall scraping is lighter).
const SPARK_DENSITY: Dictionary[StringName, float] = {&"wall_slide": 0.3, &"wall_slash": 0.3}

@export_group("Nodes")
## Optional scale pivot for squash & stretch (see use_scale_squash).
@export var squash_pivot: Node2D
@export var sprite: AnimatedSprite2D
@export var glow_sprite: AnimatedSprite2D
@export var sparks: GPUParticles2D
@export var headlamp: PointLight2D
@export var slash_pivot: Node2D
@export var slash_sprite: AnimatedSprite2D
@export var anchors: MinerAnchors

@export_group("Animation")
## vy below this plays "rise", above fall_speed_threshold plays "fall", between = "apex".
@export var rise_speed_threshold: float = -90.0
@export var fall_speed_threshold: float = 80.0
## Run playback speed follows |vx| / max_run_speed, clamped to this range.
@export var run_speed_scale_range: Vector2 = Vector2(0.65, 1.45)
@export var skid_min_speed: float = 90.0
## Drill Thrust creep faster than this walks (thrust_walk / thrust_back) instead of planting.
@export var thrust_walk_min_speed: float = 12.0
## Landings at least this fast into Idle play the "land" squash frames.
@export var land_anim_min_speed: float = 140.0

@export_group("Squash & Stretch")
## Non-integer scaling breaks the pixel grid; the frames already bake squash in.
@export var use_scale_squash: bool = false
@export var jump_stretch_scale: Vector2 = Vector2(0.9, 1.12)
@export var land_squash_scale: Vector2 = Vector2(1.15, 0.86)
@export var squash_return_time: float = 0.12

@export_group("Heat")
@export var heat_color: Color = Color(1.0, 0.42, 0.12)
@export var overheat_color: Color = Color(1.0, 0.12, 0.05)
@export var overheat_blink_rate: float = 10.0
## Heat ratio below which the bit shows no glow.
@export var heat_glow_start: float = 0.35

@export_group("Flash & Blink")
@export var flash_duration: float = 0.1
@export var blink_rate: float = 16.0

var current_animation: StringName = &""

var _oneshot: StringName = &""
var _oneshot_states: Array[StringName] = []
## &"side" or &"up" while a side / up slash plays (it has standing, running and air bodies).
var _slash_kind: StringName = &""
var _pending_land_speed: float = 0.0
var _player: Player
var _drill_mode: DrillMode = DrillMode.IDLE
var _heat_ratio: float = 0.0
var _overheated: bool = false
var _flash_timer: float = 0.0
var _blinking: bool = false
var _time: float = 0.0
var _body_material: ShaderMaterial
var _glow_material: ShaderMaterial
var _squash_tween: Tween


func _ready() -> void:
	assert(sprite != null and glow_sprite != null and anchors != null,
		"PlayerVisuals: missing sprite, glow sprite or anchors.")
	if sprite == null or glow_sprite == null or anchors == null:
		push_warning("PlayerVisuals: missing node references; visuals disabled.")
		set_process(false)
		return
	_body_material = sprite.material as ShaderMaterial
	_glow_material = glow_sprite.material as ShaderMaterial
	sprite.animation_finished.connect(_on_animation_finished)
	sprite.frame_changed.connect(_sync_frame)
	sprite.animation_changed.connect(_sync_frame)
	if slash_sprite != null:
		slash_sprite.visible = false
		slash_sprite.animation_finished.connect(hide_slash)
	_play(&"idle")


func _process(delta: float) -> void:
	_time += delta
	# Heat: the bit starts glowing past heat_glow_start; overheat blinks red.
	var heat: float = clampf(inverse_lerp(heat_glow_start, 1.0, _heat_ratio), 0.0, 1.0)
	var color: Color = heat_color
	if _overheated:
		var on: bool = fmod(_time * overheat_blink_rate, 1.0) < 0.5
		heat = 1.0 if on else 0.35
		color = overheat_color
	if _flash_timer > 0.0:
		_flash_timer = maxf(_flash_timer - delta, 0.0)
	var flash: float = 1.0 if _flash_timer > 0.0 else 0.0
	for mat: ShaderMaterial in [_body_material, _glow_material]:
		if mat == null:
			continue
		mat.set_shader_parameter(&"heat_amount", heat)
		mat.set_shader_parameter(&"heat_color", color)
		mat.set_shader_parameter(&"flash_amount", flash)
	# I-frame blink.
	sprite.visible = not _blinking or fmod(_time * blink_rate, 1.0) < 0.6


# =============================================================================
# Animation selection
# =============================================================================

## Called by the Player after every physics step (state transitions are final by now).
func update_animation(p: Player) -> void:
	_player = p
	var state: StringName = p.state_machine.get_current_name()
	var player_state: PlayerState = p.state_machine.current_state as PlayerState

	if _pending_land_speed > 0.0:
		if state == Player.S_IDLE and _pending_land_speed >= land_anim_min_speed:
			_start_oneshot(&"land", GROUND_STATES)
		_pending_land_speed = 0.0
	if _oneshot != &"" and not _oneshot_states.has(state):
		_clear_oneshot()
	if _slash_kind != &"":
		_update_slash_body(p, state)

	var anim: StringName = _oneshot
	var speed: float = 1.0
	if anim == &"":
		var phase: StringName = player_state.get_visual_phase() if player_state != null else &""
		anim = _locomotion(p, state, phase)
		if anim == &"run":
			var ratio: float = absf(p.velocity.x) / maxf(p.stats.max_run_speed, 1.0)
			speed = clampf(ratio, run_speed_scale_range.x, run_speed_scale_range.y)
		elif anim == &"thrust_walk" or anim == &"thrust_back":
			# The walk cycle is timed to the full creep speed; scale it so the boots stay planted.
			var creep: float = p.get_max_run_speed() * p.stats.drill_thrust_move_mult
			speed = clampf(absf(p.velocity.x) / maxf(creep, 1.0), 0.5, 1.5)
	if anim != current_animation:
		_play(anim, _entry_frame(anim))
	sprite.speed_scale = speed

	if state == Player.S_LEDGE_GRAB and player_state != null:
		# Progress-driven: the mantle is position-lerped, so frames follow its progress.
		var count: int = sprite.sprite_frames.get_frame_count(&"ledge")
		var progress: float = player_state.get_visual_progress()
		sprite.pause()
		sprite.frame = clampi(int(progress * count), 0, count - 1)


func _locomotion(p: Player, state: StringName, phase: StringName) -> StringName:
	match state:
		Player.S_IDLE:
			return &"idle"
		Player.S_RUN:
			var reversing: bool = p.input_dir != 0.0 and signf(p.input_dir) != signf(p.velocity.x)
			return &"skid" if reversing and absf(p.velocity.x) > skid_min_speed else &"run"
		Player.S_JUMP, Player.S_FALL:
			if p.velocity.y < rise_speed_threshold:
				return &"rise"
			if p.velocity.y < fall_speed_threshold:
				return &"apex"
			return &"fall"
		Player.S_SLIDE:
			match phase:
				&"start":
					return &"slide_in"
				&"crawl":
					return &"crawl"
			return &"slide"
		Player.S_WALL_SLIDE:
			return &"wall_slide"
		Player.S_WALL_BITE:
			return &"bite_in" if phase == &"start" else &"bite"
		Player.S_LEDGE_GRAB:
			return &"ledge"
		Player.S_DRILL_THRUST:
			if absf(p.velocity.x) < thrust_walk_min_speed:
				return &"thrust"
			# Facing is locked while drilling, so moving against it backs off.
			return &"thrust_walk" if signf(p.velocity.x) == float(p.facing) else &"thrust_back"
		Player.S_DRILL_DASH:
			return &"dash_windup" if phase == &"windup" else &"dash"
		Player.S_DRILL_DIVE:
			match phase:
				&"stall":
					return &"dive_stall"
				&"recover":
					return &"dive_impact"
			return &"dive"
		Player.S_HURT:
			return &"hurt"
	return &"idle"


## First frame for [param anim] when it replaces the current animation.
func _entry_frame(anim: StringName) -> int:
	if THRUST_ANIMS.has(anim) and THRUST_ANIMS.has(current_animation):
		return sprite.frame % 4
	return 0


func _is_running(p: Player, state: StringName) -> bool:
	return state == Player.S_RUN and _locomotion(p, state, &"") == &"run"


## Side / up slash body for the current state: standing, running (one per starting run
## phase) or airborne. Empty in states without a matching body (keep what is playing).
func _slash_body(p: Player, state: StringName, run_phase: int) -> StringName:
	var base: String = "slash_up" if _slash_kind == &"up" else "slash_side"
	if AIR_STATES.has(state):
		return StringName(base + "_air")
	if _is_running(p, state):
		return StringName("run_%s_p%d" % [base, run_phase])
	if GROUND_STATES.has(state):
		return StringName(base)
	return &""


## 0 = standing, 1 = airborne, 2 = running.
static func _slash_family(anim: StringName) -> int:
	var s: String = anim
	if s.begins_with("run_"):
		return 2
	return 1 if s.ends_with("_air") else 0


## Starting run phase of a running slash ("run_slash_side_p3" -> 3).
static func _run_slash_phase(anim: StringName) -> int:
	var s: String = anim
	return s.substr(s.length() - 1).to_int()


## Run frame the legs are on right now (0 if not running).
func _current_run_phase() -> int:
	var ahead: int = 1 if sprite.frame_progress >= 0.5 else 0
	if current_animation == &"run":
		return (sprite.frame + ahead) % RUN_FRAMES
	if _slash_family(current_animation) == 2:
		return (_run_slash_phase(current_animation) + sprite.frame + ahead) % RUN_FRAMES
	return 0


## Swaps the slash body mid-swing when the miner starts or stops running, jumps or lands,
## keeping the swing frame.
func _update_slash_body(p: Player, state: StringName) -> void:
	# Starting to run mid-swing: pick the phase that shows the planted lunge foot now.
	var want: StringName = _slash_body(p, state, posmod(-sprite.frame, RUN_FRAMES))
	if want == &"" or _slash_family(want) == _slash_family(_oneshot):
		return
	var frame: int = sprite.frame
	var progress: float = sprite.frame_progress
	_oneshot = want
	_play(want, frame, progress)


func _clear_oneshot() -> void:
	_oneshot = &""
	_slash_kind = &""


## Hooked to the state machine by the Player: queues the transition one-shots.
func on_state_changed(previous: StringName, current: StringName) -> void:
	if current != Player.S_JUMP and current != Player.S_FALL and _oneshot == &"wall_kick":
		_clear_oneshot()
	if previous == Player.S_DRILL_DIVE and current == Player.S_JUMP:
		_start_oneshot(&"bounce", AIR_STATES)
	elif previous == Player.S_DRILL_DASH and GROUND_STATES.has(current):
		_start_oneshot(&"dash_end", GROUND_STATES)
	elif (previous == Player.S_SLIDE or previous == Player.S_LEDGE_GRAB) and GROUND_STATES.has(current):
		_start_oneshot(&"land", GROUND_STATES, 1)


func _start_oneshot(anim: StringName, allowed: Array[StringName], start_frame: int = 0,
		slash_kind: StringName = &"") -> void:
	_oneshot = anim
	_oneshot_states = allowed
	_slash_kind = slash_kind
	_play(anim, start_frame)


func _play(anim: StringName, start_frame: int = 0, progress: float = 0.0) -> void:
	if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(anim):
		return
	current_animation = anim
	sprite.play(anim)
	sprite.set_frame_and_progress(start_frame, progress)
	if sparks != null:
		var ppm: ParticleProcessMaterial = sparks.process_material as ParticleProcessMaterial
		if ppm != null:
			ppm.direction = SPARK_DIRECTIONS.get(anim, DEFAULT_SPARK_DIRECTION)
		sparks.amount_ratio = SPARK_DENSITY.get(anim, 1.0)
	_sync_frame()


func _on_animation_finished() -> void:
	if sprite.animation == _oneshot:
		var finished: StringName = _oneshot
		_clear_oneshot()
		if _player != null:
			update_animation(_player)
		if _slash_family(finished) == 2 and current_animation == &"run":
			# The legs advanced one run frame per slash frame; carry on from there.
			var resume: int = (_run_slash_phase(finished) + RUN_SLASH_FRAMES) % RUN_FRAMES
			sprite.set_frame_and_progress(resume, 0.0)


## Keeps the glow overlay on the same frame and moves the anchored nodes.
func _sync_frame() -> void:
	var anim: StringName = sprite.animation
	var frame: int = sprite.frame
	if glow_sprite.animation != anim:
		glow_sprite.animation = anim
	glow_sprite.frame = frame
	if headlamp != null:
		headlamp.position = anchors.get_point(anchors.lamp, anim, frame, headlamp.position)
	if sparks != null:
		sparks.position = anchors.get_point(anchors.spark, anim, frame, sparks.position)


# =============================================================================
# Events from the player and its states
# =============================================================================

func set_facing(facing: int) -> void:
	scale.x = float(facing)


func jump_stretch() -> void:
	_punch(jump_stretch_scale)


func wall_kick(_boosted: bool) -> void:
	_start_oneshot(&"wall_kick", AIR_STATES)


func land_squash(impact_speed: float) -> void:
	_pending_land_speed = impact_speed
	if impact_speed >= land_anim_min_speed:
		_punch(land_squash_scale)


## The slide / crawl frames already show the crouch.
func set_crouched(_crouched: bool) -> void:
	pass


func set_drill_mode(mode: DrillMode) -> void:
	_drill_mode = mode
	set_sparks(mode == DrillMode.THRUST or mode == DrillMode.BITE or mode == DrillMode.DASH)


func set_sparks(on: bool) -> void:
	if sparks != null:
		sparks.emitting = on


func set_heat(ratio: float, overheated: bool) -> void:
	_heat_ratio = clampf(ratio, 0.0, 1.0)
	_overheated = overheated


## [param relative_dir] is +1 to slash the way the miner faces, -1 to slash behind.
func show_slash(dir: Player.PickaxeDir, relative_dir: int) -> void:
	var state: StringName = _player.state_machine.get_current_name() if _player != null else Player.S_IDLE
	var kind: StringName = &""
	var body: StringName
	match dir:
		Player.PickaxeDir.UP:
			kind = &"up"
		Player.PickaxeDir.DOWN:
			body = &"slash_down"
		_:
			if state == Player.S_WALL_SLIDE:
				body = &"wall_slash"
			else:
				kind = &"side"
	if kind != &"":
		_slash_kind = kind
		body = _slash_body(_player, state, _current_run_phase()) if _player != null else &""
		if body == &"":
			body = &"slash_up" if kind == &"up" else &"slash_side"
	_start_oneshot(body, PICKAXE_STATES, 0, kind)
	if slash_pivot == null or slash_sprite == null:
		return
	# Only side slashes mirror; flipping a rotated up/down slash would point it the wrong way.
	slash_pivot.scale.x = float(relative_dir) if dir == Player.PickaxeDir.SIDE else 1.0
	match dir:
		Player.PickaxeDir.UP:
			slash_pivot.rotation = -PI * 0.5
		Player.PickaxeDir.DOWN:
			slash_pivot.rotation = PI * 0.5
		_:
			slash_pivot.rotation = 0.0
	slash_sprite.visible = true
	slash_sprite.play(&"slash")
	slash_sprite.set_frame_and_progress(0, 0.0)


func hide_slash() -> void:
	if slash_sprite != null:
		slash_sprite.visible = false


func flash() -> void:
	_flash_timer = flash_duration


func set_blink(on: bool) -> void:
	_blinking = on


func _punch(target_scale: Vector2) -> void:
	if not use_scale_squash or squash_pivot == null:
		return
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	squash_pivot.scale = target_scale
	_squash_tween = create_tween()
	_squash_tween.tween_property(squash_pivot, ^"scale", Vector2.ONE, squash_return_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
