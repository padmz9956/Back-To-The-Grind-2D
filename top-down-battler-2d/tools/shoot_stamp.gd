extends Node

## Plays one full stamp shift in the running game and saves a picture of each
## sheet, of the shut desk's banner and of the pay line, for a look with a human
## eye. The probe checks the numbers; this tool only shows them.
##
## Each sheet is stamped on purpose: the first on the band's centre for a clean
## stamp, the second far off it for a smudge, the third just inside the band for
## a plain stamp, so the pay line shows all three.
##
## WAITS ARE IN SECONDS, NOT FRAMES: this window renders far faster than sixty
## frames a second, so a count of frames says nothing about how long the banner
## or the marker has been running.
##
## HOW TO RUN (there is no display on the build machine, so start Xvfb first):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/shoot_stamp.gd tools_probe.gd
##     DISPLAY=:99 $GODOT --path . --display-driver x11 --rendering-driver vulkan --audio-driver Dummy
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

const JOB := preload("res://scripts/economy/stamp_job.gd")
const SHOT_DIR := "/workspace/chats/d51f7dc8157b364d2a6a4c34/snapshots"

## How far from the band's centre each sheet is stamped, and how close the
## marker must be to that aim before the press.
const AIMS: Array[float] = [0.0, 0.5, 0.06]
const AIM_TOLERANCE: Array[float] = [0.02, 0.03, 0.015]

func _ready() -> void:
	await get_tree().process_frame
	await _run()
	get_tree().quit()

func _run() -> void:
	get_tree().change_scene_to_file("res://scenes/office.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	var scene: Node = get_tree().current_scene
	var player: CharacterBody2D = scene.get_node("Player")
	var screen: Control = scene._stamp_screen
	player.global_position = scene._map_to_world(scene.STAMP_DESK)
	player.facing_direction = Vector2.UP

	# The shut desk, once its banner has finished fading in: the fade is 0.25 s
	# and the banner holds for 2.2 s, so this sits well inside the hold.
	GameClock.set_time(3, 0)
	await get_tree().process_frame
	await _press_interact()
	await get_tree().create_timer(0.5).timeout
	await _shoot("stamp_1_shut_banner")

	# Let the shut banner finish and go away before the clock is moved to the
	# morning: a player would wait that long anyway, and a picture should not show
	# a shut desk over an open one. The banner takes 3.15 s from showing.
	await get_tree().create_timer(3.0).timeout

	# Open for business, then a picture of each sheet a quarter of a second into
	# its sweep, so the marker is clear of the bar's left edge.
	GameClock.set_time(10, 0)
	await get_tree().process_frame
	await _press_interact()
	for sheet in JOB.SHEETS:
		# The sheet's own sweep, not the beat the last stamp is read in: a press
		# during the beat lands on a disabled button and is lost.
		var wait: int = 0
		while not screen._live and wait < 60:
			await get_tree().create_timer(0.05).timeout
			wait += 1
		await get_tree().create_timer(0.25).timeout
		await _shoot("stamp_%d_sheet%d" % [sheet + 2, sheet + 1])
		await _aim_and_stamp(screen, AIMS[sheet], AIM_TOLERANCE[sheet])

	# The pay line, after the last sheet's beat.
	var frames: int = 0
	while not screen._paid and frames < 100:
		await get_tree().create_timer(0.05).timeout
		frames += 1
	await get_tree().create_timer(0.2).timeout
	await _shoot("stamp_5_pay")
	print("PROBE shots: %d sheets %s, pay line '%s'" % [
		screen._results.size(), str(screen._results), screen._toast.text])

## Wait for the marker to stand `offset` from the band's centre, then stamp
## there: 0 is a clean stamp, 0.06 a plain stamp and 0.5 a smudge.
func _aim_and_stamp(screen: Control, offset: float, tolerance: float) -> void:
	var tries: int = 0
	while screen._live and tries < 600:
		if absf(absf(screen._marker - screen._job.band_centre()) - offset) <= tolerance:
			break
		await get_tree().process_frame
		tries += 1
	screen._stamp_button.grab_focus()
	await _press_interact()

func _press_interact() -> void:
	var down := InputEventKey.new()
	down.physical_keycode = KEY_SPACE
	down.keycode = KEY_SPACE
	down.pressed = true
	Input.parse_input_event(down)
	await get_tree().process_frame
	var up := InputEventKey.new()
	up.physical_keycode = KEY_SPACE
	up.keycode = KEY_SPACE
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().process_frame

func _shoot(shot_name: String) -> void:
	for _frame in 2:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [SHOT_DIR, shot_name])
