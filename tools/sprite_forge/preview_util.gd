class_name ForgePreview
extends RefCounted
## Builds enlarged contact sheets of forge output for review (not used in game).

const BG: Color = Color("1a1e28")
const BG_ALT: Color = Color("222736")
const FLOOR: Color = Color("3a4152")


## Lays [param frames] out in rows of [param cols], scaled by [param scale], on a dark
## checker so silhouettes and outlines can be judged.
static func contact_sheet(frames: Array[Image], cols: int, scale: int, origin: Vector2i,
		crop: Rect2i = Rect2i()) -> Image:
	if frames.is_empty():
		return Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	var region: Rect2i = crop if crop.size != Vector2i.ZERO else Rect2i(Vector2i.ZERO, frames[0].get_size())
	var rows: int = ceili(float(frames.size()) / cols)
	var cell: Vector2i = region.size * scale
	var out: Image = Image.create_empty(cell.x * cols, cell.y * rows, false, Image.FORMAT_RGBA8)
	out.fill(BG)
	for i: int in frames.size():
		var cx: int = (i % cols) * cell.x
		var cy: int = (i / cols) * cell.y
		var bg: Color = BG if (i + i / cols) % 2 == 0 else BG_ALT
		out.fill_rect(Rect2i(cx, cy, cell.x, cell.y), bg)
		var floor_y: int = cy + (origin.y - region.position.y) * scale
		out.fill_rect(Rect2i(cx, floor_y, cell.x, maxi(scale / 2, 1)), FLOOR)
		var src: Image = frames[i]
		for y: int in region.size.y:
			for x: int in region.size.x:
				var c: Color = src.get_pixel(region.position.x + x, region.position.y + y)
				if c.a <= 0.0:
					continue
				out.fill_rect(Rect2i(cx + x * scale, cy + y * scale, scale, scale), c)
	return out
