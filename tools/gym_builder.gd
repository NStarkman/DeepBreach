extends Node
## Generates res://src/gym/movement_gym.tscn from the layout below.
##
## Run headless:  Godot --headless --path <project> res://tools/gym_builder.tscn
## or open tools/gym_builder.tscn in the editor and press F6.
## The result is a normal editable scene. Re-running OVERWRITES it, so either tweak
## the layout here or edit the scene by hand, not both.
##
## Coordinates are in tiles (16 px). y = 0 is the main floor surface; negative is up.

const TILE: float = 16.0
const OUTPUT_PATH: String = "res://src/gym/movement_gym.tscn"

const PLAYER_SCENE: PackedScene = preload("res://src/player/player.tscn")
const DUMMY_SCENE: PackedScene = preload("res://src/entities/test_dummy/test_dummy.tscn")
const GYM_SCRIPT: Script = preload("res://src/gym/gym.gd")
const HUD_SCRIPT: Script = preload("res://src/gym/debug_hud.gd")
const CAMERA_SCRIPT: Script = preload("res://src/camera/game_camera.gd")
const BRITTLE_SCRIPT: Script = preload("res://src/entities/brittle_block/brittle_block.gd")
const HITBOX_SCRIPT: Script = preload("res://src/components/hitbox.gd")
const HURTBOX_SCRIPT: Script = preload("res://src/components/hurtbox.gd")
const HUD_THEME: Theme = preload("res://resources/themes/debug_hud_theme.tres")

const COLOR_STONE: Color = Color(0.36, 0.38, 0.42)
const COLOR_STONE_EDGE: Color = Color(0.55, 0.58, 0.62)
const COLOR_GRATE: Color = Color(0.6, 0.36, 0.18)
const COLOR_GRATE_DARK: Color = Color(0.32, 0.2, 0.12)
const COLOR_GOOP: Color = Color(0.36, 0.12, 0.5)
const COLOR_GOOP_EDGE: Color = Color(0.75, 0.35, 1.0)
const COLOR_BRITTLE: Color = Color(0.72, 0.6, 0.38)
const COLOR_BRITTLE_CRACK: Color = Color(0.42, 0.33, 0.2)
const COLOR_HAZARD: Color = Color(0.85, 0.18, 0.14)
const COLOR_BACKGROUND: Color = Color(0.13, 0.15, 0.19)
const COLOR_GIRDER: Color = Color(0.09, 0.1, 0.13)
const COLOR_RULER: Color = Color(0.95, 0.85, 0.35)
const COLOR_LABEL: Color = Color(0.95, 0.88, 0.62)
const COLOR_HINT: Color = Color(0.7, 0.78, 0.85)
const COLOR_AMBIENT: Color = Color(0.24, 0.26, 0.33)
const COLOR_LAMP: Color = Color(1.0, 0.78, 0.45)

const BOUNDS: Rect2i = Rect2i(-6, -42, 304, 58)

enum Kind { SOLID, GOOP }

var _root: Node2D
var _geometry: Node2D
var _entities: Node2D
var _labels: Node2D
var _lamps: Node2D
var _unshaded: CanvasItemMaterial
var _light_texture: GradientTexture2D
var _counter: int = 0


func _ready() -> void:
	_build()
	var packed: PackedScene = PackedScene.new()
	var err: Error = packed.pack(_root)
	if err != OK:
		push_error("gym_builder: pack failed (%s)" % error_string(err))
	else:
		err = ResourceSaver.save(packed, OUTPUT_PATH)
		if err != OK:
			push_error("gym_builder: save failed (%s)" % error_string(err))
		else:
			print("gym_builder: wrote %s (%d nodes)" % [OUTPUT_PATH, _count_nodes(_root)])
	_root.free()
	get_tree().quit()


# =============================================================================
# Layout
# =============================================================================

func _build() -> void:
	_unshaded = CanvasItemMaterial.new()
	_unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_light_texture = _make_light_texture()

	_root = Node2D.new()
	_root.name = "MovementGym"
	_root.set_script(GYM_SCRIPT)

	var modulate: CanvasModulate = CanvasModulate.new()
	modulate.name = "Darkness"
	modulate.color = COLOR_AMBIENT
	_add(_root, modulate)

	_build_background()
	_geometry = _group("Geometry")
	_entities = _group("Entities")
	_labels = _group("Labels")
	_lamps = _group("Lamps")

	_build_boundaries_and_floor()
	_station_run_track()
	_station_slide_tunnels()
	_station_catwalk_tower()
	_station_wall_shaft()
	_station_ledge_steps()
	_station_pogo_pit()
	_station_combat_goop()

	var spawn: Marker2D = Marker2D.new()
	spawn.name = "SpawnPoint"
	spawn.position = Vector2(2.0 * TILE, -1.0)
	_add(_root, spawn)

	var player: Node2D = PLAYER_SCENE.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node2D
	player.name = "Player"
	player.position = spawn.position
	_add(_root, player)

	var camera: Camera2D = Camera2D.new()
	camera.name = "GameCamera"
	camera.set_script(CAMERA_SCRIPT)
	camera.set(&"target", player)
	camera.limit_left = int(BOUNDS.position.x * TILE)
	camera.limit_top = int(BOUNDS.position.y * TILE)
	camera.limit_right = int(BOUNDS.end.x * TILE)
	camera.limit_bottom = int(BOUNDS.end.y * TILE)
	camera.position = spawn.position
	_add(_root, camera)

	var hud: CanvasLayer = CanvasLayer.new()
	hud.name = "DebugHUD"
	hud.set_script(HUD_SCRIPT)
	hud.set(&"player", player)
	hud.set(&"hud_theme", HUD_THEME)
	_add(_root, hud)

	_root.set(&"player", player)
	_root.set(&"spawn_point", spawn)


func _build_background() -> void:
	var bg: Node2D = _group("Background")
	bg.z_index = -100
	var rect: ColorRect = _rect(bg, "Backdrop", Rect2(Vector2(BOUNDS.position) * TILE, Vector2(BOUNDS.size) * TILE), COLOR_BACKGROUND)
	rect.z_index = 0
	# Decorative scaffolding silhouettes (non-colliding) for depth.
	for x: int in range(-2, 296, 22):
		_rect(bg, "Girder", Rect2(x * TILE, -40.0 * TILE, 10.0, 40.0 * TILE), COLOR_GIRDER)
		_rect(bg, "Beam", Rect2(x * TILE - 40.0, -14.0 * TILE, 90.0, 6.0), COLOR_GIRDER)
		_rect(bg, "Beam", Rect2(x * TILE - 40.0, -28.0 * TILE, 90.0, 6.0), COLOR_GIRDER)


func _build_boundaries_and_floor() -> void:
	_block("WallLeft", -6, -42, 2, 58)
	_block("WallRight", 296, -42, 2, 58)
	_block("Ceiling", -6, -44, 304, 2)
	_block("Floor_A", -4, 0, 50, 14)          # Station 1
	_block("GapPitFloor", 46, 3, 8, 11)       # 8-tile slide-jump gap
	_block("Floor_B", 54, 0, 132, 14)         # Stations 1-5
	_block("PogoPitFloor", 186, 10, 28, 4)    # Station 6 pit
	_block("PitStepA", 214, 7, 4, 7)
	_block("PitStepB", 218, 4, 4, 10)
	_block("PitStepC", 222, 2, 4, 12)
	_block("Floor_C", 226, 0, 34, 14)         # Station 7
	_block("GoopStrip", 260, 0, 12, 14, Kind.GOOP)
	_block("Floor_D", 272, 0, 24, 14)


## 1. Run, Momentum & Jump Track.
func _station_run_track() -> void:
	_station_sign("1  RUN / MOMENTUM / JUMP", 6, -9)
	_hint("Slide-jump and watch vx turn amber (Soft Momentum)", 6, -8)
	_label("SPAWN", 0.5, -2.2, 6, COLOR_HINT)
	# Tile ruler starting at x = 6.
	_rect(_labels, "RulerStart", Rect2(6.0 * TILE, -6.0, 1.0, 6.0), COLOR_RULER, true)
	for tiles: int in [2, 4, 6, 8, 10]:
		var x: float = (6.0 + tiles) * TILE
		_rect(_labels, "RulerTick", Rect2(x, -6.0, 1.0, 6.0), COLOR_RULER, true)
		_label(str(tiles), 6.0 + tiles - 0.15, -1.1, 6, COLOR_RULER)
	# Ceiling overhangs for Ceiling Corner Correction (bottoms 5 tiles up).
	_block("Overhang", 20, -6, 3, 1)
	_block("Overhang", 27, -6, 3, 1)
	_block("Overhang", 34, -6, 2, 1)
	_block("Overhang", 40, -6, 3, 1)
	_block("Overhang", 44, -6, 3, 1)   # 1-tile slot at x = 43
	_hint("Clip a corner: it nudges you past", 26, -7.4)
	_hint("8-TILE GAP: normal jump falls short, slide-jump clears", 42, -3)
	_lamp(12, -8)
	_lamp(38, -8)


## 2. Slide Tunnels.
func _station_slide_tunnels() -> void:
	_station_sign("2  SLIDE TUNNELS", 60, -9)
	_hint("1-tile gaps: slide in, stays crouched, momentum carries out", 60, -8)
	_block("TunnelShort", 62, -4, 8, 3)
	_block("TunnelLong", 74, -4, 16, 3)
	_block("LowCeiling2Tile", 94, -5, 5, 3)
	_lamp(70, -8)
	_lamp(92, -8)


## 3. One-Way Catwalk Tower.
func _station_catwalk_tower() -> void:
	_station_sign("3  ONE-WAY CATWALK TOWER", 93, -11)
	_hint("Down+Jump drops through. Drill Dive passes through to the dummy.", 93, -10)
	_one_way("Catwalk", 106, -3, 8)
	_one_way("Catwalk", 116, -6, 8)
	_one_way("Catwalk", 106, -9, 8)
	_one_way("Catwalk", 116, -12, 8)
	_one_way("Catwalk", 109, -15, 10)
	_dummy("TowerDummy", 110, 0)
	_lamp(114, -16)


## 4. Wall Bite & Shaft.
func _station_wall_shaft() -> void:
	_station_sign("4  WALL BITE SHAFT", 121, -11)
	_hint("Drill on a wall = Bite (boosted jump). Hold toward wall = Slide.", 121, -10)
	_block("ShaftWallLeft", 132, -27, 2, 24)
	_block("ShaftWallRight", 140, -27, 2, 24)
	_block("ShaftExit", 142, -27, 8, 1)
	_hint("Single wall: kick lock", 125, -6)
	_lamp(137, -20)
	_lamp(137, -6)


## 5. Ledge Mantle Steps.
func _station_ledge_steps() -> void:
	_station_sign("5  LEDGE MANTLE STEPS", 146, -12)
	_hint("Steps of 2, 3, 4, 4, 3 tiles. Short of a 4-tile lip? Ledge Grab mantles you up.", 146, -11)
	_block("Step2", 152, -2, 4, 2)
	_block("Step3", 156, -5, 4, 5)
	_block("Step4a", 160, -9, 4, 9)
	_block("Step4b", 164, -13, 4, 13)
	_block("Step3b", 168, -16, 3, 16)
	_lamp(162, -16)


## 6. Drill Dive Pogo Pit.
func _station_pogo_pit() -> void:
	_station_sign("6  DRILL DIVE POGO PIT", 188, -9)
	_hint("Air + Down + Drill. Chain bounces across; each bounce resets air dash.", 186, -8)
	for i: int in 4:
		_brittle("Crust", 186 + i, 0, 1, 1)
	for spec: Vector2 in [Vector2(191, -1), Vector2(197, -3), Vector2(203, -2), Vector2(209, -4)]:
		_dummy("PogoTarget", spec.x, spec.y, {&"suspended": true, &"invincible": true})
	_hazard("PitSpikes", 192, 10, 16)
	_dummy("PitDummy", 189, 10)
	_dummy("PitDummy", 211, 10)
	_lamp(197, -7)
	_lamp(212, 4)


## 7. Combat & Goop Strip.
func _station_combat_goop() -> void:
	_station_sign("7  COMBAT & GOOP STRIP", 228, -9)
	_hint("Armored dummy: pickaxe clinks, Drill Thrust shreds", 228, -8)
	_dummy("ArmoredDummy", 232, 0, {&"armored": true})
	_dummy("Dummy", 238, 0)
	for col: int in 2:
		for row: int in 3:
			_brittle("BrittleWall", 244 + col, -1 - row, 1, 1)
	_hint("Brittle: thrust or dive", 242, -5)
	_hint("GOOP: slows walking, dash ignores it, dive bounces higher", 256, -6)
	_dummy("GoopNode", 266, -4, {&"suspended": true, &"invincible": true, &"goop_node": true})
	_hazard("Spikes", 280, 0, 3)
	_hint("Spikes: test Hurt", 279, -2)
	_dummy("EndDummy", 288, 0)
	_lamp(236, -7)
	_lamp(266, -7)
	_lamp(286, -7)


# =============================================================================
# Builders
# =============================================================================

func _block(block_name: String, tx: float, ty: float, tw: float, th: float, kind: Kind = Kind.SOLID) -> StaticBody2D:
	var rect: Rect2 = Rect2(tx * TILE, ty * TILE, tw * TILE, th * TILE)
	var body: StaticBody2D = StaticBody2D.new()
	body.name = _unique(block_name)
	body.position = rect.position
	body.collision_layer = PhysicsLayers.bit(PhysicsLayers.GOOP if kind == Kind.GOOP else PhysicsLayers.WORLD_SOLID)
	body.collision_mask = 0
	_add(_geometry, body)
	var shape: CollisionShape2D = CollisionShape2D.new()
	shape.name = "Shape"
	var rect_shape: RectangleShape2D = RectangleShape2D.new()
	rect_shape.size = rect.size
	shape.shape = rect_shape
	shape.position = rect.size * 0.5
	_add(body, shape)
	var fill: Color = COLOR_GOOP if kind == Kind.GOOP else COLOR_STONE
	var edge: Color = COLOR_GOOP_EDGE if kind == Kind.GOOP else COLOR_STONE_EDGE
	_rect(body, "Fill", Rect2(Vector2.ZERO, rect.size), fill)
	_rect(body, "Edge", Rect2(Vector2.ZERO, Vector2(rect.size.x, 2.0)), edge, kind == Kind.GOOP)
	return body


func _one_way(platform_name: String, tx: float, ty: float, tw: float) -> void:
	var width: float = tw * TILE
	var body: StaticBody2D = StaticBody2D.new()
	body.name = _unique(platform_name)
	body.position = Vector2(tx * TILE, ty * TILE)
	body.collision_layer = PhysicsLayers.bit(PhysicsLayers.ONE_WAY)
	body.collision_mask = 0
	_add(_geometry, body)
	var shape: CollisionShape2D = CollisionShape2D.new()
	shape.name = "Shape"
	var rect_shape: RectangleShape2D = RectangleShape2D.new()
	rect_shape.size = Vector2(width, 6.0)
	shape.shape = rect_shape
	shape.position = Vector2(width * 0.5, 3.0)
	shape.one_way_collision = true
	_add(body, shape)
	_rect(body, "Grate", Rect2(0.0, 0.0, width, 4.0), COLOR_GRATE)
	var strut_x: float = 2.0
	while strut_x < width:
		_rect(body, "Strut", Rect2(strut_x, 1.0, 1.0, 3.0), COLOR_GRATE_DARK)
		strut_x += 4.0


func _brittle(block_name: String, tx: float, ty: float, tw: float, th: float) -> void:
	var size: Vector2 = Vector2(tw * TILE, th * TILE)
	var body: StaticBody2D = StaticBody2D.new()
	body.name = _unique(block_name)
	body.position = Vector2(tx * TILE, ty * TILE)
	body.collision_layer = PhysicsLayers.bit(PhysicsLayers.BRITTLE)
	body.collision_mask = 0
	body.set_script(BRITTLE_SCRIPT)
	_add(_geometry, body)

	var shape: CollisionShape2D = CollisionShape2D.new()
	shape.name = "Shape"
	var rect_shape: RectangleShape2D = RectangleShape2D.new()
	rect_shape.size = size
	shape.shape = rect_shape
	shape.position = size * 0.5
	_add(body, shape)

	var visual: ColorRect = _rect(body, "Visual", Rect2(Vector2.ZERO, size), COLOR_BRITTLE)
	_rect(visual, "Crack", Rect2(3.0, 4.0, size.x - 7.0, 1.0), COLOR_BRITTLE_CRACK)
	_rect(visual, "Crack", Rect2(size.x * 0.5, 4.0, 1.0, size.y - 8.0), COLOR_BRITTLE_CRACK)
	_rect(visual, "Crack", Rect2(4.0, size.y - 5.0, size.x * 0.4, 1.0), COLOR_BRITTLE_CRACK)

	var hurtbox: Area2D = Area2D.new()
	hurtbox.name = "Hurtbox"
	hurtbox.collision_layer = PhysicsLayers.bit(PhysicsLayers.HURTBOXES)
	hurtbox.collision_mask = 0
	hurtbox.set_script(HURTBOX_SCRIPT)
	var tags: Array[StringName] = [&"brittle"]
	hurtbox.set(&"team", &"world")
	hurtbox.set(&"surface_kind", &"brittle")
	hurtbox.set(&"auto_apply_damage", false)
	hurtbox.set(&"required_tags", tags)
	_add(body, hurtbox)
	var hurt_shape: CollisionShape2D = CollisionShape2D.new()
	hurt_shape.name = "Shape"
	var hurt_rect: RectangleShape2D = RectangleShape2D.new()
	hurt_rect.size = size + Vector2(4.0, 4.0)
	hurt_shape.shape = hurt_rect
	hurt_shape.position = size * 0.5
	_add(hurtbox, hurt_shape)

	body.set(&"collision", shape)
	body.set(&"visual", visual)
	body.set(&"hurtbox", hurtbox)


func _hazard(hazard_name: String, tx: float, ty: float, tw: float) -> void:
	var width: float = tw * TILE
	var area: Area2D = Area2D.new()
	area.name = _unique(hazard_name)
	area.position = Vector2(tx * TILE, ty * TILE)
	area.collision_layer = PhysicsLayers.bit(PhysicsLayers.HITBOXES)
	area.collision_mask = PhysicsLayers.bit(PhysicsLayers.HURTBOXES)
	area.set_script(HITBOX_SCRIPT)
	area.set(&"team", &"hazard")
	area.set(&"active_on_start", true)
	area.set(&"damage", 1.0)
	area.set(&"rehit_interval", 0.6)
	_add(_entities, area)
	var shape: CollisionShape2D = CollisionShape2D.new()
	shape.name = "Shape"
	var rect_shape: RectangleShape2D = RectangleShape2D.new()
	rect_shape.size = Vector2(width - 2.0, 6.0)
	shape.shape = rect_shape
	shape.position = Vector2(width * 0.5, -3.0)
	_add(area, shape)
	var spikes: Polygon2D = Polygon2D.new()
	spikes.name = "Spikes"
	spikes.color = COLOR_HAZARD
	spikes.material = _unshaded
	var points: PackedVector2Array = PackedVector2Array()
	points.append(Vector2(0.0, 0.0))
	var x: float = 0.0
	while x < width:
		points.append(Vector2(x + 2.0, -7.0))
		points.append(Vector2(minf(x + 4.0, width), 0.0))
		x += 4.0
	spikes.polygon = points
	_add(area, spikes)


func _dummy(dummy_name: String, tx: float, ty: float, props: Dictionary = {}) -> void:
	var dummy: Node2D = DUMMY_SCENE.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node2D
	dummy.name = _unique(dummy_name)
	dummy.position = Vector2((tx + 0.5) * TILE, ty * TILE)
	for key: StringName in props:
		dummy.set(key, props[key])
	_add(_entities, dummy)


func _station_sign(text: String, tx: float, ty: float) -> void:
	_label(text, tx, ty, 8, COLOR_LABEL)


func _hint(text: String, tx: float, ty: float) -> void:
	_label(text, tx, ty, 6, COLOR_HINT)


func _label(text: String, tx: float, ty: float, font_size: int, color: Color) -> void:
	var label: Label = Label.new()
	label.name = _unique("Label")
	label.text = text
	label.position = Vector2(tx * TILE, ty * TILE)
	label.material = _unshaded
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_color_override(&"font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override(&"outline_size", 2)
	_add(_labels, label)


func _lamp(tx: float, ty: float) -> void:
	var light: PointLight2D = PointLight2D.new()
	light.name = _unique("Lamp")
	light.position = Vector2(tx * TILE, ty * TILE)
	light.texture = _light_texture
	light.texture_scale = 2.4
	light.energy = 0.75
	light.color = COLOR_LAMP
	_add(_lamps, light)
	var housing: ColorRect = _rect(light, "Housing", Rect2(-3.0, -2.0, 6.0, 3.0), COLOR_LAMP, true)
	housing.z_index = 5


func _rect(parent: Node, rect_name: String, rect: Rect2, color: Color, unshaded: bool = false) -> ColorRect:
	var node: ColorRect = ColorRect.new()
	node.name = _unique(rect_name)
	node.position = rect.position
	node.size = rect.size
	node.color = color
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if unshaded:
		node.material = _unshaded
	_add(parent, node)
	return node


func _group(group_name: String) -> Node2D:
	var node: Node2D = Node2D.new()
	node.name = group_name
	_add(_root, node)
	return node


func _add(parent: Node, child: Node) -> void:
	parent.add_child(child)
	child.owner = _root


func _unique(base: String) -> String:
	_counter += 1
	return "%s_%d" % [base, _counter]


func _make_light_texture() -> GradientTexture2D:
	var gradient: Gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128
	texture.height = 128
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


func _count_nodes(node: Node) -> int:
	var total: int = 1
	for child: Node in node.get_children():
		total += _count_nodes(child)
	return total
