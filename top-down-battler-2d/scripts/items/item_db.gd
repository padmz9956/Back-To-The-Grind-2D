extends Node

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const ItemData := preload("res://scripts/items/item_data.gd")
const CombineRecipe := preload("res://scripts/items/combine_recipe.gd")
const CombineBook := preload("res://scripts/items/combine_book.gd")

## ItemDB — every ItemData in the game by id, plus the combine table.
##
## Autoloaded as `ItemDB`, before `Inventory`, because a save file stores item
## ids and something has to turn them back into resources.
##
## FOLDER CONVENTION: every .tres under res://resources/items that is an ItemData
## is an item. The file name does not matter — the resource's own `id` does — so
## a file can be renamed or moved without breaking a save, a recipe or a pickup.
##
## A missing or broken resource is skipped with a warning rather than taking the
## game down: an item that no longer loads should cost the player one object, not
## the whole session.

const ITEMS_DIR: String = "res://resources/items"
const RECIPES_PATH: String = "res://resources/items/combine_recipes.tres"

var _items: Dictionary[StringName, ItemData] = {}
var _recipes: Array[CombineRecipe] = []

func _ready() -> void:
	reload()

## Re-read the folder. Called once at startup; also useful in the editor while
## making items, and by a test that makes its own item resources.
func reload() -> void:
	_items.clear()
	_recipes.clear()
	for path in _item_files():
		var resource: Resource = load(path)
		if resource is ItemData:
			register(resource as ItemData)
	_load_recipes()

## Add one item by hand, e.g. from a test or a mod. The id is the key, so a
## second item with the same id replaces the first rather than being a surprise
## later.
func register(item: ItemData) -> void:
	if item == null:
		return
	if item.id == &"":
		push_warning("ItemDB: \"%s\" has no id and cannot be found by anything." % item.display_name)
		return
	_items[item.id] = item

## The item with this id, or null. Null is the normal answer for "not an item" —
## callers check rather than crash, because saves outlive items.
func item(id: StringName) -> ItemData:
	return _items.get(id)

## The recipe for this pair, either way round, or null when they do not combine.
func recipe_for(a: ItemData, b: ItemData) -> CombineRecipe:
	if a == null or b == null or a.id == b.id:
		return null
	for recipe in _recipes:
		if recipe.matches(a.id, b.id):
			return recipe
	return null

## True when `item_id` appears in any recipe, i.e. whether COMBINE is worth
## offering for it at all. The bag still needs the partner in hand to succeed.
func has_any_recipe(item_id: StringName) -> bool:
	for recipe in _recipes:
		if recipe.mentions(item_id):
			return true
	return false

# --- Loading -------------------------------------------------------------
func _item_files() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(ITEMS_DIR)
	if dir == null:
		push_warning("ItemDB: there is no %s folder to read items from." % ITEMS_DIR)
		return out
	for file in dir.get_files():
		# Exported builds rename .tres to .res; both load the same way.
		if file.ends_with(".tres") or file.ends_with(".res"):
			out.append(ITEMS_DIR.path_join(file))
	return out

func _load_recipes() -> void:
	if not ResourceLoader.exists(RECIPES_PATH):
		return
	var book: Resource = load(RECIPES_PATH)
	if not (book is CombineBook):
		push_warning("ItemDB: %s is not a combine table." % RECIPES_PATH)
		return
	for recipe in (book as CombineBook).recipes:
		if recipe != null:
			_recipes.append(recipe)
