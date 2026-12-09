extends PlayerState
## Ledge Grab: brief snap and auto-mantle onto a ledge (~ledge_mantle_time) without
## killing flow. Speed-gated in try_air_actions (vy > ledge_grab_min_vy), so fast wall
## jumps never get caught. Jump cancels upward, Down drops.

var _start: Vector2 = Vector2.ZERO
var _target: Vector2 = Vector2.ZERO
var _progress: float = 0.0
var _dir: int = 1


func enter(_previous: StringName, data: Dictionary) -> void:
	var p: Player = player
	_target = data[&"target"]
	_dir = data[&"dir"]
	_start = p.global_position
	_progress = 0.0
	p.velocity = Vector2.ZERO
	p.set_facing(_dir)
	p.visuals.set_drill_mode(PlayerVisuals.DrillMode.IDLE)


func physics_update(delta: float) -> void:
	var p: Player = player
	if p.input_buffer.is_buffered(Player.BUF_JUMP):
		p.input_buffer.consume(Player.BUF_JUMP)
		transition(Player.S_JUMP)
		return
	if p.input_down:
		transition(Player.S_FALL)
		return

	_progress = minf(_progress + delta / maxf(p.stats.ledge_mantle_time, 0.001), 1.0)
	var rise_portion: float = clampf(p.stats.ledge_mantle_rise_portion, 0.05, 0.95)
	var rise_t: float = clampf(_progress / rise_portion, 0.0, 1.0)
	var over_t: float = clampf((_progress - rise_portion) / (1.0 - rise_portion), 0.0, 1.0)
	p.global_position = Vector2(lerpf(_start.x, _target.x, over_t), lerpf(_start.y, _target.y, rise_t))
	p.velocity = Vector2.ZERO
	if _progress >= 1.0:
		land()


func get_visual_progress() -> float:
	return _progress
