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
const SHREDDER_SCREEN := preload("res://scripts/ui/shredder_screen.gd")
const STAMP_JOB := preload("res://scripts/economy/stamp_job.gd")
const BOSS_ARC := preload("res://scripts/world/boss_arc.gd")
## The approved Audio piece for the office: a quiet ambience bed only. The boss
## loop and the office music loop stay on hold until the boss fight is playable.
const AMBIENCE := preload("res://assets/audio/office_ambience.wav")
const AMBIENCE_DB: float = -8.0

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

## THE SHREDDER: the copy corner on the east side of the office floor, in the
## art's own pixels. It only opens while the boss arc's office step is open.
const SHREDDER_MAP := Vector2(800, 480)
## How near that spot the hero must stand to use the shredder.
const SHREDDER_RANGE: float = 55.0
# The quest badge floats above the copiers at the copy corner.
const SHREDDER_MARKER_MAP := Vector2(890, 318)

## THE DAY'S SHIFTS are counted in Game.flags, under the clock's own day, so a
## save carries the count, the flags clear it on a new run, and no new save block
## is needed for one integer. Two keys and never more: the day the count belongs
## to, and how many shifts that day holds.
const SHIFT_DAY_FLAG: String = "shift_day"
const SHIFT_COUNT_FLAG: String = "shift_count"

var _stamp_screen: Control = null
## THE SHREDDER screen for the boss arc's form-sorting step, built beside the
## stamp desk in the same CanvasLayer.
var _shredder_screen: Control = null
## The quest badge over the copy corner, shown while THE SHREDDER step is open.
var _shredder_marker: Node2D = null
## The frame the hero may act on again. The press that left the desk also
## arrives here as a fresh "interact", and without this it would open the desk
## again on the same frame the screen closed.
var _resume_frame: int = 0

## The office ambience bed. It is parented to the room, so it goes quiet when
## the hero leaves.
var _ambience: AudioStreamPlayer = null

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

	_shredder_screen = SHREDDER_SCREEN.new()
	_shredder_screen.name = "ShredderScreen"
	_shredder_screen.closed.connect(_on_shredder_closed)
	layer.add_child(_shredder_screen)
	_shredder_marker = add_mission_marker(_map_to_world(SHREDDER_MARKER_MAP))
	_sync_mission_marker()

	# The office ambience bed loops under the gameplay music. It sits on the
	# Master bus, so the volume slider moves it with every other sound.
	var wav: AudioStreamWAV = AMBIENCE
	if wav.loop_mode != AudioStreamWAV.LOOP_FORWARD:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	_ambience = AudioStreamPlayer.new()
	_ambience.name = "Ambience"
	_ambience.stream = wav
	_ambience.volume_db = AMBIENCE_DB
	add_child(_ambience)
	_ambience.play()

	_enter_map(_map_to_world(ENTRY_MAP))

func _process(_delta) -> void:
	_sync_mission_marker()
	# The desk and the shredder own the input while either is up, and the hero
	# stands still rather than walking away under them.
	if _stamp_screen.visible or _shredder_screen.visible:
		return
	if Engine.get_process_frames() <= _resume_frame:
		return
	player.handle_input()
	if Input.is_action_just_pressed("interact"):
		if _at_stamp_desk():
			_take_shift()
		elif _at_shredder():
			_use_shredder()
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

func _at_shredder() -> bool:
	return player.global_position.distance_to(_map_to_world(SHREDDER_MAP)) <= SHREDDER_RANGE

## Open the shredder while its step is the open one. At any other time the
## banner says there is nothing waiting, so the hero is not left pressing it.
func _use_shredder() -> void:
	if BOSS_ARC.current_step() == BOSS_ARC.STEP_SHREDDER:
		_shredder_screen.open()
		return
	if _level_title != null:
		_level_title.show_name("THE SHREDDER . NO PENDING FORMS")

## The shredder badge is up only while THE SHREDDER is the open boss-arc step.
func _sync_mission_marker() -> void:
	_shredder_marker.set_active(BOSS_ARC.objective_target() == BOSS_ARC.TARGET_SHREDDER)

func _on_stamp_closed() -> void:
	# Only a paid shift is one of the day's three: walking out before the first
	# stamp pays nothing and uses none of the budget. The stamp desk is normal
	# work, not a lead-up mission, so a paid shift never moves the boss arc.
	if _stamp_screen.was_paid():
		_record_shift()
	_resume_frame = Engine.get_process_frames() + 1

func _on_shredder_closed() -> void:
	_resume_frame = Engine.get_process_frames() + 1
