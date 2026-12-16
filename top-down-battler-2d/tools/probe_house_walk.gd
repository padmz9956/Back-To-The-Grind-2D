extends Node

## Walks Theodore's whole house in a real scene session with real W/A/S/D key
## events: entry, study rug to the computer, bedroom rug to the bed, bathroom
## mat, kitchen lane and dining floor, living room rug, doormat and back to the
## entry. Reports a blocked tap, a failed leg, a frame with feet in a wall, or a
## missing/wrong hint at the bed or computer.
##
## Every step is a real key tap, like tools/probe_casino_walk.gd.
## Prints PROBE lines and a RESULT line. Nothing in the game references it.
##
## HOW TO RUN (headless is enough):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_house_walk.gd tools_probe.gd
##     $GODOT --headless --path . > /tmp/house_walk.log 2>&1
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid
##     grep -E "PROBE|RESULT" /tmp/house_walk.log

const SCALE: float = 1.5
const TOL: float = 2.8
const KEYS := {"left": KEY_A, "right": KEY_D, "up": KEY_W, "down": KEY_S}

## Every leg is a short axis-aligned walk: the target art x or y equals the
## previous leg's free axis, so the taps keep to the open floor and the rugs.
const ROUTE := [
	["entry to hall", Vector2(165, 300)],
	["hall up", Vector2(170, 300)],
	["study rug left", Vector2(170, 125)],
	["study rug front", Vector2(180, 125)],
	["computer", Vector2(198, 125)],
	["study rug left back", Vector2(170, 125)],
	["bedroom doorway", Vector2(170, 163)],
	["bedroom doorway in", Vector2(100, 163)],
	["bedroom floor", Vector2(100, 150)],
	["bed spot", Vector2(36, 150)],
	["bed foot", Vector2(36, 142)],
	["bedroom rug mid", Vector2(70, 142)],
	["bedroom rug top", Vector2(70, 120)],
	["bedroom rug right", Vector2(110, 120)],
	["bedroom floor right", Vector2(110, 150)],
	["bedroom doorway out", Vector2(110, 163)],
	["hall study side", Vector2(170, 163)],
	["hall near plant", Vector2(170, 180)],
	["hall by cabinet", Vector2(245, 180)],
	["bath passage", Vector2(318, 180)],
	["bath floor west", Vector2(318, 140)],
	["bath floor mid", Vector2(365, 140)],
	["bath mat side", Vector2(365, 121)],
	["bath mat", Vector2(385, 121)],
	["bath mat back", Vector2(365, 121)],
	["bath floor mid back", Vector2(365, 140)],
	["bath floor west back", Vector2(320, 140)],
	["bath passage back", Vector2(318, 175)],
	["hall by cabinet back", Vector2(245, 175)],
	["hall south", Vector2(245, 310)],
	["kitchen lane bottom", Vector2(302, 310)],
	["kitchen lane", Vector2(302, 282)],
	["kitchen floor", Vector2(348, 282)],
	["kitchen east", Vector2(370, 282)],
	["kitchen lane top back", Vector2(302, 282)],
	["kitchen lane bottom back", Vector2(302, 310)],
	["living room right", Vector2(100, 311)],
	["living rug top", Vector2(100, 288)],
	["living rug bottom", Vector2(100, 326)],
	["entry back", Vector2(165, 326)],
	["doormat", Vector2(165, 344)],
	["entry finish", Vector2(165, 320)],
]

var scene: Node
var walls: Node
var player: CharacterBody2D
var _problems: Array[String] = []
var _steps: int = 0
var _legs: int = 0
var _wall_frames: int = 0
var _first_wall: Vector2 = Vector2.INF
var _checking: bool = false

func _ready() -> void:
	Engine.time_scale = 3.0
	Engine.physics_ticks_per_second = 180
	await get_tree().process_frame
	await _run()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	get_tree().quit()

func _run() -> void:
	Game.reset_run()
	get_tree().change_scene_to_file("res://scenes/theodore_house.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	scene = get_tree().current_scene
	walls = scene.get_node("Walls")
	player = scene.get_node("Player")
	_checking = true
	print("PROBE start at art (%.2f, %.2f)" % [_art_pos().x, _art_pos().y])
	for entry in ROUTE:
		var label: String = entry[0]
		var target: Vector2 = entry[1]
		var r: Dictionary = await _steer(target, TOL)
		if r.result != "ok":
			_add("walk %s %s at art (%.2f, %.2f) heading for (%.0f, %.0f)" % [
				label, r.result, _art_pos().x, _art_pos().y, target.x, target.y])
			break
		_legs += 1
		var pos: Vector2 = _art_pos()
		if label == "computer" or label == "bed spot" or label == "bed foot":
			await _check_place(label)
		print("PROBE reached %-24s at art (%.2f, %.2f)" % [label, pos.x, pos.y])
	await get_tree().process_frame
	var hint = scene._hint
	if hint.visible:
		_add("hint still shown at the end: %s" % hint._label.text)
	else:
		print("PROBE hint hidden at the entry")
	_checking = false
	print("PROBE walked %d legs, %d taps, feet in wall %d frames%s" % [
		_legs, _steps, _wall_frames,
		"" if _first_wall == Vector2.INF \
			else " (first at art %.1f, %.1f)" % [_first_wall.x / SCALE, _first_wall.y / SCALE]])
	if _problems.is_empty():
		print("RESULT house_walk PASS: 0 problems")
	else:
		print("RESULT house_walk FAIL: %d problems" % _problems.size())
		for p in _problems:
			print("PROBE *** %s" % p)

func _check_place(label: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var hint = scene._hint
	var text: String = hint._label.text if hint.visible else ""
	if label == "computer":
		var ok: bool = scene._at_pc()
		print("PROBE at computer: _at_pc=%s hint=\"%s\"" % [str(ok), text])
		if not ok or not text.ends_with("USE THE COMPUTER"):
			_add("at the computer spot the hint/action is wrong: _at_pc=%s hint=%s" % [str(ok), text])
	else:
		var ok: bool = scene._at_bed()
		print("PROBE at %s: _at_bed=%s hint=\"%s\"" % [label, str(ok), text])
		if not ok or not text.ends_with("SLEEP IN BED"):
			_add("at %s the hint/action is wrong: _at_bed=%s hint=%s" % [label, str(ok), text])

## True while any of the nine points of the hero's foot box is inside a wall.
func _physics_process(_delta: float) -> void:
	if not _checking or player == null or not is_instance_valid(player):
		return
	var feet: Vector2 = player.global_position
	for dy in [0.0, -4.0, -8.0]:
		for dx in [-8.0, 0.0, 8.0]:
			var q: Vector2 = feet + Vector2(dx, dy)
			if walls.is_blocked(q):
				_wall_frames += 1
				if _first_wall == Vector2.INF:
					_first_wall = q
				return

func _art_pos() -> Vector2:
	return player.global_position / SCALE

func _press(action: String, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEYS[action]
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

## One real key press: hold the key until the step ends, then let go.
## Returns true when the step was refused or never started.
func _tap(action: String) -> bool:
	_press(action, true)
	var started: bool = false
	for i in 6:
		await get_tree().process_frame
		if player.is_moving:
			started = true
			break
	if started:
		var guard: int = 0
		while player.is_moving and guard < 60:
			await get_tree().process_frame
			guard += 1
	_press(action, false)
	_steps += 1
	return not started or float(player._blocked_retry) > 0.0

## Tap toward `target` on the longer axis until within `tol` on both axes.
func _steer(target: Vector2, tol: float) -> Dictionary:
	for guard in 900:
		var pos: Vector2 = _art_pos()
		var dx: float = target.x - pos.x
		var dy: float = target.y - pos.y
		if absf(dx) <= tol and absf(dy) <= tol:
			if player.is_moving:
				await get_tree().process_frame
				continue
			return {"result": "ok"}
		var action: String = ""
		if absf(dx) >= absf(dy):
			action = "right" if dx > 0.0 else "left"
		else:
			action = "down" if dy > 0.0 else "up"
		if await _tap(action):
			return {"result": "blocked", "action": action}
	return {"result": "stuck"}

func _add(text: String) -> void:
	_problems.append(text)
