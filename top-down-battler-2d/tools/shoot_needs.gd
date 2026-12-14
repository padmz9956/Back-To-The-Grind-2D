extends Node

## Photographs the body meters: the chip on the street, the pause menu with no
## SLEEP row, the hero stood at the bed, and the banner after a night in it.
##
## HOW TO RUN (needs a display, so start Xvfb first):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/shoot_needs.gd tools_probe.gd
##     DISPLAY=:99 $GODOT --path . --display-driver x11 --rendering-driver vulkan --audio-driver Dummy
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

const SHOT_DIR := "/workspace/chats/d51f7dc8157b364d2a6a4c34/snapshots"

func _ready() -> void:
	await get_tree().process_frame
	await _run()
	get_tree().quit()

func _run() -> void:
	get_tree().change_scene_to_file("res://scenes/theodore_house.tscn")
	await get_tree().create_timer(3.6).timeout
	# A hungry hero with a full drink and a fresh sleep: one red bar and two gold.
	Needs.set_all(18, 64, 100)
	await get_tree().create_timer(0.3).timeout
	await _shoot("needs_1_chip")

	var pause: Node = get_node_or_null("/root/PauseMenu")
	if pause == null:
		print("PROBE needs shots: no pause menu")
		return
	pause.open()
	await get_tree().create_timer(0.4).timeout
	print("PROBE needs shots: menu rows %s" % str(_row_labels(pause)))
	await _shoot("needs_2_menu")
	pause.close()
	await get_tree().create_timer(0.4).timeout

	# Walk up to the bed and get in: the bed is a place, so the shot shows the
	# hero standing at it before the night passes.
	var scene: Node = get_tree().current_scene
	scene.player.global_position = scene._map_to_world(scene.BED_MAP)
	scene.player.facing_direction = Vector2.UP
	await get_tree().create_timer(0.4).timeout
	await _shoot("needs_3_bed")

	await _press_interact()
	await get_tree().create_timer(0.5).timeout
	print("PROBE needs shots: after the bed clock %s, meters %s" % [
		GameClock.clock_text(), Needs.summary()])
	await _shoot("needs_4_slept")

func _row_labels(pause: Node) -> PackedStringArray:
	var labels: PackedStringArray = []
	for button in pause._buttons:
		labels.append(String(button.text))
	return labels

func _press_interact() -> void:
	var down := InputEventKey.new()
	down.keycode = KEY_SPACE
	down.physical_keycode = KEY_SPACE
	down.pressed = true
	Input.parse_input_event(down)
	await get_tree().create_timer(0.1).timeout
	var up := InputEventKey.new()
	up.keycode = KEY_SPACE
	up.physical_keycode = KEY_SPACE
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().create_timer(0.1).timeout

func _shoot(shot_name: String) -> void:
	await get_tree().create_timer(0.1).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [SHOT_DIR, shot_name])
