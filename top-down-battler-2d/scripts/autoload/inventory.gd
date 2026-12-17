extends Node

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const ItemData := preload("res://scripts/items/item_data.gd")
const InventoryEntry := preload("res://scripts/items/inventory_entry.gd")

## Inventory — the bag: a grid of cells that items occupy, plus the one outfit the
## hero is wearing and the one weapon he is holding.
##
## WHY A GRID: this is a Resident Evil bag, not a list. A coffee takes one cell,
## a laptop bag takes four, and deciding what to leave behind is the point. So an
## entry is never just an item id and a count — it is an item, a count, a corner
## and a footprint, and every question the bag screen asks ("does this fit here?",
## "what is under the cursor?") is answered by the cells those entries cover.
##
## THE SCREEN IS A VIEW, NEVER THE TRUTH: scripts/ui/inventory_screen.gd draws
## entries and asks this node to move them. Nothing may change `_entries` from
## outside, so a dropped drag, a cancelled move or a full bag can never leave the
## model disagreeing with what is on screen.
##
## SAVING: positions, quantities, the outfit, the held weapon and the grid size
## save through SaveSystem (save_key "inventory"). Items are stored by id, so editing a
## .tres updates every save that holds it, and a save naming an item that no
## longer exists loses that one entry instead of failing to load.
##
## Autoloaded as `Inventory`, after `ItemDB` (ids are resolved at load) and after
## `Game` (it clears on run_reset).

signal item_added(item_id: StringName, quantity: int)
signal item_removed(item_id: StringName, quantity: int)
signal inventory_changed
signal item_used(item_id: StringName, effect_kind: int)
signal capacity_changed(columns: int, rows: int)

const DEFAULT_COLUMNS: int = 8
const DEFAULT_ROWS: int = 6
## The largest bag a capacity upgrade can reach. Clamped so a bad save cannot ask
## for a million cells.
const MAX_COLUMNS: int = 16
const MAX_ROWS: int = 12
## What find_free_space() returns when there is nowhere to put something. A real
## cell is never negative, so this cannot be mistaken for a position.
const NO_CELL: Vector2i = Vector2i(-1, -1)

## Which items work only in a standoff (the water balloon, the smoke bomb).
const STANDOFF_ITEMS := preload("res://scripts/social/standoff_items.gd")

var columns: int = DEFAULT_COLUMNS
var rows: int = DEFAULT_ROWS

## The last thing that could not happen, in the words the bag shows the player
## ("No room for the Stapler."). Empty when the last action worked, so a screen
## can show it and then clear it instead of guessing from a bare false.
var last_message: String = ""

var _entries: Array[InventoryEntry] = []
var _next_uid: int = 1
## Where everything was before the last tidy(), so the player can change their
## mind. Empty when there is nothing to undo.
var _undo_positions: Array[Dictionary] = []

func _ready() -> void:
	var game: Node = get_node_or_null("/root/Game")
	if game != null:
		game.run_reset.connect(_reset)
	# The suit is in the bag from the first frame, not only after a new run: a
	# scene opened straight from the title shows the bag he actually carries.
	_place_outfit()

# --- Reading ------------------------------------------------------------
## A copy of the list, so a caller iterating it cannot be surprised by a change
## made from a signal it woke up. The entries themselves are shared: they are the
## live objects the screen draws.
func entries() -> Array[InventoryEntry]:
	return _entries.duplicate()

func entry_at(cell: Vector2i) -> InventoryEntry:
	for entry in _entries:
		if entry.covers(cell):
			return entry
	return null

func entry_by_uid(uid: int) -> InventoryEntry:
	for entry in _entries:
		if entry.uid == uid:
			return entry
	return null

func in_bounds(origin: Vector2i, span: Vector2i) -> bool:
	return origin.x >= 0 and origin.y >= 0 \
		and origin.x + span.x <= columns and origin.y + span.y <= rows

func count_item(item_id: StringName) -> int:
	var total: int = 0
	for entry in _entries:
		if entry.item.id == item_id:
			total += entry.quantity
	return total

func has_item(item: Variant, quantity: int = 1) -> bool:
	var item_id: StringName = _item_id(item)
	return item_id != &"" and count_item(item_id) >= quantity

func is_empty() -> bool:
	return _entries.is_empty()

## Entries whose item can be used, for the battle bag list. A weapon is held from
## the bag, not eaten in a fight, so it is left out of the battle's list.
func usable_entries() -> Array[InventoryEntry]:
	var out: Array[InventoryEntry] = []
	for entry in _entries:
		if entry.item.usable and not _is_weapon_item(entry.item):
			out.append(entry)
	return out

## Entries the town standoff's USE ITEM list offers: the usable items plus the
## ones that only work in a standoff. The battle bag stays on usable_entries(),
## so a smoke bomb is never offered as a move in a fight, and the bag screen has
## no USE for these either: they are spent in the standoff or not at all.
func standoff_entries() -> Array[InventoryEntry]:
	var out: Array[InventoryEntry] = []
	for entry in _entries:
		if entry.item == null or _is_weapon_item(entry.item):
			continue
		if entry.item.usable or STANDOFF_ITEMS.is_standoff_item(entry.item):
			out.append(entry)
	return out

## Cells taken by everything except `ignore_uid`, as cell -> true. Built fresh
## for each question: caching it would mean every move, add and remove has to
## remember to update it, and a stale cache is an item that cannot be picked up.
func _occupied(ignore_uid: int = 0) -> Dictionary:
	var taken: Dictionary = {}
	for entry in _entries:
		if entry.uid == ignore_uid:
			continue
		for cell in entry.cells():
			taken[cell] = true
	return taken

## True when the footprint fits fully inside the grid and touches nothing else.
## `ignore_uid` is the entry being dragged, which must not collide with itself.
func can_place(item: ItemData, origin: Vector2i, ignore_uid: int = 0) -> bool:
	if item == null:
		return false
	var span: Vector2i = item.size()
	if not in_bounds(origin, span):
		return false
	var taken: Dictionary = _occupied(ignore_uid)
	for y in span.y:
		for x in span.x:
			if taken.has(origin + Vector2i(x, y)):
				return false
	return true

## The first free corner for this item, scanning top-left to bottom-right, or
## NO_CELL.
func find_free_space(item: ItemData, ignore_uid: int = 0) -> Vector2i:
	if item == null:
		return NO_CELL
	return _first_free(item.size(), _occupied(ignore_uid))

func _first_free(span: Vector2i, taken: Dictionary) -> Vector2i:
	if span.x > columns or span.y > rows:
		return NO_CELL
	for y in rows - span.y + 1:
		for x in columns - span.x + 1:
			var origin := Vector2i(x, y)
			var clear: bool = true
			for dy in span.y:
				for dx in span.x:
					if taken.has(origin + Vector2i(dx, dy)):
						clear = false
						break
				if not clear:
					break
			if clear:
				return origin
	return NO_CELL

func _mark(origin: Vector2i, span: Vector2i, taken: Dictionary) -> void:
	for y in span.y:
		for x in span.x:
			taken[origin + Vector2i(x, y)] = true

## Whether `quantity` of this item could be added right now, without adding it.
## Existing stacks count first, then whole new stacks, exactly as add_item fills
## them, so this cannot promise room that add_item then fails to use.
func can_fit(item: ItemData, quantity: int = 1) -> bool:
	if item == null:
		return false
	if quantity <= 0:
		return true
	return _room_for(item, quantity) == 0

## How many of `quantity` would be left over — 0 when they all fit.
func _room_for(item: ItemData, quantity: int) -> int:
	var left: int = quantity
	if item.is_stackable():
		for entry in _entries:
			if left <= 0:
				break
			if entry.item.id != item.id or entry.quantity >= item.max_stack:
				continue
			left -= mini(item.max_stack - entry.quantity, left)
	var taken: Dictionary = _occupied()
	var span: Vector2i = item.size()
	while left > 0:
		var cell: Vector2i = _first_free(span, taken)
		if cell == NO_CELL:
			break
		_mark(cell, span, taken)
		# Only as many as this stack could hold: a stack of up to 99 does not
		# absorb one lonely item and call the rest of the space spare.
		left -= mini(maxi(item.max_stack, 1), left)
	return left

# --- Adding and removing ------------------------------------------------
## Add up to `quantity`, filling matching stacks before opening new ones.
## RETURNS HOW MANY DID NOT FIT: 0 means everything went in, which is the success
## case and the reason this is not a bool — a caller that gets 3 back can tell the
## player what is still on the floor instead of losing it silently.
func add_item(item: ItemData, quantity: int = 1) -> int:
	last_message = ""
	if item == null or quantity <= 0:
		return maxi(quantity, 0)
	var left: int = quantity
	var added: int = 0
	if item.is_stackable():
		for entry in _entries:
			if left <= 0:
				break
			if entry.item.id != item.id or entry.quantity >= item.max_stack:
				continue
			var moved: int = mini(item.max_stack - entry.quantity, left)
			entry.quantity += moved
			left -= moved
			added += moved
	while left > 0:
		var cell: Vector2i = find_free_space(item)
		if cell == NO_CELL:
			break
		var take: int = mini(maxi(item.max_stack, 1), left)
		_create(item, take, cell)
		left -= take
		added += take
	if added > 0:
		item_added.emit(item.id, added)
		_changed()
	if left > 0:
		last_message = "No room for the %s." % item.display_name
	return left

## Remove up to `quantity`, newest entries first (the thing just picked up is the
## thing meant). Returns how many were actually removed, so a caller can refuse to
## pay for something the player only half had.
func remove_item(item: Variant, quantity: int = 1) -> int:
	last_message = ""
	var item_id: StringName = _item_id(item)
	if item_id == &"" or quantity <= 0:
		return 0
	var removed: int = 0
	for index in range(_entries.size() - 1, -1, -1):
		if removed >= quantity:
			break
		var entry: InventoryEntry = _entries[index]
		if entry.item.id != item_id or _is_outfit(entry):
			continue
		var take: int = mini(entry.quantity, quantity - removed)
		entry.quantity -= take
		removed += take
		if entry.quantity <= 0:
			_entries.remove_at(index)
	if removed > 0:
		item_removed.emit(item_id, removed)
		_changed()
	return removed

## Remove one entry outright: dropping a stack on the floor, or discarding it.
## Returns the quantity that left the bag, so the caller knows how much to put in
## the world or in the bin.
func discard_entry(entry: InventoryEntry) -> int:
	last_message = ""
	if entry == null or not _entries.has(entry) or _is_outfit(entry):
		return 0
	var quantity: int = entry.quantity
	_entries.erase(entry)
	item_removed.emit(entry.item.id, quantity)
	_changed()
	return quantity

## Empty the bag down to the suit he is wearing: the outfit is his, not the
## bag's, so emptying cannot leave him with nothing on the board.
func clear() -> void:
	last_message = ""
	if _entries.is_empty():
		return
	_entries.clear()
	_undo_positions.clear()
	_place_outfit()
	_changed()

func _create(item: ItemData, quantity: int, origin: Vector2i) -> InventoryEntry:
	var entry := InventoryEntry.new(item, quantity, origin)
	entry.uid = _next_uid
	_next_uid += 1
	_entries.append(entry)
	return entry

## Reduce one entry by `amount`, removing it when it runs out.
func _consume(entry: InventoryEntry, amount: int) -> void:
	if entry == null or amount <= 0:
		return
	entry.quantity -= amount
	if entry.quantity <= 0:
		_entries.erase(entry)

# --- Moving things around -----------------------------------------------
## Lift an entry out of the grid and keep the object: the screen draws it under
## the cursor. Nothing else can take its cells while it is out.
func take_entry(entry: InventoryEntry) -> bool:
	if entry == null or not _entries.has(entry) or _is_outfit(entry):
		return false
	_entries.erase(entry)
	_changed()
	return true

## Put a carried entry (or any entry) down at `origin`.
##
## DROPPING ON THE SAME ITEM MERGES STACKS: up to that item's max_stack goes into
## the stack already there and whatever is left stays in hand, which is what
## "extra stays in hand" means for the screen's ghost preview.
## Returns {"ok": bool, "merged": int}.
func drop_entry(entry: InventoryEntry, origin: Vector2i) -> Dictionary:
	if entry == null or entry.item == null or _is_outfit(entry):
		return {"ok": false, "merged": 0}
	var target := stack_target(entry.item, origin, entry.uid)
	if target != null:
		var moved: int = merge_entries(target, entry)
		if moved > 0:
			return {"ok": true, "merged": moved}
	if not can_place(entry.item, origin, entry.uid):
		return {"ok": false, "merged": 0}
	entry.origin = origin
	if not _entries.has(entry):
		_entries.append(entry)
	_changed()
	return {"ok": true, "merged": 0}

## The stack under this footprint that the carried item could join, or null.
## Only the same item, only while that stack has room left.
func stack_target(item: ItemData, origin: Vector2i, ignore_uid: int = 0) -> InventoryEntry:
	if item == null or not item.is_stackable():
		return null
	var span: Vector2i = item.size()
	for y in span.y:
		for x in span.x:
			var other := entry_at(origin + Vector2i(x, y))
			if other == null or other.uid == ignore_uid:
				continue
			if other.item.id == item.id and other.quantity < item.max_stack:
				return other
	return null

## Pour `source` into `target`. Returns how many moved; the source is removed when
## it empties and keeps the remainder otherwise.
func merge_entries(target: InventoryEntry, source: InventoryEntry) -> int:
	if target == null or source == null or target == source:
		return 0
	if not target.item.is_stackable() or target.item.id != source.item.id:
		return 0
	var moved: int = mini(target.item.max_stack - target.quantity, source.quantity)
	if moved <= 0:
		return 0
	target.quantity += moved
	source.quantity -= moved
	if source.quantity <= 0:
		_entries.erase(source)
	_changed()
	return moved

# --- Using and combining ------------------------------------------------
## Run the item's effect and use up one of it.
##
## `target` is the fighter using it: battle passes its own fighter so a potion
## heals the person who drank it, while the bag passes nothing and the effect
## picks the hero. That one parameter is the whole battle hook.
func use_entry(entry: InventoryEntry, target: Dictionary = {}) -> bool:
	last_message = ""
	if entry == null or entry.item == null:
		return false
	var item: ItemData = entry.item
	if not item.usable:
		last_message = "The %s is not something you can use." % item.display_name
		return false
	# An outfit is worn, not used up: the bought item becomes the box in the grid
	# and the box for the outfit he had leaves. `outfit` in custom_data names it,
	# so a shop can sell an outfit without a line of code in here.
	var wear: Variant = item.custom_data.get("outfit")
	if wear is String or wear is StringName:
		var wear_id := StringName(str(wear))
		if not _is_outfit_id(wear_id):
			last_message = "That outfit is not in this build."
			return false
		# Out of the bag first, so its cell is free for the suit coming off. If the
		# bag still refuses the swap, the item goes back where it was.
		_consume(entry, 1)
		if not wear_outfit(wear_id):
			var why: String = last_message
			add_item(item, 1)
			last_message = why
			return false
		if last_message == "":
			last_message = "You put on the %s." % item.display_name
		item_used.emit(item.id, 0)
		_changed()
		return true
	# A weapon is held, not used up: USE takes it out of the grid and puts it in
	# his hands, and the weapon he was holding goes back in the bag.
	if _weapon_data(item.id) != null:
		if item.id == held_weapon:
			last_message = "You are already holding the %s." % item.display_name
			return false
		if not hold_weapon(item.id):
			return false
		last_message = "You grip the %s. Attack +%d." % [item.display_name, weapon_attack_bonus()]
		item_used.emit(item.id, 0)
		return true
	var line: String = ""
	if item.effect != null:
		line = item.effect.apply(target)
	# A bag upgrade is an effect on the bag itself, not on the player, so it is
	# data on the item rather than an effect kind.
	var expand: Variant = item.custom_data.get("expand")
	if expand is Array and (expand as Array).size() >= 2:
		expand_to(columns + int(expand[0]), rows + int(expand[1]))
		line = "The bag is roomier. Somewhere, a spine complains."
	if line == "":
		line = "You use the %s. Nothing obvious happens." % item.display_name
	last_message = line
	var effect_kind: int = int(item.effect.kind) if item.effect != null else 0
	_consume(entry, 1)
	item_used.emit(item.id, effect_kind)
	_changed()
	return true

## Combine one each of two entries through the recipe table.
##
## The whole thing runs on a snapshot: both items leave the grid before the result
## is placed, so a result that does not fit puts everything back exactly where it
## was. Entries are re-created by that restore, which is why the bag re-reads
## entries() after a failed combine instead of holding on to them.
func combine(first: InventoryEntry, second: InventoryEntry) -> bool:
	last_message = ""
	if first == null or second == null or first == second:
		return false
	var recipe := ItemDB.recipe_for(first.item, second.item)
	if recipe == null:
		last_message = "Those two do not go together."
		return false
	var result: ItemData = ItemDB.item(recipe.result)
	if result == null:
		last_message = "Whatever that makes is not in this game."
		return false
	var snapshot: Dictionary = save_data()
	_consume(first, 1)
	_consume(second, 1)
	if add_item(result, maxi(recipe.result_quantity, 1)) > 0:
		load_data(snapshot)
		last_message = "No room for the %s." % result.display_name
		return false
	last_message = recipe.flavor if recipe.flavor != "" else "Made a %s." % result.display_name
	_changed()
	return true

# --- Tidying ------------------------------------------------------------
## Repack everything, biggest first, into the first space that fits.
##
## Greedy first-fit-decreasing: not optimal, but it is the packing a person does
## by hand ("big things first, fill the holes") and it never fails on a bag that
## already has everything in it, because the sort starts from an empty grid.
func tidy() -> bool:
	last_message = ""
	if _entries.is_empty():
		return false
	_undo_positions.clear()
	for entry in _entries:
		_undo_positions.append({
			"uid": entry.uid,
			"x": entry.origin.x,
			"y": entry.origin.y,
		})
	var ordered: Array[InventoryEntry] = _entries.duplicate()
	ordered.sort_custom(_packing_order)
	var taken: Dictionary = {}
	for entry in ordered:
		if not _pack_into(entry, taken):
			# Cannot happen with the same items that were already in the bag, but
			# if it ever does the bag must not be left half-moved.
			_restore_positions()
			_undo_positions.clear()
			last_message = "That does not fit together."
			return false
	_changed()
	return true

func _packing_order(a: InventoryEntry, b: InventoryEntry) -> bool:
	var area_a: int = a.size().x * a.size().y
	var area_b: int = b.size().x * b.size().y
	if area_a != area_b:
		return area_a > area_b
	if a.size().y != b.size().y:
		return a.size().y > b.size().y
	return String(a.item.id) < String(b.item.id)

## Place one entry into the first free spot for `taken`. Returns false only when
## it does not fit at all.
func _pack_into(entry: InventoryEntry, taken: Dictionary) -> bool:
	var span: Vector2i = entry.item.size()
	var cell: Vector2i = _first_free(span, taken)
	if cell == NO_CELL:
		return false
	entry.origin = cell
	_mark(cell, span, taken)
	return true

func can_undo_tidy() -> bool:
	return not _undo_positions.is_empty()

## Put everything back where tidy() found it.
func undo_tidy() -> bool:
	if _undo_positions.is_empty():
		return false
	_restore_positions()
	_undo_positions.clear()
	_changed()
	return true

func _restore_positions() -> void:
	for saved in _undo_positions:
		var entry := entry_by_uid(int(saved["uid"]))
		if entry == null:
			continue
		entry.origin = Vector2i(int(saved["x"]), int(saved["y"]))

# --- Capacity -----------------------------------------------------------
## Grow the bag. Only ever larger: shrinking could strand an item outside the
## grid, and nothing in the game asks for a smaller bag. Items are untouched.
func expand_to(new_columns: int, new_rows: int) -> bool:
	var width: int = clampi(new_columns, columns, MAX_COLUMNS)
	var height: int = clampi(new_rows, rows, MAX_ROWS)
	if width == columns and height == rows:
		last_message = "The bag is already that big."
		return false
	columns = width
	rows = height
	capacity_changed.emit(columns, rows)
	_changed()
	return true

# --- Outfit -------------------------------------------------------------
## THE ITEM FILE IS THE WHOLE OUTFIT: resources/items/<id>.tres carries the name,
## the note, the colour and the glyph. The shop lists that file, the bag draws its
## box from it and a save rebuilds it from the item table, so there is one place to
## edit and nothing that can drift. An outfit is an item whose `custom_data` names
## the outfit it puts on, which is why this needs no list of its own.
const OUTFIT_KEY: String = "outfit"
const DEFAULT_OUTFIT: StringName = &"regular_suit"
## The prefix of the worn outfit's id in the bag. It marks the suit's box apart
## from a bought outfit item, which carries the outfit's own id until it is worn.
const OUTFIT_ID_PREFIX: String = "outfit:"

## What the hero is wearing. The hero's own sprite reads it for its art, and the bag
## card, the status page and the box in the bag read it for their words.
var outfit: StringName = DEFAULT_OUTFIT

## The item an outfit is made of, or null for an id this build does not have or
## for an item that is not an outfit. The key's value must be the item's own id,
## so the file that names an outfit is the one that gets put on. Every writer —
## load_data, _reset and wear_outfit — refuses a bad id, so `outfit` is always one
## that answers here.
func _outfit_data(id: StringName) -> ItemData:
	var item: ItemData = ItemDB.item(id)
	if item == null or str(item.custom_data.get(OUTFIT_KEY, "")) != String(id):
		return null
	return item

func _is_outfit_id(id: StringName) -> bool:
	return _outfit_data(id) != null

func _outfit_name(id: StringName) -> String:
	var item := _outfit_data(id)
	return item.display_name if item != null else String(id)

func outfit_name() -> String:
	return _outfit_name(outfit)

func outfit_note() -> String:
	var item := _outfit_data(outfit)
	return item.description if item != null else ""

## WHERE A SUIT KEEPS ITS DRAWINGS: a folder under its own id, with one file per
## picture — stand, side, front, back, portrait, battle_back, battle_back_damage.
## The id finds the art, so a new suit is its pictures and an item file with no
## line of code. A picture it does not have answers nothing, and the caller keeps
## the art it had before, so one drawing is enough to start.
##
## THE FILE NAME CARRIES THE PICTURE COUNT: a walk is a strip of drawings side by
## side, so its file says how many — side_24.png holds 24. The count cannot fall
## out of step with the art because it is part of the art's own name, and a
## picture with no number in its name is one drawing.
const OUTFIT_ART_DIR: String = "res://assets/sprites/outfits/"

## The suit art already read, by suit id: picture name -> {"texture", "frames"}.
## A step, a fight and a conversation ask for the same picture many times.
var _picture_cache: Dictionary = {}

## One picture of the suit he wears: {"texture", "frames"}, or an empty
## dictionary when the suit has no such picture.
func outfit_picture(name: String) -> Dictionary:
	return suit_pictures(outfit).get(name, {})

## A picture of the suit he wears, or null when it has none.
func outfit_art(name: String) -> Texture2D:
	var art: Texture2D = outfit_picture(name).get("texture")
	return art

## Every picture of one suit, by name: {"texture", "frames"} each. This is the
## cache itself, so treat it as read only; the folder is read once.
func suit_pictures(id: StringName) -> Dictionary:
	if not _picture_cache.has(id):
		_picture_cache[id] = _read_suit_art(id)
	var pictures: Dictionary = _picture_cache[id]
	return pictures

## The suits that have art: one folder each under OUTFIT_ART_DIR. Read from the
## folders and not from the item table, because a picture count belongs to the art,
## and a check is worth running on every folder there is.
func suits_with_art() -> Array[StringName]:
	var out: Array[StringName] = []
	var dir := DirAccess.open(OUTFIT_ART_DIR)
	if dir == null:
		return out
	for folder in dir.get_directories():
		out.append(StringName(folder))
	return out

## One suit's folder, read once: picture name -> file name and count. A counted
## file wins over a plain one, so a stray side.png cannot hide side_24.png.
func _read_suit_art(suit: StringName) -> Dictionary:
	var out: Dictionary = {}
	var folder: String = OUTFIT_ART_DIR + String(suit)
	var dir := DirAccess.open(folder)
	if dir == null:
		return out
	for file in dir.get_files():
		if not file.ends_with(".png"):
			continue
		var base: String = file.trim_suffix(".png")
		var name: String = base
		var frames: int = 1
		# The count is the last part of the name, when it is a number: side_24.
		var cut: int = base.rfind("_")
		if cut > 0 and base.substr(cut + 1).is_valid_int():
			name = base.substr(0, cut)
			frames = maxi(1, base.substr(cut + 1).to_int())
		var texture: Texture2D = load(folder.path_join(file)) as Texture2D
		if texture != null and (frames > 1 or not out.has(name)):
			out[name] = {"texture": texture, "frames": frames}
	return out

## The face he has always had, for a suit with no portrait of its own.
const REGULAR_PORTRAIT: Texture2D = preload("res://assets/sprites/protagonist_portrait.png")

## The hero's face in a conversation: the worn suit's portrait, or his own.
func hero_portrait() -> Texture2D:
	var art: Texture2D = outfit_art("portrait")
	return art if art != null else REGULAR_PORTRAIT

## Put on a whole outfit. False for an id that is not an outfit item, so a save
## from another build cannot leave him wearing nothing.
##
## THE SUIT HE TAKES OFF STAYS HIS: it goes back in the bag as an item, so a player
## who buys a second outfit keeps both and can put the first one on again. Only
## the box moves; a full bag leaves add_item's own message up.
func wear_outfit(id: StringName) -> bool:
	last_message = ""
	if not _is_outfit_id(id):
		return false
	var taken_off: StringName = outfit
	# Room first, the way a shop asks it: the box he takes off leaves the grid and
	# the new one takes a cell, so the swap needs no extra room — but the suit coming
	# off needs one cell of its own. A bag with none keeps him in the suit he has
	# instead of throwing the other one away.
	if taken_off != id and not has_item(id) and not _has_room_for_suit(id):
		last_message = "No room in the bag for the %s." % _outfit_name(taken_off)
		return false
	outfit = id
	# One copy of each suit, whatever called this: a spare item for the suit going
	# on would double it, and the suit coming off needs no second copy if one is
	# already in the bag.
	remove_item(StringName(id), count_item(id))
	_place_outfit()
	if taken_off != id and not has_item(taken_off):
		add_item(_outfit_item(taken_off, false), 1)
	_changed()
	return true

## Is there one free cell for the suit coming off? The box swap itself needs no
## extra room, so this asks only for a free cell anywhere. A carried copy of the
## suit going on is the caller's case: the box replaces it and frees its cell.
func _has_room_for_suit(id: StringName) -> bool:
	return find_free_space(_outfit_data(id)) != NO_CELL

## Put the worn outfit in the bag as one key item. Any box already there goes
## first, so there is never more than one suit in the grid; the new box is placed
## after the other items, so a load never rearranges anything to make room. A bag
## with every cell covered leaves it out and he still wears it.
func _place_outfit() -> void:
	for index in range(_entries.size() - 1, -1, -1):
		if _is_outfit(_entries[index]):
			_entries.remove_at(index)
	var item := _outfit_item(outfit, true)
	if item == null:
		return
	var cell: Vector2i = find_free_space(item)
	if cell == NO_CELL:
		return
	_create(item, 1, cell)

## Any outfit as a bag item, copied from its .tres so the file is the one source of
## the name, the note, the colour and the glyph. The boxed one is the suit he is
## wearing: one cell, a key item, drawn as a box, not usable. The other is a suit he
## owns and is not wearing: usable, so USE puts it on, under the outfit's own id —
## the same id the shop sells. Null for an id that is not an outfit.
func _outfit_item(id: StringName, boxed: bool) -> ItemData:
	var base: ItemData = _outfit_data(id)
	if base == null:
		return null
	var item: ItemData = base.duplicate()
	item.id = StringName(OUTFIT_ID_PREFIX + String(id)) if boxed else id
	item.usable = not boxed
	item.custom_data = {"box": true} if boxed else {OUTFIT_KEY: id}
	return item

func _is_outfit(entry: InventoryEntry) -> bool:
	return entry != null and entry.item != null \
			and String(entry.item.id).begins_with(OUTFIT_ID_PREFIX)

## THE SUIT IS ONE CELL: the worn outfit is a key item in the grid, drawn as a
## box, so it takes space like anything else he carries. It is not a slot he
## wears from, and no other entry has a worn flag.

# --- Weapon -------------------------------------------------------------
## ONE HELD ITEM: the hero holds at most one weapon, and the fight reads its attack
## bonus through Stats.attack(). A weapon is an item whose `custom_data` carries
## "weapon": its own id and "attack_bonus": the points it adds, so a new weapon is
## a .tres file and no line of code here. The held weapon sits outside the grid:
## USE on a carried weapon holds it, and the one coming off goes back into the
## bag, so a held weapon cannot be sold or dropped by accident.
const WEAPON_KEY: String = "weapon"
const ATTACK_BONUS_KEY: String = "attack_bonus"

## The weapon in his hands, or an empty id for bare hands.
var held_weapon: StringName = &""

## The item a weapon is made of, or null for an id this build lacks or for an
## item that is not a weapon. The key's value must be the item's own id, like an
## outfit, so the file that names a weapon is the one that gets held.
func _weapon_data(id: StringName) -> ItemData:
	var item: ItemData = ItemDB.item(id)
	if item == null or str(item.custom_data.get(WEAPON_KEY, "")) != String(id):
		return null
	return item

func _is_weapon_id(id: StringName) -> bool:
	return _weapon_data(id) != null

func _is_weapon_item(item: ItemData) -> bool:
	return item != null and _weapon_data(item.id) != null

## The attack points the held weapon adds. Stats.attack() adds this to the hero's
## own attack, so the battle and the status page read the same sum.
func weapon_attack_bonus() -> int:
	var item := _weapon_data(held_weapon)
	if item == null:
		return 0
	return int(item.custom_data.get(ATTACK_BONUS_KEY, 0))

## ONGOING EFFECT WHILE CARRIED: an item can carry `inventory_attack_bonus` in
## its custom_data (the signed stock form does). Every such entry in the bag
## adds its points to Stats.attack(), and the bonus goes away the moment the
## item leaves the bag, so the effect lasts exactly as long as it is carried.
const ONGOING_ATTACK_KEY: String = "inventory_attack_bonus"

func carried_attack_bonus() -> int:
	var total: int = 0
	for entry in _entries:
		if entry != null and entry.item != null:
			total += int(entry.item.custom_data.get(ONGOING_ATTACK_KEY, 0))
	return total

## What the status page says under HELD: the weapon and the attack it adds.
func held_weapon_text() -> String:
	var item := _weapon_data(held_weapon)
	if item == null:
		return "BARE HANDS"
	return "%s (+%d ATK)" % [item.display_name, weapon_attack_bonus()]

## Hold a carried weapon. False for an id that is not a weapon or is not in the
## bag. The weapon he was holding goes back into the grid; a bag with no room
## for it refuses the swap and leaves everything as it was.
func hold_weapon(id: StringName) -> bool:
	last_message = ""
	var next_item: ItemData = _weapon_data(id)
	if next_item == null:
		last_message = "That is not something you can hold."
		return false
	if id == held_weapon:
		return true
	if not has_item(id):
		last_message = "You are not carrying the %s." % next_item.display_name
		return false
	var previous_item: ItemData = _weapon_data(held_weapon)
	var previous: StringName = held_weapon
	# The new weapon leaves the grid first, so its cells are free for the one
	# coming off. A swap the bag still refuses puts both weapons back.
	remove_item(id, 1)
	held_weapon = id
	if previous_item != null and add_item(previous_item, 1) > 0:
		held_weapon = previous
		add_item(next_item, 1)
		last_message = "No room in the bag for the %s." % previous_item.display_name
		return false
	return true

# --- Saving -------------------------------------------------------------
func save_key() -> StringName:
	return &"inventory"

func save_data() -> Dictionary:
	var items: Array[Dictionary] = []
	for entry in _entries:
		# The suit is saved as `outfit`, not as an item: it follows what he wears
		# and is rebuilt on load, so a save never carries a copy of it.
		if _is_outfit(entry):
			continue
		items.append(entry.to_dict())
	# The held weapon is saved by id, not as an item: it is outside the grid, so
	# a save never carries a second copy of it.
	return {
		"columns": columns,
		"rows": rows,
		"entries": items,
		"outfit": String(outfit),
		"weapon": String(held_weapon),
	}

func load_data(data: Dictionary) -> void:
	columns = clampi(int(data.get("columns", DEFAULT_COLUMNS)), 1, MAX_COLUMNS)
	rows = clampi(int(data.get("rows", DEFAULT_ROWS)), 1, MAX_ROWS)
	_entries.clear()
	_undo_positions.clear()
	var items: Variant = data.get("entries", [])
	if items is Array:
		for raw in (items as Array):
			if raw is Dictionary:
				var entry = InventoryEntry.from_dict(raw as Dictionary)
				if entry != null:
					_entries.append(entry)
					_next_uid = maxi(_next_uid, entry.uid + 1)
	# MIGRATION: a save from the equipment build may still carry an "equipment"
	# section. It is ignored, not read: those items were in "entries" too, and
	# there is no worn slot to put them in now. A save naming an outfit this
	# build does not have keeps the default one instead of wearing nothing.
	outfit = StringName(str(data.get("outfit", DEFAULT_OUTFIT)))
	if not _is_outfit_id(outfit):
		outfit = DEFAULT_OUTFIT
	# THE HELD WEAPON: an old save has no "weapon" key and a missing id means
	# bare hands, so both load the way they always did.
	held_weapon = StringName(str(data.get("weapon", "")))
	if not _is_weapon_id(held_weapon):
		held_weapon = &""
	_place_outfit()
	last_message = ""
	capacity_changed.emit(columns, rows)
	_changed()

## A new run: the starting bag, the suit he owns in it, and nothing else. One
## defaulting path, not two: an empty save already means exactly that, so reset
## and load cannot drift apart.
func _reset() -> void:
	_next_uid = 1
	load_data({})

# --- Helpers ------------------------------------------------------------
func _changed() -> void:
	inventory_changed.emit()

## Items are accepted as the resource or as the id, because a shop or a quest
## knows the id it wrote down while the bag screen already holds the resource.
func _item_id(item: Variant) -> StringName:
	if item is ItemData:
		return (item as ItemData).id
	if item is StringName or item is String:
		return StringName(str(item))
	return &""
