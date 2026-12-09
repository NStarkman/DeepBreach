extends Node
## Sprite Forge: renders the miner's whole animation set from MinerAnims pose data.
##
## Run headless from the project folder:
##   godot --headless --path . res://tools/sprite_forge/miner_forge.tscn
## then let Godot import the new PNGs (open the editor, or run with --import).
##
## Writes to res://assets/sprites/player/:
##   miner_sheet.png    colour sheet: 64x64 frames (feet at (32, 48)), animations packed left
##                      to right in rows of COLS frames, never split across rows
##   miner_mask.png     same layout. R = drill bit (heat glow), G = emissive (lamp, laser)
##   miner_frames.tres  SpriteFrames into miner_sheet.png (fps, loop, frame durations)
##   miner_anchors.tres MinerAnchors: per-frame lamp + spark points
##   slash_sheet.png / slash_frames.tres  laser pickaxe crescent
## and a labelled 3x preview to docs/art/miner_sheet_preview.png.
##
## Everything is regenerated from code, so any tweak re-renders all frames consistently.
## Hand-polish in an editor only once the rig and poses are final.

const OUT_DIR: String = "res://assets/sprites/player/"
const DOC_DIR: String = "res://docs/art/"
const COLS: int = 16
## Frames per row in the labelled previews (the longest animation).
const PREVIEW_COLS: int = 12
const SLASH_FRAME: Vector2i = Vector2i(32, 40)
## Slash pivot in slash-frame pixels (pixel corner); matches Visuals/SlashPivot.
const SLASH_PIVOT: Vector2i = Vector2i(4, 20)

## Optional: also dump an enlarged contact sheet here for look-dev (empty = skip).
@export var scratch_preview_path: String = ""


func _ready() -> void:
	var anims: Array[Dictionary] = MinerAnims.build()
	var rig: MinerRig = MinerRig.new()
	var frame: Vector2i = MinerRig.FRAME
	var cells: Array[Array] = _layout(anims)
	var last: Array = cells[cells.size() - 1]
	var sheet_rows: int = (last[0] as Vector2i).y + 1
	var sheet: Image = Image.create_empty(frame.x * COLS, frame.y * sheet_rows, false, Image.FORMAT_RGBA8)
	var mask: Image = Image.create_empty(sheet.get_width(), sheet.get_height(), false, Image.FORMAT_RGBA8)
	var anchors: MinerAnchors = MinerAnchors.new()
	var rows: Array[Array] = []

	for row: int in anims.size():
		var anim: Dictionary = anims[row]
		var frames: Array = anim[&"frames"]
		var lamp: PackedVector2Array = PackedVector2Array()
		var spark: PackedVector2Array = PackedVector2Array()
		var row_images: Array[Image] = []
		for col: int in frames.size():
			var pose: Dictionary = frames[col]
			var result: Dictionary = rig.render(pose)
			var color: Image = result[&"color"]
			var dest: Vector2i = (cells[row][col] as Vector2i) * frame
			sheet.blit_rect(color, Rect2i(Vector2i.ZERO, frame), dest)
			mask.blit_rect(result[&"mask"], Rect2i(Vector2i.ZERO, frame), dest)
			row_images.append(color)
			var a: Dictionary = result[&"anchors"]
			lamp.append(a[&"lamp"])
			spark.append(_spark_point(anim[&"name"], a))
		anchors.lamp[anim[&"name"]] = lamp
		anchors.spark[anim[&"name"]] = spark
		rows.append(row_images)

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOC_DIR))
	_check(sheet.save_png(OUT_DIR + "miner_sheet.png"), "miner_sheet.png")
	_check(mask.save_png(OUT_DIR + "miner_mask.png"), "miner_mask.png")
	_check(ResourceSaver.save(anchors, OUT_DIR + "miner_anchors.tres"), "miner_anchors.tres")
	_write_sprite_frames(anims, cells, OUT_DIR + "miner_frames.tres", OUT_DIR + "miner_sheet.png", frame)
	_build_slash()
	_write_preview(anims, rows)
	_write_design_sheet(anims, rows)
	print("Sprite Forge: %d animations, %d frames." % [anims.size(), _count(anims)])
	get_tree().quit()


## Sheet cell of every frame: animations fill rows left to right and start a new row when
## they don't fit in what is left of the current one.
func _layout(anims: Array[Dictionary]) -> Array[Array]:
	var out: Array[Array] = []
	var col: int = 0
	var row: int = 0
	for anim: Dictionary in anims:
		var n: int = (anim[&"frames"] as Array).size()
		assert(n <= COLS, "Animation %s has more than %d frames" % [anim[&"name"], COLS])
		if col + n > COLS:
			col = 0
			row += 1
		var anim_cells: Array[Vector2i] = []
		for i: int in n:
			anim_cells.append(Vector2i(col + i, row))
		col += n
		out.append(anim_cells)
	return out


## Per-phase variants (run slashes _p1 to _p7) are left out of the labelled previews.
static func is_preview_variant(anim_name: StringName) -> bool:
	var s: String = anim_name
	return s.begins_with("run_slash_") and not s.ends_with("_p0")


func _spark_point(anim_name: StringName, a: Dictionary) -> Vector2:
	if anim_name == &"wall_slide" or anim_name == &"wall_slash":
		# The trailing boot scraping the wall (wall at x = -7 in sprite space).
		return Vector2(-7.0, -6.0)
	return a[&"tip"]


func _count(anims: Array[Dictionary]) -> int:
	var n: int = 0
	for anim: Dictionary in anims:
		n += (anim[&"frames"] as Array).size()
	return n


func _check(err: Error, what: String) -> void:
	if err != OK:
		push_error("Sprite Forge: failed to write %s (%s)" % [what, error_string(err)])


## SpriteFrames is written as text so it can reference the PNG before Godot imports it.
func _write_sprite_frames(anims: Array[Dictionary], cells: Array[Array], path: String,
		texture_path: String, frame: Vector2i) -> void:
	var subs: PackedStringArray = PackedStringArray()
	var anim_blocks: PackedStringArray = PackedStringArray()
	var next_id: int = 0
	for row: int in anims.size():
		var anim: Dictionary = anims[row]
		var frames: Array = anim[&"frames"]
		var durations: Array = anim[&"durations"]
		var frame_blocks: PackedStringArray = PackedStringArray()
		for col: int in frames.size():
			var id: String = "Atlas_%d" % next_id
			next_id += 1
			var at: Vector2i = (cells[row][col] as Vector2i) * frame
			subs.append('[sub_resource type="AtlasTexture" id="%s"]\natlas = ExtResource("1_sheet")\nregion = Rect2(%d, %d, %d, %d)\nfilter_clip = true\n'
				% [id, at.x, at.y, frame.x, frame.y])
			var duration: float = durations[col] if col < durations.size() else 1.0
			frame_blocks.append('{\n"duration": %s,\n"texture": SubResource("%s")\n}' % [_num(duration), id])
		anim_blocks.append('{\n"frames": [%s],\n"loop": %s,\n"name": &"%s",\n"speed": %s\n}'
			% [", ".join(frame_blocks), "true" if anim[&"loop"] else "false", anim[&"name"], _num(anim[&"fps"])])
	var text: String = '[gd_resource type="SpriteFrames" format=3]\n\n'
	text += '[ext_resource type="Texture2D" path="%s" id="1_sheet"]\n\n' % texture_path
	text += "\n".join(subs)
	text += '\n[resource]\nanimations = [%s]\n' % ", ".join(anim_blocks)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Sprite Forge: cannot write %s" % path)
		return
	file.store_string(text)
	file.close()


func _num(v: float) -> String:
	var s: String = str(snappedf(v, 0.001))
	return s if s.contains(".") else s + ".0"


# =============================================================================
# Laser pickaxe crescent
# =============================================================================

## Sweep frames: outer radius, middle thickness, visible angle window (degrees, 0 = ahead,
## -90 = up), style (0 bright, 1 cooling, 2 half dither, 3 sparse dither) and relative
## duration. The arc draws in top to bottom with the blade, flares, then trails off from
## where it started. Plays out on its own; the hitbox is only live for the first ~0.1 s.
const SWEEP: Array[Dictionary] = [
	{&"r": 15.5, &"t": 2.6, &"a": Vector2(-90, 12), &"style": 0, &"dur": 1.0},
	{&"r": 16.0, &"t": 3.2, &"a": Vector2(-90, 90), &"style": 0, &"dur": 1.0},
	{&"r": 16.6, &"t": 3.0, &"a": Vector2(-90, 90), &"style": 1, &"dur": 1.25},
	{&"r": 17.3, &"t": 2.6, &"a": Vector2(-52, 90), &"style": 1, &"dur": 1.25},
	{&"r": 18.0, &"t": 2.2, &"a": Vector2(-18, 90), &"style": 2, &"dur": 1.25},
	{&"r": 18.6, &"t": 1.8, &"a": Vector2(12, 90), &"style": 3, &"dur": 1.0},
]
const SLASH_FPS: float = 30.0


func _build_slash() -> void:
	var cyan: PackedColorArray = PixelCanvas.RAMPS[PixelCanvas.Mat.CYAN]
	var count: int = SWEEP.size()
	var sheet: Image = Image.create_empty(SLASH_FRAME.x * count, SLASH_FRAME.y, false, Image.FORMAT_RGBA8)
	var durations: Array[float] = []
	for k: int in count:
		var f: Dictionary = SWEEP[k]
		var outer_r: float = f[&"r"]
		var inner_c: Vector2 = Vector2(-5.0, 0.0)
		# Inner circle offset back from the pivot: thickest ahead, tapering to the tips.
		var inner_r: float = outer_r + 5.0 - float(f[&"t"])
		var window: Vector2 = f[&"a"]
		var style: int = f[&"style"]
		durations.append(f[&"dur"])
		for y: int in SLASH_FRAME.y:
			for x: int in SLASH_FRAME.x:
				var p: Vector2 = Vector2(x + 0.5, y + 0.5) - Vector2(SLASH_PIVOT)
				if p.x < 1.0:
					continue
				var d_out: float = outer_r - p.length()
				if d_out < 0.0 or p.distance_to(inner_c) < inner_r:
					continue
				var ang: float = rad_to_deg(p.angle())
				if ang < window.x or ang > window.y:
					continue
				# The receding end of the trail breaks up first.
				var tail: bool = window.x > -90.0 and ang < window.x + 14.0
				var c: Color
				match style:
					0:
						c = cyan[3] if d_out < 1.0 else (cyan[2] if d_out < 2.2 else cyan[1])
						# Blade head on the drawing-in frame: a hot bright leading edge.
						if window.y < 90.0 and ang > window.y - 16.0 and d_out < 2.2:
							c = cyan[3]
					1:
						c = cyan[2] if d_out < 1.0 else cyan[1]
					2:
						if (x + y) % 2 == 1:
							continue
						c = cyan[1] if d_out >= 1.0 else cyan[2]
					_:
						if (x + y) % 3 != 0:
							continue
						c = cyan[1]
				if tail and style < 2 and (x + y) % 2 == 1:
					continue
				sheet.set_pixel(k * SLASH_FRAME.x + x, y, c)
	_check(sheet.save_png(OUT_DIR + "slash_sheet.png"), "slash_sheet.png")
	var frames: Array[Dictionary] = []
	var cells: Array[Vector2i] = []
	for k: int in count:
		frames.append({})
		cells.append(Vector2i(k, 0))
	var anims: Array[Dictionary] = [{&"name": &"slash", &"fps": SLASH_FPS, &"loop": false,
		&"frames": frames, &"durations": durations}]
	_write_sprite_frames(anims, [cells], OUT_DIR + "slash_frames.tres", OUT_DIR + "slash_sheet.png", SLASH_FRAME)


# =============================================================================
# Preview
# =============================================================================

func _write_preview(all_anims: Array[Dictionary], all_rows: Array[Array]) -> void:
	var anims: Array[Dictionary] = []
	var rows: Array[Array] = []
	for r: int in all_anims.size():
		if not is_preview_variant(all_anims[r][&"name"]):
			anims.append(all_anims[r])
			rows.append(all_rows[r])
	var scale: int = 3
	var crop: Rect2i = Rect2i(4, 8, 56, 48)
	var label_w: int = 30 * 4
	var cell: Vector2i = crop.size * scale
	var out: Image = Image.create_empty(label_w + cell.x * PREVIEW_COLS, cell.y * rows.size(), false, Image.FORMAT_RGBA8)
	out.fill(ForgePreview.BG)
	for r: int in rows.size():
		var images: Array[Image] = []
		images.assign(rows[r])
		var strip: Image = ForgePreview.contact_sheet(images, PREVIEW_COLS, scale, Vector2i(MinerRig.ORIGIN), crop)
		out.blit_rect(strip, Rect2i(Vector2i.ZERO, strip.get_size()), Vector2i(label_w, r * cell.y))
		PixelFont.draw_text(out, String(anims[r][&"name"]).to_upper(), Vector2i(6, r * cell.y + cell.y / 2 - 6),
			Color("c9d2e3"), 2)
	_check(out.save_png(DOC_DIR + "miner_sheet_preview.png"), "miner_sheet_preview.png")
	if scratch_preview_path != "":
		out.save_png(scratch_preview_path)
		# Zoomed chunks of 4 animations for close review.
		var chunk: int = 0
		for start: int in range(0, rows.size(), 4):
			var flat: Array[Image] = []
			for r: int in range(start, mini(start + 4, rows.size())):
				var row_imgs: Array = rows[r]
				for c: int in PREVIEW_COLS:
					flat.append(row_imgs[c] if c < row_imgs.size() else Image.create_empty(64, 64, false, Image.FORMAT_RGBA8))
			var z: Image = ForgePreview.contact_sheet(flat, PREVIEW_COLS, 5, Vector2i(MinerRig.ORIGIN), Rect2i(6, 12, 52, 42))
			z.save_png(scratch_preview_path.replace(".png", "_z%d.png" % chunk))
			chunk += 1


# =============================================================================
# Design reference sheet
# =============================================================================

const SHEET_BG: Color = Color("141821")
const SHEET_GRID: Color = Color("1f2532")
const SHEET_TEXT: Color = Color("c9d2e3")
const SHEET_DIM: Color = Color("7d879b")


func _write_design_sheet(anims: Array[Dictionary], rows: Array[Array]) -> void:
	var by_name: Dictionary = {}
	for r: int in anims.size():
		by_name[anims[r][&"name"]] = rows[r]
	var out: Image = Image.create_empty(1280, 860, false, Image.FORMAT_RGBA8)
	out.fill(SHEET_BG)
	PixelFont.draw_text(out, "DEEP BREACH - MINER PIXEL SPEC", Vector2i(24, 20), SHEET_TEXT, 4)
	PixelFont.draw_text(out, "28 PX TALL (3.5 HEADS) IN 64X64 FRAMES, FEET AT (32,48). GAME VIEW 480X270 AT 3X.",
		Vector2i(24, 50), SHEET_DIM, 2)

	# Hero idle at 10x over a tile grid (one 16 px tile = 160 px here).
	var hero_pos: Vector2i = Vector2i(24, 80)
	var hero_crop: Rect2i = Rect2i(14, 16, 36, 33)
	var hero_scale: int = 10
	var hero_size: Vector2i = hero_crop.size * hero_scale
	for gx: int in range(0, hero_size.x + 1, 16 * hero_scale / 4):
		out.fill_rect(Rect2i(hero_pos.x + gx, hero_pos.y, 1, hero_size.y), SHEET_GRID)
	for gy: int in range(0, hero_size.y + 1, 16 * hero_scale / 4):
		out.fill_rect(Rect2i(hero_pos.x, hero_pos.y + gy, hero_size.x, 1), SHEET_GRID)
	_blit_scaled(out, (by_name[&"idle"] as Array)[0], hero_crop, hero_pos, hero_scale)
	PixelFont.draw_text(out, "GRID: 4 PX", Vector2i(hero_pos.x, hero_pos.y + hero_size.y + 8), SHEET_DIM, 2)

	# Game-scale previews next to a 16 px tile.
	var gx0: int = 420
	PixelFont.draw_text(out, "IN GAME (3X)", Vector2i(gx0, 80), SHEET_TEXT, 2)
	out.fill_rect(Rect2i(gx0, 100 + 33 * 3 - 48, 48, 48), SHEET_GRID)
	_blit_scaled(out, (by_name[&"idle"] as Array)[0], hero_crop, Vector2i(gx0 + 56, 100), 3)
	_blit_scaled(out, (by_name[&"run"] as Array)[0], hero_crop, Vector2i(gx0 + 170, 100), 3)
	_blit_scaled(out, (by_name[&"thrust"] as Array)[0], Rect2i(14, 16, 44, 33), Vector2i(gx0 + 284, 100), 3)
	PixelFont.draw_text(out, "1X", Vector2i(gx0 + 440, 80), SHEET_TEXT, 2)
	_blit_scaled(out, (by_name[&"idle"] as Array)[0], hero_crop, Vector2i(gx0 + 440, 130), 1)
	out.fill_rect(Rect2i(gx0 + 480, 147, 16, 16), SHEET_GRID)

	# Key poses.
	var poses: Array = [
		["RUN", &"run", 4], ["DRILL DASH", &"dash", 0], ["WALL BITE", &"bite", 0], ["DRILL DIVE", &"dive", 0],
		["PICKAXE", &"slash_side", 0], ["WALL SLIDE", &"wall_slide", 0], ["LEDGE HOOK", &"ledge", 0],
		["SLIDE", &"slide", 0],
	]
	var crop: Rect2i = Rect2i(4, 8, 56, 46)
	for i: int in poses.size():
		var entry: Array = poses[i]
		var at: Vector2i = Vector2i(gx0 + (i % 4) * 205, 230 + (i / 4) * 175)
		PixelFont.draw_text(out, entry[0], at, SHEET_TEXT, 2)
		_blit_scaled(out, (by_name[entry[1]] as Array)[entry[2]], crop, at + Vector2i(0, 14), 3)

	# Palette.
	var names: Array = [
		["ARMOUR ORANGE", PixelCanvas.Mat.ORANGE], ["SUIT", PixelCanvas.Mat.SUIT],
		["LEATHER", PixelCanvas.Mat.LEATHER], ["METAL / DRILL", PixelCanvas.Mat.METAL],
		["CYAN GLOW", PixelCanvas.Mat.CYAN], ["LAMP", PixelCanvas.Mat.LAMP],
		["SKIN", PixelCanvas.Mat.SKIN], ["THRUSTER", PixelCanvas.Mat.FLAME],
		["MED GREEN", PixelCanvas.Mat.GREEN], ["OUTLINE", PixelCanvas.Mat.OUTLINE],
	]
	var py: int = 470
	PixelFont.draw_text(out, "PALETTE (DARK TO LIGHT, HUE-SHIFTED)", Vector2i(24, py - 22), SHEET_TEXT, 2)
	for entry: Array in names:
		var ramp: PackedColorArray = PixelCanvas.RAMPS[entry[1]]
		PixelFont.draw_text(out, entry[0], Vector2i(24, py + 8), SHEET_DIM, 2)
		for k: int in ramp.size():
			out.fill_rect(Rect2i(200 + k * 30, py, 26, 26), ramp[k])
		py += 34

	var notes: PackedStringArray = [
		"SILHOUETTE: LAMP HELMET, BACKPACK, FOREARM DRILL.",
		"ORANGE IS ARMOUR ACCENT, DARK SUIT BETWEEN PLATES.",
		"DRILL ON THE NEAR ARM, LASER PICK IN THE FAR HAND.",
		"LIGHT FROM TOP-FRONT. 1 PX OUTLINE, WARM ON LIT EDGES.",
		"EMISSIVE: LAMP, FILTERS, CHEST LIGHT, LASER, HOT BIT.",
		"NO ROTATION OR SCALING IN ENGINE: EVERY POSE IS DRAWN.",
		"SOURCE: TOOLS/SPRITE_FORGE (RE-RENDER AFTER EDITS).",
	]
	for i: int in notes.size():
		PixelFont.draw_text(out, notes[i], Vector2i(560, 600 + i * 26), SHEET_TEXT, 2)
	_check(out.save_png(DOC_DIR + "miner_design_sheet.png"), "miner_design_sheet.png")


func _blit_scaled(dst: Image, src: Image, src_rect: Rect2i, at: Vector2i, scale: int) -> void:
	for y: int in src_rect.size.y:
		for x: int in src_rect.size.x:
			var c: Color = src.get_pixel(src_rect.position.x + x, src_rect.position.y + y)
			if c.a > 0.0:
				dst.fill_rect(Rect2i(at.x + x * scale, at.y + y * scale, scale, scale), c)
