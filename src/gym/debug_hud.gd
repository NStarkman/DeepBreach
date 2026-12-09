class_name DebugHud
extends CanvasLayer
## Live telemetry for feel tuning (F1 toggles). Shows state, velocity (vx turns amber
## above max_run_speed to confirm Soft Momentum Preservation), drill heat, feel timers
## and active input buffers.

@export var player: Player
@export var hud_theme: Theme
@export var start_visible: bool = true
@export var panel_width: float = 128.0
@export var overspeed_color: Color = Color(1.0, 0.72, 0.2)
@export var active_color: Color = Color(0.55, 1.0, 0.75)
@export var dim_color: Color = Color(0.55, 0.6, 0.66)
@export var hot_color: Color = Color(1.0, 0.35, 0.2)
@export var heat_bar_segments: int = 14
@export_multiline var controls_text: String = "A/D move  SPACE jump  J/Z pickaxe  K/X drill (hold: thrust, air+S: dive, wall: bite)\nSHIFT/L dash  C or S+dash slide  S+SPACE drop  F1 HUD  R reset"

var _label: RichTextLabel
var _controls: Label


func _ready() -> void:
	layer = 50
	assert(player != null, "DebugHud: player reference is not set.")
	if player == null:
		push_warning("DebugHud: player reference is not set; HUD disabled.")
		set_process(false)
		return
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.6)
	style.set_content_margin_all(3.0)

	var panel: PanelContainer = PanelContainer.new()
	panel.theme = hud_theme
	panel.position = Vector2(4.0, 4.0)
	panel.custom_minimum_size = Vector2(panel_width, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(&"panel", style)
	add_child(panel)

	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.custom_minimum_size = Vector2(panel_width - 6.0, 0.0)
	panel.add_child(_label)

	_controls = Label.new()
	_controls.theme = hud_theme
	_controls.text = controls_text
	_controls.add_theme_font_size_override(&"font_size", 5)
	_controls.add_theme_color_override(&"font_color", dim_color)
	_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls.anchor_top = 1.0
	_controls.anchor_bottom = 1.0
	_controls.offset_left = 4.0
	_controls.offset_top = -2.0
	_controls.offset_bottom = -2.0
	_controls.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_controls)

	visible = start_visible


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_toggle"):
		visible = not visible
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if visible and player != null:
		_label.text = _compose()


func _compose() -> String:
	var p: Player = player
	var lines: PackedStringArray = PackedStringArray()

	lines.append("[b]%s[/b]  [color=#%s]prev %s[/color]" % [
		p.state_machine.get_current_name(), dim_color.to_html(false), p.state_machine.previous_state_name])

	var vx_text: String = "%6.1f" % p.velocity.x
	if absf(p.velocity.x) > p.stats.max_run_speed + 0.5:
		vx_text = _colored(vx_text, overspeed_color)
	lines.append("vx %s   vy %6.1f" % [vx_text, p.velocity.y])
	lines.append("floor %s  goop %s  face %s  airdash %s" % [
		_flag(p.is_on_floor()), _flag(p.on_goop), "R" if p.facing > 0 else "L", _flag(p.air_dash_available)])

	var ratio: float = p.heat.get_ratio()
	var filled: int = int(round(ratio * heat_bar_segments))
	var bar: String = "|".repeat(filled) + ".".repeat(heat_bar_segments - filled)
	var heat_color: Color = hot_color if p.heat.is_overheated or ratio > 0.75 else active_color
	var heat_line: String = "HEAT %s %3d%%" % [_colored(bar, heat_color), int(ratio * 100.0)]
	if p.heat.is_overheated:
		heat_line += "  " + _colored("OVERHEAT %.2fs" % p.heat.lockout_remaining, hot_color)
	lines.append(heat_line)

	var bite_state: Node = p.state_machine.states.get(Player.S_WALL_BITE)
	var bite_left: float = 0.0
	if bite_state != null and bite_state.has_method(&"get_time_remaining"):
		bite_left = bite_state.call(&"get_time_remaining")
	lines.append("coyote %s  wallCoy %s%s" % [
		_timer(p.coyote_timer), _timer(p.wall_coyote_timer),
		" (bite)" if p.wall_coyote_timer > 0.0 and p.wall_coyote_from_bite else ""])
	lines.append("bite %s  kickLock %s  drop %s" % [
		_timer(bite_left), _timer(p.wall_kick_lock_timer), _timer(p.drop_through_timer)])
	lines.append("dashCD %s  pickCD %s  iframes %s" % [
		_timer(p.dash_cooldown_timer), _timer(p.pickaxe_cooldown_timer), _timer(p.invuln_timer)])

	var buffers: PackedStringArray = PackedStringArray()
	for action: StringName in [Player.BUF_JUMP, Player.BUF_DASH, Player.BUF_DIVE, Player.BUF_ATTACK]:
		buffers.append("%s %s" % [action, _timer(p.input_buffer.get_remaining(action))])
	lines.append("BUF " + "  ".join(buffers))
	lines.append("HP %.1f / %.1f" % [p.health.current, p.health.max_health])
	return "\n".join(lines)


func _timer(value: float) -> String:
	if value <= 0.0:
		return _colored("--", dim_color)
	return _colored("%.2f" % value, active_color)


func _flag(value: bool) -> String:
	return _colored("Y", active_color) if value else _colored("n", dim_color)


func _colored(text: String, color: Color) -> String:
	return "[color=#%s]%s[/color]" % [color.to_html(false), text]
