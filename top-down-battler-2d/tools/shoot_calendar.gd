extends Node

## Photographs the phone's home screen, calendar and notices pages with a few
## dates registered, so the grid and the markers can be seen at 640x480.
##
## HOW TO RUN (needs a display, so start Xvfb first):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/shoot_calendar.gd tools_probe.gd
##     DISPLAY=:99 $GODOT --path . --display-driver x11 --rendering-driver vulkan --audio-driver Dummy
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

const SHOT_DIR := "/workspace/chats/d51f7dc8157b364d2a6a4c34/snapshots"

func _ready() -> void:
	await get_tree().process_frame
	await _run()
	get_tree().quit()

func _run() -> void:
	Game.reset_run()
	# A few dates to look at: two this season and one next season.
	var events: Node = get_node("/root/CalendarEvents")
	events.add_yearly(&"fair", "Harvest Fair", 2, 12)
	events.add_yearly(&"market", "Market Day", 2, 19)
	events.add_yearly(&"frost", "First Frost", 3, 2)
	events.add_once(&"visitor", "The Inspector Calls", 9)
	get_tree().change_scene_to_file("res://scenes/overworld.tscn")
	await get_tree().create_timer(1.2).timeout
	var phone: Node = get_node("/root/Phone")
	phone.open()
	await _shoot("phone_calendar_home")
	phone._open_app(&"calendar")
	await _shoot("phone_calendar_page")
	# The season ahead, with its own dates.
	phone._shift_season(1)
	await _shoot("phone_calendar_next")
	phone._open_app(&"notices")
	await _shoot("phone_calendar_notices")
	phone.close()

func _shoot(shot_name: String) -> void:
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [SHOT_DIR, shot_name])
	print("PROBE calendar shots: %s" % shot_name)
