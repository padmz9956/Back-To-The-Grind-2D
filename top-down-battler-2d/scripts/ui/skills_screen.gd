extends Control

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const UiSound := preload("res://scripts/ui/ui_sound.gd")

## The skill sheet: Theodore's seven attributes, the points waiting to be spent,
## and what the next point buys.
##
## Opened by the pause menu (SKILLS), which owns the pausing: this screen assumes
## the tree is already frozen and pauses nothing itself, so it can also be
## opened from a level-up notice later without fighting over the pause state.
##
## ONE PRESS, ONE POINT: the row is the button, so choosing the attribute and
## spending on it are the same action, and there is no minus and no respec. The
## row says what the point does before it is taken, not after.
##
## THE NUMBERS COME FROM Stats: every value and effect line is asked of it, so
## this screen can never explain a rule the battle or the shop does not use.
##
## STYLE: resources/ui/retro_theme.tres — the MenuTitle and AccentLabel
## variations, the muted effect column, the standard buttons and the DimOverlay
## the pause menu and the bag dim with — so the sheet is one of that set.

signal closed

const THEME := preload("res://resources/ui/retro_theme.tres")
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")

const PANEL_WIDTH: float = 392.0
const ROW_HEIGHT: int = 27
const NAME_WIDTH: float = 108.0
const VALUE_WIDTH: float = 24.0
const EFFECT_WIDTH: float = 214.0

var _points: Label = null
var _toast: Label = null
var _rows: VBoxContainer = null
var _back: Button = null
var _buttons: Array[Button] = []
## id -> the two labels of its row, so a refresh never rebuilds a button under
## the player's focus.
var _values: Dictionary = {}
var _effects: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = THEME
	_build()
	visible = false
	_fill_viewport()
	get_viewport().size_changed.connect(_fill_viewport)
	# A point can also arrive from a level gained in battle while this screen
	# waits behind the pause menu, so it redraws on the sheet's own signal.
	Stats.changed.connect(_refresh)

func _fill_viewport() -> void:
	size = get_viewport_rect().size

# --- Building -----------------------------------------------------------
func _build() -> void:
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
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	centre.add_child(panel)

	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)

	var header := HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 10)
	column.add_child(header)

	var title := Label.new()
	title.name = "Title"
	title.text = "SKILLS"
	title.theme_type_variation = &"MenuTitle"
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	_points = Label.new()
	_points.name = "Points"
	_points.theme_type_variation = &"AccentLabel"
	header.add_child(_points)

	var hint := Label.new()
	hint.name = "Hint"
	hint.theme_type_variation = &"MutedLabel"
	hint.text = "ENTER SPENDS A POINT ON THE ROW"
	hint.add_theme_font_size_override("font_size", 11)
	column.add_child(hint)

	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.add_theme_constant_override("separation", 3)
	column.add_child(_rows)
	for id in Stats.ATTRIBUTES:
		_build_row(id)

	_toast = Label.new()
	_toast.name = "Toast"
	_toast.theme_type_variation = &"AccentLabel"
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.custom_minimum_size = Vector2(PANEL_WIDTH - 36.0, 0)
	column.add_child(_toast)

	_back = Button.new()
	_back.name = "BackButton"
	_back.text = "BACK"
	_back.custom_minimum_size = Vector2(0, 30)
	_back.pressed.connect(close)
	column.add_child(_back)

	_chain_focus()

func _build_row(id: StringName) -> void:
	var row := HBoxContainer.new()
	row.name = "%sRow" % String(id).capitalize()
	row.add_theme_constant_override("separation", 8)
	_rows.add_child(row)

	var button := Button.new()
	button.name = "%sButton" % String(id).capitalize()
	button.text = String(Stats.LABELS[id])
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(NAME_WIDTH, ROW_HEIGHT)
	button.add_theme_font_size_override("font_size", 13)
	button.mouse_entered.connect(button.grab_focus)
	button.pressed.connect(_spend.bind(id))
	row.add_child(button)
	_buttons.append(button)

	var value := Label.new()
	value.name = "Value"
	value.custom_minimum_size = Vector2(VALUE_WIDTH, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	value.add_theme_font_size_override("font_size", 15)
	row.add_child(value)
	_values[id] = value

	var effect := Label.new()
	effect.name = "Effect"
	effect.theme_type_variation = &"MutedLabel"
	effect.custom_minimum_size = Vector2(EFFECT_WIDTH, 0)
	effect.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	effect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	effect.add_theme_font_size_override("font_size", 11)
	row.add_child(effect)
	_effects[id] = effect

## Arrows and pad move down the seven rows and onto BACK, never sideways into a
## value that cannot be pressed.
func _chain_focus() -> void:
	var chain: Array[Button] = _buttons.duplicate()
	chain.append(_back)
	for index in chain.size():
		var button: Button = chain[index]
		button.focus_next = chain[(index + 1) % chain.size()].get_path()
		button.focus_previous = chain[(index - 1 + chain.size()) % chain.size()].get_path()

# --- Opening and closing -------------------------------------------------
func open() -> void:
	_toast.text = ""
	_refresh()
	visible = true
	UI_MODAL.claim(self)
	_focus_first.call_deferred()

func close() -> void:
	if not visible:
		return
	visible = false
	UI_MODAL.release(self)
	closed.emit()

func _focus_first() -> void:
	if visible and not _buttons.is_empty():
		_buttons[0].grab_focus()

# --- Drawing -------------------------------------------------------------
func _refresh() -> void:
	if _points == null:
		return
	_points.text = "FREE POINTS  %d" % Stats.free_points
	for id in Stats.ATTRIBUTES:
		var value: Label = _values.get(id)
		if value != null:
			value.text = str(Stats.attribute(id))
		var effect: Label = _effects.get(id)
		if effect != null:
			effect.text = Stats.effect_text(id)

# --- Spending ------------------------------------------------------------
func _spend(id: StringName) -> void:
	if Stats.spend(id):
		UiSound.play(UiSound.SELECT)
		_toast.text = "%s IS NOW %d" % [String(Stats.LABELS[id]), Stats.attribute(id)]
	else:
		UiSound.play(UiSound.CANCEL)
		_toast.text = "NO FREE POINTS" if Stats.free_points <= 0 \
				else "ALREADY AT MAX %d" % Stats.MAX
	_refresh()

# --- Input ---------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
