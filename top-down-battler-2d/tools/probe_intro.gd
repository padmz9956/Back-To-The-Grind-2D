extends Node

## Starts the new-game cutscene, photographs it while the park fades in and while
## Theodore speaks, then presses through the lines with the interact key and
## reports the scene the game hands over to and where the hero stands.
##
## HOW TO RUN (there is no display on the build machine, so start Xvfb first):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_intro.gd tools_probe.gd
##     DISPLAY=:99 $GODOT --path . --display-driver x11 --rendering-driver vulkan --audio-driver Dummy
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid
##
## Prints lines starting with PROBE. Nothing in the game references it.

const SHOT_DIR := "/workspace/chats/d51f7dc8157b364d2a6a4c34/snapshots"

## Seconds after the intro scene loads: the fade has just started, and the box is
## up on the third line of typing.
const SHOT_FADE_AT: float = 0.35
const SHOT_LINES_AT: float = 2.5

func _ready() -> void:
	await get_tree().process_frame
	# From the title screen, the way a player starts: NEW GAME holds the focus, so
	# one press of the accept key is the whole of it.
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	await _press_key(KEY_SPACE)
	await get_tree().process_frame
	await get_tree().process_frame
	var intro: Node = get_tree().current_scene
	print("PROBE NEW GAME opened %s, chips %s" % [intro.name, _chips()])
	var fade: ColorRect = intro.get_node("Fade/Screen")
	var box: Node = intro.get_node("DialogueBox")

	await get_tree().create_timer(SHOT_FADE_AT).timeout
	print("PROBE intro at %.2f s: black cover at alpha %.2f, dialogue up %s" % [
		SHOT_FADE_AT, fade.color.a, box.is_displaying])
	await _shoot("intro_fade", 1)

	await get_tree().create_timer(SHOT_LINES_AT - SHOT_FADE_AT).timeout
	print("PROBE intro at %.2f s: black cover at alpha %.2f, dialogue up %s, line '%s', chips %s" % [
		SHOT_LINES_AT, fade.color.a, box.is_displaying,
		box.get_node("Root/Frame/Inner/BottomText").text, _chips()])
	await _shoot("intro_lines", 1)

	# Real interact presses, spaced enough for the typewriter to finish a line.
	# Every line the box prints is kept, so the words can be read back here.
	var presses: int = 0
	var said: Array[String] = []
	while presses < 24 and get_tree().current_scene == intro:
		await _press_key(KEY_SPACE)
		await get_tree().create_timer(0.9).timeout
		presses += 1
		# The last press leaves the scene, and the box with it.
		if not is_instance_valid(box):
			break
		var label: Label = box.get_node("Root/Frame/Inner/BottomText")
		var print_now: String = String(label.text)
		if print_now != "" and not said.has(print_now):
			said.append(print_now)
			# The words are wrapped at the label's own width and measured, so a line
			# that needs more rows or more width than the box has shows up here.
			var font: Font = label.get_theme_font(&"font")
			var drawn: Vector2 = font.get_multiline_string_size(label.text,
				HORIZONTAL_ALIGNMENT_LEFT, label.size.x, label.get_theme_font_size(&"font"))
			print("PROBE line %d chars: %.0fx%.0f px drawn in a %.0fx%.0f box, fits %s" % [
				print_now.length(), drawn.x, drawn.y, label.size.x, label.size.y,
				"yes" if drawn.y <= label.size.y else "NO"])
			# The longest line is photographed once the typewriter has shown all of
			# it, so the words can be seen inside the frame.
			if print_now.length() > 80:
				var typing: int = 0
				while typing < 120 and label.visible_characters != -1:
					await get_tree().process_frame
					typing += 1
				await _shoot("intro_longest", 1)
	print("PROBE lines read back, %d of 3: %s" % [said.size(), said])

	var landed: Node = get_tree().current_scene
	var player: Node2D = landed.get_node_or_null("Player")
	var stood: String = "no hero"
	if player != null:
		stood = str(player.global_position.round())
	print("PROBE after %d presses: in %s, hero at %s, chips %s" % [presses, landed.name, stood, _chips()])
	var town_cam: Camera2D = landed.get_node_or_null("Player/Camera")
	print("PROBE town camera zoom %.3f, the game's own %.3f" % [
		town_cam.zoom.x if town_cam != null else 0.0, Settings.camera_zoom()])
	await _shoot("intro_game_start", 40)

	# A second run: the same cutscene, left at once with the skip key.
	get_tree().change_scene_to_file("res://scenes/intro.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	var second: Node = get_tree().current_scene
	var intro_cam: Camera2D = second.get_node("Camera")
	var first_zoom: float = intro_cam.zoom.x
	# A player on a bigger window: both the cutscene and the town must follow it.
	Settings.set_window_size(Vector2i(1280, 960))
	await get_tree().process_frame
	await get_tree().process_frame
	var wider_zoom: float = intro_cam.zoom.x
	var began: int = Time.get_ticks_msec()
	await get_tree().create_timer(0.5).timeout
	await _press_key(KEY_ESCAPE)
	var waited: int = 0
	while waited < 300 and get_tree().current_scene == second:
		await get_tree().process_frame
		waited += 1
	# The change is deferred: current_scene is empty for a frame in the middle.
	await get_tree().process_frame
	await get_tree().process_frame
	var wide_town_cam: Camera2D = get_tree().current_scene.get_node_or_null("Player/Camera")
	print("PROBE zoom %.3f at the first window, then cutscene %.3f and town %.3f, Settings %.3f" % [
		first_zoom, wider_zoom, wide_town_cam.zoom.x if wide_town_cam != null else 0.0,
		Settings.camera_zoom()])
	print("PROBE skip at 0.5 s: in %s after %.2f s" % [
		get_tree().current_scene.name, (Time.get_ticks_msec() - began) / 1000.0])
	Settings.set_window_size(Settings.CANVAS)

	# The cutscene held the one-menu gate; the pause menu must work again after it.
	await _press_key(KEY_TAB)
	await get_tree().process_frame
	print("PROBE pause menu in the town after the skip: paused %s" % get_tree().paused)
	get_tree().quit()

## Which of the four street chips is on screen, in the corner order they are
## built: money, bills, clock and level.
func _chips() -> String:
	var out: Array[String] = []
	for path in ["/root/Wallet", "/root/Bills", "/root/GameClock", "/root/Stats"]:
		var owner: Node = get_node_or_null(path)
		var hud: CanvasLayer = owner.get("hud") if owner != null else null
		out.append("%s %s" % [path.get_file(), "on" if hud != null and hud.visible else "off"])
	return ", ".join(out)

## A real key press for one frame, the way a keyboard sends it: the game reads
## its actions through the input map, so a bare action name would not do.
func _press_key(key: Key) -> void:
	var down := InputEventKey.new()
	down.keycode = key
	down.physical_keycode = key
	down.pressed = true
	Input.parse_input_event(down)
	await get_tree().process_frame
	var up := InputEventKey.new()
	up.keycode = key
	up.physical_keycode = key
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().process_frame

func _shoot(shot_name: String, settle: int) -> void:
	for i in settle:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [SHOT_DIR, shot_name])
