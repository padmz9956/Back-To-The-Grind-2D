class_name ClockDebugPanel
extends CanvasLayer

## Debug overlay for GameClock: pause, speed, skip an hour, jump to a time.
##
## GameClock creates one of these itself, hidden. Press F1 (or use
## GameClock.set_debug_panel_visible()) to show it. Every button has a hotkey,
## so you can drive the day without opening the panel:
##
##   F1  show / hide this panel          F5  jump to 09:00
##   F2  pause / resume time             F6  jump to 18:00
##   F3  skip one hour                   F7  HUD on / off
##   F4  cycle speed (x1, x5, x20, x60)
##
## The actions are registered with InputMap at runtime, so nothing has to be set
## up in Project Settings. Delete this file and its preload in GameClock when
## you ship if you would rather not have a debug overlay in the build.
##
## It only listens to minute_changed (time passing, which includes any jump,
## since a jump replays its minutes) and time_paused (the status line and the
## pause button). Its own buttons refresh it directly.

const ACTION_TOGGLE: StringName = &"clock_debug_toggle"
const ACTION_PAUSE: StringName = &"clock_debug_pause"
const ACTION_SKIP_HOUR: StringName = &"clock_debug_skip_hour"
const ACTION_SPEED: StringName = &"clock_debug_speed"
const ACTION_MORNING: StringName = &"clock_debug_morning"
const ACTION_EVENING: StringName = &"clock_debug_evening"
const ACTION_HUD: StringName = &"clock_debug_hud"

const SPEEDS: PackedFloat32Array = [1.0, 5.0, 20.0, 60.0]
const TEXT_COLOR: Color = Color(0.90, 0.92, 0.95, 1)
const MUTED_COLOR: Color = Color(0.68, 0.71, 0.76, 1)
const ACCENT_COLOR: Color = Color(1.0, 0.85, 0.42, 1)
const PANEL_BG: Color = Color(0.07, 0.08, 0.10, 0.90)
const PANEL_BORDER: Color = Color(1.0, 0.85, 0.42, 0.7)

var _clock: Node = null
var _panel: PanelContainer = null
var _status: Label = null
var _pause_button: Button = null
var _speed_button: Button = null
var _speed_index: int = 0
var _paused: bool = false
var _shown: bool = false

func _ready() -> void:
	layer = 95
	_register_input_actions()
	_build()

	_clock = get_node_or_null("/root/GameClock")
	if _clock == null:
		push_warning("ClockDebugPanel: GameClock is missing; the panel is inert.")
		return
	_clock.minute_changed.connect(_on_minute_changed)
	_clock.time_paused.connect(_on_time_paused)
	_clock.time_scale_changed.connect(_on_time_scale_changed)
	_speed_index = _speed_index_for(float(_clock.time_scale))
	set_panel_visible(false)

# --- Input --------------------------------------------------------------
func _register_input_actions() -> void:
	_add_action(ACTION_TOGGLE, KEY_F1)
	_add_action(ACTION_PAUSE, KEY_F2)
	_add_action(ACTION_SKIP_HOUR, KEY_F3)
	_add_action(ACTION_SPEED, KEY_F4)
	_add_action(ACTION_MORNING, KEY_F5)
	_add_action(ACTION_EVENING, KEY_F6)
	_add_action(ACTION_HUD, KEY_F7)

func _add_action(action: StringName, keycode: Key) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var event := InputEventKey.new()
	event.keycode = keycode
	InputMap.action_add_event(action, event)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(ACTION_TOGGLE):
		set_panel_visible(not _shown)
	elif event.is_action_pressed(ACTION_PAUSE):
		_toggle_pause()
	elif event.is_action_pressed(ACTION_SKIP_HOUR):
		_skip_hour()
	elif event.is_action_pressed(ACTION_SPEED):
		_cycle_speed()
	elif event.is_action_pressed(ACTION_MORNING):
		_jump_to(9, 0)
	elif event.is_action_pressed(ACTION_EVENING):
		_jump_to(18, 0)
	elif event.is_action_pressed(ACTION_HUD):
		_toggle_hud()
	else:
		return
	get_viewport().set_input_as_handled()

# --- Panel --------------------------------------------------------------
func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.offset_left = 10.0
	_panel.offset_top = 10.0
	_panel.offset_right = 262.0
	_panel.offset_bottom = 210.0

	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.border_color = PANEL_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 4)
	_panel.add_child(column)

	var title := Label.new()
	title.text = "GAME CLOCK  (debug)"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", ACCENT_COLOR)
	column.add_child(title)

	_status = Label.new()
	_status.text = "-"
	_status.add_theme_font_size_override("font_size", 12)
	_status.add_theme_color_override("font_color", TEXT_COLOR)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)

	var hint := Label.new()
	hint.text = "F2 pause  F3 +1h  F4 speed  F5 09:00  F6 18:00  F7 hud"
	hint.add_theme_font_size_override("font_size", 10)
	hint.add_theme_color_override("font_color", MUTED_COLOR)
	column.add_child(hint)

	_pause_button = _add_button(column, "PAUSE (F2)", _toggle_pause)
	_add_button(column, "SKIP 1 HOUR (F3)", _skip_hour)
	_speed_button = _add_button(column, "SPEED x1 (F4)", _cycle_speed)
	_add_button(column, "JUMP 09:00 (F5)", _jump_to.bind(9, 0))
	_add_button(column, "JUMP 18:00 (F6)", _jump_to.bind(18, 0))
	_add_button(column, "HUD ON/OFF (F7)", _toggle_hud)
	_add_button(column, "TINT ON/OFF", _toggle_day_night)

func _add_button(parent: Node, label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.add_theme_font_size_override("font_size", 11)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func set_panel_visible(visible_now: bool) -> void:
	_shown = visible_now
	_panel.visible = visible_now
	if visible_now:
		refresh()

func refresh() -> void:
	if _status == null or _clock == null:
		return
	var reasons: Array = _clock.blocked_reasons()
	var blocked_text: String = "running"
	if not reasons.is_empty():
		var names: PackedStringArray = []
		for reason in reasons:
			names.append(String(reason))
		blocked_text = "blocked by " + ", ".join(names)
	_status.text = "%s  (%s)\n%s  |  x%.2f  |  %.2f s/min" % [
		String(_clock.full_text()),
		String(_clock.period_text()),
		blocked_text,
		float(_clock.time_scale),
		float(_clock.real_seconds_per_game_minute),
	]
	_pause_button.text = "RESUME (F2)" if _paused else "PAUSE (F2)"
	_speed_button.text = "SPEED x%.0f (F4)" % SPEEDS[_speed_index]

# --- Actions ------------------------------------------------------------
func _toggle_pause() -> void:
	_paused = not _paused
	_clock.set_clock_paused(_paused)
	refresh()

func _skip_hour() -> void:
	_clock.advance_hours(1)
	refresh()

func _cycle_speed() -> void:
	_speed_index = (_speed_index + 1) % SPEEDS.size()
	_clock.set_time_scale(SPEEDS[_speed_index])
	refresh()

func _jump_to(hour_value: int, minute_value: int) -> void:
	_clock.set_time(hour_value, minute_value)
	refresh()

func _toggle_hud() -> void:
	_clock.toggle_hud()
	refresh()

func _toggle_day_night() -> void:
	_clock.toggle_day_night()
	refresh()

func _speed_index_for(scale_value: float) -> int:
	var best: int = 0
	for index in SPEEDS.size():
		if is_equal_approx(SPEEDS[index], scale_value):
			return index
		if SPEEDS[index] <= scale_value:
			best = index
	return best

# --- Clock signals ------------------------------------------------------
func _on_minute_changed(_minute: int, _hour: int, _day: int) -> void:
	if _shown:
		refresh()

func _on_time_paused(paused: bool) -> void:
	_paused = paused and _clock.blocked_reasons().has(&"paused")
	if _shown:
		refresh()

func _on_time_scale_changed(scale_value: float) -> void:
	_speed_index = _speed_index_for(scale_value)
	if _shown:
		refresh()
