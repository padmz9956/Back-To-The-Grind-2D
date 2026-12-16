class_name ItemData
extends Resource

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const ItemEffect := preload("res://scripts/items/item_effect.gd")

## One kind of thing the player can carry: what it is called, how many cells it
## takes in the bag, and what using it does.
##
## Items are Resources (resources/items/*.tres) rather than a table in code, so
## an item can be made and edited in the editor, dropped into a shop's stock or a
## WorldPickup without a line of script, and the same resource is shared by
## everything that talks about it. ItemDB is what turns a saved id back into one
## of these.
##
## ART: `icon` is what a finished item uses. With no art it stays empty and
## icon_texture() paints a tinted placeholder from `tint`, which the bag draws
## `glyph` over — enough to tell a donut from a stapler at 40 pixels.

enum Category { CONSUMABLE, KEY_ITEM, GEAR, JUNK }

## The filter tabs, in the order the bag lists them.
const CATEGORY_NAMES: PackedStringArray = ["CONSUMABLES", "KEY ITEMS", "GEAR", "JUNK"]

## The id used everywhere else (saves, recipes, pickups). Leave it out of a
## display string and use display_name: this one is a key, not a label.
@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
## Optional real art. When null, icon_texture() paints a placeholder.
@export var icon: Texture2D = null
## Placeholder colour, one per item so the bag is readable without art.
@export var tint: Color = Color(0.62, 0.64, 0.70, 1.0)
## One or two characters drawn over the placeholder ("D", "BAG", "...").
@export var glyph: String = ""
## Footprint in cells: 1x1 coffee, 2x2 laptop bag, 1x3 umbrella.
@export var grid_size: Vector2i = Vector2i.ONE
## 1 for gear; 99 for coins. A stack never occupies more cells than one item.
@export var max_stack: int = 1
@export var category: Category = Category.JUNK
## Worth, in cents, like every other amount in the game.
@export var value: int = 0
## Whether the context menu offers USE. False for a parking ticket you can only
## look at and discard.
@export var usable: bool = false
## What USE does. A usable item with no effect is a pure one-liner.
@export var effect: ItemEffect = null
## Key items cannot be dropped or discarded, and the story expects them to
## survive any tidy-up.
@export var key_item: bool = false
## Free-form extras: {"expand": [2, 1]} for the briefcase that grows the bag.
## Kept out of the typed fields so a new item idea never needs a change to this
## class.
@export var custom_data: Dictionary = {}

## Placeholder textures, made once per size and shared by every entry showing
## this item.
var _placeholders: Dictionary = {}

## The footprint, never smaller than one cell.
func size() -> Vector2i:
	return Vector2i(maxi(grid_size.x, 1), maxi(grid_size.y, 1))

func is_stackable() -> bool:
	return max_stack > 1

func category_name() -> String:
	return CATEGORY_NAMES[clampi(int(category), 0, CATEGORY_NAMES.size() - 1)]

## "$3" / "$12.50", through Wallet so a price looks the same in the bag, in a
## tooltip and in a shop.
func value_text() -> String:
	if value <= 0:
		return "WORTHLESS"
	return Wallet.format(value)

## A tinted placeholder icon: a dark edge, the item's colour, and a lighter
## diagonal band so two items of the same colour still look different.
func icon_texture(px: int = 32) -> Texture2D:
	if icon != null:
		return icon
	var side: int = maxi(px, 4)
	if _placeholders.has(side):
		return _placeholders[side]
	var image := Image.create(side, side, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var edge: Color = tint.darkened(0.55)
	var band: Color = tint.lightened(0.18)
	for y in side:
		for x in side:
			var on_edge: bool = x == 0 or y == 0 or x == side - 1 or y == side - 1
			var on_band: bool = ((x + y) % 10) < 3
			image.set_pixel(x, y, edge if on_edge else (band if on_band else tint))
	var texture := ImageTexture.create_from_image(image)
	_placeholders[side] = texture
	return texture
