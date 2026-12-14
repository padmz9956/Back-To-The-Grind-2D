# By path, not by class name, for the same reason the controllers inherit by
# path: nothing here should need the .godot global class cache to parse.
extends "res://scripts/npc_character.gd"

const OPTIONS := preload("res://scripts/world/interaction_options.gd")

## The shopkeeper every shop uses unless it names its own art.
##
## The body and the portrait are the shared shop owner drawings, so a new shop
## only places this scene, gives it a name and a greeting, and gets the same
## face. A shop that wants its own keeper sets `sprite` and `portrait` on the
## node and this script leaves them alone.
##
## THE COUNTER stands between the owner and the customer, so the reach is longer
## than a street NPC's 48 px: 90 world px is about one counter's depth.

# Both come from the one uploaded drawing: the body is it cut to 36x64 by
# tools/shop_owner_sprite.py, so the keeper at the counter is the same person as
# the face in the dialogue box.
#
# THE BODY IS DRAWN AT THE HERO'S HEIGHT, not the NPC scene's 1.3. The art is
# 64 px against the hero's 56, so 0.96 draws it at 61 px to the hero's 62. At
# 1.3 the clerk drew 83 px to the hero's 62. The Sprite node's offset
# (-32) puts his feet on the node, the same floor line as the hero's.
const BODY := preload("res://assets/sprites/shop_owner_overworld.png")
const PORTRAIT := preload("res://assets/sprites/shop_owner_portrait.png")

## The shop's name, used in the greeting and the title of the counter screen when
## the scene does not write one.
@export var shop_name: String = "shop"

## Which shared choice list he offers once the greeting ends. &"clerk" is
## SMALL TALK / BUY / SELL / LEAVE; any role the table does not know gets the
## two plain choices, so a keeper without a shop still talks.
@export var interaction_role: StringName = &"clerk"

## What SMALL TALK says. Empty fills in the default exchange in _ready, the same
## way conversation does.
@export var small_talk: Array[Dictionary] = []

## What he sells, by item id, in the order the counter lists it. Ids rather than
## ItemData resources so a .tres can be moved and the shop still finds it, and so
## a save that outlives an item simply loses that row.
##
## WHAT THE COUNTER SELLS: things to eat, drink and stay dry, the briefcase that
## grows the bag, and the two spare suits, so every outfit has a shop path. The
## counter shows eight rows at once, which is this whole list, so no item is sold
## out of sight. The bag tests' items (the stapler and the rest) keep their files
## and are not for sale.
##
## THE TUPPERWARE IS THE CHEAP FOOD: 55 food points for $2.00, against 25 for the
## $1.50 donut. Without it on the shelf a week of food cost more than a third of
## the rent, which left the desk no room to be the weekly job.
## A real stock list replaces this one on the node.
@export var stock: Array[StringName] = [
	&"lukewarm_coffee",
	&"stale_donut",
	&"tupperware",
	&"energy_drink",
	&"umbrella",
	&"bigger_briefcase",
	&"evening_suit",
	&"vacation_outfit",
]

func _ready() -> void:
	if sprite == null:
		sprite = BODY
	if portrait == null:
		portrait = PORTRAIT
	if npc_name == "Person":
		npc_name = "Shop Owner"
	if conversation.is_empty():
		conversation.assign([
			{"side": "right", "text": "\"Welcome to the %s. Have a look around.\"" % shop_name},
			{"side": "left", "text": "\"Thanks.\""},
			{"side": "right", "text": "\"Call me if you need anything.\""},
		])
	if small_talk.is_empty():
		small_talk.assign([
			{"side": "right", "text": "\"Quiet today. The coffee machine is winning.\""},
			{"side": "left", "text": "\"I only came in for the coffee.\""},
			{"side": "right", "text": "\"Then you are the only one with a plan.\""},
		])
	interaction_range = 90.0
	super._ready()

## The choices to offer the hero as he is now. The level is read at the moment
## the menu opens, not when the clerk was placed, so a level gained in a battle
## shows up the next time the player talks to him.
func interaction_options() -> Array[Dictionary]:
	return OPTIONS.available(interaction_role, int(Game.player_stats.get("level", 1)))
