class_name HealthComponent
extends Node
## Reusable hit points. Owners decide what "death" means (respawn, drop loot, etc.).

signal health_changed(current: float, maximum: float)
signal damaged(amount: float, source: Node)
signal healed(amount: float)
signal died

@export var max_health: float = 5.0
## Takes hits (emits damaged) but never loses health. Used for gym pogo targets.
@export var invincible: bool = false

var current: float = 0.0


func _ready() -> void:
	current = max_health


func damage(amount: float, source: Node = null) -> void:
	if is_dead() or amount <= 0.0:
		return
	damaged.emit(amount, source)
	if invincible:
		return
	current = maxf(current - amount, 0.0)
	health_changed.emit(current, max_health)
	if current <= 0.0:
		died.emit()


## TODO [Phase 2+]: Nano-Patches, bioluminescent cave flora and corporate med-kits all
## route through heal(); none of them exist in the Phase 1 gym.
func heal(amount: float) -> void:
	if is_dead() or amount <= 0.0:
		return
	current = minf(current + amount, max_health)
	healed.emit(amount)
	health_changed.emit(current, max_health)


func reset() -> void:
	current = max_health
	health_changed.emit(current, max_health)


func is_dead() -> bool:
	return current <= 0.0


func get_ratio() -> float:
	return current / max_health if max_health > 0.0 else 0.0
