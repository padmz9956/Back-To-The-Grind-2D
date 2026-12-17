extends Control

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const UiSound := preload("res://scripts/ui/ui_sound.gd")

## The MOVES window: the four moves a fight offers, and every move the hero has
## learned under them.
##
## PUT AWAY, NEVER FORGOTTEN: a learned move stays in the pool for good. This
## screen only decides which four travel into a fight, so a hero who levels into
## a fifth move chooses between them instead of losing one.
##
## Opened by the pause menu (MOVES), which owns the pausing: this screen freezes
## nothing itself, the way the skills sheet does not.
##
## THE NUMBERS COME FROM MOVE_REGISTRY and the lists from Game, so the rows, the
## battle's buttons and the save file cannot disagree about a move.
##
## STYLE: resources/ui/retro_theme.tres — the MenuTitle and AccentLabel
## variations, the standard buttons and the DimOverlay — so the window is one of
## the same set as the bag, the skills sheet and the status page.

signal closed

const THEME := preload("res://resources/ui/retro_theme.tres")
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")
const MOVE_REGISTRY := preload("res://scripts/battle/move_registry.gd")

const PANEL_WIDTH: float = 430.0
const ROW_HEIGHT: int = 26
const POOL_HEIGHT: float = 150.0

var _slots: VBoxContainer = null
var _put_away: Button = null
var _pool: VBoxContainer = null
var _count: Label = null
var _toast: Label = null
var _back: Button = null
var _slot_buttons: Array[Button] = []
var _pool_buttons: Array[Button] = []
## Which slot the next learned move goes into. The player picks it with ENTER on
## a slot row, so a swap is two presses and no second screen.
var _selected_slot: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = THEME
	_build()
	visible = false
	_fill_viewport()
	get_viewport().size_changed.connect(_fill_viewport)
	# A level gained in a fight can teach a move while this window waits behind
	# the pause menu, so it redraws when the hero's sheet moves.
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
	title.text = "MOVES"
	title.theme_type_variation = &"MenuTitle"
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	_count = Label.new()
	_count.name = "Count"
	_count.theme_type_variation = &"AccentLabel"
	header.add_child(_count)

	var hint := Label.new()
	hint.name = "Hint"
	hint.theme_type_variation = &"MutedLabel"
	hint.text = "ENTER ON A SLOT PICKS IT. ENTER ON A MOVE PUTS IT THERE."
	hint.add_theme_font_size_override("font_size", 10)
	column.add_child(hint)

	_slots = VBoxContainer.new()
	_slots.name = "Slots"
	_slots.add_theme_constant_override("separation", 3)
	column.add_child(_slots)
	for index in Game.MAX_MOVES:
		_build_slot(index)

	# A slot can be emptied, down to the last move. A move put away is not lost:
	# it stays in the learned pool below.
	_put_away = Button.new()
	_put_away.name = "PutAway"
	_put_away.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_put_away.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	_put_away.add_theme_font_size_override("font_size", 11)
	_put_away.mouse_entered.connect(_put_away.grab_focus)
	_put_away.pressed.connect(_put_away_selected)
	column.add_child(_put_away)

	var pool_title := Label.new()
	pool_title.name = "PoolTitle"
	pool_title.theme_type_variation = &"AccentLabel"
	pool_title.text = "LEARNED"
	column.add_child(pool_title)

	# The pool grows with the game, so it scrolls: five moves fit today, more
	# will not, and a row must never be pushed off the window.
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.custom_minimum_size = Vector2(0, POOL_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	column.add_child(scroll)

	_pool = VBoxContainer.new()
	_pool.name = "Pool"
	_pool.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pool.add_theme_constant_override("separation", 3)
	scroll.add_child(_pool)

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

func _build_slot(index: int) -> void:
	var button := Button.new()
	button.name = "Slot%d" % (index + 1)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	button.add_theme_font_size_override("font_size", 12)
	button.mouse_entered.connect(button.grab_focus)
	button.pressed.connect(_select_slot.bind(index))
	_slots.add_child(button)
	_slot_buttons.append(button)

# --- Opening and closing ------------------------------------------------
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
	if visible and not _slot_buttons.is_empty():
		_slot_buttons[clampi(_selected_slot, 0, _slot_buttons.size() - 1)].grab_focus()

# --- Drawing ------------------------------------------------------------
func _refresh() -> void:
	if _count == null:
		return
	var equipped: Array[String] = Game.equipped_moves()
	_count.text = "EQUIPPED %d/%d" % [equipped.size(), Game.MAX_MOVES]

	for index in _slot_buttons.size():
		var button: Button = _slot_buttons[index]
		var marker: String = ">" if index == _selected_slot else " "
		if index < equipped.size():
			var move_name: String = equipped[index]
			button.text = "%s %d  %s   %s" % [marker, index + 1, move_name.to_upper(),
				MOVE_REGISTRY.summary(move_name)]
		else:
			button.text = "%s %d  EMPTY" % [marker, index + 1]

	if _put_away != null:
		_put_away.text = "PUT AWAY THE MOVE IN SLOT %d" % (_selected_slot + 1)

	_fill_pool(equipped)
	_chain_focus()

## One row per learned move, rebuilt because the pool grows when a level teaches
## a move. A row that is in a slot says which one.
func _fill_pool(equipped: Array[String]) -> void:
	for child in _pool.get_children():
		_pool.remove_child(child)
		child.queue_free()
	_pool_buttons.clear()

	for move_name in Game.known_moves():
		var slot: int = equipped.find(move_name)
		var where: String = ("IN SLOT %d" % (slot + 1)) if slot >= 0 else "PUT AWAY"
		var button := Button.new()
		button.name = "Move%s" % move_name.capitalize().replace(" ", "")
		button.text = "%s   %s   %s" % [move_name.to_upper(),
			MOVE_REGISTRY.summary(move_name), where]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, ROW_HEIGHT)
		button.add_theme_font_size_override("font_size", 12)
		button.mouse_entered.connect(button.grab_focus)
		button.pressed.connect(_equip.bind(move_name))
		_pool.add_child(button)
		_pool_buttons.append(button)

## Arrows and the pad walk the four slots, the learned list and BACK in one
## column, never sideways into a label that cannot be pressed.
func _chain_focus() -> void:
	var chain: Array[Button] = []
	chain.append_array(_slot_buttons)
	if _put_away != null:
		chain.append(_put_away)
	chain.append_array(_pool_buttons)
	chain.append(_back)
	for index in chain.size():
		var button: Button = chain[index]
		button.focus_next = chain[(index + 1) % chain.size()].get_path()
		button.focus_previous = chain[(index - 1 + chain.size()) % chain.size()].get_path()

# --- Swapping ------------------------------------------------------------
func _select_slot(index: int) -> void:
	_selected_slot = index
	UiSound.play(UiSound.SELECT)
	_toast.text = "SLOT %d IS THE ONE TO FILL" % (index + 1)
	_refresh()

## Empty the picked slot. The move stays in the learned pool, and the last one
## cannot leave because a fight with no move has nothing to offer.
func _put_away_selected() -> void:
	var equipped: Array[String] = Game.equipped_moves()
	if _selected_slot >= equipped.size():
		UiSound.play(UiSound.CANCEL)
		_toast.text = "SLOT %d IS ALREADY EMPTY" % (_selected_slot + 1)
		return
	var move_name: String = equipped[_selected_slot]
	if not Game.unequip_move(move_name):
		UiSound.play(UiSound.CANCEL)
		_toast.text = "ONE MOVE ALWAYS STAYS EQUIPPED"
		return
	UiSound.play(UiSound.SELECT)
	_toast.text = "%s IS PUT AWAY. IT IS STILL LEARNED." % move_name.to_upper()
	_refresh()

## Put a learned move in the selected slot. The move that was there stays
## learned, so nothing is lost by trying things.
func _equip(move_name: String) -> void:
	if not Game.equip_move_in_slot(move_name, _selected_slot):
		UiSound.play(UiSound.CANCEL)
		_toast.text = "THAT MOVE CANNOT GO THERE"
		return
	UiSound.play(UiSound.SELECT)
	_toast.text = "%s IS IN SLOT %d" % [move_name.to_upper(), _selected_slot + 1]
	_refresh()
	# The row that was pressed is rebuilt by the refresh, so the focus is given
	# back on the next frame instead of pointing at a freed button.
	if visible:
		_slot_buttons[_selected_slot].call_deferred("grab_focus")

# --- Input --------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
