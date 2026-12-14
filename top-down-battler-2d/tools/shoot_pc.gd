extends Node

## Photographs the bedroom computer: the desktop, an icon chosen, and the room
## with the monitor shut, so the layout can be read at 640x480.
##
## HOW TO RUN (needs a display, so start Xvfb first):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/shoot_pc.gd tools_probe.gd
##     DISPLAY=:99 $GODOT --path . --display-driver x11 --rendering-driver vulkan --audio-driver Dummy
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

const SHOT_DIR := "/workspace/chats/d51f7dc8157b364d2a6a4c34/snapshots"
const PC := preload("res://scripts/ui/pc_screen.gd")

func _ready() -> void:
	await get_tree().process_frame
	await _run()
	get_tree().quit()

func _run() -> void:
	Game.reset_run()
	GameClock.set_time(10, 0)
	get_tree().change_scene_to_file("res://scenes/theodore_house.tscn")
	await get_tree().create_timer(2.0).timeout
	var scene: Node = get_tree().current_scene
	scene.player.global_position = scene._map_to_world(scene.BED_MAP)
	await get_tree().create_timer(0.5).timeout
	await _shoot("pc_4_bed_hint")
	scene.player.global_position = scene._map_to_world(scene.PC_MAP)
	await get_tree().create_timer(0.4).timeout
	await _shoot("pc_3_desk")

	scene._pc_screen.open()
	await _shoot("pc_1_home")
	scene._pc_screen._on_icon(PC.APPS[1])
	await _shoot("pc_5_notes")
	scene._pc_screen._close_app()
	scene._pc_screen._on_icon(PC.APPS[2])
	await _shoot("pc_6_mail")
	(scene._pc_screen._app_body.get_child(0) as Button).pressed.emit()
	await _shoot("pc_7_letter")
	scene._pc_screen._close_app()
	scene._pc_screen._on_icon(PC.APPS[3])
	await _shoot("pc_2_chosen")
	scene._pc_screen.close()
	await get_tree().create_timer(0.3).timeout

func _shoot(shot_name: String) -> void:
	await get_tree().create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [SHOT_DIR, shot_name])
	print("PROBE pc shots: %s" % shot_name)
