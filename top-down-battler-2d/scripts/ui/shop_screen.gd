extends Control

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const ItemData := preload("res://scripts/items/item_data.gd")
const UiSound := preload("res://scripts/ui/ui_sound.gd")

## The counter: what the clerk sells, and what he buys back.
##
## WHY ONE SCREEN WITH TWO MODES: BUY and SELL are the same list of rows with a
## different question behind them, so they share the panel, the row drawing and
## the money readout. Only the source of the rows and the direction of the money
## change. Shop (scripts/economy/shop.gd) still does the moving: this screen never
## touches Wallet or Inventory itself, so a refused sale cannot take an item and
## a refused buy cannot take the money.
##
## ONE UNIT PER PRESS: a row buys or sells a single one, which is the simplest
## thing that can be explained in one line of text under the list. The bag merges
## stacks, so ten coffees are ten presses and no quantity chooser.
##
## PRICES ARE PLACEHOLDERS: what he charges is the item's own value and what he
## pays is half of it. A shop that wants its own prices changes _buy_price and
## _sell_price, and nothing else in here.
##
## STYLE: resources/ui/retro_theme.tres, the DimOverlay dim and the 30 px buttons,
## so the counter, the choice menu, the bag and the pause menu are one set.

signal closed

const THEME := preload("res://resources/ui/retro_theme.tres")
const SHOP := preload("res://scripts/economy/shop.gd")
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")
const TIME_BLOCK := preload("res://scripts/ui/time_block.gd")

## What the counter holds the clock with. Its own reason, not the pause menu's:
## the chips step aside for the shop without the shop stopping time.
const BLOCK_REASON: StringName = &"shop_menu"

const MODE_BUY: StringName = &"buy"
const MODE_SELL: StringName = &"sell"

const PANEL_WIDTH: float = 330.0
const ROW_HEIGHT: int = 28
## Rows shown before the list scrolls: eight holds the whole MART list, and
## keeps the whole panel well under 480 tall with the header and the BACK button.
const VISIBLE_ROWS: int = 8
## What he charges for an item that is worth nothing of its own, so a row can
## never be pressed for free.
const FLOOR_PRICE_CENTS: int = 100

var _shop := SHOP.new()

var _title: Label = null
var _money: Label = null
var _mode_label: Label = null
var _scroll: ScrollContainer = null
var _rows: VBoxContainer = null
var _toast: Label = null
var _buttons: Array[Button] = []

var _mode: StringName = MODE_BUY
var _shop_name: String = ""
var _stock: Array[StringName] = []
## The keeper behind BUY, asked for a comment on what he just sold. Null when a
## shop opens the counter itself: the sale is then said without one.
var _keeper: Node = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = THEME
	_build()
	visible = false
	_fill_viewport()
	get_viewport().size_changed.connect(_fill_viewport)

	# The street's chips are drawn under this screen's dim, so they come off the
	# screen while it is open, the way they do for a menu. The node follows the
	# screen's own visibility, so open and close need no code here.
	var block: Node = TIME_BLOCK.new()
	block.name = "TimeBlock"
	block.reason = BLOCK_REASON
	block.mode = TIME_BLOCK.MODE_PARENT_VISIBLE
	add_child(block)

	Wallet.balance_changed.connect(
		func(_old: int, _new: int, _delta: int, _reason: StringName) -> void: _update_money())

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

	_title = Label.new()
	_title.name = "Title"
	_title.theme_type_variation = &"MenuTitle"
	header.add_child(_title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	_money = Label.new()
	_money.name = "Money"
	_money.add_theme_font_size_override("font_size", 13)
	header.add_child(_money)

	_mode_label = Label.new()
	_mode_label.name = "ModeLabel"
	_mode_label.theme_type_variation = &"AccentLabel"
	column.add_child(_mode_label)

	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.custom_minimum_size = Vector2(0, VISIBLE_ROWS * (ROW_HEIGHT + 4))
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# A SHOP SELLS MORE THAN IT SHOWS: the list is longer than its window, so the
	# scroll has to follow the focused row. Without this the last rows — the two
	# spare suits among them — can be focused and bought but never seen.
	_scroll.follow_focus = true
	column.add_child(_scroll)

	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 4)
	_scroll.add_child(_rows)

	_toast = Label.new()
	_toast.name = "Toast"
	_toast.theme_type_variation = &"AccentLabel"
	_toast.add_theme_font_size_override("font_size", 11)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# A wrapping label asks for the width it has, and at layout time it has none:
	# without a width of its own it would ask for a column one letter wide.
	_toast.custom_minimum_size = Vector2(PANEL_WIDTH - 36.0, 0)
	column.add_child(_toast)

	var back := Button.new()
	back.name = "BackButton"
	back.text = "BACK"
	back.custom_minimum_size = Vector2(0, 30)
	back.pressed.connect(close)
	column.add_child(back)
	_buttons.append(back)

# --- Opening ------------------------------------------------------------
func open_buy(shop_name: String, stock: Array[StringName], keeper: Node = null) -> void:
	_shop_name = shop_name
	_stock = stock
	_keeper = keeper
	_mode = MODE_BUY
	_open()

func open_sell(shop_name: String, keeper: Node = null) -> void:
	_shop_name = shop_name
	_keeper = keeper
	_mode = MODE_SELL
	_open()

func _open() -> void:
	_title.text = _shop_name.to_upper()
	_mode_label.text = "FOR SALE" if _mode == MODE_BUY else "WHAT HE WILL BUY"
	_toast.text = ""
	_refresh()
	visible = true
	# Only one menu at a time: the pause menu does not open over the counter.
	UI_MODAL.claim(self)
	_focus_first.call_deferred()

func close() -> void:
	if not visible:
		return
	visible = false
	UI_MODAL.release(self)
	closed.emit()

# --- The list -----------------------------------------------------------
func _refresh() -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_buttons.clear()
	if _mode == MODE_BUY:
		_build_buy_rows()
	else:
		_build_sell_rows()
	_update_money()

func _build_buy_rows() -> void:
	var listed: int = 0
	for id in _stock:
		var item: ItemData = ItemDB.item(id)
		if item == null:
			# A save or a scene can name an item this build does not have; a
			# missing row is better than a shop that fails to open.
			continue
		_add_row(item.display_name, _buy_price(item), _buy.bind(id))
		listed += 1
	if listed == 0:
		_add_note("Nothing for sale today.")

func _build_sell_rows() -> void:
	var listed: int = 0
	for entry in Inventory.entries():
		if entry.item == null or entry.item.key_item:
			# The story's key items are not for sale, so they are not offered.
			continue
		# ONE UNIT PER PRESS here too: the row names the stack so the player knows
		# how many he has, then the press sells a single one and the price column is
		# what the counter pays for that one.
		_add_row("%s x%d" % [entry.item.display_name, entry.quantity],
			_sell_price(entry.item), _sell.bind(entry.uid))
		listed += 1
	if listed == 0:
		_add_note("You have nothing he wants.")

## One row: a button with the item's name and, beside it, what the counter pays
## or charges. The price is a label, not part of the button, so the column lines
## up whatever the name's length.
func _add_row(text: String, price_cents: int, on_press: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_rows.add_child(row)

	var button := Button.new()
	button.name = "Row%d" % _buttons.size()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	button.add_theme_font_size_override("font_size", 13)
	button.mouse_entered.connect(button.grab_focus)
	button.pressed.connect(on_press)
	row.add_child(button)
	_buttons.append(button)

	var price := Label.new()
	price.text = Wallet.format(price_cents, true)
	price.custom_minimum_size = Vector2(72, 0)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	price.add_theme_font_size_override("font_size", 13)
	row.add_child(price)

func _add_note(text: String) -> void:
	var note := Label.new()
	note.text = text
	note.theme_type_variation = &"MutedLabel"
	note.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	_rows.add_child(note)

func _focus_first() -> void:
	if not visible:
		return
	for button in _buttons:
		if is_instance_valid(button) and not button.disabled:
			button.grab_focus()
			return

# --- Buying and selling -------------------------------------------------
func _buy(id: StringName) -> void:
	var item: ItemData = ItemDB.item(id)
	if item == null:
		return
	if _shop.buy({"id": id, "quantity": 1}, _buy_price(item)):
		UiSound.play(UiSound.SELECT)
		_toast.text = _bought_text(item)
	else:
		UiSound.play(UiSound.CANCEL)
		_toast.text = _error_text()
	_refresh()
	_focus_first()

## What the counter says after a sale: the item and the price, and the clerk's
## line under it when he has one. Two lines, so a comment wraps on its own
## instead of running on beside the item's name.
func _bought_text(item: ItemData) -> String:
	return _with_keeper("Bought the %s." % item.display_name, item.id, "buy_line")

func _sold_text(item: ItemData, price: int) -> String:
	return _with_keeper("Sold the %s for %s." % [item.display_name,
		Wallet.format(price, true)], item.id, "sell_line")

## The keeper's comment for this item, asked by the method that answers it. A
## shop with no keeper, or a keeper with no line for this item, says the plain
## sentence alone.
func _with_keeper(line: String, item_id: StringName, ask: String) -> String:
	if _keeper == null or not _keeper.has_method(ask):
		return line
	var said: String = String(_keeper.call(ask, item_id))
	return line if said.is_empty() else line + "\n" + said

func _sell(uid: int) -> void:
	var entry := Inventory.entry_by_uid(uid)
	if entry == null:
		return
	var price: int = _sell_price(entry.item)
	var name: String = entry.item.display_name
	if _shop.sell({"id": entry.item.id, "quantity": 1}, price):
		UiSound.play(UiSound.SELECT)
		_toast.text = _sold_text(entry.item, price)
	else:
		UiSound.play(UiSound.CANCEL)
		_toast.text = _error_text()
	_refresh()
	_focus_first()

## The money through the one place that writes it, so the HUD, the statement and
## this line never disagree. Charisma is asked here and nowhere else in the shop,
## so the list, the press and the wallet all quote the same price.
func _buy_price(item: ItemData) -> int:
	var base: int = item.value if item.value > 0 else FLOOR_PRICE_CENTS
	return Stats.buy_price(base)

func _sell_price(item: ItemData) -> int:
	return maxi(Stats.sell_price(maxi(_buy_price(item) / 2, 1)), 1)

func _error_text() -> String:
	match _shop.last_error:
		&"no_space":
			return "No room in the bag."
		&"cannot_afford":
			return "Not enough money."
		&"not_owned":
			return "You do not have that."
		&"unknown_item":
			return "The clerk does not have that."
	return "That did not work."

func _update_money() -> void:
	if _money != null:
		_money.text = Wallet.money_text()

# --- Input --------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
