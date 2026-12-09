class_name MinerAnims
extends RefCounted
## Pose data for every miner animation. Each entry:
##   { name, fps, loop, frames: Array[Dictionary pose], durations: Array[float] (optional,
##     relative frame durations for SpriteFrames) }
## Angles: 0 = forward, 90 = down, -90 = up, 180 = back. Positions: px from the feet
## origin, y negative is up. Hips move in whole pixels so torsos never shimmer.

const A: float = MinerRig.ANKLE_Y
const LINE: Color = Color(0.62, 0.66, 0.74, 0.55)
const LINE_DIM: Color = Color(0.5, 0.54, 0.62, 0.3)


static func _p(d: Dictionary) -> Dictionary:
	return MinerRig.pose(d)


## Ankle target for a foot planted at [param x] with the boot tilted [param deg]
## (heel strike / toe-off): lifted so the lowest corner of the boot sits on the floor.
static func _plant(x: float, deg: float) -> Vector2:
	return Vector2(x, A - MinerRig.boot_drop(deg))


static func build() -> Array[Dictionary]:
	var anims: Array[Dictionary] = []
	anims.append(_idle())
	anims.append(_run())
	anims.append(_skid())
	anims.append(_rise())
	anims.append(_apex())
	anims.append(_fall())
	anims.append(_land())
	anims.append(_slide_in())
	anims.append(_slide())
	anims.append(_crawl())
	anims.append(_wall_slide())
	anims.append(_wall_kick())
	anims.append(_bite_in())
	anims.append(_bite())
	anims.append(_ledge())
	anims.append(_thrust())
	anims.append(_thrust_walk(false))
	anims.append(_thrust_walk(true))
	anims.append(_dash_windup())
	anims.append(_dash())
	anims.append(_dash_end())
	anims.append(_dive_stall())
	anims.append(_dive())
	anims.append(_dive_impact())
	anims.append(_bounce())
	anims.append(_slash_side(false))
	anims.append(_slash_side(true))
	anims.append(_slash_up(false))
	anims.append(_slash_up(true))
	anims.append(_slash_down())
	anims.append(_wall_slash())
	anims.append(_hurt())
	anims.append(_heal())
	anims.append_array(_run_slashes(false))
	anims.append_array(_run_slashes(true))
	return anims


static func _anim(anim_name: StringName, fps: float, loop: bool, frames: Array[Dictionary],
		durations: Array[float] = []) -> Dictionary:
	return {&"name": anim_name, &"fps": fps, &"loop": loop, &"frames": frames, &"durations": durations}


# =============================================================================
# Ground locomotion
# =============================================================================

static func _idle() -> Dictionary:
	# Breathing: the torso settles 1px and rises; the head lags a frame; the drill sways.
	var hips: Array[int] = [-11, -11, -11, -10, -10, -10, -11, -11]
	var heads: Array[float] = [0, 0, 0, -1, 0, 0, 1, 0]
	var sway: Array[float] = [0, 1, 2, 4, 5, 4, 2, 1]
	var frames: Array[Dictionary] = []
	for i: int in 8:
		frames.append(_p({
			&"hip": Vector2(0, hips[i]), &"head": Vector2(0, heads[i]),
			&"nf": Vector2(3, A), &"ff": Vector2(-3, A),
			&"na": Vector2(80 + sway[i], 40 + sway[i] * 1.5), &"fa": Vector2(96 + sway[i] * 0.5, 82),
		}))
	return _anim(&"idle", 7.0, true, frames)


## Near-leg run cycle (phase 0 = near foot planting in front). Far leg runs 4 frames later.
const RUN_FEET: Array[Vector2] = [
	Vector2(5.5, A), Vector2(3, A), Vector2(-1, A), Vector2(-4.5, -4.5),
	Vector2(-5.5, -7.5), Vector2(-1.5, -8.5), Vector2(3.5, -7.5), Vector2(6, -5),
]
const RUN_FOOT_ANGLES: Array[float] = [-15, 0, 0, 30, 60, 40, 0, -20]
const RUN_HIPS: Array[int] = [-10, -9, -10, -11, -10, -9, -10, -11]
const RUN_LEAN: float = 10.0


## Legs (and hip bob) of run phase [param i].
static func _run_legs(i: int) -> Dictionary:
	var j: int = (i + 4) % 8
	return {
		&"hip": Vector2(0, RUN_HIPS[i]),
		&"nf": RUN_FEET[i], &"nfa": RUN_FOOT_ANGLES[i],
		&"ff": RUN_FEET[j], &"ffa": RUN_FOOT_ANGLES[j],
	}


## Arm swing of run phase [param i].
static func _run_arms(i: int) -> Dictionary:
	var s: float = cos(TAU * i / 8.0)
	return {&"na": Vector2(92 + 23 * s, 62 + 38 * s), &"fa": Vector2(92 - 32 * s, 48 - 60 * s)}


static func _run() -> Dictionary:
	var frames: Array[Dictionary] = []
	for i: int in 8:
		var f: Dictionary = {&"lean": RUN_LEAN}
		f.merge(_run_legs(i))
		f.merge(_run_arms(i))
		frames.append(_p(f))
	return _anim(&"run", 14.0, true, frames)


static func _skid() -> Dictionary:
	var base: Dictionary = {
		&"hip": Vector2(-1, -9), &"lean": -14.0,
		&"nf": Vector2(6, A), &"nfa": -25.0, &"ff": Vector2(-2, A), &"ffa": 0.0,
		&"na": Vector2(128, 100), &"fa": Vector2(35, -5),
	}
	var f1: Dictionary = base.duplicate()
	f1[&"off"] = Vector2(1, 0)
	f1[&"na"] = Vector2(124, 96)
	return _anim(&"skid", 14.0, true, [_p(base), _p(f1)])


# =============================================================================
# Air
# =============================================================================

static func _rise() -> Dictionary:
	var f0: Dictionary = _p({
		&"hip": Vector2(0, -12), &"lean": 4.0,
		&"nf": Vector2(3, -6.5), &"nfa": 20.0, &"ff": _plant(-2, 50), &"ffa": 50.0,
		&"na": Vector2(70, 25), &"fa": Vector2(-35, -70),
	})
	var f1: Dictionary = _p({
		&"hip": Vector2(0, -12), &"lean": 4.0,
		&"nf": Vector2(3, -7), &"nfa": 25.0, &"ff": Vector2(-2, -4.5), &"ffa": 45.0,
		&"na": Vector2(74, 30), &"fa": Vector2(-28, -62),
	})
	return _anim(&"rise", 10.0, true, [f0, f1])


static func _apex() -> Dictionary:
	var f0: Dictionary = _p({
		&"hip": Vector2(0, -12), &"lean": 6.0,
		&"nf": Vector2(3, -8), &"nfa": 10.0, &"ff": Vector2(-1, -7), &"ffa": 30.0,
		&"na": Vector2(55, 15), &"fa": Vector2(20, -25),
	})
	var f1: Dictionary = _p({
		&"hip": Vector2(0, -12), &"lean": 4.0,
		&"nf": Vector2(2.5, -6), &"nfa": 15.0, &"ff": Vector2(-1.5, -5.5), &"ffa": 35.0,
		&"na": Vector2(45, 5), &"fa": Vector2(-5, -45),
	})
	return _anim(&"apex", 12.0, false, [f0, f1])


static func _fall() -> Dictionary:
	var f0: Dictionary = _p({
		&"hip": Vector2(0, -11), &"lean": 2.0,
		&"nf": Vector2(2, -4.8), &"nfa": 15.0, &"ff": Vector2(-2.5, -5.8), &"ffa": 35.0,
		&"na": Vector2(40, -5), &"fa": Vector2(-25, -65), &"head": Vector2(0, 0),
	})
	var f1: Dictionary = _p({
		&"hip": Vector2(0, -11), &"lean": 2.0,
		&"nf": Vector2(2, -4.8), &"nfa": 18.0, &"ff": Vector2(-2.5, -5.5), &"ffa": 32.0,
		&"na": Vector2(34, -12), &"fa": Vector2(-35, -75),
	})
	return _anim(&"fall", 10.0, true, [f0, f1])


static func _land() -> Dictionary:
	var f0: Dictionary = _p({
		&"hip": Vector2(0, -7), &"lean": 16.0, &"head": Vector2(0, 1),
		&"nf": Vector2(3.5, A), &"ff": Vector2(-3.5, A),
		&"na": Vector2(55, 25), &"fa": Vector2(110, 125),
	})
	var f1: Dictionary = _p({
		&"hip": Vector2(0, -9), &"lean": 9.0,
		&"nf": Vector2(3, A), &"ff": Vector2(-3, A),
		&"na": Vector2(70, 32), &"fa": Vector2(105, 100),
	})
	var f2: Dictionary = _p({
		&"hip": Vector2(0, -10), &"lean": 3.0,
		&"nf": Vector2(3, A), &"ff": Vector2(-3, A),
		&"na": Vector2(78, 38), &"fa": Vector2(98, 88),
	})
	return _anim(&"land", 20.0, false, [f0, f1, f2], [1.0, 1.0, 1.4])


# =============================================================================
# Slide / crawl (must fit the 14px slide collision; tunnels are 16px tall)
# =============================================================================

static func _slide_pose(t: float) -> Dictionary:
	return _p({
		&"hip": Vector2(-1, -6), &"lean": -58.0, &"head": Vector2(2, 4),
		&"nf": Vector2(7, A), &"nfa": -55.0, &"ff": Vector2(-3, A), &"ffa": 10.0, &"fk": 1.0,
		&"na": Vector2(125 + t * 4, 160 - t * 4), &"fa": Vector2(10 - t * 5, -20),
	})


static func _slide_in() -> Dictionary:
	var f0: Dictionary = _p({
		&"hip": Vector2(0, -8), &"lean": -25.0, &"head": Vector2(1, 1),
		&"nf": Vector2(6, A), &"nfa": -35.0, &"ff": Vector2(-2, A),
		&"na": Vector2(115, 130), &"fa": Vector2(30, 0),
	})
	return _anim(&"slide_in", 24.0, false, [f0])


static func _slide() -> Dictionary:
	var f0: Dictionary = _slide_pose(0.0)
	var f1: Dictionary = _slide_pose(1.0)
	f1[&"off"] = Vector2(0, 0)
	return _anim(&"slide", 12.0, true, [f0, f1])


static func _crawl() -> Dictionary:
	var frames: Array[Dictionary] = []
	for i: int in 4:
		var s: float = sin(TAU * i / 4.0)
		frames.append(_p({
			&"hip": Vector2(-4, -5), &"lean": 78.0, &"head": Vector2(1, 2),
			&"nf": Vector2(-10 + s * 1.5, -3.2), &"nfa": 170.0, &"nk": -1.0,
			&"ff": Vector2(-10 - s * 1.5, -3.2), &"ffa": 170.0, &"fk": -1.0,
			# Elbows angled forward so the drill housing rests on the floor, not in it.
			&"na": Vector2(48 - s * 8, -2), &"fa": Vector2(60 + s * 8, 8),
		}))
	return _anim(&"crawl", 9.0, true, frames)


# =============================================================================
# Walls & ledges
# =============================================================================

## Back against the wall (wall at x = -7 in sprite space), facing out, Hollow Knight-style.
static func _wall_slide_pose(i: int) -> Dictionary:
	var sway: Array[float] = [0.0, 2.0, -1.0]
	return _p({
		&"hip": Vector2(0, -11), &"lean": -4.0, &"hv": &"down",
		&"nf": Vector2(3, -6.5), &"nfa": 25.0 + sway[i] * 2.0, &"ff": Vector2(-4.5, -4.5), &"ffa": -5.0,
		&"na": Vector2(78 + sway[i], 55 + sway[i] * 2.0), &"fa": Vector2(150 + sway[i], 172),
		&"off": Vector2(0, 1 if i == 1 else 0),
	})


static func _wall_slide() -> Dictionary:
	var frames: Array[Dictionary] = [_wall_slide_pose(0), _wall_slide_pose(1), _wall_slide_pose(2)]
	return _anim(&"wall_slide", 12.0, true, frames)


static func _wall_kick() -> Dictionary:
	var f0: Dictionary = _p({
		&"hip": Vector2(1, -10), &"lean": 14.0,
		&"nf": Vector2(-3, -6), &"nfa": 10.0, &"ff": Vector2(-6, -6), &"ffa": 0.0,
		&"na": Vector2(120, 110), &"fa": Vector2(140, 150),
	})
	var f1: Dictionary = _p({
		&"hip": Vector2(1, -12), &"lean": 24.0,
		&"nf": Vector2(-4, -5), &"nfa": 40.0, &"ff": Vector2(-7, -3.5), &"ffa": 50.0,
		&"na": Vector2(30, -10), &"fa": Vector2(-30, -55),
	})
	var f2: Dictionary = _p({
		&"hip": Vector2(0, -12), &"lean": 10.0,
		&"nf": Vector2(2, -6.5), &"nfa": 25.0, &"ff": Vector2(-3, -4.5), &"ffa": 45.0,
		&"na": Vector2(60, 20), &"fa": Vector2(-30, -65),
	})
	return _anim(&"wall_kick", 20.0, false, [f0, f1, f2])


## Facing the wall (wall face at x = +7). The bit is clipped at the wall so it reads as buried.
static func _bite_pose(spin: float, jitter: int, clip_x: float) -> Dictionary:
	return _p({
		&"hip": Vector2(-2, -10), &"lean": -8.0,
		&"nf": Vector2(5, -5.5), &"nfa": -55.0, &"ff": Vector2(3.5, -8.5), &"ffa": -50.0,
		&"na": Vector2(40, -28), &"fa": Vector2(70, 40), &"spin": spin,
		&"clip": Rect2(-100, -100, 100 + clip_x, 200), &"off": Vector2(jitter, 0),
	})


static func _bite_in() -> Dictionary:
	var f0: Dictionary = _bite_pose(0.0, 1, 10.0)
	f0[&"na"] = Vector2(25, -20)
	f0[&"hip"] = Vector2(-1, -11)
	var f1: Dictionary = _bite_pose(0.5, 0, 8.5)
	return _anim(&"bite_in", 24.0, false, [f0, f1])


static func _bite() -> Dictionary:
	var frames: Array[Dictionary] = [
		_bite_pose(0.0, 0, 8.5), _bite_pose(0.33, 1, 8.5), _bite_pose(0.66, 0, 8.5),
	]
	return _anim(&"bite", 20.0, true, frames)


## The drill hooks over the ledge like an ice axe and hauls the miner up.
static func _ledge() -> Dictionary:
	var f0: Dictionary = _p({
		&"hip": Vector2(-1, -11), &"lean": 6.0, &"hv": &"up",
		&"nf": Vector2(1, -4.6), &"nfa": 40.0, &"ff": Vector2(-2, -5.2), &"ffa": 50.0,
		&"na": Vector2(-75, 35), &"fa": Vector2(-70, -55),
	})
	var f1: Dictionary = _p({
		&"hip": Vector2(0, -12), &"lean": 14.0,
		&"nf": Vector2(3, -7), &"nfa": 30.0, &"ff": Vector2(-1, -4.5), &"ffa": 50.0,
		&"na": Vector2(-35, 55), &"fa": Vector2(-20, -60),
	})
	var f2: Dictionary = _p({
		&"hip": Vector2(1, -12), &"lean": 30.0,
		&"nf": Vector2(5, -9.5), &"nfa": 0.0, &"ff": Vector2(-2, -6), &"ffa": 50.0,
		&"na": Vector2(40, 85), &"fa": Vector2(55, 90),
	})
	var f3: Dictionary = _p({
		&"hip": Vector2(1, -9), &"lean": 18.0,
		&"nf": Vector2(4, A), &"ff": Vector2(-2, A),
		&"na": Vector2(70, 40), &"fa": Vector2(85, 70),
	})
	return _anim(&"ledge", 25.0, false, [f0, f1, f2, f3])


# =============================================================================
# Drill
# =============================================================================

const THRUST_ARM: Vector2 = Vector2(22, 2)


static func _thrust() -> Dictionary:
	var frames: Array[Dictionary] = []
	for i: int in 4:
		frames.append(_p({
			&"hip": Vector2(-1, -10), &"lean": 8.0,
			&"nf": Vector2(4, A), &"ff": Vector2(-5, A),
			&"na": THRUST_ARM, &"fa": Vector2(125, 85), &"spin": i * 0.25,
			&"off": Vector2(-1 if i % 2 == 1 else 0, 0),
		}))
	return _anim(&"thrust", 20.0, true, frames)


## Braced walk under the Drill Thrust: 6-phase near-leg cycle (phase 0 = heel strike in
## front, planted through phase 3, far leg 3 phases later). Planted feet move 2.9 px per
## frame, which matches the 58 px/s creep at 20 fps, so the boots don't skate. Tilted
## planted feet (phases 0 and 3) are lifted by _plant() so heel / toe stay on the floor.
const WALK_FOOT_ANGLES: Array[float] = [-10, 0, 0, 25, 35, 5]
const WALK_FEET: Array[Vector2] = [
	Vector2(3.5, A), Vector2(0.6, A), Vector2(-2.3, A), Vector2(-5.2, A),
	Vector2(-2.0, A - 2.5), Vector2(2.0, A - 1.5),
]


static func _walk_foot(n: int) -> Vector2:
	var foot: Vector2 = WALK_FEET[n]
	if foot.y == A:
		return _plant(foot.x, WALK_FOOT_ANGLES[n])
	return foot
const WALK_HIPS: Array[int] = [-10, -10, -11, -10, -10, -11]


## 12 frames = 2 leg cycles x 3 drill-spin cycles, so both loop cleanly. [param back]
## plays the leg cycle in reverse (backing off while drilling; facing is locked).
static func _thrust_walk(back: bool) -> Dictionary:
	var frames: Array[Dictionary] = []
	for i: int in 12:
		var n: int = (6 - i % 6) % 6 if back else i % 6
		var f: int = (n + 3) % 6
		frames.append(_p({
			&"hip": Vector2(-1, WALK_HIPS[n]), &"lean": 5.0 if back else 9.0,
			&"nf": _walk_foot(n), &"nfa": WALK_FOOT_ANGLES[n],
			&"ff": _walk_foot(f), &"ffa": WALK_FOOT_ANGLES[f],
			&"na": THRUST_ARM, &"fa": Vector2(125, 85), &"spin": (i % 4) * 0.25,
		}))
	return _anim(&"thrust_back" if back else &"thrust_walk", 20.0, true, frames)


static func _dash_windup() -> Dictionary:
	var f0: Dictionary = _p({
		&"hip": Vector2(-1, -9), &"lean": 22.0,
		&"nf": Vector2(3, A), &"ff": Vector2(-4, A),
		&"na": Vector2(150, 175), &"fa": Vector2(35, 10),
	})
	return _anim(&"dash_windup", 30.0, false, [f0])


static func _speed_lines_h(phase: int) -> Array:
	var fx: Array = []
	var rows: Array[int] = [-21, -15, -8]
	for k: int in rows.size():
		var x0: float = -10.0 - float((phase * 3 + k * 5) % 7)
		for x: int in 5 - k:
			fx.append([Vector2(x0 - x, rows[k]), LINE if x < 2 else LINE_DIM])
	return fx


static func _dash() -> Dictionary:
	var frames: Array[Dictionary] = []
	for i: int in 3:
		frames.append(_p({
			&"hip": Vector2(0, -9), &"lean": 45.0, &"head": Vector2(0, 0),
			&"nf": Vector2(3, -4.5), &"nfa": 20.0, &"ff": Vector2(-7, -5), &"ffa": 60.0,
			&"na": Vector2(8, 0), &"fa": Vector2(160, 172), &"spin": i / 3.0,
			&"flame": 2 + (i % 2), &"flame_dir": Vector2(-1, 0.15), &"fx": _speed_lines_h(i),
		}))
	return _anim(&"dash", 24.0, true, frames)


static func _dash_end() -> Dictionary:
	var f0: Dictionary = _p({
		&"hip": Vector2(0, -9), &"lean": 14.0,
		&"nf": Vector2(5, A), &"nfa": -20.0, &"ff": Vector2(-4, A),
		&"na": Vector2(55, 15), &"fa": Vector2(130, 140), &"flame": 1, &"flame_dir": Vector2(-1, 0.4),
	})
	var f1: Dictionary = _p({
		&"hip": Vector2(0, -10), &"lean": 7.0,
		&"nf": Vector2(4, A), &"ff": Vector2(-3, A),
		&"na": Vector2(72, 35), &"fa": Vector2(105, 95),
	})
	return _anim(&"dash_end", 16.0, false, [f0, f1])


static func _dive_tuck(spin: float) -> Dictionary:
	return _p({
		&"hip": Vector2(-1, -8), &"lean": 15.0, &"hv": &"down", &"head": Vector2(0, 1),
		&"nf": Vector2(0.5, -8.0), &"nfa": 35.0, &"ff": Vector2(-2.5, -7.0), &"ffa": 45.0,
		&"na": Vector2(84, 88), &"fa": Vector2(55, 115), &"spin": spin,
	})


static func _dive_stall() -> Dictionary:
	var f0: Dictionary = _p({
		&"hip": Vector2(0, -12), &"lean": -6.0, &"hv": &"up",
		&"nf": Vector2(3, -8.5), &"nfa": 15.0, &"ff": Vector2(-1, -8), &"ffa": 30.0,
		&"na": Vector2(-50, -80), &"fa": Vector2(-30, -60),
	})
	var f1: Dictionary = _dive_tuck(0.0)
	f1[&"na"] = Vector2(40, 75)
	return _anim(&"dive_stall", 30.0, false, [f0, f1])


static func _speed_lines_v(phase: int) -> Array:
	var fx: Array = []
	var cols: Array[int] = [-6, -1, 5]
	for k: int in cols.size():
		var y0: float = -30.0 - float((phase * 3 + k * 4) % 6)
		for y: int in 5 - (k % 2):
			fx.append([Vector2(cols[k], y0 - y), LINE if y < 2 else LINE_DIM])
	return fx


static func _dive() -> Dictionary:
	var frames: Array[Dictionary] = []
	for i: int in 3:
		var f: Dictionary = _dive_tuck(i / 3.0)
		f[&"fx"] = _speed_lines_v(i)
		f[&"off"] = Vector2(1 if i == 1 else 0, 0)
		frames.append(f)
	return _anim(&"dive", 24.0, true, frames)


static func _dive_impact() -> Dictionary:
	var floor_clip: Rect2 = Rect2(-100, -100, 200, 99.0)
	var f0: Dictionary = _p({
		&"hip": Vector2(0, -6), &"lean": 26.0, &"head": Vector2(0, 1), &"hv": &"down",
		&"nf": Vector2(4, A), &"ff": Vector2(-3.5, A),
		&"na": Vector2(75, 88), &"fa": Vector2(130, 150), &"clip": floor_clip,
	})
	var f1: Dictionary = _p({
		&"hip": Vector2(0, -8), &"lean": 16.0, &"hv": &"down",
		&"nf": Vector2(3.5, A), &"ff": Vector2(-3, A),
		&"na": Vector2(75, 80), &"fa": Vector2(115, 120), &"clip": floor_clip,
	})
	var f2: Dictionary = _p({
		&"hip": Vector2(0, -10), &"lean": 6.0,
		&"nf": Vector2(3, A), &"ff": Vector2(-3, A),
		&"na": Vector2(78, 50), &"fa": Vector2(100, 92),
	})
	return _anim(&"dive_impact", 14.0, false, [f0, f1, f2], [1.4, 1.0, 1.0])


static func _bounce() -> Dictionary:
	var f0: Dictionary = _dive_tuck(0.5)
	f0[&"na"] = Vector2(30, -20)
	f0[&"hip"] = Vector2(-1, -9)
	var f1: Dictionary = _p({
		&"hip": Vector2(0, -11), &"lean": 6.0, &"hv": &"up",
		&"nf": Vector2(2.5, -6.5), &"nfa": 25.0, &"ff": Vector2(-2, -5.5), &"ffa": 40.0,
		&"na": Vector2(10, -40), &"fa": Vector2(-50, -85),
	})
	var f2: Dictionary = _p({
		&"hip": Vector2(0, -12), &"lean": 4.0,
		&"nf": Vector2(3, -7), &"nfa": 25.0, &"ff": Vector2(-2, -4.5), &"ffa": 45.0,
		&"na": Vector2(65, 25), &"fa": Vector2(-30, -65),
	})
	return _anim(&"bounce", 18.0, false, [f0, f1, f2])


# =============================================================================
# Laser Pickaxe (far hand). The hitbox is live on frame 0, so frame 0 is the strike;
# the blade retracts on frames 2-3.
# =============================================================================

const GROUND_LUNGE: Dictionary = {&"nf": Vector2(5, A), &"ff": Vector2(-4, A), &"hip": Vector2(0, -10)}
const AIR_LEGS: Dictionary = {&"nf": Vector2(3, -6.5), &"nfa": 20.0, &"ff": Vector2(-3, -5),
	&"ffa": 40.0, &"hip": Vector2(0, -11)}


static func _with(base: Dictionary, legs: Dictionary) -> Dictionary:
	var d: Dictionary = base.duplicate()
	d.merge(legs, true)
	return _p(d)


static func _slash_side(air: bool) -> Dictionary:
	var legs: Dictionary = AIR_LEGS if air else GROUND_LUNGE
	var frames: Array[Dictionary] = [
		_with({&"lean": 18.0, &"fa": Vector2(8, 22), &"pick": 1, &"fa_front": true,
			&"na": Vector2(140, 160)}, legs),
		_with({&"lean": 20.0, &"fa": Vector2(48, 78), &"pick": 1, &"fa_front": true,
			&"na": Vector2(132, 145)}, legs),
		_with({&"lean": 12.0, &"fa": Vector2(78, 100), &"pick": 2, &"fa_front": true,
			&"na": Vector2(110, 110)}, legs),
		_with({&"lean": 6.0, &"fa": Vector2(92, 92), &"pick": 0,
			&"na": Vector2(90, 60)}, legs),
	]
	return _anim(&"slash_side_air" if air else &"slash_side", 18.0, false, frames)


static func _slash_up(air: bool) -> Dictionary:
	var legs: Dictionary = AIR_LEGS if air else {&"nf": Vector2(3, A), &"ff": Vector2(-3, A),
		&"hip": Vector2(0, -11)}
	var frames: Array[Dictionary] = [
		_with({&"lean": -6.0, &"hv": &"up", &"fa": Vector2(-82, -102), &"pick": 1,
			&"fa_front": true, &"na": Vector2(105, 95)}, legs),
		_with({&"lean": -4.0, &"hv": &"up", &"fa": Vector2(-55, -30), &"pick": 1,
			&"fa_front": true, &"na": Vector2(100, 85)}, legs),
		_with({&"lean": 0.0, &"fa": Vector2(15, 50), &"pick": 2, &"fa_front": true,
			&"na": Vector2(92, 70)}, legs),
		_with({&"lean": 2.0, &"fa": Vector2(80, 85), &"pick": 0, &"na": Vector2(85, 55)}, legs),
	]
	return _anim(&"slash_up_air" if air else &"slash_up", 18.0, false, frames)


## Running ground slashes: the upper body swings while the legs keep the run cycle. There
## is one animation per run phase the slash starts on (suffix _p0 to _p7); the legs advance
## one run frame per slash frame, so PlayerVisuals resumes the run on phase p + 4.
static func _run_slashes(up: bool) -> Array[Dictionary]:
	var source: Array = (_slash_up(false) if up else _slash_side(false))[&"frames"]
	# How far each frame's lean moves from the standing slash toward the run lean.
	var lean_mix: Array[float] = [0.35, 0.35, 0.5, 0.75]
	var out: Array[Dictionary] = []
	for p: int in 8:
		var frames: Array[Dictionary] = []
		for k: int in 4:
			var i: int = (p + k) % 8
			var f: Dictionary = (source[k] as Dictionary).duplicate()
			f.merge(_run_legs(i), true)
			f[&"lean"] = lerpf(f[&"lean"], RUN_LEAN, lean_mix[k])
			if k == 3:
				# Recovery: the arms settle halfway into the run swing that follows.
				var arms: Dictionary = _run_arms(i)
				f[&"na"] = (f[&"na"] as Vector2).lerp(arms[&"na"], 0.5)
				f[&"fa"] = (f[&"fa"] as Vector2).lerp(arms[&"fa"], 0.5)
			frames.append(f)
		var anim_name: String = "run_slash_%s_p%d" % ["up" if up else "side", p]
		out.append(_anim(StringName(anim_name), 18.0, false, frames))
	return out


static func _slash_down() -> Dictionary:
	var tuck: Dictionary = {&"nf": Vector2(3, -9), &"nfa": 20.0, &"ff": Vector2(-2, -8),
		&"ffa": 35.0, &"hip": Vector2(0, -13)}
	var frames: Array[Dictionary] = [
		_with({&"lean": 10.0, &"hv": &"down", &"fa": Vector2(82, 92), &"pick": 1, &"pick_side": -1.0,
			&"fa_front": true, &"na": Vector2(40, 0)}, tuck),
		_with({&"lean": 8.0, &"hv": &"down", &"fa": Vector2(100, 115), &"pick": 1,
			&"pick_side": -1.0, &"fa_front": true, &"na": Vector2(45, 10)}, tuck),
		_with({&"lean": 4.0, &"fa": Vector2(105, 100), &"pick": 2, &"na": Vector2(55, 20)}, AIR_LEGS),
		_with({&"lean": 2.0, &"fa": Vector2(-10, -50), &"pick": 0, &"na": Vector2(45, 0)}, AIR_LEGS),
	]
	return _anim(&"slash_down", 18.0, false, frames)


static func _wall_slash() -> Dictionary:
	var frames: Array[Dictionary] = []
	var arms: Array[Vector2] = [Vector2(8, 22), Vector2(48, 78), Vector2(78, 100), Vector2(92, 92)]
	var picks: Array[int] = [1, 1, 2, 0]
	for i: int in 4:
		var f: Dictionary = _wall_slide_pose(0)
		f[&"fa"] = arms[i]
		f[&"pick"] = picks[i]
		f[&"fa_front"] = picks[i] > 0
		f[&"hv"] = &"base"
		f[&"lean"] = 4.0
		frames.append(f)
	return _anim(&"wall_slash", 18.0, false, frames)


# =============================================================================
# Damage / items
# =============================================================================

static func _hurt() -> Dictionary:
	var f0: Dictionary = _p({
		&"hip": Vector2(-1, -11), &"lean": -20.0, &"hv": &"up", &"head": Vector2(-1, 0),
		&"nf": Vector2(3, -5.2), &"nfa": 20.0, &"ff": Vector2(-3, -5.2), &"ffa": 30.0,
		&"na": Vector2(-20, -50), &"fa": Vector2(-125, -150),
	})
	var f1: Dictionary = f0.duplicate()
	f1[&"na"] = Vector2(-10, -40)
	f1[&"fa"] = Vector2(-135, -160)
	f1[&"off"] = Vector2(-1, 0)
	return _anim(&"hurt", 12.0, true, [f0, f1])


## TODO [Phase 2+]: wired up when healing items exist. Injector to the chest, glow pulses.
static func _heal() -> Dictionary:
	var frames: Array[Dictionary] = []
	var glow: Array[float] = [0.0, 0.4, 1.0, 0.7, 0.3, 0.1]
	for i: int in 6:
		frames.append(_p({
			&"hip": Vector2(0, -11), &"lean": 4.0, &"hv": &"down",
			&"nf": Vector2(3, A), &"ff": Vector2(-3, A),
			&"na": Vector2(85, 55), &"fa": Vector2(62, -85), &"fa_front": true,
			&"item": 1, &"glow": glow[i],
		}))
	return _anim(&"heal", 8.0, true, frames)
