extends Node

## Checks the casino's slot banks: each bank is solid in the mask, the floor in
## front of each one can be reached from the entrance, and the interact key opens
## the machine from every bay.
##
## The bank rectangles come from tools/slot_banks.json, the same list the mask
## tool paints, so the mask cannot change under the probe.
##
## HOW TO RUN (there is no display on the build machine, so start Xvfb first):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_casino.gd tools_probe.gd
##     DISPLAY=:99 $GODOT --path . --display-driver x11 --rendering-driver vulkan --audio-driver Dummy
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid
##
## Prints lines starting with PROBE. Nothing in the game references it.

const GRID := preload("res://tools/walk_grid.gd")
const SHOT_DIR := "/workspace/chats/d51f7dc8157b364d2a6a4c34/snapshots"
const BANKS_PATH := "res://tools/slot_banks.json"

## The banks as boxes in the painting's own pixels, or an empty list if the file
## cannot be read: the caller then fails instead of passing on nothing.
func _banks() -> Array[Rect2]:
	var boxes: Array[Rect2] = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(BANKS_PATH))
	if data is not Dictionary or data.get("banks") == null:
		return boxes
	for box: Variant in data["banks"]:
		var x0: float = box[0]
		var y0: float = box[1]
		boxes.append(Rect2(x0, y0, float(box[2]) - x0, float(box[3]) - y0))
	return boxes

func _ready() -> void:
	await get_tree().process_frame
	await _check()
	get_tree().quit()

func _check() -> void:
	var banks: Array[Rect2] = _banks()
	if banks.is_empty():
		print("PROBE *** no banks in %s***" % BANKS_PATH)
		return

	get_tree().change_scene_to_file("res://scenes/casino.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	var scene: Node = get_tree().current_scene
	var map: Sprite2D = scene.get_node("Map")
	var walls: Node = scene.get_node("Walls")
	var player: Node2D = scene.get_node("Player")
	var world: Vector2 = (map.texture.get_size() as Vector2) * map.scale
	var g: Dictionary = GRID.grid(world, walls)
	var seen: PackedByteArray = GRID.flood(g, player.global_position)

	# 1. No bank may be walked over.
	for index in banks.size():
		var bank: Rect2 = banks[index]
		var centre: Vector2 = (bank.position + bank.size * 0.5) * map.scale
		var front: Vector2 = Vector2(centre.x, (bank.end.y + 10.0) * map.scale.y)
		# The nearest floor he can reach, in front of the bank, as a second look
		# at the aisle: a bank with no floor near it could never be played.
		var stand: Vector2 = GRID.nearest(seen, g, front, 400.0)
		print("PROBE bank %d: solid in the mask %s, nearest floor he can reach %s" % [
			index, walls.is_blocked(centre), stand])
		if not walls.is_blocked(centre):
			print("PROBE *** bank %d can be walked over ***" % index)

	# 2. Every bay must be floor he can reach from the door, and the machine must
	# open from it on the interact key.
	for bay: Vector2 in scene.SLOT_BAYS:
		var spot: Vector2 = bay * map.scale
		var cell: Vector2i = GRID.cell_of(spot, g)
		var reach: bool = seen[cell.y * g.cols + cell.x] == 1
		player.global_position = spot
		await get_tree().process_frame
		print("PROBE bay %s: reachable %s, at the slots %s" % [bay, reach, scene._at_slots()])
		if not reach:
			print("PROBE *** bay %s is not floor he can reach ***" % bay)
			continue
		await _press_interact()
		var opened: bool = scene._slot_screen.visible
		print("PROBE bay %s: machine open on the interact key %s" % [bay, opened])
		if not opened:
			print("PROBE *** the machine did not open at %s ***" % bay)
		scene._slot_screen.close()
		await get_tree().process_frame

	# 3. A picture of the floor in front of the lower left bank.
	player.global_position = scene.SLOT_BAYS[2] * map.scale
	await _shoot("casino_slot_bay", 30)

func _press_interact() -> void:
	var down := InputEventKey.new()
	down.physical_keycode = KEY_SPACE
	down.pressed = true
	Input.parse_input_event(down)
	await get_tree().process_frame
	var up := InputEventKey.new()
	up.physical_keycode = KEY_SPACE
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().process_frame

func _shoot(shot_name: String, settle: int) -> void:
	for i in settle:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [SHOT_DIR, shot_name])
