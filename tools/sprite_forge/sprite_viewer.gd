extends Node2D
## Art review scene: plays every miner animation side by side at game zoom (the project
## stretch already scales the 480x270 view 3x),
## with names, frame counts and fps, over a dark cave backdrop with a 16 px tile row.
## Run it from the editor (F6) after re-rendering with miner_forge.tscn.
## Space: pause/resume. Left/Right: step frames while paused. L: toggle cave lighting.

const FRAMES: SpriteFrames = preload("res://assets/sprites/player/miner_frames.tres")
const CELL: Vector2i = Vector2i(60, 52)
const COLS: int = 8

var _sprites: Array[AnimatedSprite2D] = []
var _paused: bool = false
var _modulate: CanvasModulate


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("141821"))
	_modulate = CanvasModulate.new()
	_modulate.color = Color(1, 1, 1)
	add_child(_modulate)
	var names: PackedStringArray = PackedStringArray()
	for anim: StringName in FRAMES.get_animation_names():
		var s: String = anim
		# Run slashes come in 8 start phases; showing _p0 is enough.
		if not (s.begins_with("run_slash_") and not s.ends_with("_p0")):
			names.append(s)
	var root: Node2D = Node2D.new()
	add_child(root)
	for i: int in names.size():
		var anim: StringName = names[i]
		var cell: Vector2 = Vector2((i % COLS) * CELL.x + CELL.x / 2.0, (i / COLS) * CELL.y + 36)
		var floor_line: ColorRect = ColorRect.new()
		floor_line.color = Color("2a3142")
		floor_line.position = cell + Vector2(-24, 0)
		floor_line.size = Vector2(48, 1)
		root.add_child(floor_line)
		var sprite: AnimatedSprite2D = AnimatedSprite2D.new()
		sprite.sprite_frames = FRAMES
		sprite.offset = Vector2(0, -16)
		sprite.position = cell
		sprite.play(anim)
		# One-shot animations replay after a short hold so they can be reviewed.
		sprite.animation_finished.connect(_replay.bind(sprite))
		root.add_child(sprite)
		_sprites.append(sprite)
		var label: Label = Label.new()
		label.text = "%s
%d f  %d fps" % [anim, FRAMES.get_frame_count(anim), int(FRAMES.get_animation_speed(anim))]
		label.add_theme_font_size_override(&"font_size", 5)
		label.add_theme_constant_override(&"line_spacing", -2)
		label.modulate = Color("9aa4b8")
		label.position = cell + Vector2(-28, 1)
		add_child(label)


func _replay(sprite: AnimatedSprite2D) -> void:
	await get_tree().create_timer(0.5).timeout
	if not _paused:
		sprite.play(sprite.animation)
		sprite.frame = 0


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_SPACE:
			_paused = not _paused
			for s: AnimatedSprite2D in _sprites:
				if _paused:
					s.pause()
				else:
					s.play()
		KEY_RIGHT, KEY_LEFT:
			if _paused:
				var step: int = 1 if key.physical_keycode == KEY_RIGHT else -1
				for s: AnimatedSprite2D in _sprites:
					var count: int = FRAMES.get_frame_count(s.animation)
					s.frame = posmod(s.frame + step, count)
		KEY_L:
			_modulate.color = Color(1, 1, 1) if _modulate.color.r < 0.9 else Color(0.45, 0.48, 0.58)
