class_name PixelCanvas
extends RefCounted
## Palette-indexed pixel canvas used by the Sprite Forge.
##
## Parts are rasterised one at a time into a mask (sampled at pixel centres, no
## anti-aliasing), shaded with a fixed light direction (bevel: lit top/front edges,
## shadowed bottom/back edges) and committed back-to-front. finish() then adds
## separation lines between overlapping parts and the 1px outer outline, and converts
## the result to a colour image plus a mask image (R = drill bit heat, G = emissive).
##
## World space: x right, y down, (0, 0) = the miner's feet origin, which sits on the
## pixel boundary at [member origin]. Pixel (px, py) covers world x in [px - ox, px - ox + 1).

enum Mat { OUTLINE, ORANGE, SUIT, LEATHER, METAL, CYAN, LAMP, SKIN, OLIVE, FLAME, GREEN, DUST }

const EMISSIVE: Array[int] = [Mat.CYAN, Mat.LAMP, Mat.FLAME, Mat.GREEN]

## Colour ramps, darkest first. Hue-shifted: shadows lean red/purple, highlights lean yellow.
static var RAMPS: Array[PackedColorArray] = [
	PackedColorArray([Color("110d14")]),
	PackedColorArray([Color("43190f"), Color("86361a"), Color("c45b22"), Color("eb8a3a"), Color("ffc477")]),
	PackedColorArray([Color("15131b"), Color("24212c"), Color("383443"), Color("524d5f")]),
	PackedColorArray([Color("24160f"), Color("46291b"), Color("6d452a"), Color("90633a")]),
	PackedColorArray([Color("1f222b"), Color("3e4553"), Color("6a7486"), Color("a1abb9"), Color("e2e9ee")]),
	PackedColorArray([Color("12495a"), Color("1f9ab6"), Color("62e4f6"), Color("d6fdff")]),
	PackedColorArray([Color("a8641c"), Color("f2b33d"), Color("ffe58a"), Color("fffbe6")]),
	PackedColorArray([Color("5c362a"), Color("9a6248"), Color("c9916c")]),
	PackedColorArray([Color("2b3326"), Color("46523a"), Color("66734f")]),
	PackedColorArray([Color("8a2a12"), Color("e2541d"), Color("ff9f3a"), Color("ffe08a")]),
	PackedColorArray([Color("1d4d2a"), Color("3fbf5a"), Color("a8ffb0")]),
	PackedColorArray([Color("3a3530"), Color("5e5750"), Color("8a8178")]),
]

## Default (mid-tone) ramp index per material, used by bevel shading.
static var BASE: PackedInt32Array = [0, 2, 2, 2, 2, 2, 2, 1, 1, 2, 1, 1]

var w: int
var h: int
var origin: Vector2
## Direction the light comes FROM in bevel terms: up and toward the facing side.
var light_up: float = 1.0
var light_front: float = 0.6

var mat: PackedInt32Array
var shade: PackedInt32Array
var grp: PackedInt32Array
var layer: PackedInt32Array
var sep: PackedByteArray
var heat: PackedByteArray

var _layer_counter: int = 0


func _init(width: int, height: int, origin_px: Vector2) -> void:
	w = width
	h = height
	origin = origin_px
	var n: int = w * h
	mat.resize(n)
	mat.fill(-1)
	shade.resize(n)
	grp.resize(n)
	grp.fill(-1)
	layer.resize(n)
	layer.fill(-1)
	sep.resize(n)
	heat.resize(n)


# =============================================================================
# Part construction
# =============================================================================

## A part under construction: a mask plus optional per-pixel material / shade presets.
class Part:
	var canvas: PixelCanvas
	var mask: PackedByteArray
	var pmat: PackedInt32Array
	var pshade: PackedInt32Array
	var material: int = Mat.SUIT
	## -1 = per-material default from BASE.
	var base: int = -1
	var group: int = 0
	var separates: bool = false
	var is_heat: bool = false
	var far: int = 0
	var allow_spec: bool = false
	var clip_max: Vector2 = Vector2(INF, INF)
	var clip_min: Vector2 = Vector2(-INF, -INF)

	func _init(c: PixelCanvas, m: int, b: int, g: int) -> void:
		canvas = c
		material = m
		base = b
		group = g
		var n: int = c.w * c.h
		mask.resize(n)
		pmat.resize(n)
		pmat.fill(-1)
		pshade.resize(n)
		pshade.fill(-1)

	func _clipped(p: Vector2) -> bool:
		return p.x > clip_max.x or p.y > clip_max.y or p.x < clip_min.x or p.y < clip_min.y

	func put(px: int, py: int, m: int = -1, s: int = -1) -> void:
		if px < 0 or py < 0 or px >= canvas.w or py >= canvas.h:
			return
		var i: int = py * canvas.w + px
		mask[i] = 1
		if m >= 0:
			pmat[i] = m
		if s >= 0:
			pshade[i] = s

	## Calls [param fn](px, py, world_centre) for every pixel whose centre is inside the box.
	func _scan(min_w: Vector2, max_w: Vector2, fn: Callable) -> void:
		var x0: int = maxi(floori(min_w.x + canvas.origin.x) - 1, 0)
		var y0: int = maxi(floori(min_w.y + canvas.origin.y) - 1, 0)
		var x1: int = mini(ceili(max_w.x + canvas.origin.x) + 1, canvas.w - 1)
		var y1: int = mini(ceili(max_w.y + canvas.origin.y) + 1, canvas.h - 1)
		for py: int in range(y0, y1 + 1):
			for px: int in range(x0, x1 + 1):
				var c: Vector2 = Vector2(px + 0.5, py + 0.5) - canvas.origin
				if not _clipped(c):
					fn.call(px, py, c)

	func capsule(a: Vector2, b: Vector2, r: float, m: int = -1, s: int = -1) -> Part:
		var lo: Vector2 = Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(r, r)
		var hi: Vector2 = Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(r, r)
		var ab: Vector2 = b - a
		var len2: float = maxf(ab.length_squared(), 0.0001)
		_scan(lo, hi, func(px: int, py: int, c: Vector2) -> void:
			var t: float = clampf((c - a).dot(ab) / len2, 0.0, 1.0)
			if c.distance_to(a + ab * t) <= r:
				put(px, py, m, s))
		return self

	func poly(points: PackedVector2Array, m: int = -1, s: int = -1) -> Part:
		var lo: Vector2 = points[0]
		var hi: Vector2 = points[0]
		for p: Vector2 in points:
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
		_scan(lo, hi, func(px: int, py: int, c: Vector2) -> void:
			if Geometry2D.is_point_in_polygon(c, points):
				put(px, py, m, s))
		return self

	func ellipse(center: Vector2, rx: float, ry: float, m: int = -1, s: int = -1) -> Part:
		_scan(center - Vector2(rx, ry), center + Vector2(rx, ry),
			func(px: int, py: int, c: Vector2) -> void:
				var d: Vector2 = (c - center) / Vector2(rx, ry)
				if d.length_squared() <= 1.0:
					put(px, py, m, s))
		return self

	## Sets the pixel containing world point [param p].
	func dot(p: Vector2, m: int = -1, s: int = -1) -> Part:
		if _clipped(p):
			return self
		var q: Vector2 = (p + canvas.origin).floor()
		put(int(q.x), int(q.y), m, s)
		return self

	## Recolours the pixel at world point [param p] only if this part already covers it
	## (details never grow the silhouette).
	func tint(p: Vector2, m: int, s: int) -> Part:
		var q: Vector2 = (p + canvas.origin).floor()
		if has(int(q.x), int(q.y)):
			put(int(q.x), int(q.y), m, s)
		return self

	## Stamps a hand-authored template. [param top_left] is in pixel space.
	func stamp(rows: PackedStringArray, legend: Dictionary, top_left: Vector2i) -> Part:
		for y: int in rows.size():
			var row: String = rows[y]
			for x: int in row.length():
				var ch: String = row[x]
				if ch == ".":
					continue
				var entry: Vector2i = legend[ch]
				put(top_left.x + x, top_left.y + y, entry.x, entry.y)
		return self

	func has(px: int, py: int) -> bool:
		if px < 0 or py < 0 or px >= canvas.w or py >= canvas.h:
			return false
		return mask[py * canvas.w + px] == 1

	## Reshades already-set pixels with [param fn](px, py, world_centre) -> shade (-1 keeps).
	func reshade(fn: Callable) -> Part:
		for i: int in mask.size():
			if mask[i] == 0:
				continue
			var px: int = i % canvas.w
			var py: int = i / canvas.w
			var s: int = fn.call(px, py, Vector2(px + 0.5, py + 0.5) - canvas.origin)
			if s >= 0:
				pshade[i] = s
		return self

	func commit() -> void:
		canvas._commit(self)


func part(material: int, base: int, group: int) -> Part:
	return Part.new(self, material, base, group)


func _commit(p: Part) -> void:
	_layer_counter += 1
	for i: int in p.mask.size():
		if p.mask[i] == 0:
			continue
		var px: int = i % w
		var py: int = i / w
		var m: int = p.pmat[i] if p.pmat[i] >= 0 else p.material
		var ramp_len: int = RAMPS[m].size()
		var s: int
		if p.pshade[i] >= 0:
			s = p.pshade[i]
		else:
			var offset: int = _bevel(p, px, py)
			if offset > 1 and not p.allow_spec:
				offset = 1
			s = (p.base if p.base >= 0 and p.pmat[i] < 0 else BASE[m]) + offset
		if not EMISSIVE.has(m):
			s -= p.far
		mat[i] = m
		shade[i] = clampi(s, 0, ramp_len - 1)
		grp[i] = p.group
		layer[i] = _layer_counter
		sep[i] = 1 if p.separates else 0
		heat[i] = 1 if p.is_heat else 0


func _bevel(p: Part, px: int, py: int) -> int:
	var score: float = 0.0
	if not p.has(px, py - 1):
		score += light_up
	if not p.has(px, py + 1):
		score -= light_up
	if not p.has(px + 1, py):
		score += light_front
	if not p.has(px - 1, py):
		score -= light_front
	if score >= 1.5:
		return 2
	if score >= 0.55:
		return 1
	if score <= -0.55:
		return -1
	return 0


# =============================================================================
# Finishing
# =============================================================================

func _idx(px: int, py: int) -> int:
	if px < 0 or py < 0 or px >= w or py >= h:
		return -1
	return py * w + px


## Separation lines, outline, and conversion. Returns [colour image, mask image].
func finish() -> Array[Image]:
	var n: int = w * h
	var out_mat: PackedInt32Array = mat.duplicate()
	var out_shade: PackedInt32Array = shade.duplicate()
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

	# Separation: a part in front darkens the pixels of the part behind it along their seam.
	for i: int in n:
		if mat[i] < 0 or EMISSIVE.has(mat[i]):
			continue
		var px: int = i % w
		var py: int = i / w
		for d: Vector2i in dirs:
			var j: int = _idx(px + d.x, py + d.y)
			if j < 0 or mat[j] < 0:
				continue
			if sep[j] == 1 and grp[j] != grp[i] and layer[j] > layer[i]:
				out_shade[i] = 0
				break

	# Outline (4-connected) around the whole silhouette; glowing parts get a tinted edge.
	for i: int in n:
		if mat[i] >= 0:
			continue
		var px: int = i % w
		var py: int = i / w
		var touches: bool = false
		var all_emissive: bool = true
		var glow_mat: int = -1
		for d: Vector2i in dirs:
			var j: int = _idx(px + d.x, py + d.y)
			if j < 0 or mat[j] < 0:
				continue
			touches = true
			if EMISSIVE.has(mat[j]):
				glow_mat = mat[j]
			else:
				all_emissive = false
		if touches:
			if all_emissive and glow_mat >= 0:
				out_mat[i] = glow_mat
				out_shade[i] = 0
			else:
				out_mat[i] = Mat.OUTLINE
				out_shade[i] = 0
				# Selective outline: edges facing the light (above / in front of the shape)
				# use the material's darkest tone instead of black, if it is orange.
				var below: int = _idx(px, py + 1)
				var behind: int = _idx(px - 1, py)
				var above: int = _idx(px, py - 1)
				var ahead: int = _idx(px + 1, py)
				var dark_side: bool = (above >= 0 and mat[above] >= 0) or (ahead >= 0 and mat[ahead] >= 0)
				if not dark_side:
					var src: int = below if below >= 0 and mat[below] >= 0 else behind
					if src >= 0 and mat[src] == Mat.ORANGE:
						out_mat[i] = Mat.ORANGE
						out_shade[i] = 0

	var color: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var masks: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for i: int in n:
		var m: int = out_mat[i]
		if m < 0:
			continue
		var px: int = i % w
		var py: int = i / w
		color.set_pixel(px, py, RAMPS[m][out_shade[i]])
		var r: float = 1.0 if heat[i] == 1 else 0.0
		var g: float = 1.0 if EMISSIVE.has(m) and mat[i] >= 0 else 0.0
		masks.set_pixel(px, py, Color(r, g, 0.0, 1.0))
	return [color, masks]


## Pixel-space position (top-left of the pixel) containing world point [param p].
func to_px(p: Vector2) -> Vector2i:
	var q: Vector2 = (p + origin).floor()
	return Vector2i(int(q.x), int(q.y))


## Snaps a world point to the centre of the pixel containing it (stabilises limbs).
func snap(p: Vector2) -> Vector2:
	return (p + origin).floor() + Vector2(0.5, 0.5) - origin
