class_name MinerRig
extends RefCounted
## The miner's pose skeleton and part drawing. One call to render(pose) rasterises a
## full 64x64 frame (colour + mask) and reports anchor points (lamp, drill tip, spark).
##
## Pose keys (all optional, see default_pose()):
##   hip      Vector2  pelvis joint, world px from the feet origin (y up is negative)
##   lean     float    torso lean in degrees, + = forward
##   head     Vector2  extra head offset from the neck, px
##   hv       StringName  head template: &"base", &"down", &"up"
##   nf / ff  Vector2  near / far ankle targets (2-bone IK)
##   nfa/ffa  float    near / far foot angle, degrees, + = toes down
##   nk / fk  float    knee direction, +1 = knee points forward
##   na / fa  Vector2  near (drill) / far (pickaxe) arm: (upper angle, forearm angle),
##                     degrees, screen space: 0 = forward, 90 = down, -90 = up
##   pick     int      0 = holstered, 1 = laser blade lit, 2 = handle only
##   pick_side float   which side of the handle the pick blade points (+1 / -1)
##   spin     float    drill bit spiral phase 0..1 (animates the spin)
##   flame    int      backpack thruster flame size 0..3
##   flame_dir Vector2 thruster direction
##   clip     Rect2    world-space rect the drill bit is clipped to (buried bit)
##   fa_front bool     draw the far arm in front of the body
##   off      Vector2  whole-figure offset (shake / bob)
##   item     int      1 = green med-injector in the far hand (heal)
##   glow     float    0..1 pulse of the injector glow
##   fx       Array    post-outline effect pixels: [Vector2 world, Color]

const FRAME: Vector2i = Vector2i(64, 64)
## Feet origin in pixel space (a pixel boundary, so flip_h mirrors exactly).
const ORIGIN: Vector2 = Vector2(32, 48)

const THIGH: float = 4.4
const SHIN: float = 4.3
const UPPER: float = 3.7
const FORE: float = 3.6
const BIT_LEN: float = 6.5
const ANKLE_Y: float = -3.5
const LIGHT: Vector2 = Vector2(0.45, -0.9)

enum G { FAR_ARM = 1, FAR_LEG, PACK, TORSO, HEAD, NEAR_LEG, NEAR_ARM, BIT, BLADE, FLAME }

const Mat := PixelCanvas.Mat

## Head templates, facing right. Anchor (neck) = column 3, one row below the template.
const HEAD_ANCHOR: Vector2i = Vector2i(3, 8)
const HEADS: Dictionary = {
	&"base": [
		"..23332...",
		".2344432..",
		"23344543nW",
		"2333443onY",
		"abbaabbbb.",
		"b43bbrar..",
		"b32bonpu..",
		".bb.nntu..",
	],
	&"down": [
		"..23332...",
		".2344432..",
		"2334454onW",
		"233344333Y",
		"abbaabbbb.",
		"b43bbrar..",
		"b32bonpu..",
		".bb.nntu..",
	],
	&"up": [
		"..23332nW.",
		".234443onY",
		"233445432.",
		"233344332.",
		"abbaabbbb.",
		"b43bbrar..",
		"b32bonpu..",
		".bb.nntu..",
	],
}
## Pixel (in template space) of the lamp lens, per head template.
const HEAD_LAMP: Dictionary = {&"base": Vector2i(9, 2), &"down": Vector2i(9, 2), &"up": Vector2i(8, 0)}

var legend: Dictionary = {
	"1": Vector2i(Mat.ORANGE, 0), "2": Vector2i(Mat.ORANGE, 1), "3": Vector2i(Mat.ORANGE, 2),
	"4": Vector2i(Mat.ORANGE, 3), "5": Vector2i(Mat.ORANGE, 4),
	"a": Vector2i(Mat.SUIT, 0), "b": Vector2i(Mat.SUIT, 1), "c": Vector2i(Mat.SUIT, 2),
	"d": Vector2i(Mat.SUIT, 3),
	"m": Vector2i(Mat.METAL, 0), "n": Vector2i(Mat.METAL, 1), "o": Vector2i(Mat.METAL, 2),
	"p": Vector2i(Mat.METAL, 3), "q": Vector2i(Mat.METAL, 4),
	"y": Vector2i(Mat.LAMP, 1), "Y": Vector2i(Mat.LAMP, 2), "W": Vector2i(Mat.LAMP, 3),
	"t": Vector2i(Mat.CYAN, 1), "u": Vector2i(Mat.CYAN, 2), "v": Vector2i(Mat.CYAN, 3),
	"r": Vector2i(Mat.SKIN, 0), "s": Vector2i(Mat.SKIN, 1), "S": Vector2i(Mat.SKIN, 2),
	"l": Vector2i(Mat.LEATHER, 1), "L": Vector2i(Mat.LEATHER, 2),
	"k": Vector2i(Mat.OUTLINE, 0),
}


static func default_pose() -> Dictionary:
	return {
		&"hip": Vector2(0, -12), &"lean": 0.0, &"head": Vector2.ZERO, &"hv": &"base",
		&"nf": Vector2(2, ANKLE_Y), &"ff": Vector2(-2, ANKLE_Y),
		&"nfa": 0.0, &"ffa": 0.0, &"nk": 1.0, &"fk": 1.0,
		&"na": Vector2(95, 62), &"fa": Vector2(95, 75),
		&"pick": 0, &"pick_side": 1.0, &"spin": 0.0,
		&"flame": 0, &"flame_dir": Vector2(-1, 0.25),
		&"clip": Rect2(-100, -100, 200, 200), &"fa_front": false,
		&"off": Vector2.ZERO, &"fx": [], &"item": 0, &"glow": 0.0,
	}


static func pose(overrides: Dictionary) -> Dictionary:
	var p: Dictionary = default_pose()
	p.merge(overrides, true)
	return p


## Linear blend of two poses (numbers and vectors; discrete keys come from [param a]
## below t = 0.5, from [param b] above).
static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in a:
		var va: Variant = a[key]
		var vb: Variant = b.get(key, va)
		if va is float and vb is float:
			out[key] = lerpf(va, vb, t)
		elif va is Vector2 and vb is Vector2:
			out[key] = (va as Vector2).lerp(vb, t)
		else:
			out[key] = va if t < 0.5 else vb
	return out


# =============================================================================
# Rendering
# =============================================================================

func render(p: Dictionary) -> Dictionary:
	var cv: PixelCanvas = PixelCanvas.new(FRAME.x, FRAME.y, ORIGIN)
	var off: Vector2 = p[&"off"]
	var hip: Vector2 = (p[&"hip"] as Vector2) + off
	var lean: float = deg_to_rad(p[&"lean"])

	var neck: Vector2 = _tf(hip, lean, Vector2(0.5, -8.1))
	var sh_near: Vector2 = _tf(hip, lean, Vector2(0.4, -6.6))
	var sh_far: Vector2 = _tf(hip, lean, Vector2(-0.8, -6.6))
	var hip_near: Vector2 = _tf(hip, lean, Vector2(0.5, -0.4))
	var hip_far: Vector2 = _tf(hip, lean, Vector2(-0.9, -0.4))

	var anchors: Dictionary = {}
	var far_arm_pts: Array[Vector2] = _arm_points(sh_far, p[&"fa"])
	var near_arm_pts: Array[Vector2] = _arm_points(sh_near, p[&"na"])

	if not p[&"fa_front"]:
		_draw_far_arm(cv, far_arm_pts, p)
	_draw_leg(cv, hip_far, (p[&"ff"] as Vector2) + off, p[&"ffa"], p[&"fk"], 1, G.FAR_LEG)
	_draw_backpack(cv, hip, lean, p)
	_draw_torso(cv, hip, lean)
	anchors[&"lamp"] = _draw_head(cv, neck + (p[&"head"] as Vector2), p[&"hv"])
	_draw_leg(cv, hip_near, (p[&"nf"] as Vector2) + off, p[&"nfa"], p[&"nk"], 0, G.NEAR_LEG)
	if p[&"fa_front"]:
		_draw_far_arm(cv, far_arm_pts, p)
	var tip: Vector2 = _draw_near_arm(cv, near_arm_pts, p)
	var clip: Rect2 = p[&"clip"]
	anchors[&"tip"] = Vector2(minf(tip.x, clip.end.x - 0.5), minf(tip.y, clip.end.y - 0.5))
	anchors[&"glove"] = far_arm_pts[2]
	if int(p[&"pick"]) == 1:
		anchors[&"blade"] = _draw_blade(cv, far_arm_pts, p)
	if int(p[&"item"]) > 0:
		anchors[&"item"] = _draw_item(cv, far_arm_pts, p)

	var images: Array[Image] = cv.finish()
	for fx: Array in p[&"fx"]:
		var q: Vector2i = cv.to_px(fx[0])
		if q.x >= 0 and q.y >= 0 and q.x < FRAME.x and q.y < FRAME.y:
			images[0].set_pixel(q.x, q.y, fx[1])
	return {&"color": images[0], &"mask": images[1], &"anchors": anchors}


static func _tf(hip: Vector2, lean: float, local: Vector2) -> Vector2:
	return hip + local.rotated(lean)


static func _arm_points(shoulder: Vector2, angles: Vector2) -> Array[Vector2]:
	var elbow: Vector2 = shoulder + Vector2.from_angle(deg_to_rad(angles.x)) * UPPER
	var wrist: Vector2 = elbow + Vector2.from_angle(deg_to_rad(angles.y)) * FORE
	return [shoulder, elbow, wrist]


## Two-bone IK. [param bend] +1 puts the middle joint on the forward (+x) side of a
## downward limb.
static func _ik(root: Vector2, target: Vector2, l1: float, l2: float, bend: float) -> Vector2:
	var d: Vector2 = target - root
	var dist: float = clampf(d.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.01)
	var cos_a: float = (l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist)
	var a: float = acos(clampf(cos_a, -1.0, 1.0))
	return root + Vector2.from_angle(d.angle() - a * bend) * l1


static func _lit_normal(dir: Vector2) -> Vector2:
	var n: Vector2 = Vector2(-dir.y, dir.x)
	return n if n.dot(LIGHT) >= 0.0 else -n


## Boot outline relative to the ankle (foot angle 0 = flat, toe forward).
const BOOT: PackedVector2Array = [Vector2(-1.6, -1.2), Vector2(1.0, -1.2), Vector2(3.0, 0.2),
	Vector2(3.3, 2.4), Vector2(-2.0, 2.4)]
const BOOT_SOLE_Y: float = 2.4


## How far below the flat sole a boot tilted by [param foot_deg] reaches (toe or heel).
## Raise a planted ankle by this much so the tilted boot still stands on the floor.
static func boot_drop(foot_deg: float) -> float:
	var r: float = deg_to_rad(foot_deg)
	var lowest: float = -INF
	for v: Vector2 in BOOT:
		lowest = maxf(lowest, v.rotated(r).y)
	return maxf(lowest - BOOT_SOLE_Y, 0.0)


func _draw_leg(cv: PixelCanvas, hip: Vector2, target: Vector2, foot_deg: float,
		knee_dir: float, far: int, group: int) -> void:
	var knee: Vector2 = _ik(hip, target, THIGH, SHIN, knee_dir)
	var ankle: Vector2 = knee + (target - knee).normalized() * SHIN
	knee = cv.snap(knee)
	ankle = cv.snap(ankle)
	var leg: PixelCanvas.Part = cv.part(Mat.SUIT, -1, group)
	leg.far = far
	leg.separates = far == 0
	leg.capsule(hip, knee, 1.55, Mat.SUIT)
	leg.capsule(knee, ankle, 1.45, Mat.ORANGE)
	var r: float = deg_to_rad(foot_deg)
	var boot: PackedVector2Array = PackedVector2Array()
	for v: Vector2 in BOOT:
		boot.append(ankle + v.rotated(r))
	leg.poly(boot, Mat.LEATHER)
	var sole: PackedVector2Array = PackedVector2Array()
	for v: Vector2 in [Vector2(-2.0, 1.45), Vector2(3.3, 1.45), Vector2(3.3, 2.4), Vector2(-2.0, 2.4)]:
		sole.append(ankle + v.rotated(r))
	leg.poly(sole, Mat.LEATHER, 0)
	leg.commit()


func _draw_torso(cv: PixelCanvas, hip: Vector2, lean: float) -> void:
	var t: PixelCanvas.Part = cv.part(Mat.SUIT, -1, G.TORSO)
	t.separates = true
	t.poly(_tfs(hip, lean, [Vector2(-3.2, -2.8), Vector2(3.2, -2.8), Vector2(3.3, 0.9),
		Vector2(-3.1, 0.9)]), Mat.SUIT)
	t.poly(_tfs(hip, lean, [Vector2(-3.3, -2.0), Vector2(2.6, -2.0), Vector2(4.1, -4.3),
		Vector2(4.1, -6.1), Vector2(3.0, -7.8), Vector2(-2.2, -7.8), Vector2(-3.4, -6.8)]), Mat.SUIT)
	# Orange chest plate on the front, collar ring at the neck.
	t.poly(_tfs(hip, lean, [Vector2(2.0, -3.6), Vector2(4.2, -4.3), Vector2(4.2, -6.2),
		Vector2(3.1, -7.9), Vector2(1.4, -7.9)]), Mat.ORANGE)
	# Harness strap across the suit.
	t.capsule(_tf(hip, lean, Vector2(-2.4, -7.2)), _tf(hip, lean, Vector2(1.2, -3.0)), 0.45,
		Mat.LEATHER, 1)
	t.poly(_tfs(hip, lean, [Vector2(-2.4, -8.9), Vector2(2.6, -8.9), Vector2(3.2, -7.4),
		Vector2(-2.6, -7.4)]), Mat.SUIT, 3)
	# Belt, pouch, buckle.
	t.poly(_tfs(hip, lean, [Vector2(-3.3, -2.9), Vector2(3.4, -2.9), Vector2(3.4, -1.7),
		Vector2(-3.3, -1.7)]), Mat.LEATHER, 1)
	t.tint(_tf(hip, lean, Vector2(3.0, -2.4)), Mat.METAL, 3)
	t.tint(_tf(hip, lean, Vector2(2.6, -5.6)), Mat.CYAN, 2)
	t.commit()


func _draw_backpack(cv: PixelCanvas, hip: Vector2, lean: float, p: Dictionary) -> void:
	var b: PixelCanvas.Part = cv.part(Mat.ORANGE, -1, G.PACK)
	b.poly(_tfs(hip, lean, [Vector2(-6.7, -7.1), Vector2(-6.0, -7.8), Vector2(-2.6, -7.8),
		Vector2(-2.6, -1.4), Vector2(-5.9, -1.4), Vector2(-6.7, -2.4)]), Mat.ORANGE)
	b.poly(_tfs(hip, lean, [Vector2(-6.8, -4.6), Vector2(-2.6, -4.6), Vector2(-2.6, -3.7),
		Vector2(-6.8, -3.7)]), Mat.SUIT, 1)
	b.poly(_tfs(hip, lean, [Vector2(-6.3, -1.6), Vector2(-4.2, -1.6), Vector2(-4.2, 0.3),
		Vector2(-6.3, 0.3)]), Mat.METAL)
	b.tint(_tf(hip, lean, Vector2(-5.9, -6.7)), Mat.ORANGE, 4)
	b.tint(_tf(hip, lean, Vector2(-4.9, -6.7)), Mat.SUIT, 0)
	b.tint(_tf(hip, lean, Vector2(-3.9, -6.7)), Mat.ORANGE, 4)
	b.commit()
	var flame: int = p[&"flame"]
	if flame <= 0:
		return
	var nozzle: Vector2 = _tf(hip, lean, Vector2(-5.2, 0.6))
	var dir: Vector2 = (p[&"flame_dir"] as Vector2).normalized()
	var n: Vector2 = Vector2(-dir.y, dir.x)
	var length: float = 2.5 + 2.0 * flame
	var f: PixelCanvas.Part = cv.part(Mat.FLAME, -1, G.FLAME)
	f.poly(PackedVector2Array([nozzle + n * 1.6, nozzle - n * 1.6, nozzle + dir * length]))
	f.reshade(func(_px: int, _py: int, c: Vector2) -> int:
		var u: float = (c - nozzle).dot(dir) / length
		return 3 if u < 0.25 else (2 if u < 0.6 else 1))
	f.commit()


func _draw_head(cv: PixelCanvas, neck: Vector2, variant: StringName) -> Vector2:
	var rows: PackedStringArray = PackedStringArray(HEADS[variant])
	var top_left: Vector2i = cv.to_px(neck) - HEAD_ANCHOR
	var head: PixelCanvas.Part = cv.part(Mat.ORANGE, -1, G.HEAD)
	head.separates = true
	head.stamp(rows, legend, top_left)
	head.commit()
	var lamp_px: Vector2i = top_left + (HEAD_LAMP[variant] as Vector2i)
	return Vector2(lamp_px) + Vector2(0.5, 0.5) - ORIGIN


func _draw_far_arm(cv: PixelCanvas, pts: Array[Vector2], p: Dictionary) -> void:
	var sh: Vector2 = cv.snap(pts[0])
	var el: Vector2 = cv.snap(pts[1])
	var wr: Vector2 = cv.snap(pts[2])
	var fd: Vector2 = (pts[2] - pts[1]).normalized()
	var arm: PixelCanvas.Part = cv.part(Mat.SUIT, -1, G.FAR_ARM)
	arm.far = 1
	arm.capsule(sh, el, 1.35, Mat.SUIT)
	arm.capsule(el, wr, 1.3, Mat.SUIT)
	arm.ellipse(sh + Vector2(0, 0.4), 1.8, 1.5, Mat.ORANGE)
	arm.ellipse(wr + fd * 0.6, 1.3, 1.3, Mat.LEATHER)
	if int(p[&"pick"]) > 0:
		var head: Vector2 = wr + fd * 3.6
		arm.capsule(wr + fd * 0.8, head, 0.5, Mat.METAL, 2)
		arm.ellipse(head, 0.9, 0.9, Mat.METAL, 3)
	arm.commit()


func _draw_blade(cv: PixelCanvas, pts: Array[Vector2], p: Dictionary) -> Vector2:
	var fd: Vector2 = (pts[2] - pts[1]).normalized()
	var head: Vector2 = cv.snap(pts[2]) + fd * 3.6
	var side: float = p[&"pick_side"]
	var bd: Vector2 = fd.rotated(PI * 0.5 * side)
	var mid: Vector2 = head + bd * 2.6 + fd * 0.4
	var tip: Vector2 = head + bd * 5.0 - fd * 0.9
	var blade: PixelCanvas.Part = cv.part(Mat.CYAN, -1, G.BLADE)
	blade.capsule(head, mid, 0.85, Mat.CYAN, 1)
	blade.capsule(mid, tip, 0.7, Mat.CYAN, 1)
	blade.capsule(head - bd * 1.9, head, 0.6, Mat.CYAN, 1)
	blade.capsule(head + bd * 0.5, mid, 0.35, Mat.CYAN, 2)
	blade.capsule(mid, tip - bd * 0.6, 0.3, Mat.CYAN, 2)
	blade.dot(tip, Mat.CYAN, 3)
	blade.commit()
	return tip


func _draw_item(cv: PixelCanvas, pts: Array[Vector2], p: Dictionary) -> Vector2:
	var fd: Vector2 = (pts[2] - pts[1]).normalized()
	var hand: Vector2 = cv.snap(pts[2]) + fd * 0.6
	var item: PixelCanvas.Part = cv.part(Mat.GREEN, -1, G.BLADE)
	item.capsule(hand - fd * 0.6, hand + fd * 2.2, 0.8, Mat.GREEN, 1)
	item.dot(hand + fd * 1.4, Mat.GREEN, 2)
	item.capsule(hand + fd * 2.6, hand + fd * 3.0, 0.5, Mat.METAL, 3)
	item.commit()
	return hand + fd * 1.4


## Returns the drill tip in world space.
func _draw_near_arm(cv: PixelCanvas, pts: Array[Vector2], p: Dictionary) -> Vector2:
	var sh: Vector2 = cv.snap(pts[0])
	var el: Vector2 = cv.snap(pts[1])
	var wr: Vector2 = cv.snap(pts[2])
	var fd: Vector2 = (pts[2] - pts[1]).normalized()
	var n: Vector2 = _lit_normal(fd)
	var clip: Rect2 = p[&"clip"]

	var arm: PixelCanvas.Part = cv.part(Mat.SUIT, -1, G.NEAR_ARM)
	arm.separates = true
	arm.clip_min = clip.position
	arm.clip_max = clip.end
	arm.capsule(sh, el, 1.35, Mat.SUIT)
	arm.capsule(el + fd * 0.4, wr + fd * 0.7, 1.95, Mat.ORANGE)
	arm.capsule(el + fd * 1.0 + n * 1.1, wr + n * 1.1, 0.45, Mat.METAL, 2)
	arm.ellipse(sh + Vector2(0.2, 0.5), 2.1, 1.7, Mat.ORANGE)
	var ring: Vector2 = wr + fd * 1.35
	arm.poly(PackedVector2Array([ring + n * 2.3 - fd * 0.55, ring + n * 2.3 + fd * 0.55,
		ring - n * 2.3 + fd * 0.55, ring - n * 2.3 - fd * 0.55]), Mat.METAL, 1)
	arm.commit()

	var b0: Vector2 = wr + fd * 1.9
	var tip: Vector2 = b0 + fd * BIT_LEN
	var spin: float = p[&"spin"]
	var bit: PixelCanvas.Part = cv.part(Mat.METAL, -1, G.BIT)
	bit.is_heat = true
	bit.clip_min = clip.position
	bit.clip_max = clip.end
	bit.poly(PackedVector2Array([b0 + n * 2.35, b0 - n * 2.35, tip]))
	bit.reshade(func(_px: int, _py: int, c: Vector2) -> int:
		var u: float = (c - b0).dot(fd)
		var v: float = (c - b0).dot(n)
		var half: float = 2.35 * (1.0 - u / BIT_LEN)
		var s: int = 2
		if v > half * 0.35:
			s = 3
		elif v < -half * 0.45:
			s = 1
		var band: float = fposmod(u * 1.0 + v * 0.9 - spin * 3.0, 3.0)
		if band < 1.0:
			s -= 1
		if u > BIT_LEN - 1.6:
			s = 4 if v >= -0.3 else 3
		return clampi(s, 0, 4))
	bit.commit()
	return tip


static func _tfs(hip: Vector2, lean: float, local: Array[Vector2]) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for v: Vector2 in local:
		out.append(_tf(hip, lean, v))
	return out
