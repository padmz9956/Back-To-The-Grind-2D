extends Node

## Walks the hero into each doorway with the movement keys only, and walks him
## past one, to show that no door needs the interact key any more. Then walks him
## through a city lamp post, which used to stop him.
##
## HOW TO RUN (there is no display on the build machine, so start Xvfb first):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_walk_doors.gd tools_probe.gd
##     DISPLAY=:99 $GODOT --path . --display-driver x11 --rendering-driver vulkan --audio-driver Dummy
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid
##
## Prints lines starting with PROBE. Nothing in the game references it.

const SHOT_DIR := "/workspace/chats/d51f7dc8157b364d2a6a4c34/snapshots"

## A lamp post in the city, in the map's own pixels, and the row above it the
## hero could not pass before the mask opened the pole.
const LAMP_POST := Vector2(430, 320)
const LAMP_POST_TOP := 300.0

## Where the hero stands, in the map's own pixels, and the key held from there.
const CASES := [
	{"scene": "res://scenes/overworld.tscn", "start": Vector2(490, 285), "key": &"up",
		"expect": "Mart", "label": "town into the MART"},
	{"scene": "res://scenes/overworld.tscn", "start": Vector2(792, 630), "key": &"up",
		"expect": "TheodoreHouse", "label": "town into Theodore's house"},
	{"scene": "res://scenes/city1.tscn", "start": Vector2(750, 310), "key": &"up",
		"expect": "Casino", "label": "city into the casino", "shot": "walk_casino"},
	{"scene": "res://scenes/city1.tscn", "start": Vector2(985, 318), "key": &"up",
		"expect": "Office", "label": "city into the office"},
	{"scene": "res://scenes/theodore_house.tscn", "start": Vector2(165, 336), "key": &"down",
		"expect": "Overworld", "label": "house back out to the town"},
	# Back out of the city's two doorways. The step down is the door, so the start
	# sits on the last row inside the floor edge and the walk crosses it.
	{"scene": "res://scenes/casino.tscn", "start": Vector2(534, 780), "key": &"down",
		"expect": "City1", "label": "casino back out to the city"},
	{"scene": "res://scenes/office.tscn", "start": Vector2(485, 770), "key": &"down",
		"expect": "City1", "label": "office back out to the city"},
	# The casino's doorway is at map x 731..769: a hero walking the pavement to
	# the east of it must stay on the street.
	{"scene": "res://scenes/city1.tscn", "start": Vector2(690, 300), "key": &"right",
		"expect": "City1", "label": "walking past the casino"},
]

## Counted, so the run says whether anything is wrong instead of leaving the
## reader to compare lines.
var _failed: int = 0

func _ready() -> void:
	await get_tree().process_frame
	for case in CASES:
		await _walk(case)
	await _lamp_post()
	print("PROBE doors: %d failed" % _failed)
	get_tree().quit()

func _open(path: String) -> Node:
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	return get_tree().current_scene

## Holds the case's key until the scene changes or the walk runs out of frames.
func _walk(case: Dictionary) -> void:
	var scene: Node = await _open(case["scene"])
	var map: Sprite2D = scene.get_node("Map")
	var player: Node2D = scene.get_node("Player")
	player.global_position = case["start"] * map.scale
	await get_tree().process_frame

	var key: StringName = case["key"]
	Input.action_press(key)
	var frames: int = 0
	while frames < 150 and is_instance_valid(scene) and get_tree().current_scene == scene:
		await get_tree().process_frame
		frames += 1
	Input.action_release(key)

	var landed: Node = get_tree().current_scene
	if case.has("shot"):
		await _shoot(case["shot"], 40)
	var wrong: bool = landed.name != case["expect"]
	if wrong:
		_failed += 1
	print("PROBE %s: in %s after %d frames, wanted %s%s" % [
		case["label"], landed.name, frames, case["expect"],
		"  <-- WRONG SCENE" if wrong else ""])

## North through a lamp post that used to refuse the step.
func _lamp_post() -> void:
	var scene: Node = await _open("res://scenes/city1.tscn")
	var map: Sprite2D = scene.get_node("Map")
	var player: Node2D = scene.get_node("Player")
	player.global_position = LAMP_POST * map.scale
	await get_tree().process_frame

	Input.action_press(&"up")
	for _frame in 120:
		await get_tree().process_frame
	Input.action_release(&"up")
	var reached: float = player.global_position.y / map.scale.y
	var passed: bool = reached <= LAMP_POST_TOP
	if not passed:
		_failed += 1
	print("PROBE walking through the lamp post: map y %.0f -> %.0f, past it %s" % [
		LAMP_POST.y, reached, "yes" if passed else "NO"])
	await _shoot("walk_lamp_post", 2)

## A picture needs a display. Without one the frame has no picture to read, so
## the shot is skipped and the walk still reports: a probe run headless on the
## build machine used to stop dead at the first case that asked for a shot.
func _shoot(shot_name: String, settle: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in settle:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [SHOT_DIR, shot_name])
