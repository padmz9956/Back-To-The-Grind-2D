extends RefCounted

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const ItemData := preload("res://scripts/items/item_data.gd")

## THE TWO ITEMS THAT ONLY WORK IN A STANDOFF: the water balloon and the smoke
## bomb, plus any later item made the same way.
##
## A standoff item is an item whose `custom_data` carries one of two keys:
##
##   "standoff_bonus": N       the next phrase roll is easier by N (water balloon)
##   "standoff_escape": true   the standoff ends at once: no fight, no mark (smoke bomb)
##
## The bag offers no USE for these: a smoke bomb thrown at a lamp post is a wasted
## smoke bomb. The town's standoff offers them in its USE ITEM list, and the rule
## is written here once so the list and the effect cannot disagree about which
## items they are.
##
## The line the player reads after using one is the item's own `effect.message`,
## so the joke lives in the .tres beside the numbers, like every other item.

const BONUS_KEY: String = "standoff_bonus"
const ESCAPE_KEY: String = "standoff_escape"

## True for an item that is meant for the standoff.
static func is_standoff_item(item: ItemData) -> bool:
	if item == null:
		return false
	return item.custom_data.has(BONUS_KEY) or bool(item.custom_data.get(ESCAPE_KEY, false))

## The bonus the item gives the next phrase roll. 0 for a smoke bomb and for a
## thing that is not a standoff item.
static func phrase_bonus(item: ItemData) -> int:
	if item == null:
		return 0
	return maxi(int(item.custom_data.get(BONUS_KEY, 0)), 0)

## True for the smoke bomb and anything else that ends the standoff on its own.
static func ends_standoff(item: ItemData) -> bool:
	return item != null and bool(item.custom_data.get(ESCAPE_KEY, false))

## What the hero reads after using it: the item's own line.
static func line(item: ItemData) -> String:
	if item == null or item.effect == null:
		return ""
	return item.effect.message
