# Inherited by path so this file parses without the global class cache (see
# overworld_controller.gd).
extends "res://scripts/map_scene.gd"

## The MART, building 2 on the town's north row.
##
## The gas station interior is the generic shop interior: a new shop copies this
## scene, swaps the art and the mask, and changes the name and the door points.
## Nothing else in here is specific to the MART.
##
## TALKING TO THE CLERK is two screens deep: the greeting, which ends in the
## choices inside the same box (DialogueBox: SMALL TALK, BUY, SELL, LEAVE), then
## the counter (ShopScreen) for BUY and SELL. The choice list comes from the NPC,
## not from this scene, so a different role or a hero at a higher level gets a
## different set of choices without a change here.

# The inside has no door of its own: the art stops at the shop's floor edge,
# because the hero came in through the MART's door in the town. So the way out is
# that edge, not a door and not a prompt: walk down over it and he is back in the
# town. The entry sits far above the edge line, so walking in never walks
# straight back out.
const ENTRY_MAP := Vector2(240, 268)
# Map y 306 is where his boots reach the painted edge: the art ends at 310, and
# his sprite's feet are drawn 6 world px below his own y.
const FLOOR_EDGE_MAP_Y := 306.0

# Back in the town, below the MART's doorway. The doorway is a patch the hero
# walks into (overworld_controller.MART_DOORSTEP), so this step sits under it at
# map (490, 270): arriving outside the patch means the town does not walk him
# straight back into the shop.
const TOWN_DOORSTEP := Vector2(1225, 675)

const SHOP_SCREEN := preload("res://scripts/ui/shop_screen.gd")

## Which lines a conversation shows: the greeting before the answers, or a round
## of small talk that goes back to them.
const PURPOSE_GREETING: StringName = &"greeting"
const PURPOSE_SMALL_TALK: StringName = &"talk"

@onready var dialogue_box = $DialogueBox
@onready var shopkeeper = $Shopkeeper

var _shop_screen: Control = null
## The frame the hero may act on again. The press that chose LEAVE also arrives
## here as a fresh "interact", and without this it would open the clerk again on
## the same frame the answers closed.
var _resume_frame: int = 0

func _ready():
	Game.set_location("mart")
	show_area_name("The Mart")
	# The screens are built here rather than placed in the scene so a new shop
	# only has to copy this script and the art. They go in a CanvasLayer: a
	# Control under the map would slide with the camera.
	var layer := CanvasLayer.new()
	layer.name = "Menus"
	layer.layer = 110
	add_child(layer)

	_shop_screen = SHOP_SCREEN.new()
	_shop_screen.name = "ShopScreen"
	_shop_screen.closed.connect(_on_shop_closed)
	layer.add_child(_shop_screen)

	dialogue_box.choice_chosen.connect(_on_option_chosen)
	_enter_map(_map_to_world(ENTRY_MAP))

func _process(_delta):
	# The conversation (answers included) and the counter own the input while they
	# are up. The hero stands still rather than walking away under a menu.
	if dialogue_box.is_displaying or _shop_screen.visible:
		return
	# See _resume_frame: the press that closed a menu is not a new interaction.
	if Engine.get_process_frames() <= _resume_frame:
		return
	player.handle_input()
	if Input.is_action_just_pressed("interact"):
		_handle_interaction()
	# The floor edge is the door. Near the bottom of the art the shop is over,
	# so the next step down hands the hero back to the town.
	if player.global_position.y >= _map_row_y(FLOOR_EDGE_MAP_Y):
		_leave()

func _handle_interaction():
	if shopkeeper.on_interact(player.global_position, player.get_facing_direction()):
		_start_conversation(PURPOSE_GREETING)

# Portraits are whole chest-up art at its own size, so each side is handed over
# at 1x and lands on the same baseline.
func _start_conversation(purpose: StringName):
	# He always has a set to give: his own lines when the node writes them, or
	# the next of the cycling ones. Each conversation moves that count on, so a
	# second visit is not the first visit again.
	var lines: Array[Dictionary] = shopkeeper.next_greeting()
	if purpose == PURPOSE_SMALL_TALK:
		lines = shopkeeper.next_small_talk()
	# His face follows his suit: the portrait of the outfit he wears when it has
	# one, the regular portrait otherwise.
	var face: Texture2D = Inventory.hero_portrait()
	var participants := {
		"left": {
			"name": String(Game.player_stats.get("name", "Hero")),
			"texture": face,
			"crop": face.get_height(),
			"scale": 1.0,
		},
		"right": {
			"name": shopkeeper.npc_name,
			"texture": shopkeeper.portrait,
			"crop": shopkeeper.portrait.get_height(),
			"scale": 1.0,
		},
	}
	# The answers travel with the lines: the box shows them in place of a next
	# line, so the last line the clerk says stays on screen beside them.
	dialogue_box.start_conversation({
		"participants": participants,
		"lines": lines,
		"choices": shopkeeper.interaction_options(),
	})

func _on_option_chosen(id: StringName):
	# Whatever the choice does, the press that made it is still "interact" this
	# frame. Guarding here is what stops that one press from closing the answers
	# and opening the clerk again.
	_resume_frame = Engine.get_process_frames() + 1
	match id:
		&"talk":
			_start_conversation(PURPOSE_SMALL_TALK)
		&"buy":
			# The clerk is handed over so the counter can say what he thinks of
			# what he just sold, in his own voice.
			_shop_screen.open_buy(shopkeeper.shop_name, shopkeeper.stock, shopkeeper)
		&"sell":
			_shop_screen.open_sell(shopkeeper.shop_name, shopkeeper)
		_:
			# LEAVE, and any choice this build does not know: back to the floor.
			dialogue_box.close()

## Leaving the counter returns to the choices, not to the greeting: the player
## has already said hello, and repeating it would make browsing slow.
func _on_shop_closed():
	_resume_frame = Engine.get_process_frames() + 1
	# The answers come back inside the box that is still up, beside the last line.
	dialogue_box.ask(shopkeeper.interaction_options())

func _leave():
	# This stops _process before the deferred scene change happens, so the edge
	# is crossed once and not again while the town loads.
	set_process(false)
	Game.entry_point = TOWN_DOORSTEP
	Game.set_location("overworld")
	get_tree().change_scene_to_file("res://scenes/overworld.tscn")
