extends Node

## Photographs the hero in the street: the still he shows while he stands, and one
## picture of the side walk, so the size, the ground contact and the two drawings
## can be compared at 640x480.
##
## HOW TO RUN (needs a display, so start Xvfb first):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/shoot_walk.gd tools_probe.gd
##     DISPLAY=:99 $GODOT --path . --display-driver x11 --rendering-driver vulkan --audio-driver Dummy
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

const SHOT_DIR := "/workspace/chats/d51f7dc8157b364d2a6a4c34/snapshots"

func _ready() -> void:
	await get_tree().process_frame
	await _run()
	get_tree().quit()

func _run() -> void:
	Game.reset_run()
	get_tree().change_scene_to_file("res://scenes/overworld.tscn")
	await get_tree().create_timer(2.0).timeout
	var player: CharacterBody2D = get_tree().current_scene.player

	await _shoot("stand_down")

	# The still faces the camera, so a left facing leaves it alone.
	player.facing_direction = Vector2.LEFT
	await _shoot("stand_left")

	# One walk picture: the strip is set by hand while the frame is held still,
	# because a real step would finish before the shot is taken.
	player.set_process(false)
	player.is_moving = true
	player.facing_direction = Vector2.RIGHT
	player._walk_time = 0.35
	player._process(0.0)
	await _shoot("walk_right")
	player.is_moving = false
	player.set_process(true)

func _shoot(shot_name: String) -> void:
	await get_tree().create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [SHOT_DIR, shot_name])
	print("PROBE walk shots: %s" % shot_name)
