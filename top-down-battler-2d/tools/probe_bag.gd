extends Node

## Checks the bag's outfit box and the removed SPLIT: the worn suit takes one
## cell, is saved as the outfit and not as an item, cannot be lifted, dropped,
## used, binned or removed, and the bag screen offers no split button. Also the
## shop path: a second outfit is bought and worn, and the suit it replaced goes
## back in the bag as an item he can wear again. Last, the MART counter itself: a
## row for the vacation outfit, the list scrolled to it, and the press that buys it.
##
## Run like the other probes: copy this file over tools_probe.gd, add it as the
## SysProbe autoload, and run Godot headless.

var _failed: int = 0

func _ready() -> void:
	await get_tree().process_frame
	Game.reset_run()
	await get_tree().process_frame
	await get_tree().process_frame
	_check_outfit()
	_check_save()
	_check_wearing()
	_check_file()
	_check_shop_outfit()
	_check_carried_save()
	_check_wear_back()
	_check_refusals()
	_check_screen()
	await _check_mart_counter()
	_check_no_duplicates()
	_check_near_full()
	_check_briefcase()
	print("PROBE bag: %d failed" % _failed)
	get_tree().quit()

func _want(label: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("PROBE bag: %-42s %s (want %s) %s" % [label, str(got), str(want), "ok" if ok else "FAILED"])

func _ok(label: String, ok: bool) -> void:
	if not ok:
		_failed += 1
	print("PROBE bag: %-42s %s" % [label, "ok" if ok else "FAILED"])

func _outfit_entry() -> InventoryEntry:
	for entry in Inventory.entries():
		if String(entry.item.id).begins_with(Inventory.OUTFIT_ID_PREFIX):
			return entry
	return null

func _entry_of(id: StringName) -> InventoryEntry:
	for entry in Inventory.entries():
		if entry.item.id == id:
			return entry
	return null

func _outfit_count() -> int:
	var count: int = 0
	for entry in Inventory.entries():
		if String(entry.item.id).begins_with(Inventory.OUTFIT_ID_PREFIX):
			count += 1
	return count

## The suit he starts in is in the bag, on one cell, and nothing can be put on it.
func _check_outfit() -> void:
	_want("a new run has the suit and nothing else", Inventory.entries().size(), 1)
	var entry: InventoryEntry = _outfit_entry()
	_ok("the entry is the worn outfit", entry != null)
	if entry == null:
		return
	_ok("it takes one cell", entry.size() == Vector2i.ONE)
	_want("it is named after the outfit", entry.item.display_name, "Regular Suit")
	_ok("it is a key item", entry.item.key_item)
	_ok("the bag draws it as a box", bool(entry.item.custom_data.get("box", false)))
	_ok("it sits inside the grid", Inventory.in_bounds(entry.origin, entry.size()))
	_want("no item can be put on it", Inventory.can_place(
		ItemDB.item(&"lukewarm_coffee"), entry.origin), false)

## The suit is saved as `outfit`, so a save carries no copy of it and a load
## rebuilds exactly one box.
func _check_save() -> void:
	Inventory.add_item(ItemDB.item(&"lukewarm_coffee"), 2)
	var saved: Dictionary = Inventory.save_data()
	var copies: int = 0
	for raw in (saved["entries"] as Array):
		if String((raw as Dictionary)["id"]).begins_with(Inventory.OUTFIT_ID_PREFIX):
			copies += 1
	_want("the suit is not saved as an item", copies, 0)
	Inventory.load_data(saved)
	_want("a load makes one box", _outfit_count(), 1)
	_want("a load keeps the coffee", Inventory.count_item(&"lukewarm_coffee"), 2)

## Wearing the suit he already wears replaces the box instead of adding a second.
func _check_wearing() -> void:
	var before: int = Inventory.entries().size()
	Inventory.wear_outfit(Inventory.DEFAULT_OUTFIT)
	_want("wearing it again keeps one box", _outfit_count(), 1)
	_want("and adds nothing to the bag", Inventory.entries().size(), before)
	_want("wearing an outfit the game does not have", Inventory.wear_outfit(&"nope"), false)

## The whole save path, not just save_data(): a saved file brings the box back,
## and buying something leaves it in place.
func _check_file() -> void:
	SaveSystem.save_game()
	Inventory.clear()
	SaveSystem.load_game()
	_want("a saved file brings the suit back", _outfit_count(), 1)
	Inventory.add_item(ItemDB.item(&"lukewarm_coffee"), 1)
	_want("a bought item joins the suit", _outfit_count(), 1)
	_want("and the suit still takes one cell", _outfit_entry().size(), Vector2i.ONE)

## The shop path: the MART's stock lists a second outfit, buying it puts a box of
## its own in the bag, and wearing it swaps the box he had for the new one.
func _check_shop_outfit() -> void:
	var clerk = preload("res://scripts/world/shopkeeper.gd").new()
	_ok("the MART's stock lists the evening suit", clerk.stock.has(&"evening_suit"))
	clerk.free()

	var item: ItemData = ItemDB.item(&"evening_suit")
	_ok("the evening suit is an item the shop can sell", item != null)
	if item == null:
		return
	_want("it is one cell", item.size(), Vector2i.ONE)
	_ok("it is a key item", item.key_item)
	_ok("it is usable, so the bag offers USE", item.usable)
	_want("it names the outfit it puts on", String(item.custom_data.get("outfit", "")), "evening_suit")

	var old_box: InventoryEntry = _outfit_entry()
	# Bought through the shop helper, so the money and the bag move together as
	# they do at the MART counter.
	Wallet.add(20000, &"probe")
	var counter = preload("res://scripts/economy/shop.gd").new()
	_ok("the counter sells it", counter.buy({"id": &"evening_suit", "quantity": 1}, 9000))
	var bought: InventoryEntry = null
	for entry in Inventory.entries():
		if entry.item.id == &"evening_suit":
			bought = entry
	_ok("a bought outfit sits in the bag as its own item", bought != null)
	if bought == null:
		return
	_want("the bought item takes one cell", bought.size(), Vector2i.ONE)

	_want("using it works", Inventory.use_entry(bought), true)
	_want("wearing it changes the outfit", String(Inventory.outfit), "evening_suit")
	_want("one box is left in the bag", _outfit_count(), 1)
	var new_box: InventoryEntry = _outfit_entry()
	_ok("the box is the new outfit", new_box != null and new_box.item.display_name == "Evening Suit")
	_ok("and a different colour", new_box != null and old_box != null
			and new_box.item.tint != old_box.item.tint)
	_want("the bought item is gone", Inventory.count_item(&"evening_suit"), 0)
	_want("the outfit is named on the page", Inventory.outfit_name(), "Evening Suit")
	# The suit he took off does not vanish: it is in the bag as an item he owns.
	_want("the suit he took off joins the bag", Inventory.count_item(&"regular_suit"), 1)
	var taken_off: InventoryEntry = _entry_of(&"regular_suit")
	_ok("it can be put on again", taken_off != null and taken_off.item.usable)
	_want("it names its outfit", String(taken_off.item.custom_data.get("outfit", ""))
			if taken_off != null else "", "regular_suit")
	_ok("it is not drawn as the box", taken_off != null
			and not bool(taken_off.item.custom_data.get("box", false)))
	_ok("the bag holds one box and the old suit", _outfit_count() == 1
			and _entry_of(&"regular_suit") != null)

## A suit he took off is an item like any other: a save carries it and a load puts
## it back in the bag with the box he wears.
func _check_carried_save() -> void:
	SaveSystem.save_game()
	Inventory.clear()
	SaveSystem.load_game()
	_want("a load keeps the suit he took off", Inventory.count_item(&"regular_suit"), 1)
	_want("and one box", _outfit_count(), 1)
	_want("and he still wears the evening suit", Inventory.outfit_name(), "Evening Suit")

## Wearing the regular suit again swaps back from the bag, so the table works both
## ways and a suit he took off is one he can put back on.
func _check_wear_back() -> void:
	var suit: InventoryEntry = _entry_of(&"regular_suit")
	_ok("the old suit can be worn from the bag", suit != null and Inventory.use_entry(suit))
	_want("wearing the regular suit again", Inventory.outfit_name(), "Regular Suit")
	_want("one box again", _outfit_count(), 1)
	_ok("the box names the regular suit", _outfit_entry().item.display_name == "Regular Suit")
	_want("the evening suit joins the bag", Inventory.count_item(&"evening_suit"), 1)
	_ok("and the box still takes one cell", _outfit_entry().size() == Vector2i.ONE)

## Nothing in the bag can move, spend, bin or drop the suit.
func _check_refusals() -> void:
	var entry: InventoryEntry = _outfit_entry()
	if entry == null:
		_ok("there is a suit to refuse", false)
		return
	_ok("the suit cannot be lifted", not Inventory.take_entry(entry))
	_want("the suit cannot be binned", Inventory.discard_entry(entry), 0)
	_want("the suit cannot be removed", Inventory.remove_item(entry.item, 1), 0)
	_want("the suit cannot be used", Inventory.use_entry(entry), false)
	_ok("the suit cannot be put down", not bool(Inventory.drop_entry(
		entry, Vector2i(0, 0))["ok"]))
	_ok("the suit stays in the bag", Inventory.entries().has(entry))
	# The bag screen hides DROP and DISCARD for a key item, so a suit he owns but
	# is not wearing cannot be lost from the bag either.
	var carried: InventoryEntry = _entry_of(&"evening_suit")
	_ok("a suit he is not wearing is a key item", carried != null and carried.item.key_item)

## The bag screen: no SPLIT button, and the suit reaches the grid like any entry.
## Wearing a suit straight through the API, not through USE, still leaves at most
## one copy of each suit: one box for the suit he wears and one item for the other.
func _check_no_duplicates() -> void:
	Inventory.clear()
	Inventory.wear_outfit(Inventory.DEFAULT_OUTFIT)
	# The bag builds a suit from its item file, so the spare copy is made the same
	# way rather than looked up in the item table.
	Inventory.add_item(Inventory._outfit_item(Inventory.DEFAULT_OUTFIT, false), 1)
	_want("a spare copy of the suit he wears", Inventory.count_item(&"regular_suit"), 1)
	Inventory.wear_outfit(Inventory.DEFAULT_OUTFIT)
	_want("wearing it takes the spare copy out", Inventory.count_item(&"regular_suit"), 0)
	_want("and leaves one box", _outfit_count(), 1)

	Inventory.add_item(Inventory._outfit_item(Inventory.DEFAULT_OUTFIT, false), 1)
	Inventory.wear_outfit(&"evening_suit")
	_want("the suit he took off keeps one copy", Inventory.count_item(&"regular_suit"), 1)
	_want("one box after the swap", _outfit_count(), 1)
	_want("he wears the evening suit", Inventory.outfit_name(), "Evening Suit")
	_want("and the evening suit is not also in the bag",
			Inventory.count_item(&"evening_suit"), 0)

## A one-cell item that is not in the item table, to fill the grid for a test. Any
## item can be put in a bag, so a filler needs no .tres and no shop.
func _filler(index: int) -> ItemData:
	var item := ItemData.new()
	item.id = StringName("probe_filler_%d" % index)
	item.display_name = "Filler"
	item.grid_size = Vector2i.ONE
	item.max_stack = 1
	return item

## Near the brim: with one free cell, a bought outfit is worn and both the new box
## and the suit he took off still reach the bag. Then a bag with no free cell at all
## refuses a swap instead of losing a suit.
func _check_near_full() -> void:
	# The box alone, then fillers: the box plus one free cell and nothing else.
	Inventory.clear()
	Inventory.wear_outfit(Inventory.DEFAULT_OUTFIT)
	Inventory.clear()
	_want("the bag starts with the box alone", Inventory.entries().size(), 1)
	for index in range(Inventory.columns * Inventory.rows - 2):
		Inventory.add_item(_filler(index), 1)
	_want("the bag is full but for one cell",
			Inventory.entries().size(), Inventory.columns * Inventory.rows - 1)

	Wallet.add(20000, &"probe")
	var counter = preload("res://scripts/economy/shop.gd").new()
	_ok("the last cell buys the evening suit",
			counter.buy({"id": &"evening_suit", "quantity": 1}, 9000))
	_want("and the bag is full", Inventory.entries().size(),
			Inventory.columns * Inventory.rows)

	var bought: InventoryEntry = _entry_of(&"evening_suit")
	_ok("the bought suit is worn from a full bag", bought != null and Inventory.use_entry(bought))
	_want("the box has a cell", _outfit_count(), 1)
	_ok("the box is the evening suit", _outfit_entry() != null
			and _outfit_entry().item.display_name == "Evening Suit")
	_ok("the box sits inside the grid", _outfit_entry() != null
			and Inventory.in_bounds(_outfit_entry().origin, _outfit_entry().size()))
	_want("the suit he took off reached the bag", Inventory.count_item(&"regular_suit"), 1)
	_want("the bought item is gone", Inventory.count_item(&"evening_suit"), 0)
	_want("every cell is used", Inventory.entries().size(),
			Inventory.columns * Inventory.rows)
	_ok("and the bag says he put it on", String(Inventory.last_message).contains("put on"))

	# A full bag with no spare suit in it: the swap is refused, and nothing is lost.
	Inventory.clear()
	Inventory.wear_outfit(Inventory.DEFAULT_OUTFIT)
	Inventory.clear()
	_want("the bag starts with the box alone again", Inventory.entries().size(), 1)
	for index in range(Inventory.columns * Inventory.rows - 1):
		Inventory.add_item(_filler(index), 1)
	_want("the bag is full again", Inventory.entries().size(),
			Inventory.columns * Inventory.rows)
	_want("wearing a suit with no cell for it", Inventory.wear_outfit(&"evening_suit"), false)
	_want("he keeps the suit he has", Inventory.outfit_name(), "Regular Suit")
	_want("the box does not move", _outfit_count(), 1)
	_ok("the bag holds what it held", Inventory.entries().size()
			== Inventory.columns * Inventory.rows)
	_ok("and says why", String(Inventory.last_message).contains("No room"))

## THE BIGGER BRIEFCASE: the MART sells it, and using it grows the bag by the
## size the item's own file carries.
func _check_briefcase() -> void:
	var clerk = preload("res://scripts/world/shopkeeper.gd").new()
	_ok("the MART's stock lists the bigger briefcase", clerk.stock.has(&"bigger_briefcase"))
	clerk.free()

	var item: ItemData = ItemDB.item(&"bigger_briefcase")
	var grow: Variant = item.custom_data.get("expand") if item != null else null
	_ok("the briefcase is an item that names the room it adds",
			grow is Array and (grow as Array).size() >= 2)
	if not (grow is Array and (grow as Array).size() >= 2):
		return

	Inventory.clear()
	Inventory.add_item(item, 1)
	var entry: InventoryEntry = _entry_of(&"bigger_briefcase")
	_ok("the briefcase sits in the bag", entry != null)
	if entry == null:
		return
	var before: Vector2i = Vector2i(Inventory.columns, Inventory.rows)
	_ok("USE grows the bag", Inventory.use_entry(entry))
	print("PROBE bag: the bag was %s, the briefcase made it %s" % [
		str(before), str(Vector2i(Inventory.columns, Inventory.rows))])
	_want("the bag is wider", Inventory.columns, before.x + int((grow as Array)[0]))
	_want("the bag is taller", Inventory.rows, before.y + int((grow as Array)[1]))
	_want("the briefcase is used up", Inventory.count_item(&"bigger_briefcase"), 0)

## THE MART COUNTER, as a player meets it: the clerk's own stock on the counter
## screen, a row for the vacation outfit, a list longer than its window that
## scrolls to the focused row, and the press that buys that suit.
func _check_mart_counter() -> void:
	var clerk = preload("res://scripts/world/shopkeeper.gd").new()
	var screen: Control = preload("res://scripts/ui/shop_screen.gd").new()
	add_child(screen)
	screen.open_buy(clerk.shop_name, clerk.stock)
	# The counter lays out and takes the focus it gives its first row.
	await get_tree().process_frame
	await get_tree().process_frame
	var names: Array[String] = []
	for button in screen._buttons:
		names.append(String(button.text))
	_want("the counter lists every item the MART sells", names.size(), clerk.stock.size())
	_ok("the counter has a row for the vacation outfit", names.has("Vacation Outfit"))
	_ok("the counter has a row for the sledgehammer", names.has("Sledgehammer"))
	clerk.free()

	var row: Button = null
	for button in screen._buttons:
		if String(button.text) == "Vacation Outfit":
			row = button
	if row == null:
		screen.close()
		screen.queue_free()
		return

	Inventory.clear()
	Wallet.set_balance(50000, &"probe")
	# The shelf is longer than the counter's window, so the list has to scroll,
	# and the row that takes the focus has to come fully into view: no row can sit
	# below a scroll where the player may not find it.
	var bar: VScrollBar = screen._scroll.get_v_scroll_bar()
	row.grab_focus()
	await get_tree().process_frame
	await get_tree().process_frame
	var row_rect: Rect2 = row.get_global_rect()
	var view_rect: Rect2 = screen._scroll.get_global_rect()
	print("PROBE bag: counter window %.0f px, list %.0f px, scroll %.0f, outfit row %.0f..%.0f in view %.0f..%.0f" % [
		bar.page, bar.max_value, bar.value, row_rect.position.y, row_rect.end.y,
		view_rect.position.y, view_rect.end.y])
	_ok("the counter scrolls a list longer than its window", bar.max_value > bar.page)
	_ok("the counter follows the focus to the last rows", bar.value > 0.0
			and row_rect.position.y >= view_rect.position.y - 0.5
			and row_rect.end.y <= view_rect.end.y + 0.5)

	row.pressed.emit()
	_want("the press buys the vacation outfit",
			Inventory.count_item(&"vacation_outfit"), 1)
	_ok("and the money went down", Wallet.get_balance() < 50000)
	var bought: InventoryEntry = _entry_of(&"vacation_outfit")
	_ok("USE puts it on", bought != null and Inventory.use_entry(bought))
	_want("he wears the vacation outfit", Inventory.outfit_name(), "Vacation Outfit")
	screen.close()
	screen.queue_free()

func _check_screen() -> void:
	var screen = preload("res://scripts/ui/inventory_screen.gd").new()
	add_child(screen)
	screen.open()
	var labels: Array[String] = []
	for button in screen._footer_buttons:
		labels.append(String(button.text))
	_ok("the bag has no SPLIT button", not labels.has("SPLIT"))
	_ok("the footer keeps TIDY, UNDO, USE, DROP and BACK",
		labels == ["TIDY", "UNDO", "USE", "DROP", "BACK"])
	_want("the grid draws every entry", screen._grid.entries.size(),
		Inventory.entries().size())
	_ok("the suit has no SPLIT hint", not String(screen._detail_hint.text).contains("SPLIT"))
	screen.close()
	screen.queue_free()
