class_name HeatComponent
extends Node
## Drill Heat (0..max_heat). Builds on drill use, cools after an idle delay and locks
## the drill out on overheat. The Laser Pickaxe, Slide and Jump never check heat.
## Ticked explicitly by the owner so it freezes during hitstop with everything else.

signal heat_changed(heat: float, max_heat: float)
signal overheated
signal recovered

var stats: PlayerStats
var heat: float = 0.0
var is_overheated: bool = false
var lockout_remaining: float = 0.0
var _cool_delay_remaining: float = 0.0


func configure(p_stats: PlayerStats) -> void:
	stats = p_stats
	assert(stats != null, "HeatComponent: PlayerStats is required.")


## Drill actions may start only below 100% heat and outside an overheat lockout.
func can_use() -> bool:
	return not is_overheated and heat < stats.max_heat


func get_ratio() -> float:
	return heat / stats.max_heat if stats.max_heat > 0.0 else 0.0


func add_burst(amount: float) -> void:
	if is_overheated or amount <= 0.0:
		return
	_cool_delay_remaining = stats.heat_cool_delay
	_set_heat(heat + amount)
	if heat >= stats.max_heat:
		_trigger_overheat()


func add_continuous(rate_per_second: float, delta: float) -> void:
	add_burst(rate_per_second * delta)


## Successful Drill Dive bounces refund heat to reward pogo chains.
func refund(amount: float) -> void:
	if is_overheated:
		return
	_set_heat(heat - amount)


func tick(delta: float) -> void:
	if is_overheated:
		lockout_remaining -= delta
		if lockout_remaining <= 0.0:
			lockout_remaining = 0.0
			is_overheated = false
			_set_heat(0.0, true)
			recovered.emit()
			EventBus.overheat_ended.emit()
		return
	if _cool_delay_remaining > 0.0:
		_cool_delay_remaining -= delta
		return
	if heat > 0.0:
		_set_heat(heat - stats.heat_cool_rate * delta)


func reset() -> void:
	var was_overheated: bool = is_overheated
	is_overheated = false
	lockout_remaining = 0.0
	_cool_delay_remaining = 0.0
	_set_heat(0.0, true)
	if was_overheated:
		recovered.emit()
		EventBus.overheat_ended.emit()


func _trigger_overheat() -> void:
	is_overheated = true
	lockout_remaining = stats.overheat_lockout
	_set_heat(stats.max_heat, true)
	overheated.emit()
	EventBus.overheat_started.emit()


func _set_heat(value: float, force_emit: bool = false) -> void:
	var clamped: float = clampf(value, 0.0, stats.max_heat)
	if not force_emit and is_equal_approx(clamped, heat):
		return
	heat = clamped
	heat_changed.emit(heat, stats.max_heat)
	EventBus.heat_changed.emit(heat, stats.max_heat, is_overheated)
