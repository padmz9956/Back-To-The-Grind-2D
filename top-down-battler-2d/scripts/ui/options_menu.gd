class_name OptionsMenu
extends Control

## The options screen: master volume, window size, fullscreen, and the controls,
## each of which can be rebound where it is listed.
##
## One script and no art of its own, so the title menu and the pause menu show
## the same panel instead of two screens that drift apart. It is built in code
## the way the clock HUD is: panel, slider and buttons are made in _ready(), so
## nothing has to be wired up in a scene.
##
## STYLE: the whole panel takes resources/ui/retro_theme.tres, the same file the
## pause menu and the bag take, so restyling any of them is editing the theme.
## The gold title and headings, the muted setting names, the darker controls
## table and the dim behind the panel are theme type variations (MenuTitle,
## AccentLabel, MutedLabel, ControlsTable, DimOverlay), and the binding buttons
## are the theme's smaller KeyButton variation. No colour is written here.
##
## USAGE — add it wherever it should draw, then open it:
##
##     var options := preload("res://scripts/ui/options_menu.gd").new()
##     add_child(options)
##     options.opened_from = options_button   # gets the focus back when it closes
##     options.open()
##
## Every value it shows is read from the Settings autoload, and every change goes
## straight back to it, so there is no second copy of the settings to keep in
## sync. A binding is the same: the panel listens for one press and hands it to
## Settings, which edits InputMap and saves it with the rest of the options.
##
## Pressing a binding arms it; the next key or pad button becomes the binding and
## Esc backs out, so the table is never stuck waiting for a key.

const THEME := preload("res://resources/ui/retro_theme.tres")
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")

## The settings column, which sits beside the controls table rather than above
## it: side by side the panel fits a 640x480 window with height to spare, and the
## table keeps one line per binding.
const SETTINGS_WIDTH: float = 196.0
## Wide enough for the longest action name ("PAUSE / BACK"), so every key button
## starts in the same place.
const NAME_WIDTH: float = 116.0
## What a binding button says while it waits for a press.
const LISTENING_TEXT: String = "PRESS A KEY OR BUTTON..."

## One line per bindable action, in the order a player meets them. The key names
## are read out of InputMap instead of being written here, so a rebind (or a build
## with different defaults) shows up correctly without touching this file.
const CONTROL_ROWS := [
	{"label": "MOVE UP", "action": &"up"},
	{"label": "MOVE DOWN", "action": &"down"},
	{"label": "MOVE LEFT", "action": &"left"},
	{"label": "MOVE RIGHT", "action": &"right"},
	{"label": "INTERACT", "action": &"interact"},
	{"label": "PAUSE / BACK", "action": &"ui_cancel"},
	{"label": "CONFIRM", "action": &"ui_accept"},
	{"label": "OPEN MENU", "action": &"menu_open"},
	{"label": "PHONE", "action": &"phone"},
]

## How many bindings to list for one action, so every row stays on one line.
const MAX_KEYS_SHOWN: int = 3

## Focus goes back here when the panel closes. Set it before open().
var opened_from: Control = null

var _volume_slider: HSlider = null
var _volume_value: Label = null
var _resolution_button: OptionButton = null
var _fullscreen_button: Button = null
## Shown only while the game runs in the editor's Game tab, where the editor owns
## the window and the two window rows cannot do anything.
var _window_note: Label = null
var _back_button: Button = null
## The size behind each item of _resolution_button, so a selected index can be
## turned back into pixels (and a clamped size can be listed as it really is).
var _resolution_sizes: Array = []
## One button per action, so a binding can be changed where it is listed.
var _binding_buttons: Dictionary[StringName, Button] = {}
## The action being listened for, &"" when nothing is being rebound. Its row is
## _binding_buttons[_rebinding], so the action is the whole state.
var _rebinding: StringName = &""

func _ready() -> void:
	# The pause menu opens this on a paused tree, so it has to keep taking input
	# and drawing while everything else is frozen.
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Top-left anchors with an explicit size, rather than full-rect anchors: an
	# overlay parented to another Control keeps the zero size it was made with,
	# which would pin the panel to the top-left corner and leave the dim invisible.
	# With fixed anchors the size below is the one that sticks, and it is refreshed
	# whenever the window changes.
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = THEME
	_build()
	visible = false
	_fill_viewport()
	get_viewport().size_changed.connect(_fill_viewport)
	Settings.changed.connect(_refresh_values)

func _fill_viewport() -> void:
	size = get_viewport_rect().size

# --- Building -----------------------------------------------------------
func _build() -> void:
	# Dim the game (or the title art) behind the panel so the text stays legible.
	# A Panel rather than a ColorRect because a Panel takes its colour from the
	# theme's DimOverlay variation.
	var dim := Panel.new()
	dim.name = "Dim"
	dim.theme_type_variation = &"DimOverlay"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var centre := CenterContainer.new()
	centre.name = "Centre"
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(centre)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = Vector2(548, 0)
	centre.add_child(panel)

	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)

	var title := Label.new()
	title.name = "Title"
	title.text = "OPTIONS"
	title.theme_type_variation = &"MenuTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	# Settings on the left, the controls table on the right. Stacked, the two of
	# them were taller than the window; side by side the panel fits, and every
	# binding still gets a line of its own.
	var body := HBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 16)
	column.add_child(body)

	var settings := VBoxContainer.new()
	settings.name = "Settings"
	settings.custom_minimum_size = Vector2(SETTINGS_WIDTH, 0)
	settings.add_theme_constant_override("separation", 6)
	body.add_child(settings)

	_build_volume_row(settings)
	_build_resolution_row(settings)
	_build_fullscreen_row(settings)
	_build_window_note(settings)
	_build_controls(body)
	_build_back_button(column)

	_refresh_values()
	# Visual order, so Tab and the D-pad walk the panel top to bottom.
	var chain: Array = [_volume_slider, _resolution_button, _fullscreen_button]
	for entry in CONTROL_ROWS:
		chain.append(_binding_buttons[entry["action"]])
	chain.append(_back_button)
	var count: int = chain.size()
	for index in count:
		var control: Control = chain[index]
		control.focus_next = chain[(index + 1) % count].get_path()
		control.focus_previous = chain[(index - 1 + count) % count].get_path()

func _build_volume_row(parent: Node) -> void:
	_setting_name(parent, "VolumeLabel", "MASTER VOLUME")
	var row := _control_row(parent, "VolumeRow")

	_volume_slider = HSlider.new()
	_volume_slider.name = "VolumeSlider"
	_volume_slider.min_value = 0.0
	_volume_slider.max_value = 100.0
	_volume_slider.step = 1.0
	_volume_slider.custom_minimum_size = Vector2(0, 22)
	_volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_volume_slider.value_changed.connect(_on_volume_changed)
	row.add_child(_volume_slider)

	_volume_value = Label.new()
	_volume_value.name = "VolumeValue"
	_volume_value.custom_minimum_size = Vector2(54, 0)
	_volume_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_volume_value)

func _build_resolution_row(parent: Node) -> void:
	_setting_name(parent, "ResolutionLabel", "RESOLUTION")
	var row := _control_row(parent, "ResolutionRow")

	_resolution_button = OptionButton.new()
	_resolution_button.name = "ResolutionButton"
	_resolution_button.custom_minimum_size = Vector2(0, 26)
	_resolution_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for size in Settings.RESOLUTIONS:
		_resolution_sizes.append(size)
		_resolution_button.add_item(Settings.resolution_text(size))
	_resolution_button.item_selected.connect(_on_resolution_selected)
	row.add_child(_resolution_button)

func _build_fullscreen_row(parent: Node) -> void:
	_setting_name(parent, "FullscreenLabel", "FULLSCREEN")
	var row := _control_row(parent, "FullscreenRow")

	_fullscreen_button = Button.new()
	_fullscreen_button.name = "FullscreenButton"
	_fullscreen_button.toggle_mode = true
	_fullscreen_button.custom_minimum_size = Vector2(90, 26)
	_fullscreen_button.toggled.connect(_on_fullscreen_toggled)
	row.add_child(_fullscreen_button)

## A line under the window rows, hidden unless the editor is holding the window.
func _build_window_note(parent: Node) -> void:
	_window_note = Label.new()
	_window_note.name = "WindowNote"
	_window_note.theme_type_variation = &"MutedLabel"
	_window_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_window_note.custom_minimum_size = Vector2(SETTINGS_WIDTH, 0)
	_window_note.text = "THE EDITOR CONTROLS THE WINDOW WHILE THE GAME RUNS INSIDE IT."
	parent.add_child(_window_note)

func _build_controls(parent: Node) -> void:
	var column := VBoxContainer.new()
	column.name = "ControlsColumn"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 4)
	parent.add_child(column)

	var heading := Label.new()
	heading.name = "ControlsHeading"
	heading.text = "CONTROLS"
	heading.theme_type_variation = &"AccentLabel"
	column.add_child(heading)

	# The table is a shade darker than the panel around it; that shade is the
	# theme's ControlsTable variation, not a box made here.
	var box := PanelContainer.new()
	box.name = "Controls"
	box.theme_type_variation = &"ControlsTable"
	column.add_child(box)

	var grid := GridContainer.new()
	grid.name = "Keys"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 1)
	box.add_child(grid)

	for entry in CONTROL_ROWS:
		var action: StringName = entry["action"]

		var name_label := Label.new()
		name_label.text = String(entry["label"])
		name_label.custom_minimum_size = Vector2(NAME_WIDTH, 0)
		name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_label.theme_type_variation = &"MutedLabel"
		grid.add_child(name_label)

		# A button rather than a label: the binding changes where it is listed,
		# so there is no second screen to keep in step with this table.
		var key_button := Button.new()
		key_button.name = "Key_%s" % String(action)
		key_button.text = _keys_text(action)
		key_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		key_button.custom_minimum_size = Vector2(0, 24)
		key_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		key_button.theme_type_variation = &"KeyButton"
		key_button.pressed.connect(_begin_rebind.bind(action))
		grid.add_child(key_button)
		_binding_buttons[action] = key_button

func _build_back_button(parent: Node) -> void:
	_back_button = Button.new()
	_back_button.name = "BackButton"
	_back_button.text = "BACK"
	_back_button.custom_minimum_size = Vector2(0, 30)
	_back_button.pressed.connect(close)
	parent.add_child(_back_button)

## A setting's name, above its control: the settings column has to stay narrow
## enough to sit beside the controls table.
func _setting_name(parent: Node, node_name: String, text: String) -> void:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.theme_type_variation = &"MutedLabel"
	parent.add_child(label)

## The row under a setting's name, holding that setting's control.
func _control_row(parent: Node, row_name: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = row_name
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	return row

# --- Reading the bindings -----------------------------------------------
## "W / UP ARROW / PAD 11" style text for one action, keyboard first because that
## is what most players are looking at.
func _keys_text(action: StringName) -> String:
	if not InputMap.has_action(action):
		return "--"
	var keyboard: Array[String] = []
	var pad: Array[String] = []
	for event in InputMap.action_get_events(action):
		var text: String = _event_text(event)
		if text.is_empty() or keyboard.has(text) or pad.has(text):
			continue
		if event is InputEventKey:
			keyboard.append(text)
		else:
			pad.append(text)

	# Keys first, and a pad-only action falls back to its buttons rather than
	# showing nothing. The cap keeps the row on one line.
	var shown: Array[String] = keyboard
	if shown.is_empty():
		shown = pad
	return " / ".join(shown.slice(0, MAX_KEYS_SHOWN)) if not shown.is_empty() else "--"

func _event_text(event: InputEvent) -> String:
	if event is InputEventKey:
		var key: InputEventKey = event
		var code: Key = key.physical_keycode if key.physical_keycode != 0 else key.keycode
		return _key_text(code)
	if event is InputEventJoypadButton:
		return "PAD %d" % int((event as InputEventJoypadButton).button_index)
	if event is InputEventJoypadMotion:
		var axis: int = (event as InputEventJoypadMotion).axis
		return "STICK Y" if axis == JOY_AXIS_LEFT_Y or axis == JOY_AXIS_RIGHT_Y else "STICK X"
	return ""

## Arrows, Esc and Enter by their on-screen names rather than the engine's
## ("Up", "Escape", "Enter"), which read badly next to the WASD keys.
func _key_text(code: Key) -> String:
	match code:
		KEY_UP:
			return "UP ARROW"
		KEY_DOWN:
			return "DOWN ARROW"
		KEY_LEFT:
			return "LEFT ARROW"
		KEY_RIGHT:
			return "RIGHT ARROW"
		KEY_ESCAPE:
			return "ESC"
		KEY_ENTER, KEY_KP_ENTER:
			return "ENTER"
		KEY_SPACE:
			return "SPACE"
		KEY_TAB:
			return "TAB"
	return OS.get_keycode_string(code)

# --- Values -------------------------------------------------------------
## Pull everything back from Settings. Called at the end of _build, when the panel
## opens, and whenever Settings says something changed, so the slider follows a
## change made in the pause menu while the title-screen copy is still alive.
func _refresh_values() -> void:
	_volume_slider.set_value_no_signal(Settings.master_volume * 100.0)
	_volume_value.text = _volume_text(Settings.master_volume)
	_fullscreen_button.set_pressed_no_signal(Settings.fullscreen)
	_fullscreen_button.text = "ON" if Settings.fullscreen else "OFF"
	# The editor's Game tab owns the window: neither row can change it there, so
	# both are greyed out and the note explains why.
	var held_by_editor: bool = Settings.window_is_controlled_by_editor()
	_fullscreen_button.disabled = held_by_editor
	_window_note.visible = held_by_editor
	# Windowed fullscreen runs at the desktop's size, so the size choice has
	# nothing to do while it is on.
	_resolution_button.disabled = Settings.fullscreen or held_by_editor
	_sync_resolution_selection()
	# The title screen and the pause menu can each hold a copy of this panel:
	# whichever one changes a binding, both show it.
	for action: StringName in _binding_buttons.keys():
		if action == _rebinding:
			continue
		_binding_buttons[action].text = _keys_text(action)

func _volume_text(value: float) -> String:
	if value <= 0.001:
		return "MUTED"
	return "%d%%" % roundi(value * 100.0)

## Select the item matching the stored size, adding it when the size was clamped
## to the monitor and is therefore not one of the presets.
func _sync_resolution_selection() -> void:
	var index: int = _resolution_sizes.find(Settings.window_size)
	if index < 0:
		_resolution_sizes.append(Settings.window_size)
		_resolution_button.add_item(Settings.resolution_text(Settings.window_size))
		index = _resolution_sizes.size() - 1
	_resolution_button.select(index)

# --- Changing -----------------------------------------------------------
func _on_volume_changed(value: float) -> void:
	Settings.set_master_volume(value / 100.0)

func _on_resolution_selected(index: int) -> void:
	if index < 0 or index >= _resolution_sizes.size():
		return
	Settings.set_window_size(_resolution_sizes[index])

func _on_fullscreen_toggled(pressed: bool) -> void:
	Settings.set_fullscreen(pressed)

# --- Opening and closing ------------------------------------------------
func open() -> void:
	_refresh_values()
	visible = true
	# One menu at a time: nothing opens over the options panel.
	UI_MODAL.claim(self)
	_volume_slider.grab_focus()

func close() -> void:
	if not visible:
		return
	_cancel_rebind()
	visible = false
	UI_MODAL.release(self)
	if opened_from != null and is_instance_valid(opened_from) and opened_from.is_inside_tree():
		opened_from.grab_focus()

## Esc / B backs out of the options rather than the pause menu. _input runs
## before _unhandled_input (which the pause menu uses) and marks the press
## handled, so one press cannot both close the options and unpause the game.
##
## While a binding is armed the same key means "never mind" instead, and the
## press is swallowed so it cannot reach the pause menu either.
func _input(event: InputEvent) -> void:
	if not visible:
		return

	if _rebinding != &"":
		if event.is_action_pressed("ui_cancel"):
			_cancel_rebind()
		elif _is_bindable(event):
			_finish_rebind(event)
		# Swallow the whole input device while listening: otherwise arrows would
		# also move the focus and the pad would also press a button under it.
		if event is InputEventKey or event is InputEventJoypadButton \
				or event is InputEventJoypadMotion:
			get_viewport().set_input_as_handled()
		return

	if not event.is_action_pressed("ui_cancel"):
		return
	close()
	get_viewport().set_input_as_handled()

# --- Rebinding ----------------------------------------------------------
func _begin_rebind(action: StringName) -> void:
	# Pressing a second row while the first is waiting simply moves the wait.
	_cancel_rebind()
	_rebinding = action
	_binding_buttons[action].text = LISTENING_TEXT

## Stop listening and let the table redraw itself from InputMap, which puts the
## real binding back on the row. _refresh_values() already redraws every row
## that is not the listening one, so there is nothing else to undo.
func _cancel_rebind() -> void:
	if _rebinding == &"":
		return
	_rebinding = &""
	_refresh_values()

## Hand the press that ends the wait to Settings. On success Settings announces
## the change, which redraws the table with the new binding; a press it cannot
## store (a click, say) redraws it with the old one.
func _finish_rebind(event: InputEvent) -> void:
	var action: StringName = _rebinding
	_rebinding = &""
	if not Settings.set_binding(action, event):
		_refresh_values()
		return
	_binding_buttons[action].grab_focus()

## A press that can become a binding: a key or a pad button, held down, not a
## key repeat. Settings.event_to_dict drops anything it cannot store.
func _is_bindable(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key: InputEventKey = event
		if not key.pressed or key.echo:
			return false
	elif event is InputEventJoypadButton:
		if not (event as InputEventJoypadButton).pressed:
			return false
	return not Settings.event_to_dict(event).is_empty()
