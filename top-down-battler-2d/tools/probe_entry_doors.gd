extends Node

## Photographs the entrance of each city interior and then walks the hero down
## through it, to check that the doorway reads as open floor and that the step
## out still hands him back to the city.
##
## HOW TO RUN (there is no display on the build machine, so start Xvfb first):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_entry_doors.gd tools_probe.gd
##     $GODOT --path . --display-driver x11 --rendering-driver vulkan --audio-driver Dummy
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid
##
## Prints lines starting with PROBE. Nothing in the game references it.

const SHOT_DIR := "/workspace/chats/d51f7dc8157b364d2a6a4c34/snapshots"

# ENTRY_MAP and CITY_DOORSTEP of each area's script, in its own map pixels.
const AREAS := [
	{
		"scene": "res://scenes/casino.tscn",
		"name": "casino",
		"entry": Vector2(534, 692),
		"step": Vector2(1875, 740),
	},
	{
		"scene": "res://scenes/office.tscn",
		"name": "office",
		"entry": Vector2(485, 686),
		"step": Vector2(2470, 740),
		# The three rooms that used to be sealed, so each shot shows the hero on
		# that room's own floor.
		"shots": [
			["office_manager", Vector2(255, 240)],
			["office_meeting", Vector2(660, 150)],
			["office_bath", Vector2(800, 160)],
		],
	},
]

func _ready() -> void:
	await get_tree().process_frame
	for area in AREAS:
		await _check(area)
	get_tree().quit()

func _open(path: String) -> Node:
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	return get_tree().current_scene

## Waits `settle` frames for the camera, then saves a shot called `name`.
func _shoot(name: String, settle: int) -> String:
	for i in settle:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path: String = "%s/%s.png" % [SHOT_DIR, name]
	get_viewport().get_texture().get_image().save_png(path)
	return path

## One load per area: the entrance shot first, then "down" held until the scene
## changes, so the step out is measured on the same entrance the shot shows.
func _check(area: Dictionary) -> void:
	var scene: Node = await _open(area.scene)
	var player: Node2D = scene.get_node("Player")
	var map: Sprite2D = scene.get_node("Map")

	# A few steps up from the entrance, so the camera takes in the whole doorway.
	player.global_position = (area.entry + Vector2(0, 24)) * map.scale
	var shot: String = await _shoot("%s_doorway" % area.name, 6)
	print("PROBE %s entrance shot %s of a %s map, hero at %s" % [
		area.name, shot, map.texture.get_size() * map.scale,
		player.global_position.round()])

	for room in area.get("shots", []):
		player.global_position = room[1] * map.scale
		# The camera eases to the hero, so give it time to arrive before the shot.
		var room_shot: String = await _shoot(room[0], 40)
		print("PROBE %s room shot %s with the hero at %s" % [
			area.name, room_shot, player.global_position.round()])

	# Just inside the entrance, then straight down: the front edge of the floor
	# has to hand him back to the city on the doorstep the script remembers.
	player.global_position = (area.entry + Vector2(0, 16)) * map.scale
	await get_tree().process_frame
	Input.action_press("down")
	var frames: int = 0
	while frames < 900 and is_instance_valid(scene) and get_tree().current_scene == scene:
		await get_tree().process_frame
		frames += 1
	Input.action_release("down")
	var landed: Node = get_tree().current_scene
	var city_player: Node2D = landed.get_node_or_null("Player")
	var stood: String = "no hero"
	if city_player != null:
		stood = str(city_player.global_position.round())
	print("PROBE %s walk down: left the room after %d frames, now in %s with the hero at %s, wanted %s" % [
		area.name, frames, landed.name, stood, area.step])
