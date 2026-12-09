class_name TestDummy
extends CharacterBody2D
## Gym target. Reacts to the Pickaxe, Drill Thrust, Drill Dash and Drill Dive bounce.
## Variants (set per instance):
## - armored: only &"armor_shred" hits (Drill Thrust) strip armor; others "clink".
## - suspended: floats on a spring at its spawn point (Drill Dive pogo target).
## - goop_node: purple symbiote node; Drill Dive bounces off it with the high goop bounce.
## - invincible: never dies (keeps pogo chains going).

@export_group("Nodes")
@export var health: HealthComponent
@export var hurtbox: Hurtbox
@export var visual: Node2D
@export var body_polygon: Polygon2D
@export var armor_visual: CanvasItem
@export var hp_fill: ColorRect
@export var armor_fill: ColorRect
@export var body_shape: CollisionShape2D

@export_group("Variant")
@export var armored: bool = false
@export var suspended: bool = false
@export var goop_node: bool = false
@export var invincible: bool = false

@export_group("Tuning")
@export var max_armor: float = 3.0
@export var respawn_time: float = 2.0
@export var gravity: float = 900.0
@export var max_fall_speed: float = 400.0
@export var ground_friction: float = 700.0
@export var knockback_scale: float = 1.0
@export var clink_knockback_scale: float = 0.25
@export var suspended_spring: float = 90.0
@export var suspended_damping: float = 10.0
@export var flash_duration: float = 0.08
@export var armor_tag: StringName = &"armor_shred"
@export var goop_color: Color = Color(0.5, 0.2, 0.7)
@export var floating_text_rise: float = 14.0
@export var floating_text_time: float = 0.5
@export var floating_text_size: int = 8
## Minimum seconds between floating texts (Drill Thrust ticks 10x/sec).
@export var floating_text_min_interval: float = 0.2

var armor: float = 0.0
var _anchor: Vector2 = Vector2.ZERO
var _flash_timer: float = 0.0
var _dead: bool = false
var _flash_material: ShaderMaterial
var _hp_bar_width: float = 16.0
var _text_material: CanvasItemMaterial
var _last_text_msec: int = -100000


func _ready() -> void:
	var ok: bool = health != null and hurtbox != null and visual != null and body_shape != null
	assert(ok, "TestDummy '%s': missing node references." % name)
	if not ok:
		push_warning("TestDummy '%s': missing node references; disabled." % name)
		set_physics_process(false)
		return
	_anchor = global_position
	_flash_material = visual.material as ShaderMaterial
	_text_material = CanvasItemMaterial.new()
	_text_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	if hp_fill != null:
		_hp_bar_width = hp_fill.size.x
	health.invincible = invincible
	hurtbox.auto_apply_damage = false
	hurtbox.hit_received.connect(_on_hit)
	health.died.connect(_on_died)
	_reset_state()


func _physics_process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer = maxf(_flash_timer - delta, 0.0)
	if _flash_material != null:
		_flash_material.set_shader_parameter(&"flash_amount", 1.0 if _flash_timer > 0.0 else 0.0)
	if _dead:
		return
	if suspended:
		velocity += (_anchor - global_position) * suspended_spring * delta
		velocity = velocity.lerp(Vector2.ZERO, clampf(suspended_damping * delta, 0.0, 1.0))
		global_position += velocity * delta
	else:
		velocity.y = minf(velocity.y + gravity * delta, max_fall_speed)
		if is_on_floor():
			velocity.x = move_toward(velocity.x, 0.0, ground_friction * delta)
		move_and_slide()


func _on_hit(hitbox: Hitbox) -> void:
	if _dead:
		return
	var knockback: Vector2 = hitbox.get_knockback_for(self) * knockback_scale
	_flash_timer = flash_duration
	if armored and armor > 0.0:
		if hitbox.has_tag(armor_tag):
			armor = maxf(armor - hitbox.damage, 0.0)
			_spawn_text("SHRED", Color(1.0, 0.7, 0.3))
			if armor <= 0.0:
				_spawn_text("ARMOR BROKEN", Color(1.0, 0.45, 0.2))
				_refresh_variant()
		else:
			knockback *= clink_knockback_scale
			_spawn_text("CLINK", Color(0.7, 0.75, 0.8))
		velocity += knockback
		_refresh_bars()
		return
	health.damage(hitbox.damage, hitbox.source)
	velocity += knockback
	_spawn_text(_format_damage(hitbox.damage), Color(1.0, 0.95, 0.85))
	_refresh_bars()


func _on_died() -> void:
	_dead = true
	visual.visible = false
	hurtbox.invulnerable = true
	body_shape.set_deferred(&"disabled", true)
	EventBus.entity_destroyed.emit(self)
	get_tree().create_timer(respawn_time).timeout.connect(_respawn)


func _respawn() -> void:
	global_position = _anchor
	velocity = Vector2.ZERO
	health.reset()
	body_shape.set_deferred(&"disabled", false)
	visual.visible = true
	hurtbox.invulnerable = false
	_dead = false
	_reset_state()


func _reset_state() -> void:
	armor = max_armor if armored else 0.0
	_refresh_variant()
	_refresh_bars()


func _refresh_variant() -> void:
	var has_armor: bool = armored and armor > 0.0
	if armor_visual != null:
		armor_visual.visible = has_armor
	if armor_fill != null:
		armor_fill.visible = has_armor
	if goop_node:
		hurtbox.surface_kind = &"goop"
		if body_polygon != null:
			body_polygon.color = goop_color
	elif has_armor:
		hurtbox.surface_kind = &"armor"
	else:
		hurtbox.surface_kind = &"flesh"


func _refresh_bars() -> void:
	if hp_fill != null:
		hp_fill.size.x = _hp_bar_width * health.get_ratio()
		hp_fill.visible = not invincible
	if armor_fill != null and max_armor > 0.0:
		armor_fill.size.x = _hp_bar_width * (armor / max_armor)


func _format_damage(amount: float) -> String:
	return str(int(amount)) if is_equal_approx(amount, roundf(amount)) else "%.1f" % amount


func _spawn_text(text: String, color: Color) -> void:
	var parent: Node = get_parent()
	var now: int = Time.get_ticks_msec()
	if parent == null or now - _last_text_msec < int(floating_text_min_interval * 1000.0):
		return
	_last_text_msec = now
	var label: Label = Label.new()
	label.text = text
	label.material = _text_material
	label.add_theme_font_size_override(&"font_size", floating_text_size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_color_override(&"font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	label.add_theme_constant_override(&"outline_size", 2)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(64.0, 12.0)
	label.z_index = 50
	parent.add_child(label)
	label.global_position = global_position + Vector2(-32.0 + randf_range(-4.0, 4.0), -44.0)
	var tween: Tween = label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, ^"position:y", label.position.y - floating_text_rise, floating_text_time)
	tween.tween_property(label, ^"modulate:a", 0.0, floating_text_time).set_delay(floating_text_time * 0.4)
	tween.chain().tween_callback(label.queue_free)
