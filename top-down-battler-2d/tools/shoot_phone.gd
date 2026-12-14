extends Node

## Photographs the prototype cellphone: the home screen, a text thread, the mail,
## the bank, the internet and the phrase list, so the design can be read at
## 640x480.
##
## HOW TO RUN (needs a display, so start Xvfb first):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/shoot_phone.gd tools_probe.gd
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
	await get_tree().create_timer(3.0).timeout
	var phone: Node = get_node_or_null("/root/Phone")
	if phone == null:
		print("PROBE phone shots: no phone autoload")
		return
	# A statement to read: a shift, a coffee and one spin, so the texts and the
	# feed letter have a real day to quote, and one bill still owed.
	Wallet.add(12000, &"stamp_pay")
	Wallet.spend(350, &"coffee")
	Wallet.spend(500, &"slot_bet")
	Wallet.add(2500, &"slot_win")
	phone.open()
	await _shoot("phone_1_home")

	phone._on_row(&"app:texts")
	await _shoot("phone_2_texts")
	phone._on_row(&"thread:mom")
	await _shoot("phone_3_thread")
	phone._back()
	phone._on_row(&"thread:casino")
	await _shoot("phone_3b_casino_thread")

	phone._go_home()
	phone._on_row(&"app:mail")
	await _shoot("phone_4_mail")
	phone._on_row(&"mail:power")
	await _shoot("phone_5_mail_open")

	phone._go_home()
	phone._on_row(&"app:bank")
	await _shoot("phone_6_bank")
	phone._on_row(&"app:bills")
	await _shoot("phone_6b_bills")

	phone._go_home()
	phone._on_row(&"app:web")
	await _shoot("phone_7_web")
	phone._on_row(&"site:city")
	await _shoot("phone_8_city_hall")
	phone._back()
	phone._on_row(&"site:academy")
	await _shoot("phone_8b_academy")

	phone._go_home()
	phone._on_row(&"app:phrases")
	await _shoot("phone_9_phrases")

	# The GPS: the two levels, the places inside the town, one place chosen, and
	# the city's own places.
	phone._go_home()
	phone._on_row(&"app:gps")
	await _shoot("phone_10_gps")
	phone._map._open_places()
	await _shoot("phone_11_gps_places")
	phone._map._select_place(0)
	await _shoot("phone_12_gps_place")
	phone._map._back_page()
	phone._map._select_level("city1")
	await _shoot("phone_13_gps_city")
	phone._map._open_places()
	await _shoot("phone_14_gps_city_places")

func _shoot(shot_name: String) -> void:
	await get_tree().create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [SHOT_DIR, shot_name])
	print("PROBE phone shots: %s" % shot_name)
