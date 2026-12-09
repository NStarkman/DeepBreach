extends PlayerState
## Momentum slide: 1-tile-tall collision, bursts to slide_speed then decays. Stays
## crouched (crawling) while a low ceiling blocks standing. Jump keeps the boosted vx.

var _timer: float = 0.0
var _dir: int = 1
var _elapsed: float = 0.0
var _crawling: bool = false


func enter(_previous: StringName, _data: Dictionary) -> void:
	var p: Player = player
	_dir = int(p.input_dir) if p.input_dir != 0.0 else p.facing
	p.set_facing(_dir)
	p.set_slide_shape(true)
	_timer = p.stats.slide_duration
	_elapsed = 0.0
	_crawling = false
	var carried: float = absf(p.velocity.x) if signf(p.velocity.x) == float(_dir) else 0.0
	p.velocity.x = _dir * maxf(p.stats.slide_speed, carried)
	p.visuals.set_drill_mode(PlayerVisuals.DrillMode.IDLE)
	p.dust_burst.restart()


func exit() -> void:
	player.set_slide_shape(false)


func physics_update(delta: float) -> void:
	var p: Player = player
	var buffer: InputBufferComponent = p.input_buffer
	_timer -= delta
	_elapsed += delta
	var blocked: bool = not p.can_stand()

	if not blocked and buffer.is_buffered(Player.BUF_JUMP):
		buffer.consume(Player.BUF_JUMP)
		if p.input_down and p.is_on_one_way_floor():
			p.drop_through()
			transition(Player.S_FALL)
		else:
			transition(Player.S_JUMP)
		return
	if not blocked and not p.input_down and buffer.is_buffered(Player.BUF_DASH) and p.can_drill_dash():
		buffer.consume(Player.BUF_DASH)
		transition(Player.S_DRILL_DASH)
		return

	if blocked and _timer <= 0.0 and p.input_dir != 0.0:
		_dir = int(p.input_dir)
		p.set_facing(_dir)
	var speed: float = move_toward(absf(p.velocity.x), 0.0, p.stats.slide_decel * delta)
	if blocked:
		speed = maxf(speed, p.stats.slide_crawl_speed)
	_crawling = blocked and speed <= p.stats.slide_crawl_speed + 1.0
	p.velocity.x = _dir * speed
	p.apply_gravity(delta)

	if _timer <= 0.0 and not blocked:
		land()


func post_move_update(_delta: float) -> void:
	if not player.is_on_floor():
		transition(Player.S_FALL)


func get_visual_phase() -> StringName:
	if _crawling:
		return &"crawl"
	return &"start" if _elapsed < 0.05 else &""
