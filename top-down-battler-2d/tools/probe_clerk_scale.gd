extends Node

## Stands the hero beside the clerk at the MART counter and photographs them, so
## the two drawn heights can be seen and measured in one picture.
##
## HOW TO RUN (there is no display on the build machine, so start Xvfb first):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_clerk_scale.gd tools_probe.gd
##     DISPLAY=:99 $GODOT --path . --display-driver x11 --rendering-driver vulkan --audio-driver Dummy
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid
##
## Prints lines starting with PROBE. Nothing in the game references it.

const SHOT_DIR := "/workspace/chats/d51f7dc8157b364d2a6a4c34/snapshots"

## A pixel this far from the same pixel with the body hidden counts as the body.
## The floor under them is flat, so only the body changes.
const BODY_STEP: int = 18

func _ready() -> void:
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://scenes/mart.tscn")
	await get_tree().process_frame
	await get_tree().process_frame

	var scene: Node = get_tree().current_scene
	var player: Node2D = scene.get_node("Player")
	var clerk: Node2D = scene.get_node("Shopkeeper")

	# The floor in front of the counter, one step below and to the clerk's left,
	# so both bodies are fully in frame.
	player.global_position = clerk.global_position + Vector2(-34, 46)
	# The room banner and the camera ease both take a moment, and the first shot
	# would catch the banner over the counter.
	for _frame in 40:
		await get_tree().process_frame

	var both: Image = await _shoot("clerk_scale")
	# One body hidden per shot: the difference against the first picture is that
	# body alone, so its height is measured from what is drawn.
	clerk.visible = false
	var without_clerk: Image = await _shoot("clerk_scale_no_clerk")
	clerk.visible = true
	player.visible = false
	var without_hero: Image = await _shoot("clerk_scale_no_hero")
	print("PROBE on screen: clerk %d px tall, hero %d px tall" % [
		_changed_rect(both, without_clerk).size.y, _changed_rect(both, without_hero).size.y])
	get_tree().quit()

## Waits for the frame to be drawn, then saves and returns the screen.
func _shoot(shot_name: String) -> Image:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	image.save_png("%s/%s.png" % [SHOT_DIR, shot_name])
	return image

## The box around every pixel that differs between two shots of the same view.
func _changed_rect(a: Image, b: Image) -> Rect2i:
	var box := Rect2i()
	for y in a.get_height():
		for x in a.get_width():
			if _changed(a, b, x, y):
				var point := Rect2i(x, y, 1, 1)
				box = point if box.size == Vector2i.ZERO else box.merge(point)
	return box

func _changed(a: Image, b: Image, x: int, y: int) -> bool:
	var pa: Color = a.get_pixel(x, y)
	var pb: Color = b.get_pixel(x, y)
	return absf(pa.r - pb.r) * 255.0 > BODY_STEP \
		or absf(pa.g - pb.g) * 255.0 > BODY_STEP \
		or absf(pa.b - pb.b) * 255.0 > BODY_STEP
