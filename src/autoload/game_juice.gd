extends Node
## Centralized game-feel services (autoload "GameJuice").
## - Hitstop: freezes the world via Engine.time_scale and ends on real (unscaled) time.
## - Camera trauma: forwards to EventBus.screenshake_requested.
## Physics frames keep running during hitstop (with delta = 0), so the player can still
## capture input presses; InputBufferComponent freezes its timers so those presses fire on
## the first frame after the freeze ends.

## Time scale applied while frozen. 0.0 = full freeze.
@export var hitstop_time_scale: float = 0.0
## Hard cap so overlapping requests can never lock the game for long.
@export var max_hitstop_duration: float = 0.25

var _frozen: bool = false
var _hitstop_end_usec: int = 0
var _restore_time_scale: float = 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	EventBus.hitstop_requested.connect(hitstop)


func _process(_delta: float) -> void:
	if _frozen and Time.get_ticks_usec() >= _hitstop_end_usec:
		_end_hitstop()


## Freeze the game for [param duration] seconds of real time. Overlapping requests extend
## the freeze to whichever ends last; they do not stack.
func hitstop(duration: float) -> void:
	if duration <= 0.0:
		return
	var clamped: float = minf(duration, max_hitstop_duration)
	var end_usec: int = Time.get_ticks_usec() + int(clamped * 1_000_000.0)
	if not _frozen:
		_frozen = true
		_restore_time_scale = Engine.time_scale
		Engine.time_scale = hitstop_time_scale
	_hitstop_end_usec = maxi(_hitstop_end_usec, end_usec)


func is_frozen() -> bool:
	return _frozen


## Add camera trauma (0..1). Kept here so gameplay code has one place to ask for juice.
func add_trauma(amount: float) -> void:
	EventBus.screenshake_requested.emit(amount)


func _end_hitstop() -> void:
	_frozen = false
	Engine.time_scale = _restore_time_scale
