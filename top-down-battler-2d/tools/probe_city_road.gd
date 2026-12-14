extends Node

## Checks the city road the hero walks as he comes in from the town: the first
## telephone pole and the paint on the road must not stop him.
##
## HOW TO RUN (there is no display on the build machine, so start Xvfb first):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_city_road.gd tools_probe.gd
##     DISPLAY=:99 $GODOT --path . --display-driver x11 --rendering-driver vulkan --audio-driver Dummy
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid
##
## Prints lines starting with PROBE. Nothing in the game references it.

const GRID := preload("res://tools/walk_grid.gd")
const SHOT_DIR := "/workspace/chats/d51f7dc8157b364d2a6a4c34/snapshots"

## The first telephone pole on the way in, in the map's own pixels.
const POLE := Rect2(209, 302, 26, 96)
## Paint dashes on the west road, in the map's own pixels.
const PAINT_MARKS: Array[Vector2] = [Vector2(44, 348), Vector2(381, 348), Vector2(412, 348)]
## Where he starts the walk, the map x he must pass to show nothing stopped him,
## and how long to try. The pole is at x 209 to 235.
const WALK_FROM := Vector2(150, 340)
const WALK_TO := 260.0
const WALK_FRAMES := 900

func _ready() -> void:
	await get_tree().process_frame
	await _check()
	get_tree().quit()

func _check() -> void:
	get_tree().change_scene_to_file("res://scenes/city1.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	var scene: Node = get_tree().current_scene
	var map: Sprite2D = scene.get_node("Map")
	var walls: Node = scene.get_node("Walls")
	var player: Node2D = scene.get_node("Player")
	var world: Vector2 = (map.texture.get_size() as Vector2) * map.scale
	var g: Dictionary = GRID.grid(world, walls)
	var seen: PackedByteArray = GRID.flood(g, player.global_position)

	# 1. The pole and the paint must be floor in the mask.
	var pole_middle: Vector2 = (POLE.position + POLE.size * 0.5) * map.scale
	var pole_cell: Vector2i = GRID.cell_of(pole_middle, g)
	var pole_free: bool = GRID.free_at(g, pole_cell.x, pole_cell.y)
	var pole_reach: bool = pole_free and seen[pole_cell.y * g.cols + pole_cell.x] == 1
	print("PROBE telephone pole at %s: free %s, reachable %s" % [POLE, pole_free, pole_reach])
	if not pole_free:
		print("PROBE *** the first telephone pole still stops him ***")
	for mark in PAINT_MARKS:
		var cell: Vector2i = GRID.cell_of(mark * map.scale, g)
		var free: bool = GRID.free_at(g, cell.x, cell.y)
		var reach: bool = free and seen[cell.y * g.cols + cell.x] == 1
		print("PROBE paint dash at %s: free %s, reachable %s" % [mark, free, reach])
		if not free:
			print("PROBE *** the paint at %s still stops him ***" % mark)

	# 2. Walk it with the keys: east along the road, past the pole.
	player.global_position = WALK_FROM * map.scale
	await get_tree().process_frame
	Input.action_press(&"right")
	# Walk until he is past the pole, or give up: a fixed number of frames is a
	# race against the frame rate, because the step per frame is not fixed.
	var frames: int = 0
	while frames < WALK_FRAMES and player.global_position.x / map.scale.x < WALK_TO:
		await get_tree().process_frame
		frames += 1
	Input.action_release(&"right")
	var reached: float = player.global_position.x / map.scale.x
	print("PROBE walking east from map x %.0f: reached x %.0f in %d frames, past the pole %s" % [
		WALK_FROM.x, reached, frames, "yes" if reached >= WALK_TO else "NO"])
	await _shoot("city_road_walk", 2)

func _shoot(shot_name: String, settle: int) -> void:
	for i in settle:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [SHOT_DIR, shot_name])
