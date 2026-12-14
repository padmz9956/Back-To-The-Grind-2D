# Inherited by path so this file parses without the global class cache (see
# overworld_controller.gd).
extends "res://scripts/map_scene.gd"

## Building 3 on the city's north row: the OFFICE, its floor plan drawn at 0.7x.
##
## Same shape as the casino next door: one painting, walls and desks blocked in
## the mask. The inside has no door of its own, the way the MART's has none: the
## entrance is an open gap in the painting and the way out is its front edge.
##
## At the other interiors' 1.5x a desk stood four metres wide against the hero's
## 56 px height, so the office is drawn at 0.7x: a desk is 2 m, a chair 0.55 m
## and the floor about 22 by 18 m. His 16 px feet do not fit the painted doors at
## this scale, so the mask widens every room door and frees the floor of each
## room with a door, with that room's furniture blocked.

const STAMP_SCREEN := preload("res://scripts/ui/stamp_screen.gd")
const STAMP_JOB := preload("res://scripts/economy/stamp_job.gd")

## Just inside the entrance, on the lobby floor, in the art's own pixels.
const ENTRY_MAP := Vector2(485, 686)

## The front edge of the lobby, out on the doormat: the last row his boots can
## reach before the art ends, so the step down always meets this line.
const FLOOR_EDGE_MAP_Y := 782.0

## One step clear of the office's door in the city, in the city's world pixels.
const CITY_DOORSTEP := Vector2(2470, 740)

## The stamp desk: the open floor just under the middle desk cluster on the
## right of the floor plan, in the art's own pixels. It is the carpet in front of
## a desk a worker would sit at, not the desk itself, so the hero stands at the
## desk and reaches over it. It takes a shift in office hours only, and the
## hours are the job's (stamp_job.gd).
const STAMP_DESK := Vector2(586, 443)
## How near that spot the hero must stand to take a shift.
const STAMP_RANGE: float = 55.0

## THE DAY'S SHIFTS are counted in Game.flags, under the clock's own day, so a
## save carries the count, the flags clear it on a new run, and no new save block
## is needed for one integer. Two keys and never more: the day the count belongs
## to, and how many shifts that day holds.
const SHIFT_DAY_FLAG: String = "shift_day"
const SHIFT_COUNT_FLAG: String = "shift_count"

var _stamp_screen: Control = null
## The frame the hero may act on again. The press that left the desk also
## arrives here as a fresh "interact", and without this it would open the desk
## again on the same frame the screen closed.
var _resume_frame: int = 0

func _ready() -> void:
	Game.set_location("office")
	show_area_name("The Office")
	# The desk is built here rather than placed in the scene, the way the casino
	# builds its machine. It goes in a CanvasLayer: a Control under the map would
	# slide with the camera.
	var layer := CanvasLayer.new()
	layer.name = "Menus"
	layer.layer = 110
	add_child(layer)

	_stamp_screen = STAMP_SCREEN.new()
	_stamp_screen.name = "StampScreen"
	_stamp_screen.closed.connect(_on_stamp_closed)
	layer.add_child(_stamp_screen)

	_enter_map(_map_to_world(ENTRY_MAP))

func _process(_delta) -> void:
	# The desk owns the input while it is up, and the hero stands still rather
	# than walking away under it.
	if _stamp_screen.visible:
		return
	if Engine.get_process_frames() <= _resume_frame:
		return
	player.handle_input()
	if Input.is_action_just_pressed("interact") and _at_stamp_desk():
		_take_shift()
	if player.global_position.y >= _map_row_y(FLOOR_EDGE_MAP_Y):
		_go_to_city(CITY_DOORSTEP)

## How many shifts he has already worked on the clock's day. A count stamped
## with a different day reads as none, so the budget refills at midnight without
## anything having to listen for it.
func shifts_today() -> int:
	if int(Game.flags.get(SHIFT_DAY_FLAG, -1)) != int(GameClock.day):
		return 0
	return int(Game.flags.get(SHIFT_COUNT_FLAG, 0))

func _record_shift() -> void:
	Game.set_flag(SHIFT_DAY_FLAG, int(GameClock.day))
	Game.set_flag(SHIFT_COUNT_FLAG, shifts_today() + 1)

## Open the desk in office hours, while the day's budget lasts. Outside them, or
## after the last shift, the banner says why, so the hero is not left pressing a
## desk that does nothing.
func _take_shift() -> void:
	if not STAMP_JOB.is_open(GameClock.hour, GameClock.minute, GameClock.weekday):
		if _level_title != null:
			# The banner reads the job's own last start time, so the sign says why a
			# shift cannot begin and cannot fall behind a change to the hours.
			_level_title.show_name(
					"DESK SHUT . LAST SHIFT %s . MON TO FRI" % STAMP_JOB.last_start_text().to_upper())
		return
	var done: int = shifts_today()
	if not STAMP_JOB.can_work(done):
		if _level_title != null:
			_level_title.show_name("QUOTA MET . DESK SHUT UNTIL 9 AM")
		return
	_stamp_screen.open(done + 1)

func _at_stamp_desk() -> bool:
	return player.global_position.distance_to(_map_to_world(STAMP_DESK)) <= STAMP_RANGE

func _on_stamp_closed() -> void:
	# Only a paid shift is one of the day's three: walking out before the first
	# stamp pays nothing and uses none of the budget.
	if _stamp_screen.was_paid():
		_record_shift()
	_resume_frame = Engine.get_process_frames() + 1
