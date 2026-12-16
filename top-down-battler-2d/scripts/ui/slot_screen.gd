extends Control

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const UiSound := preload("res://scripts/ui/ui_sound.gd")

## The 777's slot machine on screen: three turning reels, one payline, and the
## credits, bet and win under the glass.
##
## WHY THE MACHINE IS A SEPARATE SCRIPT: scripts/economy/slot_machine.gd owns the
## strips and the paytable, so the odds can be counted with no screen at all.
## This file shows what that script decides and moves the money through Wallet,
## which stays the only place a balance changes.
##
## STYLE: every colour and font comes from resources/ui/retro_theme.tres, like
## the counter and the pause menu. The reels' gold frame and payline are the one
## exception, drawn by slot_reel.gd to match the cabinet in the painting.

signal closed

const THEME := preload("res://resources/ui/retro_theme.tres")
const MACHINE := preload("res://scripts/economy/slot_machine.gd")
const REEL := preload("res://scripts/ui/slot_reel.gd")
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")
const TIME_BLOCK := preload("res://scripts/ui/time_block.gd")

## The clock chips step aside for the machine without stopping time, the way they
## do for the counter: its own reason, not the pause menu's.
const BLOCK_REASON: StringName = &"slots"

## One symbol on screen is 32 px of art at 3x, so the pixel art stays sharp.
const ART: int = 32
const CELL: int = 96
## The window is two and a half symbols tall, so a symbol sits whole on the line
## with half of its neighbours above and below it, the way a real reel reads.
const WINDOW_HEIGHT: int = 240
const ROWS: int = 3
const GAP: int = 16
const GLASS_WIDTH: int = CELL * 3 + GAP * 2
## One symbol on screen is 32 px of art at 3x, so the pixel art stays sharp.
## The strip image holds two turns of the reel and three symbols over. A landing
## turns the strip a whole turn before it slows, so it needs the room, and the
## second turn is the first one again: putting the strip back by a turn after a
## stop is invisible.

## In slot_machine.gd's symbol order, so the strips drawn here and the paytable
## there cannot drift apart.
const SYMBOL_ART := [
	preload("res://assets/sprites/slots/seven.png"),
	preload("res://assets/sprites/slots/diamond.png"),
	preload("res://assets/sprites/slots/bell.png"),
	preload("res://assets/sprites/slots/bar.png"),
	preload("res://assets/sprites/slots/cherry.png"),
	preload("res://assets/sprites/slots/coin.png"),
]

## The bets the BET button steps through, in cents: $1 up to $25.
const BET_STEPS: Array[int] = [100, 200, 500, 1000, 2500]

## How fast the strips turn while a reel free-runs, and how the stops stagger, so
## the three land one after another instead of together.
const SPIN_SPEED: float = 2600.0
const FIRST_STOP_SECONDS: float = 0.6
const STOP_GAP_SECONDS: float = 0.33
const LAND_SECONDS: float = 0.45
## The little rock a real reel makes when it catches.
const BOUNCE_PIXELS: float = 6.0
const BOUNCE_SECONDS: float = 0.07

## The jackpot multiple, used only to shout about it: slot_machine.gd pays it.
const JACKPOT_MULTIPLE: int = 400

var _machine = MACHINE.new()
var _rng := RandomNumberGenerator.new()
var _reels: Array = []
var _strip_px: float = 0.0
## Where each strip is, in pixels, from 0 up to one full turn of the reel.
var _scroll: Array[float] = [0.0, 0.0, 0.0]
## True while a reel is free-running: _process turns it until _land() calls it.
var _free: Array[bool] = [false, false, false]

var _bet_index: int = 0
var _spinning: bool = false
## What the last spin paid, in cents, for the WIN display and for a test.
var last_win_cents: int = 0

var _credits: Label = null
var _bet_value: Label = null
var _win_value: Label = null
var _bet_button: Button = null
var _spin_button: Button = null
var _leave_button: Button = null
var _toast: Label = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = THEME
	_rng.randomize()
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
	title.text = "THE 777 SLOTS"
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var purse := Label.new()
	purse.name = "Purse"
	purse.add_theme_font_size_override("font_size", 13)
	header.add_child(purse)
	_credits = purse

	column.add_child(_build_glass())
	column.add_child(_build_readout())

	_toast = Label.new()
	_toast.name = "Toast"
	_toast.theme_type_variation = &"AccentLabel"
	_toast.add_theme_font_size_override("font_size", 11)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.custom_minimum_size = Vector2(0, 14)
	column.add_child(_toast)

	column.add_child(_build_buttons())

## The glass: three reel windows in the cabinet's own chip frame.
func _build_glass() -> Control:
	var frame := PanelContainer.new()
	frame.name = "Glass"
	frame.theme_type_variation = &"ClockChip"

	var glass := Control.new()
	glass.custom_minimum_size = Vector2(GLASS_WIDTH, WINDOW_HEIGHT)
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(glass)

	var reels: Array = _machine.reels()
	_strip_px = float(CELL * (reels[0] as Array).size())
	for index in reels.size():
		var reel = REEL.new()
		reel.name = "Reel%d" % index
		reel.setup(_strip_texture(reels[index]), CELL, WINDOW_HEIGHT, _strip_px)
		reel.position = Vector2(index * (CELL + GAP), 0.0)
		glass.add_child(reel)
		_reels.append(reel)
		_rest_reel(index)
	return frame

## Park a reel on a stop of its own, so a machine nobody has played does not
## show three identical columns.
func _rest_reel(index: int) -> void:
	var stop: int = _rng.randi_range(0, 23)
	_scroll[index] = _offset_for(stop)
	_reels[index].set_scroll(_scroll[index])

## Where the strip sits when `stop` stands on the payline, in pixels.
func _offset_for(stop: int) -> float:
	return fposmod(float(stop * CELL) - float((WINDOW_HEIGHT - CELL) / 2), _strip_px)

## The reel drawn into one tall image: two turns of its 24 symbols, three over,
## each 32 px symbol at screen size. The extra turn is what lets a landing turn a
## whole turn and still stay inside its own image.
func _strip_texture(reel: Array) -> ImageTexture:
	var art: Array[Image] = []
	for symbol in SYMBOL_ART.size():
		var image: Image = (SYMBOL_ART[symbol] as Texture2D).get_image().duplicate()
		image.convert(Image.FORMAT_RGBA8)
		image.resize(CELL, CELL, Image.INTERPOLATE_NEAREST)
		art.append(image)

	var cells: int = reel.size() * 2 + ROWS
	var strip := Image.create_empty(CELL, CELL * cells, false, Image.FORMAT_RGBA8)
	for cell in cells:
		strip.blit_rect(art[int(reel[cell % reel.size()])], Rect2i(0, 0, CELL, CELL),
			Vector2i(0, cell * CELL))
	return ImageTexture.create_from_image(strip)

## CREDITS, BET and WIN in three chips, the way the cabinet's meters are set out.
func _build_readout() -> Control:
	var row := HBoxContainer.new()
	row.name = "Readout"
	row.add_theme_constant_override("separation", 6)

	var credits := _meter("CREDITS", &"Credits")
	_credits = credits[1]
	var bet := _meter("BET", &"Bet")
	_bet_value = bet[1]
	var win := _meter("WIN", &"Win")
	_win_value = win[1]
	row.add_child(credits[0])
	row.add_child(bet[0])
	row.add_child(win[0])
	return row

## One meter: its name in small caps over the number, in the cabinet's chip.
func _meter(caption: String, meter_name: StringName) -> Array:
	var chip := PanelContainer.new()
	chip.name = String(meter_name)
	chip.theme_type_variation = &"MoneyChip"
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	chip.add_child(column)

	var label := Label.new()
	label.text = caption
	label.theme_type_variation = &"MutedLabel"
	label.add_theme_font_size_override("font_size", 10)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(label)

	var value := Label.new()
	value.theme_type_variation = &"AccentLabel"
	value.add_theme_font_size_override("font_size", 18)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.text = "$0"
	column.add_child(value)
	return [chip, value]

func _build_buttons() -> Control:
	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER

	_bet_button = _button("BetButton", "BET $1", 100.0)
	_bet_button.pressed.connect(_on_bet)
	row.add_child(_bet_button)

	_spin_button = _button("SpinButton", "SPIN", 100.0)
	_spin_button.pressed.connect(_on_spin)
	row.add_child(_spin_button)

	_leave_button = _button("LeaveButton", "LEAVE", 88.0)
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

func open() -> void:
	if visible:
		return
	_spinning = false
	for index in _reels.size():
		_rest_reel(index)
	last_win_cents = 0
	_win_value.text = "-"
	_toast.text = "THREE ON THE LINE TO WIN"
	_set_bet_text()
	_update_money()
	visible = true
	# Only one menu at a time: the pause menu does not open over the machine.
	UI_MODAL.claim(self)
	_spin_button.grab_focus.call_deferred()

func close() -> void:
	# A spin in flight is paid out before the machine is left, so the money can
	# never be taken and the reels forgotten half-turned.
	if not visible or _spinning:
		return
	visible = false
	UI_MODAL.release(self)
	closed.emit()

# --- Betting ------------------------------------------------------------

func _bet_now() -> int:
	return BET_STEPS[_bet_index]

func _set_bet_text() -> void:
	_bet_button.text = "BET " + Wallet.format(_bet_now())
	_bet_value.text = Wallet.format(_bet_now(), true)

func _on_bet() -> void:
	if _spinning:
		return
	_bet_index = (_bet_index + 1) % BET_STEPS.size()
	_set_bet_text()
	UiSound.play(UiSound.SELECT)

func _update_money() -> void:
	if _credits != null:
		_credits.text = Wallet.money_text()

# --- Spin ---------------------------------------------------------------

func _on_spin() -> void:
	if _spinning:
		return
	var bet: int = _bet_now()
	if not Wallet.spend(bet, &"slot_bet"):
		_toast.text = "NOT ENOUGH MONEY"
		UiSound.play(UiSound.CANCEL)
		return
	_spinning = true
	last_win_cents = 0
	_win_value.text = "-"
	_bet_button.disabled = true
	_spin_button.disabled = true
	_play(bet)

## The spin itself: the stops are decided before the reels move, so what lands on
## the line is what the machine already paid for.
func _play(bet: int) -> void:
	var stops: Array[int] = _machine.spin(_rng)
	for index in _reels.size():
		_free[index] = true
	await get_tree().create_timer(FIRST_STOP_SECONDS).timeout
	for index in _reels.size():
		_land(index, stops[index])
		if index + 1 < _reels.size():
			await get_tree().create_timer(STOP_GAP_SECONDS).timeout
	await get_tree().create_timer(LAND_SECONDS + BOUNCE_SECONDS * 2.0).timeout
	_finish(bet, stops)

## Turn one reel to `stop` and let it catch: the strip runs forward to the frame
## where that stop stands on the payline, slows, then rocks once.
func _land(reel: int, stop: int) -> void:
	_free[reel] = false
	var target: float = _offset_for(stop)
	# The strip turns downwards, so it runs back to the frame that holds this
	# stop on the line. It starts a whole turn further on than it stands, which is
	# the same picture, so the run always has room and never crosses the top edge.
	var travel: float = fposmod(_scroll[reel] - target, _strip_px)
	var from: float = _scroll[reel] + _strip_px
	var rest: float = from - travel
	_scroll[reel] = fposmod(rest, _strip_px)

	var tween := create_tween()
	tween.tween_method(_reels[reel].set_scroll, from, rest, LAND_SECONDS) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_method(_reels[reel].set_scroll, rest, rest + BOUNCE_PIXELS, BOUNCE_SECONDS) \
		.set_trans(Tween.TRANS_SINE)
	tween.tween_method(_reels[reel].set_scroll, rest + BOUNCE_PIXELS, rest, BOUNCE_SECONDS) \
		.set_trans(Tween.TRANS_SINE)
	# The rock ends a hair off the frame the tween measured; the frame is where
	# the strip has to sit, or the next spin starts from a symbol half over the
	# line.
	tween.tween_callback(_reels[reel].set_scroll.bind(rest))

func _finish(bet: int, stops: Array[int]) -> void:
	var line: Array = _machine.symbols(stops)
	var multiple: int = _machine.payout(line)
	last_win_cents = bet * multiple
	if last_win_cents > 0:
		Wallet.add(last_win_cents, &"slot_win")
		_win_value.text = Wallet.format(last_win_cents, true)
		if multiple >= JACKPOT_MULTIPLE:
			_toast.text = "JACKPOT!"
		else:
			_toast.text = "WIN"
		UiSound.play(UiSound.SELECT)
	else:
		_win_value.text = Wallet.format(0)
		_toast.text = "NO WIN"
		UiSound.play(UiSound.CANCEL)
	_bet_button.disabled = false
	_spin_button.disabled = false
	_spinning = false

# --- Input --------------------------------------------------------------

func _process(delta: float) -> void:
	for index in _reels.size():
		if not _free[index]:
			continue
		_scroll[index] = fposmod(_scroll[index] - SPIN_SPEED * delta, _strip_px)
		_reels[index].set_scroll(_scroll[index])

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
