class_name Hitbox
extends Area2D
## Damage-dealing area. While active it scans overlapping Hurtboxes every physics tick.
## rehit_interval > 0 makes it multi-hit (Drill Thrust ticks); 0 = once per activation.
## Monitoring stays on permanently and "active" gates hits, so activating a hitbox
## registers overlaps on the same frame with no physics-server round trip.

signal hit_landed(hurtbox: Hurtbox)

@export var team: StringName = &"player"
## Node used to work out knockback direction. Falls back to the hitbox position.
@export var source: Node2D
@export var active_on_start: bool = false

@export_group("Attack")
@export var damage: float = 1.0
## Knockback in pixels/second. X is mirrored to push away from the source.
@export var knockback: Vector2 = Vector2(100.0, -60.0)
## Free-form tags read by receivers, e.g. &"armor_shred", &"brittle", &"pogo".
@export var tags: Array[StringName] = []
@export var rehit_interval: float = 0.0
@export var hitstop: float = 0.0
@export var screenshake: float = 0.0

var active: bool = false
var _hit_cooldowns: Dictionary[int, float] = {}


func _ready() -> void:
	monitoring = true
	monitorable = false
	active = active_on_start


func activate() -> void:
	active = true
	_hit_cooldowns.clear()


func deactivate() -> void:
	active = false
	_hit_cooldowns.clear()


func has_tag(tag: StringName) -> bool:
	return tags.has(tag)


func get_knockback_for(target: Node2D) -> Vector2:
	var origin: Vector2 = source.global_position if source != null else global_position
	var dir_x: float = signf(target.global_position.x - origin.x)
	if dir_x == 0.0:
		dir_x = 1.0
	return Vector2(knockback.x * dir_x, knockback.y)


func _physics_process(delta: float) -> void:
	if not active or GameJuice.is_frozen():
		return
	for id: int in _hit_cooldowns.keys():
		_hit_cooldowns[id] -= delta
	for area: Area2D in get_overlapping_areas():
		var hurtbox: Hurtbox = area as Hurtbox
		if hurtbox == null or hurtbox.team == team:
			continue
		var id: int = hurtbox.get_instance_id()
		if _hit_cooldowns.has(id) and (rehit_interval <= 0.0 or _hit_cooldowns[id] > 0.0):
			continue
		if not hurtbox.receive_hit(self):
			continue
		_hit_cooldowns[id] = rehit_interval
		if hitstop > 0.0:
			EventBus.hitstop_requested.emit(hitstop)
		if screenshake > 0.0:
			EventBus.screenshake_requested.emit(screenshake)
		EventBus.damage_dealt.emit(hurtbox.get_parent(), damage, source)
		hit_landed.emit(hurtbox)
		if not active:
			break
