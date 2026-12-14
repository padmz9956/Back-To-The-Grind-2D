# Inherited by path so this file parses without the global class cache (see
# overworld_controller.gd).
extends "res://scripts/map_scene.gd"

## Building 2 on the city's north row: the 777 CASINO, its floor plan 1.5x.
##
## The floor is one painting, not a set of rooms the game builds, so the walls
## and the furniture are blocked in the mask and the hero walks the open floor.
##
## THE INSIDE HAS NO DOOR OF ITS OWN, the way the MART's has none: the hero came
## in through the casino's door in the city, so the entrance is an open gap in
## the painting and the way out is its front edge. Walk down over that edge and
## he is back on the street. The spawn sits well inside the hall, so walking in
## never walks straight back out.
##
## THE SLOTS are the four painted banks of machines. Standing in front of any of
## them and pressing interact opens the machine: three reels, one payline, and the
## bet taken from the wallet (scripts/ui/slot_screen.gd).

const SLOT_SCREEN := preload("res://scripts/ui/slot_screen.gd")

## Just inside the entrance, in the art's own pixels.
const ENTRY_MAP := Vector2(534, 692)

## The front edge of the hall, out on the doormat: the last row his boots can
## reach before the mask stops them, so the step down always meets this line.
const FLOOR_EDGE_MAP_Y := 798.0

## The floor in front of each bank, in the art's own pixels: the aisle between
## the upper banks and the row below them, then the open floor under the lower
## banks. Every bank plays, and each spot is carpet a player would stand on to
## pull the lever, not the machine itself. The two upper spots sit in the middle
## of the aisle, which is only as tall as the hero's boots; the lower right one
## stands clear of the plant beside that bank.
const SLOT_BAYS: Array[Vector2] = [
	Vector2(521, 423),   # the JACKPOT bank, upper left
	Vector2(724, 423),   # the blue JACKPOT bank, upper right
	Vector2(521, 532),   # the lower left bank
	Vector2(684, 532),   # the LUCKY bank, lower right
]
## How near one of those spots the hero must stand to play.
const SLOT_RANGE: float = 80.0

## One step clear of the casino's door in the city, in the city's world pixels:
## its map is drawn at 2.5x, so this lands in front of the red carpet.
const CITY_DOORSTEP := Vector2(1875, 740)

var _slot_screen: Control = null
## The frame the hero may act on again. The press that left the machine also
## arrives here as a fresh "interact", and without this it would open it again on
## the same frame the screen closed.
var _resume_frame: int = 0

func _ready() -> void:
	Game.set_location("casino")
	show_area_name("The 777")
	# The screen is built here rather than placed in the scene so the casino's art
	# and its one interactive machine stay in one file. It goes in a CanvasLayer:
	# a Control under the map would slide with the camera.
	var layer := CanvasLayer.new()
	layer.name = "Menus"
	layer.layer = 110
	add_child(layer)

	_slot_screen = SLOT_SCREEN.new()
	_slot_screen.name = "SlotScreen"
	_slot_screen.closed.connect(_on_slots_closed)
	layer.add_child(_slot_screen)

	_enter_map(_map_to_world(ENTRY_MAP))

func _process(_delta) -> void:
	# The machine owns the input while it is up, and the hero stands still rather
	# than walking away under it.
	if _slot_screen.visible:
		return
	if Engine.get_process_frames() <= _resume_frame:
		return
	player.handle_input()
	if Input.is_action_just_pressed("interact") and _at_slots():
		_slot_screen.open()
	if player.global_position.y >= _map_row_y(FLOOR_EDGE_MAP_Y):
		_go_to_city(CITY_DOORSTEP)

func _at_slots() -> bool:
	var here: Vector2 = player.global_position
	for bay: Vector2 in SLOT_BAYS:
		if here.distance_to(_map_to_world(bay)) <= SLOT_RANGE:
			return true
	return false

func _on_slots_closed() -> void:
	_resume_frame = Engine.get_process_frames() + 1
