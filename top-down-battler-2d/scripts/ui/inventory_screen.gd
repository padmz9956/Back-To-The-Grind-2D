class_name InventoryScreen
extends Control

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const ItemData := preload("res://scripts/items/item_data.gd")
const InventoryEntry := preload("res://scripts/items/inventory_entry.gd")
const InventoryGrid := preload("res://scripts/ui/inventory_grid.gd")
const UiSound := preload("res://scripts/ui/ui_sound.gd")

## The bag: the grid, the things in it, and everything the player can do to them.
##
## A MVVM-ish split with Inventory: this screen never edits the bag directly. It
## asks (can_place, find_free_space, stack_target), then tells (drop_entry, tidy,
## use_entry), then redraws from Inventory.entries(). That is
## what makes a cancelled drag, a full bag or a refused placement a no-op instead
## of a screen showing something the model disagrees with.
##
## OPENED BY the pause menu (Bag), which owns the pausing: this screen assumes the
## tree is already frozen and does not pause anything itself, so it can also be
## dropped into a shop or a chest later without fighting over the pause state.
##
## CONTROLS
##   mouse    click to pick up, click to place, drag and release, right-click for
##            the actions
##   keys/pad arrows or stick move the cursor, confirm picks up and places,
##            cancel puts it back or leaves
##
## STYLE: the whole panel takes resources/ui/retro_theme.tres, so the colours,
## borders and font sizes of every button, label, popup, panel and the dim behind
## them come from one file. The gold title and toast are the theme's MenuTitle and
## AccentLabel variations, the dim is DimOverlay — the same shade the pause and
## options menus use — and the footer buttons are the same size as the pause
## menu's options, so the three overlays read as one set. The toast's 11px size,
## which no variation carries, is the only size written here.

signal closed

const THEME := preload("res://resources/ui/retro_theme.tres")
const GRID := preload("res://scripts/ui/inventory_grid.gd")
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")

const PICKUP_SCENE_PATH: String = "res://scenes/world_pickup.tscn"

const DETAIL_HEIGHT: float = 108.0
const SIDE_WIDTH: float = 268.0
## Width for the wrapping text in the side column: the column less the panel's
## padding on each side.
const SIDE_TEXT_WIDTH: float = SIDE_WIDTH - 24.0

## Context menu entries, in the order they are offered.
const ACTION_USE: int = 1
const ACTION_EXAMINE: int = 2
const ACTION_COMBINE: int = 3
const ACTION_DROP: int = 4
const ACTION_DISCARD: int = 5

## -1 is the ALL tab; the rest are ItemData.Category values.
const FILTER_ALL: int = -1

var _grid: InventoryGrid = null
var _clock_label: Label = null
var _money_label: Label = null
var _detail_name: Label = null
var _detail_meta: Label = null
var _detail_text: Label = null
var _detail_hint: Label = null
var _toast_label: Label = null
var _outfit_name: Label = null
var _outfit_note: Label = null
var _filter_buttons: Array[Button] = []
var _footer_buttons: Array[Button] = []
var _tidy_button: Button = null
var _undo_button: Button = null
var _context: PopupMenu = null

## The entry in hand, taken out of the grid while it is carried.
var _held: InventoryEntry = null
## Where it was lifted from, so a cancel puts it back exactly there.
var _held_origin: Vector2i = Vector2i.ZERO
## The cell the mouse went down on. A release on the same cell is a click (pick
## up and keep holding), a release elsewhere is a drag (drop it there).
var _press_cell: Vector2i = InventoryGrid.NO_CELL
## -1 = ALL, otherwise an ItemData.Category. A view only: positions never change.
var _filter: int = FILTER_ALL
## Set by COMBINE, then the next entry clicked is the second ingredient.
var _combine_source: InventoryEntry = null
## What the detail box describes when nothing is hovered: the last thing examined
## or picked up.
var _focused_entry: InventoryEntry = null
var _hover_entry: InventoryEntry = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Fixed top-left anchors with the viewport's size, the same shape as the
	# options panel: a full-rect preset on a Control parented to a CanvasLayer
	# does not reliably get a size, and the dim would be invisible.
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = THEME
	_build()
	visible = false
	_fill_viewport()
	get_viewport().size_changed.connect(_fill_viewport)
	Inventory.inventory_changed.connect(_refresh)
	Inventory.capacity_changed.connect(_on_capacity_changed)
	Inventory.item_used.connect(_on_item_used)

func _fill_viewport() -> void:
	size = get_viewport_rect().size

# --- Building -----------------------------------------------------------
func _build() -> void:
	# A Panel, not a ColorRect, so the dim's colour comes from the theme.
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
	column.add_theme_constant_override("separation", 5)
	panel.add_child(column)

	_build_header(column)
	_build_tabs(column)
	_build_body(column)
	_build_footer(column)

	_context = PopupMenu.new()
	_context.name = "ItemActions"
	_context.id_pressed.connect(_on_context_action)
	add_child(_context)

func _build_header(parent: Node) -> void:
	var row := HBoxContainer.new()
	row.name = "Header"
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var title := Label.new()
	title.text = "BAG"
	title.theme_type_variation = &"MenuTitle"
	row.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	var clock: Node = get_node_or_null("/root/GameClock")
	if clock != null:
		clock.minute_changed.connect(func(_m: int, _h: int, _d: int) -> void: _update_header())
	_clock_label = _small_label(row)

	var wallet: Node = get_node_or_null("/root/Wallet")
	if wallet != null:
		wallet.balance_changed.connect(
			func(_o: int, _n: int, _d: int, _r: StringName) -> void: _update_header())
	_money_label = _small_label(row)
	_update_header()

func _small_label(parent: Node) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 13)
	parent.add_child(label)
	return label

func _build_tabs(parent: Node) -> void:
	var row := HBoxContainer.new()
	row.name = "Tabs"
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)

	var group := ButtonGroup.new()
	var labels: Array[String] = ["ALL"]
	for name in ItemData.CATEGORY_NAMES:
		labels.append(name)
	for index in labels.size():
		var button := Button.new()
		button.name = "Tab%d" % index
		button.text = labels[index]
		button.toggle_mode = true
		button.button_group = group
		button.add_theme_font_size_override("font_size", 11)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Focus follows the mouse here too, the way the pause menu's rows do.
		button.mouse_entered.connect(button.grab_focus)
		button.pressed.connect(_on_filter_pressed.bind(index - 1))
		row.add_child(button)
		_filter_buttons.append(button)
	_filter_buttons[0].button_pressed = true

func _build_body(parent: Node) -> void:
	var body := HBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 12)
	parent.add_child(body)

	_grid = GRID.new()
	_grid.name = "Grid"
	# Centred against the side column, which is taller than the board: a board
	# pinned to the top would leave a band of nothing under it.
	_grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_grid.cell_clicked.connect(_on_cell_clicked)
	_grid.cell_hovered.connect(_on_cell_hovered)
	_grid.pointer_left.connect(_on_pointer_left)
	body.add_child(_grid)

	var side := VBoxContainer.new()
	side.name = "Side"
	side.custom_minimum_size = Vector2(SIDE_WIDTH, 0)
	side.add_theme_constant_override("separation", 6)
	body.add_child(side)

	# The description box: what the cursor is on, in full. It takes the height
	# the outfit card does not need, because reading an item is what the bag is
	# for.
	var detail := PanelContainer.new()
	detail.name = "Detail"
	# Sized by what it holds, not stretched: the body is then as tall as the grid
	# and the box, and the panel does not carry an empty band under the board.
	detail.custom_minimum_size = Vector2(0, DETAIL_HEIGHT)
	side.add_child(detail)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	detail.add_child(column)

	_detail_name = Label.new()
	_detail_name.add_theme_font_size_override("font_size", 13)
	column.add_child(_detail_name)

	_detail_meta = Label.new()
	_detail_meta.add_theme_font_size_override("font_size", 10)
	column.add_child(_detail_meta)

	_detail_text = Label.new()
	_detail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_text.add_theme_font_size_override("font_size", 10)
	_detail_text.custom_minimum_size = Vector2(SIDE_TEXT_WIDTH, 32)
	column.add_child(_detail_text)

	_detail_hint = Label.new()
	_detail_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_hint.add_theme_font_size_override("font_size", 10)
	_detail_hint.custom_minimum_size = Vector2(SIDE_TEXT_WIDTH, 0)
	column.add_child(_detail_hint)

	# What he is wearing, as one whole outfit: a card, not a list of slots.
	var outfit_panel := PanelContainer.new()
	outfit_panel.name = "Outfit"
	side.add_child(outfit_panel)

	var outfit_column := VBoxContainer.new()
	outfit_column.add_theme_constant_override("separation", 2)
	outfit_panel.add_child(outfit_column)

	_outfit_name = _small_label(outfit_column)

	_outfit_note = Label.new()
	_outfit_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_outfit_note.add_theme_font_size_override("font_size", 10)
	# A wrapping label reports its height for the width it has, and at layout
	# time that width is nothing yet: without a width of its own the note asks
	# for a column one letter wide and the card grows taller than the screen.
	_outfit_note.custom_minimum_size = Vector2(SIDE_TEXT_WIDTH, 0)
	outfit_column.add_child(_outfit_note)

func _build_footer(parent: Node) -> void:
	var row := HBoxContainer.new()
	row.name = "Footer"
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	_tidy_button = _footer_button(row, "TIDY", _on_tidy_pressed)
	_undo_button = _footer_button(row, "UNDO", _on_undo_pressed)
	_footer_button(row, "USE", _on_use_pressed)
	_footer_button(row, "DROP", _on_drop_pressed)
	_footer_button(row, "BACK", close)

	_toast_label = Label.new()
	_toast_label.name = "Toast"
	_toast_label.theme_type_variation = &"AccentLabel"
	_toast_label.add_theme_font_size_override("font_size", 11)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(_toast_label)

	# Visual order becomes Tab order. Untyped on purpose: the chain mixes tabs,
	# the grid and footer buttons, and a typed copy of _filter_buttons refuses
	# anything that is not a Button. Every footer button is in the chain, the
	# same way the pause menu puts all six of its options in its own.
	var chain: Array = []
	chain.append_array(_filter_buttons)
	chain.append(_grid)
	chain.append_array(_footer_buttons)
	for index in chain.size():
		var control: Control = chain[index]
		control.focus_next = chain[(index + 1) % chain.size()].get_path()
		control.focus_previous = chain[(index - 1 + chain.size()) % chain.size()].get_path()

func _footer_button(parent: Node, text: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.name = "%sButton" % text.capitalize()
	button.text = text
	# The pause menu's options are 15px and 31 tall; these are one step smaller
	# so five of them still fit across a 640-wide bag, but the same font family,
	# nearly the same height and the same hover-focus behaviour, so the two menus
	# feel alike.
	button.add_theme_font_size_override("font_size", 13)
	button.custom_minimum_size = Vector2(0, 28)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_entered.connect(button.grab_focus)
	button.pressed.connect(on_press)
	parent.add_child(button)
	_footer_buttons.append(button)
	return button

# --- Opening and closing ------------------------------------------------
func open() -> void:
	visible = true
	# One menu at a time, for the same reason the shop claims it: the pause menu
	# must not open over an open bag.
	UI_MODAL.claim(self)
	_press_cell = InventoryGrid.NO_CELL
	_refresh()
	_grid.grab_focus()

func close() -> void:
	if not visible:
		return
	_cancel_held()
	visible = false
	UI_MODAL.release(self)
	_toast("")
	closed.emit()

func _toast(text: String) -> void:
	_toast_label.text = text

# --- Refreshing the view ------------------------------------------------
func _refresh() -> void:
	if _grid == null:
		return
	_grid.setup(Inventory.columns, Inventory.rows)
	_grid.entries = Inventory.entries()
	_grid.dimmed.clear()
	if _filter != FILTER_ALL:
		for entry in _grid.entries:
			if int(entry.item.category) != _filter:
				_grid.dimmed[entry.uid] = true
	_grid.cursor = Vector2i(
		clampi(_grid.cursor.x, 0, maxi(Inventory.columns - 1, 0)),
		clampi(_grid.cursor.y, 0, maxi(Inventory.rows - 1, 0)))
	_update_header()
	_update_outfit()
	_update_detail()
	_tidy_button.disabled = Inventory.is_empty()
	_undo_button.disabled = not Inventory.can_undo_tidy()
	_grid.queue_redraw()

func _update_header() -> void:
	var clock: Node = get_node_or_null("/root/GameClock")
	if _clock_label != null and clock != null:
		_clock_label.text = String(clock.clock_text())
	var wallet: Node = get_node_or_null("/root/Wallet")
	if _money_label != null and wallet != null:
		_money_label.text = String(wallet.money_text())

func _update_outfit() -> void:
	_outfit_name.text = Inventory.outfit_name()
	_outfit_note.text = Inventory.outfit_note()

func _update_detail() -> void:
	var entry: InventoryEntry = _hover_entry
	if entry == null:
		entry = _focused_entry
	if entry == null and _grid != null:
		# Nothing hovered or examined: describe what the cursor is on.
		entry = Inventory.entry_at(_grid.cursor)
	if entry == null or not is_instance_valid(entry):
		_detail_name.text = "NOTHING SELECTED"
		_detail_meta.text = ""
		_detail_text.text = "Pick something up with confirm, or click it."
		_detail_hint.text = "COMBINE: click the second item." if _combine_source != null \
			else "CONFIRM pick up · CANCEL back"
		return
	var item: ItemData = entry.item
	var span: Vector2i = entry.size()
	_detail_name.text = item.display_name
	_detail_meta.text = "%s · %d x %d · %s" % [
		item.category_name(), span.x, span.y, item.value_text()]
	_detail_text.text = item.description
	var hints: Array[String] = []
	if item.usable:
		hints.append("USE")
	if ItemDB.has_any_recipe(item.id):
		hints.append("COMBINE")
	hints.append("DROP" if not item.key_item else "KEY ITEM")
	_detail_hint.text = " · ".join(hints)

func _on_capacity_changed(_columns: int, _rows: int) -> void:
	_refresh()

func _on_item_used(_item_id: StringName, _kind: int) -> void:
	_toast(Inventory.last_message)

# --- Cursor and hover ---------------------------------------------------
func _move_cursor(step: Vector2i) -> void:
	_grid.set_cursor(_grid.cursor + step)
	_update_ghost(_grid.cursor)
	# The box describes what the cursor is on, so the keyboard reads items too.
	_update_detail()

func _on_cell_hovered(cell: Vector2i) -> void:
	_hover_entry = Inventory.entry_at(cell) if cell != InventoryGrid.NO_CELL else null
	if _held != null:
		_update_ghost(cell)
	_update_detail()

func _on_pointer_left() -> void:
	_hover_entry = null
	_update_detail()

func _update_ghost(cell: Vector2i) -> void:
	if _held == null:
		_grid.clear_ghost()
		return
	var at: Vector2i = cell if cell != InventoryGrid.NO_CELL else _grid.cursor
	# A stack merge is allowed on a cell that can_place() rejects (it is taken by
	# the very stack being merged into), so the ghost asks about both.
	var fits: bool = Inventory.can_place(_held.item, at) \
		or Inventory.stack_target(_held.item, at, _held.uid) != null
	_grid.set_ghost(_held, at, fits)

# --- Carrying things ----------------------------------------------------
func _lift(entry: InventoryEntry) -> void:
	if entry == null or not Inventory.take_entry(entry):
		return
	_held = entry
	_held_origin = entry.origin
	_focused_entry = entry
	UiSound.play(UiSound.SELECT)
	_update_ghost(_grid.cursor)
	_refresh()

## Put the carried entry down at `cell`. A merge leaves whatever did not fit in
## hand ("extra stays in hand"), which is why this checks quantity afterwards.
func _place_held(cell: Vector2i) -> void:
	if _held == null or cell == InventoryGrid.NO_CELL:
		return
	var result: Dictionary = Inventory.drop_entry(_held, cell)
	if not bool(result.get("ok", false)):
		UiSound.play(UiSound.CANCEL)
		_toast(Inventory.last_message if Inventory.last_message != "" else "It does not fit there.")
		return
	UiSound.play(UiSound.SELECT)
	if int(result.get("merged", 0)) > 0 and _held.quantity > 0:
		_toast("Stack full: %d %s still in hand." % [_held.quantity, _held.item.display_name])
		_update_ghost(cell)
		_refresh()
		return
	_clear_held()
	_refresh()

## Cancel: put it back exactly where it came from. Always fits, because that is
## where it was.
func _return_held() -> void:
	if _held == null:
		return
	var entry: InventoryEntry = _held
	Inventory.drop_entry(entry, _held_origin)
	_clear_held()
	UiSound.play(UiSound.CANCEL)
	_refresh()

func _cancel_held() -> void:
	if _held != null:
		_return_held()
	_combine_source = null

func _clear_held() -> void:
	_held = null
	_press_cell = InventoryGrid.NO_CELL
	_grid.clear_ghost()

# --- Actions ------------------------------------------------------------
func _on_use_pressed() -> void:
	var entry: InventoryEntry = _held if _held != null else Inventory.entry_at(_grid.cursor)
	_use(entry)

func _use(entry: InventoryEntry) -> void:
	if entry == null:
		return
	if not Inventory.use_entry(entry):
		UiSound.play(UiSound.CANCEL)
		_toast(Inventory.last_message)
		return
	UiSound.play(UiSound.SELECT)
	_toast(Inventory.last_message)
	_focused_entry = null
	_refresh()

func _on_drop_pressed() -> void:
	var entry: InventoryEntry = _held if _held != null else Inventory.entry_at(_grid.cursor)
	_drop_to_world(entry)

## Put a stack on the floor in front of the player, as a WorldPickup, so it can be
## picked up again. Key items and a bag opened somewhere without a player (a shop
## screen, the title menu) refuse instead of destroying anything.
func _drop_to_world(entry: InventoryEntry) -> void:
	if entry == null:
		return
	if entry.item.key_item:
		UiSound.play(UiSound.CANCEL)
		_toast("The %s is not yours to leave behind." % entry.item.display_name)
		return
	var scene: Node = get_tree().current_scene
	var player: Node2D = null
	if scene != null:
		player = scene.get_node_or_null("Player") as Node2D
	if player == null:
		UiSound.play(UiSound.CANCEL)
		_toast("There is nowhere to put it down.")
		return
	var packed: Resource = load(PICKUP_SCENE_PATH) if ResourceLoader.exists(PICKUP_SCENE_PATH) else null
	if not (packed is PackedScene):
		UiSound.play(UiSound.CANCEL)
		_toast("Dropping is not set up in this build.")
		return
	var pickup: Node = (packed as PackedScene).instantiate()
	# A dropped stack needs its own identity, or the game would think the second
	# one ever dropped had already been collected.
	pickup.set("item_id", entry.item.id)
	pickup.set("quantity", entry.quantity)
	pickup.set("pickup_id", StringName("dropped_%d" % Time.get_ticks_msec()))
	pickup.set("respawn", false)
	var facing: Vector2 = Vector2.DOWN
	if player.has_method("get_facing_direction"):
		facing = player.get_facing_direction()
	# Everything that can fail has now passed, so the item can leave the bag.
	if _held == entry:
		_clear_held()
	else:
		Inventory.discard_entry(entry)
	scene.add_child(pickup)
	if pickup is Node2D:
		(pickup as Node2D).global_position = player.global_position + facing * 22.0
	UiSound.play(UiSound.SELECT)
	_toast("Left the %s on the floor." % entry.item.display_name)
	_refresh()

func _on_tidy_pressed() -> void:
	if _held != null:
		UiSound.play(UiSound.CANCEL)
		_toast("Put it down before tidying up.")
		return
	if Inventory.tidy():
		UiSound.play(UiSound.SELECT)
		_toast("Tidied. UNDO puts it back.")
	else:
		UiSound.play(UiSound.CANCEL)
		_toast(Inventory.last_message)
	_refresh()

func _on_undo_pressed() -> void:
	if Inventory.undo_tidy():
		UiSound.play(UiSound.SELECT)
		_toast("Put back the way it was.")
	else:
		UiSound.play(UiSound.CANCEL)
	_refresh()

# --- Combining ----------------------------------------------------------
func _begin_combine(entry: InventoryEntry) -> void:
	if entry == null:
		return
	_combine_source = entry
	_focused_entry = entry
	UiSound.play(UiSound.SELECT)
	_toast("Combine %s with...?" % entry.item.display_name)
	_update_detail()

func _try_combine(other: InventoryEntry) -> void:
	var source: InventoryEntry = _combine_source
	_combine_source = null
	if source == null or other == null or other == source:
		_update_detail()
		return
	var ok: bool = Inventory.combine(source, other)
	UiSound.play(UiSound.SELECT if ok else UiSound.CANCEL)
	_toast(Inventory.last_message)
	_focused_entry = null
	_refresh()

# --- Mouse and keys -----------------------------------------------------
func _on_cell_clicked(cell: Vector2i, button: int) -> void:
	_grid.grab_focus()
	_grid.set_cursor(cell)
	if button == MOUSE_BUTTON_RIGHT:
		var under := Inventory.entry_at(cell)
		if under != null:
			_open_context(under, get_global_mouse_position())
		return
	_press_cell = cell
	if _held != null:
		_place_held(cell)
		return
	var entry := Inventory.entry_at(cell)
	if entry == null:
		return
	if _combine_source != null:
		_try_combine(entry)
		return
	_lift(entry)

func _open_context(entry: InventoryEntry, at: Vector2) -> void:
	_context.clear()
	_context.set_meta("entry_uid", entry.uid)
	if entry.item.usable:
		_context.add_item("USE", ACTION_USE)
	_context.add_item("EXAMINE", ACTION_EXAMINE)
	if ItemDB.has_any_recipe(entry.item.id):
		_context.add_item("COMBINE", ACTION_COMBINE)
	if not entry.item.key_item:
		_context.add_item("DROP", ACTION_DROP)
		_context.add_item("DISCARD", ACTION_DISCARD)
	_context.position = Vector2i(at)
	_context.popup()

func _on_context_action(id: int) -> void:
	var uid: int = int(_context.get_meta("entry_uid", 0))
	var entry := Inventory.entry_by_uid(uid)
	if entry == null:
		return
	match id:
		ACTION_USE:
			_use(entry)
		ACTION_EXAMINE:
			_focused_entry = entry
			_hover_entry = null
			_update_detail()
			_toast(entry.item.description)

		ACTION_COMBINE:
			_begin_combine(entry)
		ACTION_DROP:
			_drop_to_world(entry)
		ACTION_DISCARD:
			var quantity: int = Inventory.discard_entry(entry)
			if quantity > 0:
				UiSound.play(UiSound.CANCEL)
				_toast("Binned the %s. It will not be missed." % entry.item.display_name)
			_refresh()

func _on_filter_pressed(index: int) -> void:
	_filter = index
	UiSound.play(UiSound.CURSOR)
	_refresh()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	# The popup takes its own keys; a stray one here would close the bag under it.
	if _context != null and _context.visible:
		return

	if event is InputEventKey and (event as InputEventKey).echo:
		return

	if event.is_action_pressed("ui_cancel"):
		if _held != null:
			_return_held()
		elif _combine_source != null:
			_combine_source = null
			_toast("")
			_update_detail()
		else:
			close()
		get_viewport().set_input_as_handled()
		return

	if _grid != null and _grid.has_focus():
		var step := Vector2i.ZERO
		if event.is_action_pressed("up"):
			step = Vector2i(0, -1)
		elif event.is_action_pressed("down"):
			step = Vector2i(0, 1)
		elif event.is_action_pressed("left"):
			step = Vector2i(-1, 0)
		elif event.is_action_pressed("right"):
			step = Vector2i(1, 0)
		elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
			_activate_cursor()
			get_viewport().set_input_as_handled()
			return
		if step != Vector2i.ZERO:
			_move_cursor(step)
			get_viewport().set_input_as_handled()
			return

	# A drag that ends anywhere: releasing over the board drops it there,
	# releasing outside puts it back. A release on the cell it was picked up from
	# is a click, so the item stays in hand for the keyboard to place.
	if _held != null and event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT and not mouse.pressed:
			var cell := _grid.cell_at(_grid.get_local_mouse_position())
			if cell == InventoryGrid.NO_CELL:
				_return_held()
			elif cell != _press_cell:
				_place_held(cell)
			_press_cell = InventoryGrid.NO_CELL

func _activate_cursor() -> void:
	if _held != null:
		_place_held(_grid.cursor)
		return
	var entry := Inventory.entry_at(_grid.cursor)
	if entry == null:
		return
	if _combine_source != null:
		_try_combine(entry)
		return
	_lift(entry)
