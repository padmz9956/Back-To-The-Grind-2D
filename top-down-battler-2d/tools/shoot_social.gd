extends Node

## Photographs the standoff menu in front of a fight: the four answers, the
## phrase list and the item list, so the labels can be read at 640x480.
##
## HOW TO RUN (needs a display, so start Xvfb first):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/shoot_social.gd tools_probe.gd
##     DISPLAY=:99 $GODOT --path . --display-driver x11 --rendering-driver vulkan --audio-driver Dummy
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

const SHOT_DIR := "/workspace/chats/d51f7dc8157b364d2a6a4c34/snapshots"
const PHRASES := preload("res://scripts/social/phrases.gd")

func _ready() -> void:
	await get_tree().process_frame
	await _run()
	get_tree().quit()

func _run() -> void:
	Game.reset_run()
	get_tree().change_scene_to_file("res://scenes/overworld.tscn")
	await get_tree().create_timer(3.0).timeout
	var scene: Node = get_tree().current_scene
	var npc: CharacterBody2D = scene.npcs[0]
	var player: CharacterBody2D = scene.get_node("Player")
	# Stood in front of him, facing him, so the shot is the moment the menu opens.
	player.global_position = npc.global_position + Vector2(0, 34)
	player.facing_direction = Vector2.UP
	await get_tree().create_timer(0.4).timeout
	await _shoot("social_0_street")

	scene.start_conversation(npc)
	var box: Node = scene.get_node("DialogueBox")
	var presses: int = 0
	while box.is_displaying and not box.asking and presses < 30:
		await _press_interact()
		presses += 1
	await get_tree().create_timer(0.4).timeout
	print("PROBE social shots: menu %s" % str(_labels(box)))
	await _shoot("social_1_menu")

	box._choose(&"social")
	await get_tree().create_timer(0.4).timeout
	print("PROBE social shots: phrases %s" % str(_labels(box)))
	await _shoot("social_2_phrases")

	box._choose(&"back")
	await get_tree().create_timer(0.3).timeout
	# Four usable items, so the shot shows a page with MORE under it.
	for id in [&"tupperware", &"lukewarm_coffee", &"stale_donut", &"energy_drink"]:
		Inventory.add_item(ItemDB.item(id))
	box._choose(&"item")
	await get_tree().create_timer(0.4).timeout
	print("PROBE social shots: items %s" % str(_labels(box)))
	await _shoot("social_3_items")

	# A phrase that lands, with the die forced, so the shot shows the reply and
	# the standing under it.
	box._choose(&"back")
	await get_tree().create_timer(0.3).timeout
	box._choose(&"social")
	await get_tree().create_timer(0.3).timeout
	scene._try_phrase(npc, PHRASES.CALM, 20)
	# The first line has finished typing by now, so each press moves one line on:
	# two presses land on the standing line, with the reply still above it.
	await get_tree().create_timer(1.2).timeout
	for step in 3:
		await _press_interact()
		await get_tree().create_timer(0.3).timeout
	await get_tree().create_timer(0.5).timeout
	print("PROBE social shots: result %s" % str(box.get("_lines")))
	await _shoot("social_4_result")

func _labels(box: Node) -> Array[String]:
	var out: Array[String] = []
	for button in box.get("_choice_buttons"):
		out.append(String(button.text))
	return out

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
