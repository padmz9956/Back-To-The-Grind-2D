extends Node

## Checks that a hero whose feet are inside a wall gets back onto open ground and
## can walk again, and that a hero on clear ground is left where he stands. The
## trap spot is found by asking the walls, so the check still means something
## after the mask is opened up: it is the kind of place a save or a doorstep can
## hand him over to.
##
## Nothing in the game references it.
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_city_stuck.gd tools_probe.gd
##     $GODOT --path . --headless --quit-after 900
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

var _failed: int = 0

func _ready() -> void:
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://scenes/city1.tscn")
	await get_tree().create_timer(0.8).timeout
	var scene: Node = get_tree().current_scene
	var map: Sprite2D = scene.get_node("Map")
	var walls: Node = scene.get_node("Walls")
	var player: CharacterBody2D = scene.get_node("Player")

	# A spot with his feet in a wall, if the map still has one.
	var trap: Vector2 = Vector2.INF
	for y in range(370, 430, 2):
		for x in range(20, 260, 2):
			var at: Vector2 = Vector2(x, y) * map.scale
			# Well inside a wall, not brushing one by a pixel: a hero who only
			# touches a fence is not stuck, and needs no escape.
			if bool(walls.is_foot_blocked(at)) \
					and bool(walls.is_foot_blocked(at + Vector2(0, -3) * map.scale)) \
					and bool(walls.is_foot_blocked(at + Vector2(0, 3) * map.scale)):
				trap = at
				break
		if trap != Vector2.INF:
			break
	if trap == Vector2.INF:
		print("PROBE stuck: no spot with his feet in a wall left in the city")
		_finish(player, map)
		return
	player.global_position = trap
	_check(bool(walls.is_foot_blocked(player.global_position)),
			"the spot starts with his feet in the kerb")
	await get_tree().create_timer(1.2).timeout
	_check(not bool(walls.is_foot_blocked(player.global_position)),
			"he is moved out of the kerb on his own")
	var freed_at: Vector2 = player.global_position
	print("PROBE stuck: escaped to map %s" % [str(freed_at / map.scale)])

	# And he can walk again: one of the four ways must take him somewhere.
	var moved: float = 0.0
	for key in [&"right", &"left", &"up", &"down"]:
		var before: Vector2 = player.global_position
		Input.action_press(key)
		await get_tree().create_timer(0.4).timeout
		Input.action_release(key)
		moved = maxf(moved, player.global_position.distance_to(before))
	_check(moved > 20.0, "he walks again after the escape (%.0f px)" % moved)
	_finish(player, map)

func _finish(player: CharacterBody2D, map: Sprite2D) -> void:
	# Clear ground: he stays where he is put. The step he was in is ended first,
	# or he walks on from the spot the check put him in.
	player.is_moving = false
	player.velocity = Vector2.ZERO
	var clear: Vector2 = Vector2(300, 340) * map.scale
	player.global_position = clear
	await get_tree().create_timer(1.0).timeout
	_check(player.global_position.distance_to(clear) < 2.0,
			"a hero on clear ground is not moved")

	print("PROBE city stuck: %d failed" % _failed)
	get_tree().quit()

func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
	print("PROBE stuck: %s %s" % ["ok  " if ok else "FAIL", what])
