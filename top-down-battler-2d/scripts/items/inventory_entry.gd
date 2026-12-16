class_name InventoryEntry
extends RefCounted

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const ItemData := preload("res://scripts/items/item_data.gd")

## One stack sitting in the bag: which item, how many, where, and which way up.
##
## A separate object from ItemData because the same coffee can sit in two places
## with two quantities: ItemData says what coffee *is*, an entry says that this
## particular coffee is at (3, 2), times four.
##
## Entries are RefCounted, not Resources: they are live state that changes every
## time something is dragged, and a Resource would get saved to disk by accident
## if anything ever cached it.

## Unique for the life of a session. The bag compares uids to answer "does this
## item overlap itself?" while it is being dragged.
var uid: int = 0
var item: ItemData = null
var quantity: int = 1
## Top-left cell in the grid, NO_CELL while the entry is being carried.
var origin: Vector2i = Vector2i.ZERO

func _init(item_data: ItemData = null, amount: int = 1, at: Vector2i = Vector2i.ZERO) -> void:
	item = item_data
	quantity = maxi(amount, 0)
	origin = at

## The footprint this entry takes.
func size() -> Vector2i:
	return item.size() if item != null else Vector2i.ZERO

## Every cell it covers, top-left first. Built on demand rather than stored, so
## a move cannot leave a stale cell list behind.
func cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var span: Vector2i = size()
	for y in span.y:
		for x in span.x:
			out.append(origin + Vector2i(x, y))
	return out

func covers(cell: Vector2i) -> bool:
	var span: Vector2i = size()
	return cell.x >= origin.x and cell.y >= origin.y \
		and cell.x < origin.x + span.x and cell.y < origin.y + span.y

## "Lukewarm Coffee x4". The bag builds its own labels; this is for logs and
## messages, where the quantity matters.
func label() -> String:
	if item == null:
		return "(nothing)"
	if quantity > 1:
		return "%s x%d" % [item.display_name, quantity]
	return item.display_name

# --- Saving --------------------------------------------------------------
## Just enough to rebuild the entry: the item is looked up by id, so editing an
## .tres changes every save that holds it (names, descriptions, sizes) while the
## player's arrangement survives.
func to_dict() -> Dictionary:
	return {
		"uid": uid,
		"id": String(item.id) if item != null else "",
		"quantity": quantity,
		"x": origin.x,
		"y": origin.y,
	}

## Null when the save names an item this build no longer has, so one deleted
## .tres cannot make an old save unloadable.
static func from_dict(data: Dictionary):
	var item_id: StringName = StringName(str(data.get("id", "")))
	var item: ItemData = ItemDB.item(item_id)
	if item == null:
		push_warning("Inventory: the save holds \"%s\", which is not an item any more." % item_id)
		return null
	var entry = new(item, int(data.get("quantity", 1)),
		Vector2i(int(data.get("x", 0)), int(data.get("y", 0))))
	entry.uid = int(data.get("uid", 0))
	return entry
