class_name MinerAnchors
extends Resource
## Per-frame anchor points baked by the Sprite Forge (tools/sprite_forge), in sprite
## space facing right, relative to the feet origin. PlayerVisuals moves the headlamp
## light and the spark emitter to follow the art.

## Helmet lamp lens, per animation, one entry per frame.
@export var lamp: Dictionary[StringName, PackedVector2Array] = {}
## Where sparks emit (drill tip, or the gloved hand scraping the wall), per frame.
@export var spark: Dictionary[StringName, PackedVector2Array] = {}


func get_point(table: Dictionary[StringName, PackedVector2Array], anim: StringName, frame: int,
		fallback: Vector2) -> Vector2:
	var points: PackedVector2Array = table.get(anim, PackedVector2Array())
	if points.is_empty():
		return fallback
	return points[clampi(frame, 0, points.size() - 1)]
