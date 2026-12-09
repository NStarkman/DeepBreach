class_name PlayerState
extends State
## Base for miner states. Holds the shared transition checks so every state routes
## buffered inputs the same way.

## Whether the Laser Pickaxe may swing during this state.
@export var allows_pickaxe: bool = false
## Whether this state passes through OneWayPlatforms (Drill Dive).
@export var ignores_one_way: bool = false

var player: Player


## Cosmetic sub-phase for PlayerVisuals (e.g. &"stall", &"windup"). Never gameplay.
func get_visual_phase() -> StringName:
	return &""


## 0..1 progress for progress-driven animations (LedgeGrab); -1 when unused.
func get_visual_progress() -> float:
	return -1.0


## Grounded transitions shared by Idle, Run (and partly DrillThrust). Returns true if
## the state changed: the caller must return immediately.
func try_ground_actions() -> bool:
	var p: Player = player
	var buffer: InputBufferComponent = p.input_buffer
	if buffer.is_buffered(Player.BUF_JUMP):
		buffer.consume(Player.BUF_JUMP)
		if p.input_down and p.is_on_one_way_floor():
			p.drop_through()
			transition(Player.S_FALL)
		else:
			transition(Player.S_JUMP)
		return true
	if buffer.is_buffered(Player.BUF_DASH):
		if p.input_down and p.abilities.can_slide:
			buffer.consume(Player.BUF_DASH)
			transition(Player.S_SLIDE)
			return true
		if p.can_drill_dash():
			buffer.consume(Player.BUF_DASH)
			transition(Player.S_DRILL_DASH)
			return true
	if buffer.is_buffered(Player.BUF_SLIDE) and p.abilities.can_slide:
		buffer.consume(Player.BUF_SLIDE)
		transition(Player.S_SLIDE)
		return true
	if Input.is_action_pressed(&"drill") and p.abilities.can_drill_thrust and p.heat.can_use():
		transition(Player.S_DRILL_THRUST)
		return true
	return false


## Airborne transitions shared by Jump and Fall. Priority: dash, dive, jumps
## (ground coyote -> wall coyote -> adjacent wall), ledge grab, wall bite / slide.
func try_air_actions(allow_ground_coyote: bool) -> bool:
	var p: Player = player
	var buffer: InputBufferComponent = p.input_buffer

	if buffer.is_buffered(Player.BUF_DASH) and p.can_drill_dash():
		buffer.consume(Player.BUF_DASH)
		transition(Player.S_DRILL_DASH)
		return true

	if buffer.is_buffered(Player.BUF_DIVE) and p.can_drill_dive():
		buffer.consume(Player.BUF_DIVE)
		buffer.clear(Player.BUF_DRILL)
		transition(Player.S_DRILL_DIVE)
		return true

	if buffer.is_buffered(Player.BUF_JUMP):
		if allow_ground_coyote and p.coyote_timer > 0.0:
			buffer.consume(Player.BUF_JUMP)
			transition(Player.S_JUMP)
			return true
		if p.abilities.can_wall_jump:
			# Wall coyote first, so a late press after detaching from a Bite keeps the boost.
			if p.wall_coyote_timer > 0.0:
				buffer.consume(Player.BUF_JUMP)
				transition(Player.S_JUMP, {
					&"wall_normal": p.wall_coyote_normal,
					&"boosted": p.wall_coyote_from_bite,
				})
				return true
			var adjacent: int = p.get_wall_dir(int(p.input_dir))
			if adjacent != 0 and not p.is_kick_locked_toward(adjacent):
				buffer.consume(Player.BUF_JUMP)
				transition(Player.S_JUMP, {&"wall_normal": float(-adjacent), &"boosted": false})
				return true

	var dir: int = int(p.input_dir)
	if dir == 0 or p.is_kick_locked_toward(dir):
		return false

	if p.abilities.can_ledge_grab and p.velocity.y > p.stats.ledge_grab_min_vy:
		var ledge: Dictionary = p.detect_ledge(dir)
		if not ledge.is_empty():
			transition(Player.S_LEDGE_GRAB, ledge)
			return true

	if p.is_wall_on(dir):
		if p.wants_wall_bite() and p.can_wall_bite():
			buffer.clear(Player.BUF_DRILL)
			transition(Player.S_WALL_BITE, {&"wall_dir": dir})
			return true
		if p.abilities.can_wall_slide and p.velocity.y >= 0.0:
			transition(Player.S_WALL_SLIDE, {&"wall_dir": dir})
			return true
	return false


## Pick Idle or Run after touching down.
func land() -> void:
	var p: Player = player
	if p.input_dir != 0.0 or absf(p.velocity.x) > p.stats.idle_speed_threshold:
		transition(Player.S_RUN)
	else:
		transition(Player.S_IDLE)
