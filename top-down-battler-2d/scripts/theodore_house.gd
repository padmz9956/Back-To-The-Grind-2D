# Inherited by path so this file parses without the global class cache (see
# overworld_controller.gd).
extends "res://scripts/map_scene.gd"

## Theodore's house: the hero's home, and the one place he can sleep.
##
## THE BED is the only rest in the game, so it is a place he walks to and presses
## interact at, not a menu row. Needs owns what a night costs (eight hours, the
## rest meter filled, food and drink spent); this file only says where the bed
## stands and shows the banner afterwards.
##
## THE COMPUTER stands on the bedroom desk. It is walked up to and opened with
## interact, like the bed; the screen itself is scripts/ui/pc_screen.gd, which
## owns the desktop, and this file only says where the desk is.
##
## THE CHIP AT THE FOOT of the screen names the thing in reach and the key it
## takes, so the two places he can act on are not guessed at.

const PC_SCREEN := preload("res://scripts/ui/pc_screen.gd")
const INTERACT_HINT := preload("res://scripts/ui/interact_hint.gd")
const BOSS_ARC := preload("res://scripts/world/boss_arc.gd")

# Where the hero stands coming in: the boards just inside the front door. Only
# used when the area was opened on its own, so the town does not hand a point over.
const ENTRY_MAP := Vector2(165, 328)

# The doorway in the south wall, in the art's own pixels: the whole porch, so a
# step down anywhere in it goes back outside. The entry point sits above the
# porch, so arriving never walks straight back out.
const FRONT_DOORSTEP := Rect2(140, 350, 70, 16)

# One 40 px step clear of the town house, so the doorway is in reach but the
# return does not fire by itself.
const TOWN_DOORSTEP := Vector2(1980, 1530)

# The floor at the foot of the bed in the bedroom's north-west corner, in the
# art's own pixels. The spot is clear of the mask and reachable from the front
# door (tools/probe_bed_sites.gd).
const BED_MAP := Vector2(36, 150)
# How near that spot he must stand to get in: a stride of the bedroom floor in
# front of the bed, so he walks up to it but can stand clear of the bed.
const BED_RANGE: float = 34.0

# The floor beside the bedroom chair, in the art's own pixels: the nearest spot
# to the computer the hero can stand on, clear of the desk, the chair and the
# rug. tools/probe_pc.gd checks it is free and reachable from the door every run.
const PC_MAP := Vector2(222, 108)
# How near the computer he must stand to sit down at it. The desk is 55 art px
# wide, so this reaches the chair and the floor on both sides of it.
const PC_RANGE: float = 55.0
# The quest badge floats above the computer monitor on the bedroom desk.
const PC_MARKER_MAP := Vector2(193, 52)

var _pc_screen: Control = null
## Typed as the node it is, not as its class name: the house parses without the
## global class cache (see the extends line).
var _hint: CanvasLayer = null
## The REPLY ALL quest badge over the computer, while that step is open.
var _mission_marker: Node2D = null
## The frame the hero may act on again. The press that closed the computer
## arrives here as a fresh "interact", and without this the screen would open
## again on the same frame it shut.
var _resume_frame: int = 0

func _ready():
	# A SEALED HOUSE PUTS HIM OUT. A save taken inside the house before the bill
	# was foreclosed would otherwise let him sleep in a house he no longer has, so
	# the check runs before anything else and hands him to the town doorstep.
	if Bills.is_foreclosed():
		Game.entry_point = TOWN_DOORSTEP
		get_tree().change_scene_to_file("res://scenes/overworld.tscn")
		return
	Game.set_location("theodore_house")
	show_area_name("Theodore's House")
	# The computer's screen is built here rather than placed in the scene, the
	# way the office builds its desk, and goes in a CanvasLayer: a Control under
	# the map would slide with the camera.
	var layer := CanvasLayer.new()
	layer.name = "Menus"
	layer.layer = 110
	add_child(layer)

	_pc_screen = PC_SCREEN.new()
	_pc_screen.name = "PcScreen"
	_pc_screen.closed.connect(_on_pc_closed)
	layer.add_child(_pc_screen)

	_hint = INTERACT_HINT.new()
	_hint.name = "InteractHint"
	add_child(_hint)

	_mission_marker = add_mission_marker(_map_to_world(PC_MARKER_MAP))
	_sync_mission_marker()
	_enter_map(_map_to_world(ENTRY_MAP))

func _process(_delta):
	_sync_mission_marker()
	# The computer owns the input while its screen is up, and the hero sits
	# still rather than walking away from it or out of the front door. The chip
	# goes with the room, so it never shows through the monitor.
	if _pc_screen.visible:
		_hint.hide_action()
		return
	# See _resume_frame: the press that shut the monitor is not a new act.
	if Engine.get_process_frames() <= _resume_frame:
		return
	player.handle_input()
	_update_hint()
	if Input.is_action_just_pressed("interact"):
		# The bed is checked first: it is on the other side of the bedroom and
		# the two never share a spot, but the order makes that plain.
		if _at_bed():
			_sleep()
			return
		if _at_pc():
			_pc_screen.open()
			return
	if not _map_rect_to_world(FRONT_DOORSTEP).has_point(player.global_position):
		return
	set_process(false)
	Game.entry_point = TOWN_DOORSTEP
	get_tree().change_scene_to_file("res://scenes/overworld.tscn")

func _at_bed() -> bool:
	return player.global_position.distance_to(_map_to_world(BED_MAP)) <= BED_RANGE

func _at_pc() -> bool:
	return player.global_position.distance_to(_map_to_world(PC_MAP)) <= PC_RANGE

## The computer badge is up only while REPLY ALL is the open boss-arc step.
func _sync_mission_marker() -> void:
	if _mission_marker != null:
		_mission_marker.set_active(BOSS_ARC.objective_target() == BOSS_ARC.TARGET_COMPUTER)

## What interact does here, in the chip at the foot of the screen, or nothing.
func _update_hint() -> void:
	if _at_bed():
		_hint.show_action("SLEEP IN BED")
	elif _at_pc():
		_hint.show_action("USE THE COMPUTER")
	else:
		_hint.hide_action()

## The banner is the receipt: the clock jumped, so he should see what it cost.
func _sleep() -> void:
	show_area_name(String(Needs.sleep_in_bed()))

func _on_pc_closed() -> void:
	_resume_frame = Engine.get_process_frames() + 1
