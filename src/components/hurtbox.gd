class_name Hurtbox
extends Area2D
## Damage-receiving area. Hitboxes on a different team call receive_hit().
## Owners either let it apply damage to a HealthComponent automatically or handle
## hit_received themselves (armor, i-frames, custom reactions).

signal hit_received(hitbox: Hitbox)

@export var team: StringName = &"enemy"
@export var health_component: HealthComponent
@export var auto_apply_damage: bool = true
## What a Drill Dive bounces off: &"flesh", &"armor", &"brittle" or &"goop" (high bounce).
@export var surface_kind: StringName = &"flesh"
@export var bounceable: bool = true
## If set, only hitboxes carrying at least one of these tags can hit (e.g. brittle rock).
@export var required_tags: Array[StringName] = []

var invulnerable: bool = false


func _ready() -> void:
	monitoring = false
	monitorable = true


func receive_hit(hitbox: Hitbox) -> bool:
	if invulnerable:
		return false
	if not required_tags.is_empty():
		var allowed: bool = false
		for tag: StringName in required_tags:
			if hitbox.has_tag(tag):
				allowed = true
				break
		if not allowed:
			return false
	if auto_apply_damage and health_component != null:
		health_component.damage(hitbox.damage, hitbox.source)
	hit_received.emit(hitbox)
	return true
