extends Control

const UiSound := preload("res://scripts/ui/ui_sound.gd")

## THE SHREDDER on screen: the office form sorting game from the boss arc.
##
## WHY THE RULES ARE NOT HERE: scripts/world/shredder_job.gd owns the forms, the
## right action for each and the stock-removal reveal, so a probe can sort every
## form with no window open. This file shows what that decides and moves the
## clock through GameClock.
##
## HOW IT PLAYS: pages come down the tray. Routine forms go to the shredder
## (SHRED); the forms that matter are pulled back (KEEP). A wrong tray costs
## time and the form stays until it is sorted right. The last form is the
## reveal: STOCK REMOVAL, signed by The Auditor and approved by The Boss, with
## Desk 4 named as the responsible party. Sorting it completes the office step
## through BOSS_ARC.note_shredder().
##
## STYLE: every colour and font comes from resources/ui/retro_theme.tres, like
## the stamp desk and the other screens. The clock is held with its own reason,
## so the pause menu and the desk cannot release each other's hold.

signal closed

const THEME := preload("res://resources/ui/retro_theme.tres")
const JOB := preload("res://scripts/world/shredder_job.gd")
const BOSS_ARC := preload("res://scripts/world/boss_arc.gd")
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")
const TIME_BLOCK := preload("res://scripts/ui/time_block.gd")

## The screen holds the clock with its own reason while it is up.
const BLOCK_REASON: StringName = &"shredder"

const ACCENT_COLOR: Color = Color(1.0, 0.85, 0.42)
const WARN_COLOR: Color = Color(1.0, 0.52, 0.46)

var _job = null
var _progress_label: Label = null
var _form_title: Label = null
var _body_label: Label = null
var _feedback_label: Label = null
var _shred_button: Button = null
var _keep_button: Button = null
var _leave_button: Button = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = THEME
	_build()
	visible = false

	_fill_viewport()
	get_viewport().size_changed.connect(_fill_viewport)

	var block: Node = TIME_BLOCK.new()
	block.name = "TimeBlock"
	block.reason = BLOCK_REASON
	block.mode = TIME_BLOCK.MODE_PARENT_VISIBLE
	add_child(block)

# --- Building -----------------------------------------------------------

func _fill_viewport() -> void:
	size = get_viewport_rect().size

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
	title.theme_type_variation = &"MenuTitle"
	title.text = "THE SHREDDER"
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	_progress_label = Label.new()
	_progress_label.name = "Progress"
	_progress_label.theme_type_variation = &"MutedLabel"
	_progress_label.add_theme_font_size_override("font_size", 11)
	header.add_child(_progress_label)

	_form_title = Label.new()
	_form_title.name = "FormTitle"
	_form_title.theme_type_variation = &"AccentLabel"
	_form_title.add_theme_font_size_override("font_size", 14)
	_form_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_form_title.custom_minimum_size = Vector2(300, 18)
	column.add_child(_form_title)

	var frame := PanelContainer.new()
	frame.name = "Frame"
	frame.theme_type_variation = &"ClockChip"
	column.add_child(frame)

	_body_label = Label.new()
	_body_label.name = "Body"
	_body_label.theme_type_variation = &"PhoneText"
	_body_label.add_theme_font_size_override("font_size", 11)
	_body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.custom_minimum_size = Vector2(300, 70)
	frame.add_child(_body_label)

	_feedback_label = Label.new()
	_feedback_label.name = "Feedback"
	_feedback_label.theme_type_variation = &"AccentLabel"
	_feedback_label.add_theme_font_size_override("font_size", 10)
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.custom_minimum_size = Vector2(0, 14)
	column.add_child(_feedback_label)

	column.add_child(_build_buttons())

func _build_buttons() -> Control:
	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER

	_shred_button = _button("ShredButton", "SHRED", 110.0)
	_shred_button.pressed.connect(_choose.bind(JOB.ACTION_SHRED))
	row.add_child(_shred_button)

	_keep_button = _button("KeepButton", "KEEP", 110.0)
	_keep_button.pressed.connect(_choose.bind(JOB.ACTION_KEEP))
	row.add_child(_keep_button)

	_leave_button = _button("LeaveButton", "LEAVE", 80.0)
	_leave_button.pressed.connect(close)
	row.add_child(_leave_button)
	return row

func _button(button_name: String, text: String, width: float) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.custom_minimum_size = Vector2(width, 30.0)
	button.mouse_entered.connect(button.grab_focus)
	return button

# --- Opening and closing ------------------------------------------------

## Open the shredder. A fresh job starts unless one is already under way; a
## half-sorted stack continues where the player left it.
func open() -> void:
	if visible:
		return
	if _job == null or _job.is_done():
		_job = JOB.new()
	_feedback_label.text = ""
	_feedback_label.add_theme_color_override("font_color", ACCENT_COLOR)
	_shred_button.disabled = false
	_keep_button.disabled = false
	visible = true
	UI_MODAL.claim(self)
	_refresh()
	if not _job.is_done():
		_shred_button.grab_focus.call_deferred()
	UiSound.play(UiSound.SELECT)

func close() -> void:
	if not visible:
		return
	visible = false
	UI_MODAL.release(self)
	closed.emit()
	UiSound.play(UiSound.CANCEL)

# --- Sorting ------------------------------------------------------------

## Sort the form in the tray. SHRED sends it to the shredder, KEEP pulls it back.
## A wrong tray adds its minutes to the clock; the right tray moves the stack on.
func _choose(action: StringName) -> void:
	if not visible or _job == null or _job.is_done():
		return
	var result: Dictionary = _job.choose(action)
	if not bool(result["ok"]):
		return
	if not bool(result["correct"]):
		var minutes: int = int(result["minutes"])
		if minutes > 0:
			GameClock.advance_minutes(minutes)
		_feedback_label.text = "WRONG TRAY . +%d MIN . TRY AGAIN" % minutes
		_feedback_label.add_theme_color_override("font_color", WARN_COLOR)
		UiSound.play(UiSound.CANCEL)
		return
	if bool(result["done"]):
		BOSS_ARC.note_shredder()
		_feedback_label.text = ""
		UiSound.play(UiSound.SELECT)
		_refresh()
		return
	if bool(result["reveal"]):
		_feedback_label.text = "YOU PULLED BACK THE STOCK REMOVAL FORM"
	else:
		_feedback_label.text = "SHREDDED" if action == JOB.ACTION_SHRED else "PULLED BACK"
	_feedback_label.add_theme_color_override("font_color", ACCENT_COLOR)
	UiSound.play(UiSound.SELECT)
	_refresh()

func _refresh() -> void:
	if _job == null:
		return
	if _job.is_done():
		_progress_label.text = "SORTED %d/%d" % [_job.total(), _job.total()]
		_form_title.text = "FORMS SORTED"
		_body_label.text = _job.reveal_text() + "\n\nYou keep the form. Take it to the plaza in town."
		_shred_button.disabled = true
		_keep_button.disabled = true
		_leave_button.grab_focus.call_deferred()
		return
	var form: Dictionary = _job.current()
	_progress_label.text = "FORM %d/%d" % [_job.index + 1, _job.total()]
	_form_title.text = String(form["title"])
	var lines: PackedStringArray = []
	for line in form["lines"]:
		lines.append(String(line))
	_body_label.text = "\n".join(lines)

func _input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	close()
	get_viewport().set_input_as_handled()
