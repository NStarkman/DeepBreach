class_name BrittleBlock
extends StaticBody2D
## BrittleTerrain: shattered by hits tagged &"brittle" (Drill Thrust, Drill Dive) or by
## direct drill contact (Player.try_break_brittle). Respawns in the gym so stations
## stay repeatable; it waits until nothing is standing inside its footprint.

@export var collision: CollisionShape2D
@export var visual: CanvasItem
@export var hurtbox: Hurtbox
## Seconds before the block reforms. 0 = never.
@export var respawn_time: float = 4.0
@export var respawn_retry_time: float = 0.5
@export var break_screenshake: float = 0.2
@export var debris_color: Color = Color(0.8, 0.68, 0.45)
@export var debris_count: int = 5
@export var debris_fall_distance: float = 24.0
@export var debris_time: float = 0.45

var is_broken: bool = false


func _ready() -> void:
	var ok: bool = collision != null and visual != null and hurtbox != null
	assert(ok, "BrittleBlock '%s': missing node references." % name)
	if not ok:
		push_warning("BrittleBlock '%s': missing node references." % name)
		return
	hurtbox.hit_received.connect(_on_hit)


func break_block() -> void:
	if is_broken:
		return
	is_broken = true
	collision.set_deferred(&"disabled", true)
	hurtbox.invulnerable = true
	visual.visible = false
	EventBus.screenshake_requested.emit(break_screenshake)
	EventBus.entity_destroyed.emit(self)
	_spawn_debris()
	if respawn_time > 0.0:
		get_tree().create_timer(respawn_time).timeout.connect(_try_respawn)


func _on_hit(_hitbox: Hitbox) -> void:
	break_block()


func _try_respawn() -> void:
	if _is_occupied():
		get_tree().create_timer(respawn_retry_time).timeout.connect(_try_respawn)
		return
	is_broken = false
	collision.set_deferred(&"disabled", false)
	hurtbox.invulnerable = false
	visual.visible = true


func _is_occupied() -> bool:
	var params: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	params.shape = collision.shape
	params.transform = collision.global_transform
	params.collision_mask = PhysicsLayers.ACTOR_MASK
	return not get_world_2d().direct_space_state.intersect_shape(params, 1).is_empty()


func _spawn_debris() -> void:
	var rect: RectangleShape2D = collision.shape as RectangleShape2D
	var extents: Vector2 = rect.size * 0.5 if rect != null else Vector2(8.0, 8.0)
	var center: Vector2 = collision.global_position
	for i: int in debris_count:
		var chunk: ColorRect = ColorRect.new()
		chunk.color = debris_color
		chunk.size = Vector2(2.0, 2.0)
		chunk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		get_parent().add_child(chunk)
		chunk.global_position = center + Vector2(randf_range(-extents.x, extents.x), randf_range(-extents.y, extents.y))
		var drift: Vector2 = Vector2(randf_range(-10.0, 10.0), debris_fall_distance)
		var tween: Tween = chunk.create_tween()
		tween.set_parallel(true)
		tween.tween_property(chunk, ^"position", chunk.position + drift, debris_time) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(chunk, ^"modulate:a", 0.0, debris_time)
		tween.chain().tween_callback(chunk.queue_free)
