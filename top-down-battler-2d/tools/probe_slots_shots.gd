extends Node

## Opens the casino, stands the hero in front of the JACKPOT bank and presses
## interact, then photographs the machine resting, spinning and settled.
##
## HOW TO RUN (there is no display on the build machine, so start Xvfb first):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_slots_shots.gd tools_probe.gd
##     DISPLAY=:99 $GODOT --path . --display-driver x11 --rendering-driver vulkan --audio-driver Dummy
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid
##
## Prints lines starting with PROBE. Nothing in the game references it.

const SHOT_DIR := "/workspace/chats/d51f7dc8157b364d2a6a4c34/snapshots"

## The carpet in front of the JACKPOT bank, in the art's own pixels.
const BAY := Vector2(520, 445)

func _ready() -> void:
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://scenes/casino.tscn")
	await get_tree().process_frame
	await get_tree().process_frame

	var scene: Node = get_tree().current_scene
	var map: Sprite2D = scene.get_node("Map")
	var player: Node2D = scene.get_node("Player")
	var screen: Control = scene.get_node("Menus/SlotScreen")
	Wallet.set_balance(10000, &"probe")

	player.global_position = BAY * map.scale
	# The banner names the room first and the camera eases to the hero: both take
	# a moment, and a shot taken now would show the name over the machine.
	var bank: String = await _shoot("slots_bank", 90)
	print("PROBE casino shot %s, hero at %s, bay at %s" % [
		bank, player.global_position.round(), (BAY * map.scale).round()])

	await _press("interact")
	for frame in 4:
		await get_tree().process_frame
	print("PROBE interact at the bank: machine visible %s" % screen.visible)
	if not screen.visible:
		get_tree().quit()
		return

	var open_shot: String = await _shoot("slots_open", 2)
	print("PROBE open shot %s, credits %s, bet %s" % [
		open_shot, screen._credits.text, screen._bet_value.text])

	screen._on_spin()
	await get_tree().create_timer(0.75).timeout
	var spin_shot: String = await _shoot("slots_spin", 1)
	print("PROBE spin shot %s, spinning %s" % [spin_shot, screen._spinning])

	await get_tree().create_timer(1.9).timeout
	var result_shot: String = await _shoot("slots_result", 1)
	print("PROBE result shot %s, win shown %s, credits %s, spinning %s" % [
		result_shot, screen._win_value.text, screen._credits.text, screen._spinning])
	print("PROBE wallet %s, last win %s" % [
		Wallet.money_text(), Wallet.format(screen.last_win_cents, true)])
	get_tree().quit()

## A real key press for one frame: an InputEventAction goes through the input
## path, so a scene's is_action_just_pressed() sees it the way it sees a key.
func _press(action: StringName) -> void:
	var down := InputEventAction.new()
	down.action = action
	down.pressed = true
	Input.parse_input_event(down)
	await get_tree().process_frame
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().process_frame

## Waits `settle` frames, then saves a shot called `name`.
func _shoot(name: String, settle: int) -> String:
	for i in settle:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path: String = "%s/%s.png" % [SHOT_DIR, name]
	get_viewport().get_texture().get_image().save_png(path)
	return path
