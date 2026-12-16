extends Control

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const UiSound := preload("res://scripts/ui/ui_sound.gd")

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
## theme's own gold (scripts/ui/stamp_bar.gd). The sheet, its ink marks and the
## three pips are picture cues only: they never decide the result.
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
## The result word's colour, indexed by JOB.Result: red for a smudge, gold for
## a stamp, pale gold for a clean one.
const RESULT_COLORS: Array[Color] = [
	Color(1.0, 0.52, 0.46), Color(1.0, 0.85, 0.42), Color(1.0, 0.95, 0.68)]
const ACCENT_COLOR: Color = Color(1.0, 0.85, 0.42)
## How long the pay line takes to fade in, in seconds.
const PAY_FADE_SECONDS: float = 0.25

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
var _sheet: Control = null
var _pips: Control = null
var _sheet_label: Label = null
var _toast: Label = null
var _purse: Label = null
var _stamp_button: Button = null
var _leave_button: Button = null
var _toast_tween: Tween = null
var _button_tween: Tween = null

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

	_sheet = SheetView.new()
	_sheet.name = "SheetView"
	_sheet.custom_minimum_size = Vector2(BAR.WIDTH, 88.0)
	_sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_sheet)

	var frame := PanelContainer.new()
	frame.name = "Frame"
	frame.theme_type_variation = &"ClockChip"
	column.add_child(frame)

	_bar = BAR.new()
	_bar.name = "Bar"
	frame.add_child(_bar)

	_pips = PipsView.new()
	_pips.name = "Pips"
	_pips.custom_minimum_size = Vector2(BAR.WIDTH, 12.0)
	column.add_child(_pips)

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
	_sheet.clear_marks()
	_pips.set_results(_results, false)
	_clear_toast()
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
	_clear_toast()
	_pips.set_results(_results, true)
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
	_toast.add_theme_color_override("font_color", RESULT_COLORS[result])
	_pop_toast()
	_sheet.add_mark(result, _marker)
	_bar.flash_press()
	_pips.set_results(_results, false)
	_squash(_stamp_button)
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
	_kill_toast_tween()
	_toast.text = "%s%s . %d XP . %d MIN ON THE CLOCK" % [
		Wallet.format(cents), " (HALF)" if half_pay else "", last_xp, JOB.MINUTES_PER_SHIFT]
	_toast.add_theme_color_override("font_color", ACCENT_COLOR)
	_toast.scale = Vector2.ONE
	_toast.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "modulate:a", 1.0, PAY_FADE_SECONDS)
	_stamp_button.disabled = true
	_pips.set_results(_results, false)
	_leave_button.grab_focus.call_deferred()
	UiSound.play(UiSound.SELECT)

func _update_money() -> void:
	if _purse != null:
		_purse.text = Wallet.money_text()

# --- Picture cues -------------------------------------------------------

func _kill_toast_tween() -> void:
	if _toast_tween != null:
		_toast_tween.kill()

## Set the result word back to the accent gold and its resting look, and stop
## any pop or fade still running on it.
func _clear_toast() -> void:
	_kill_toast_tween()
	_toast.text = ""
	_toast.add_theme_color_override("font_color", ACCENT_COLOR)
	_toast.modulate.a = 1.0
	_toast.scale = Vector2.ONE

## The result word pops in large and settles to its normal size.
func _pop_toast() -> void:
	_kill_toast_tween()
	_toast.pivot_offset = _toast.size * 0.5
	_toast.modulate.a = 1.0
	_toast.scale = Vector2(1.55, 1.55)
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "scale", Vector2.ONE, 0.18) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## A short squash on a button when it is pressed.
func _squash(button: Button) -> void:
	if _button_tween != null:
		_button_tween.kill()
	button.pivot_offset = button.size * 0.5
	button.scale = Vector2.ONE
	_button_tween = create_tween()
	_button_tween.tween_property(button, "scale", Vector2(0.9, 0.9), 0.05)
	_button_tween.tween_property(button, "scale", Vector2.ONE, 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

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

# --- The sheet, its marks and the pips ----------------------------------

## The sheet on the desk: a small ruled page. Each stamp leaves an ink mark on
## it, so a shift shows its three results together at the end. Picture only:
## the judge is already done before add_mark() is called.
class SheetView extends Control:
	const JOB := preload("res://scripts/economy/stamp_job.gd")

	const PAPER := Color(0.91, 0.86, 0.72)
	const PAPER_EDGE := Color(0.60, 0.54, 0.40)
	const RULE := Color(0.45, 0.40, 0.30, 0.35)
	const HEADER_INK := Color(0.28, 0.24, 0.18, 0.75)
	const PERFECT_INK := Color(1.0, 0.78, 0.18)
	const GOOD_INK := Color(0.72, 0.24, 0.20)
	const MISS_INK := Color(0.42, 0.44, 0.48)

	const MARK_W: float = 78.0
	const MARK_H: float = 18.0
	const MARGIN: float = 20.0
	const ROW0: float = 36.0
	const ROW_STEP: float = 15.0
	const TILTS: Array[float] = [-0.14, 0.10, -0.08]
	const POP_SECONDS: float = 0.16
	const SHAKE_SECONDS: float = 0.18

	var _marks: Array[Dictionary] = []
	var _shake: float = 0.0
	## True when nothing is popping or shaking, so _process does no work.
	var _settled: bool = true

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func clear_marks() -> void:
		_marks.clear()
		_shake = 0.0
		_settled = true
		queue_redraw()

	## Leave a stamp mark where the marker stood, `fraction` being 0..1 along the
	## bar. The mark pops in, and the sheet shakes for a moment.
	func add_mark(result: int, fraction: float) -> void:
		_marks.append({"result": result, "fraction": clampf(fraction, 0.0, 1.0), "age": 0.0})
		_shake = SHAKE_SECONDS
		_settled = false
		queue_redraw()

	func _process(delta: float) -> void:
		if _settled:
			return
		if _shake > 0.0:
			_shake = maxf(_shake - delta, 0.0)
		var popping: bool = false
		for mark in _marks:
			if float(mark["age"]) < POP_SECONDS:
				mark["age"] = minf(float(mark["age"]) + delta, POP_SECONDS)
				popping = true
		_settled = _shake <= 0.0 and not popping
		queue_redraw()

	func _draw() -> void:
		var shake_x: float = 0.0
		if _shake > 0.0:
			shake_x = sin(_shake * 90.0) * 5.0 * (_shake / SHAKE_SECONDS)
		var w: float = size.x
		var h: float = size.y
		# The paper with its shadow and its edge.
		draw_rect(Rect2(Vector2(2.0 + shake_x, 2.0), Vector2(w, h)), Color(0, 0, 0, 0.35))
		draw_rect(Rect2(Vector2(shake_x, 0.0), Vector2(w, h)), PAPER)
		draw_rect(Rect2(Vector2(shake_x + 0.5, 0.5), Vector2(w - 1.0, h - 1.0)),
			PAPER_EDGE, false, 1.0)
		var font: Font = get_theme_font(&"font", &"Label")
		if font != null:
			draw_string(font, Vector2(shake_x + 10.0, 15.0), "INTEROFFICE MEMO",
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, HEADER_INK)
		# Ruled lines under the header.
		for row in 4:
			var line_y: float = floorf(26.0 + row * ROW_STEP)
			draw_line(Vector2(shake_x + 10.0, line_y), Vector2(shake_x + w - 10.0, line_y),
				RULE, 1.0)
		# The marks, one per sheet on its own ruled line.
		var usable: float = w - MARGIN * 2.0
		for i in _marks.size():
			var mark: Dictionary = _marks[i]
			var t: float = clampf(float(mark["age"]) / POP_SECONDS, 0.0, 1.0)
			var centre := Vector2(
				shake_x + MARGIN + usable * float(mark["fraction"]),
				ROW0 + float(i) * ROW_STEP)
			_draw_mark(font, int(mark["result"]), centre, TILTS[i % TILTS.size()],
				lerpf(1.7, 1.0, t), lerpf(0.25, 1.0, t))

	func _draw_mark(font: Font, result: int, centre: Vector2, tilt: float,
			pop_scale: float, alpha: float) -> void:
		draw_set_transform(centre, tilt, Vector2(pop_scale, pop_scale))
		var box := Rect2(Vector2(-MARK_W * 0.5, -MARK_H * 0.5), Vector2(MARK_W, MARK_H))
		var miss: bool = result == JOB.Result.MISS
		var perfect: bool = result == JOB.Result.PERFECT
		var ink: Color = MISS_INK if miss else (PERFECT_INK if perfect else GOOD_INK)
		var word: String = "SMUDGE" if miss else ("CLEAN" if perfect else "STAMPED")
		if miss:
			# A grey blotch where the stamp slipped, with its word still on it.
			draw_circle(Vector2(-22.0, 1.0), 8.0, Color(MISS_INK, 0.20 * alpha))
			draw_circle(Vector2(18.0, -2.0), 9.0, Color(MISS_INK, 0.20 * alpha))
			draw_circle(Vector2(0.0, 2.0), 10.0, Color(MISS_INK, 0.16 * alpha))
		else:
			draw_rect(box, Color(ink, alpha), false, 2.5)
			if perfect:
				draw_rect(box.grow(-4.0), Color(ink, 0.85 * alpha), false, 1.0)
		if font != null:
			draw_string(font, Vector2(box.position.x, 4.0), word,
				HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 11, Color(ink, alpha))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## The shift's three result pips: a ring for a sheet not stamped yet (the next
## one brighter), and a dot in its result colour for a stamped one.
class PipsView extends Control:
	const JOB := preload("res://scripts/economy/stamp_job.gd")
	const GOLD := Color(1.0, 0.85, 0.42)
	const BRIGHT := Color(1.0, 0.95, 0.68)
	const MISS := Color(0.72, 0.42, 0.40)
	const PENDING := Color(1.0, 0.85, 0.42, 0.35)
	const SPACING: float = 22.0

	var _results: Array[int] = []
	var _active: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_results(results: Array[int], active: bool) -> void:
		_results = results.duplicate()
		_active = active
		queue_redraw()

	func _draw() -> void:
		var centre_y: float = size.y * 0.5
		var mid: float = (JOB.SHEETS - 1) * 0.5
		for i in JOB.SHEETS:
			var centre := Vector2(size.x * 0.5 + (float(i) - mid) * SPACING, centre_y)
			if i < _results.size():
				match _results[i]:
					JOB.Result.PERFECT:
						draw_circle(centre, 5.0, BRIGHT)
						draw_circle(centre, 2.0, Color(0.09, 0.1, 0.12))
					JOB.Result.GOOD:
						draw_circle(centre, 4.5, GOLD)
					_:
						draw_circle(centre, 4.0, MISS)
			else:
				var ring: Color = BRIGHT if _active and i == _results.size() else PENDING
				draw_arc(centre, 4.5, 0.0, TAU, 20, ring, 1.5, true)
