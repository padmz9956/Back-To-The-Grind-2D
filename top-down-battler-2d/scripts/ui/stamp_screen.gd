extends Control

## The stamp desk on screen: one sheet at a time, a marker running across the
## bar, and the wage, the XP and the hour the shift pays at the end.
##
## WHY THE RULES ARE NOT HERE: scripts/economy/stamp_job.gd owns the band, the
## judge, the day's three shifts and the pay, so a probe can play a shift and
## count the money with no window open. This file shows what that script decides,
## says which of the day's shifts this one is, and moves the money through
## Wallet, Game and GameClock, the three places the game keeps them.
##
## STYLE: every colour and font comes from resources/ui/retro_theme.tres, like
## the counter, the machine and the pause menu. The bar draws itself with the
## theme's own gold (scripts/ui/stamp_bar.gd).
##
## A SHIFT CANNOT BE LEFT HALF DONE: the stamp being pressed and the sheet being
## judged happen in one step, and the way out is shut while a sheet is running,
## so a click on LEAVE can never take the hour without paying it.

signal closed

const THEME := preload("res://resources/ui/retro_theme.tres")
const JOB := preload("res://scripts/economy/stamp_job.gd")
const BAR := preload("res://scripts/ui/stamp_bar.gd")
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")
const TIME_BLOCK := preload("res://scripts/ui/time_block.gd")

## The clock chips step aside for the desk without stopping time, the way they
## do for the counter: its own reason, not the pause menu's.
const BLOCK_REASON: StringName = &"stamp"

## How fast the marker crosses the bar: a little under a second one way, so a
## sheet is a quick judgement and a shift stays a minute.
const MARKER_SWEEPS_PER_SECOND: float = 0.8
## The beat between the stamp landing and the next sheet, so the result is read.
const NEXT_SHEET_SECONDS: float = 0.55

## What a stamped sheet says, indexed by JOB.Result.
const RESULT_TEXT: Array[String] = ["SMUDGED", "STAMPED", "CLEAN STAMP"]

var _job = JOB.new()
var _marker: float = 0.0
var _direction: float = 1.0
## True while a sheet waits for the stamp. The marker moves only then.
var _live: bool = false
## True once the shift is paid: the only other time the desk lets the player out.
var _paid: bool = false
var _results: Array[int] = []

## Which of the day's shifts this one is, counting the first as 1. The office
## hands it in from its own count, and the job's table turns the third into half
## pay, so the same screen serves all three without knowing the rule itself.
var shift_number: int = 1

## The XP the last shift's sheets were paid, after the sheet's Intelligence bonus.
## Game.gain_exp decides it, so nothing else can count a different number.
var last_xp: int = 0

var _bar: Control = null
var _sheet_label: Label = null
var _toast: Label = null
var _purse: Label = null
var _stamp_button: Button = null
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

	Wallet.balance_changed.connect(
		func(_old: int, _new: int, _delta: int, _reason: StringName) -> void: _update_money())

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
	title.text = "STAMP DESK"
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var purse := Label.new()
	purse.name = "Purse"
	purse.add_theme_font_size_override("font_size", 13)
	header.add_child(purse)
	_purse = purse

	_sheet_label = Label.new()
	_sheet_label.name = "Sheet"
	_sheet_label.theme_type_variation = &"MutedLabel"
	_sheet_label.add_theme_font_size_override("font_size", 11)
	_sheet_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_sheet_label)

	var frame := PanelContainer.new()
	frame.name = "Frame"
	frame.theme_type_variation = &"ClockChip"
	column.add_child(frame)

	_bar = BAR.new()
	_bar.name = "Bar"
	frame.add_child(_bar)

	_toast = Label.new()
	_toast.name = "Toast"
	_toast.theme_type_variation = &"AccentLabel"
	_toast.add_theme_font_size_override("font_size", 11)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.custom_minimum_size = Vector2(0, 14)
	column.add_child(_toast)

	column.add_child(_build_buttons())

func _build_buttons() -> Control:
	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER

	_stamp_button = _button("StampButton", "STAMP", 130.0)
	_stamp_button.pressed.connect(_on_stamp)
	row.add_child(_stamp_button)

	_leave_button = _button("LeaveButton", "LEAVE", 100.0)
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

func open(shift_number_now: int = 1) -> void:
	if visible:
		return
	shift_number = shift_number_now
	_paid = false
	last_xp = 0
	_results.clear()
	_update_money()
	visible = true
	# Only one menu at a time: the pause menu does not open over the desk.
	UI_MODAL.claim(self)
	_start_sheet()

func close() -> void:
	# The hour is paid only at the end of a shift, so a sheet already stamped
	# keeps the player at the desk: leaving between stamps would take the time
	# and pay nothing. Before the first stamp, and after the pay, the way out is
	# open.
	if not visible or not (_paid or _results.is_empty()):
		return
	visible = false
	UI_MODAL.release(self)
	closed.emit()

## True when the last shift was stamped and paid. The office asks it before it
## counts the shift against the day, so leaving before the first stamp costs
## nothing and uses none of the day's budget.
func was_paid() -> bool:
	return _paid

# --- One sheet ----------------------------------------------------------

func _start_sheet() -> void:
	_bar.set_band(_job.roll_band())
	_marker = 0.0
	_direction = 1.0
	_bar.set_marker(_marker)
	_live = true
	_sheet_label.text = _sheet_text()
	_toast.text = ""
	_stamp_button.disabled = false
	_stamp_button.grab_focus.call_deferred()

## "SHEET 1/3 . SHIFT 2/3", and "HALF PAY" once the day's rate drops. Kept short
## on purpose: the line is 11 px on a 320 px panel.
func _sheet_text() -> String:
	var text: String = "SHEET %d/%d . SHIFT %d/%d" % [
		mini(_results.size() + 1, JOB.SHEETS), JOB.SHEETS, shift_number, JOB.MAX_SHIFTS_PER_DAY]
	if JOB.shift_scale(shift_number) < 1.0:
		text += " . HALF PAY"
	return text

func _on_stamp() -> void:
	if not visible or not _live:
		return
	var result: int = _job.judge(_marker)
	_results.append(result)
	_live = false
	_stamp_button.disabled = true
	_toast.text = RESULT_TEXT[result]
	UiSound.play(UiSound.CANCEL if result == JOB.Result.MISS else UiSound.SELECT)
	_sheet_label.text = "SHEET %d OF %d" % [_results.size(), JOB.SHEETS]
	# The press is done with; waiting out the beat shows the result, then the
	# next sheet or the pay.
	await get_tree().create_timer(NEXT_SHEET_SECONDS).timeout
	if _results.size() >= JOB.SHEETS:
		_finish()
	else:
		_start_sheet()

# --- The pay ------------------------------------------------------------

## Pay the shift: money into the wallet, XP through Game (the sheet's
## Intelligence bonus lives there), and the hour on the clock. The hour passes
## after the pay is counted, so a bill that comes due during it is charged to a
## shift that has already been paid for.
##
## THE DAY'S RATE: the third shift of the day is paid at half, and the job's
## shift_cents() is the one place that is decided. The XP is not cut with it: the
## sheets were stamped, and the level is what makes a shift worth taking late.
func _finish() -> void:
	var cents: int = JOB.shift_cents(_results, shift_number)
	var half_pay: bool = JOB.shift_scale(shift_number) < 1.0
	var base_xp: int = JOB.xp_for(_results)
	if cents > 0:
		Wallet.add(cents, &"stamp_pay")
	last_xp = 0
	if base_xp > 0:
		last_xp = Game.gain_exp(base_xp)
	GameClock.advance_minutes(JOB.MINUTES_PER_SHIFT)
	_paid = true
	_sheet_label.text = "SHIFT DONE"
	_toast.text = "%s%s . %d XP . %d MIN ON THE CLOCK" % [
		Wallet.format(cents), " (HALF)" if half_pay else "", last_xp, JOB.MINUTES_PER_SHIFT]
	_stamp_button.disabled = true
	_leave_button.grab_focus.call_deferred()
	UiSound.play(UiSound.SELECT)

func _update_money() -> void:
	if _purse != null:
		_purse.text = Wallet.money_text()

# --- Input --------------------------------------------------------------

func _process(delta: float) -> void:
	if not visible or not _live:
		return
	_marker += _direction * MARKER_SWEEPS_PER_SECOND * delta
	# The bar is a bounce, not a lap: the marker turns at each end and comes back,
	# so a sheet is always a stamp it can reach.
	if _marker >= 1.0:
		_marker = 2.0 - _marker
		_direction = -1.0
	elif _marker <= 0.0:
		_marker = -_marker
		_direction = 1.0
	_bar.set_marker(_marker)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
