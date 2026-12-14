extends Node

## Walks the hero off every road or sandy path in a map, in four directions, and
## reports every spot where a thin line in his way stops him before he clears it.
## He starts on the road and walks towards the pavement: that is the walk the
## player makes when he steps off a kerb.
##
## A thick blocker is a car, a planter or a building: he is meant to stop there,
## so those spots are skipped, as is a line that has no road on its near side
## (a bench rail has paving on both sides, so it is not a kerb).
##
## It REPORTS and does not pass or fail. Every stop it can still find is a drawn
## object standing on the kerb - a pole, a parked car, a window edge - and
## stopping there is right. A fail line would stay red for good and say nothing,
## so the count and the spots are printed for a person to read instead.
##
## The scan reads the collision boxes the scene built, copied into a grid once, so
## a sweep of the whole map is quick. The walks themselves use the real body.
##
## Nothing in the game references it.
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_kerb_crossings.gd tools_probe.gd
##     $GODOT --path . --headless --quit-after 60000
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

## The maps to sweep, the colour of their roads or paths (sampled from the art),
## and how far a pixel may be from that colour and still be road.
const MAPS: Array = [
	{"scene": "res://scenes/city1.tscn", "name": "city1",
		"paths": [Color8(121, 126, 130)], "tolerance": 14},
	{"scene": "res://scenes/overworld.tscn", "name": "overworld",
		"paths": [Color8(213, 182, 128), Color8(161, 154, 138)], "tolerance": 12},
]
## Sample the map every 8 map px. A wall shorter than that could sit between two
## samples, but every kerb these maps draw is longer.
const STRIDE: int = 8
## The four ways he can step, with the input action that walks it.
const STEPS: Array = [[&"up", Vector2(0, -1)], [&"down", Vector2(0, 1)],
	[&"left", Vector2(-1, 0)], [&"right", Vector2(1, 0)]]

# Long enough to walk a step off the kerb at the slowest pace a needs bar gives
# him: a spot that runs out of time is not a stop, so the wait is generous.
const WALK_SECONDS: float = 0.8
## A line this thin in his way is a kerb or a mark, not something drawn.
const THIN_MAP: float = 14.0
## Only walk from a road pixel this close to the line: further off he is not
## stepping off the kerb, and the walk would need time he does not have.
const NEAR_MAP: float = 20.0

## The scene's own collision boxes, as a cell grid: [y][x] true for solid.
var _solid: Array = []
var _cols: int = 0
var _rows: int = 0
var _cell_world: float = 1.0

func _ready() -> void:
	await get_tree().process_frame
	for spec in MAPS:
		var stops: Array = await _sweep(spec)
		print("PROBE kerb: %s: %d spots stop him" % [spec["name"], stops.size()])
		for stop in stops:
			print("PROBE kerb: %s stopped at map %s" % [spec["name"], str(stop)])
	get_tree().quit()

## Try the walk from every road pixel of the map, four ways.
func _sweep(spec: Dictionary) -> Array:
	get_tree().change_scene_to_file(spec["scene"])
	await get_tree().create_timer(0.8).timeout
	var scene: Node = get_tree().current_scene
	var map: Sprite2D = scene.get_node("Map")
	var walls: Node = scene.get_node("Walls")
	var player: CharacterBody2D = scene.get_node("Player")
	var art: Image = map.texture.get_image()
	_build_grid(walls, map)
	var stops: Array = []
	for y in range(0, art.get_height(), STRIDE):
		for x in range(0, art.get_width(), STRIDE):
			var here: Vector2 = Vector2(x, y)
			if not _is_path(art, here, spec) or _blocked(here * map.scale):
				continue
			for step in STEPS:
				var way: Vector2 = step[1]
				var start: float = _thin_line_at(here, way, map)
				if start < 0.0 or start > NEAR_MAP:
					continue
				if not _path_before(art, here, way, start, spec):
					continue
				var centre: Vector2 = here + way * (start + 3.0)
				if not _runs_on(centre, way, map):
					continue
				if not await _walk(map, player, here * map.scale, step[0], way, start):
					stops.append(here)
					break
				# The scene changed under the probe: the rest of this map is moot.
				if not is_instance_valid(player):
					return stops
	return stops

## Copy the boxes the scene built into a cell grid, so the scan is array work.
func _build_grid(walls: Node, map: Sprite2D) -> void:
	_cell_world = float(walls.cell_px) * float(walls.map_scale)
	_cols = int(map.texture.get_width() / walls.cell_px)
	_rows = int(map.texture.get_height() / walls.cell_px)
	_solid.clear()
	for y in _rows:
		var line := []
		line.resize(_cols)
		line.fill(false)
		_solid.append(line)
	for r in walls.built_rects:
		for y in range(int(r.position.y), int(r.end.y)):
			if y < 0 or y >= _rows:
				continue
			for x in range(int(r.position.x), int(r.end.x)):
				if x >= 0 and x < _cols:
					_solid[y][x] = true

## The hero's whole foot box at this world point, against the copied boxes.
func _blocked(at: Vector2) -> bool:
	for corner in [Vector2(-8, -8), Vector2(8, -8), Vector2(-8, 0), Vector2(8, 0), Vector2(0, 0)]:
		var cell: Vector2 = (at + corner) / _cell_world
		var x: int = int(cell.x)
		var y: int = int(cell.y)
		if x >= 0 and y >= 0 and x < _cols and y < _rows and _solid[y][x]:
			return true
	return false

## Walk `way` from `from` on `key` and say whether he clears the line by 6 map px.
func _walk(map: Sprite2D, player: CharacterBody2D, from: Vector2, key: StringName,
		way: Vector2, start: float) -> bool:
	player.global_position = from
	player.is_moving = false
	player.velocity = Vector2.ZERO
	await get_tree().process_frame
	Input.action_press(key)
	# Watch every frame and let go as soon as he is past the line, so he cannot
	# walk on into a door and change the scene under the probe.
	var moved: float = 0.0
	var waited: float = 0.0
	while waited < WALK_SECONDS:
		await get_tree().process_frame
		if not is_instance_valid(player):
			Input.action_release(key)
			print("PROBE kerb: the walk reached a door, stops not counted")
			return true
		waited += get_process_delta_time()
		moved = (player.global_position - from).dot(way) / map.scale.x
		if moved >= start + 6.0:
			break
	Input.action_release(key)
	return moved >= start + 6.0

## True when the map art at this map px is the road or path of this map.
func _is_path(art: Image, at_map: Vector2, spec: Dictionary) -> bool:
	if at_map.x < 0.0 or at_map.y < 0.0 or at_map.x >= art.get_width() or at_map.y >= art.get_height():
		return false
	var c: Color = art.get_pixel(int(at_map.x), int(at_map.y))
	var tolerance: int = spec["tolerance"]
	for ref in spec["paths"]:
		if absi(c.r8 - ref.r8) <= tolerance and absi(c.g8 - ref.g8) <= tolerance \
				and absi(c.b8 - ref.b8) <= tolerance:
			return true
	return false

## True when the art is road paint `start` map px along `way` before the line. A
## kerb has road on its near side; a bench rail has paving on both sides.
func _path_before(art: Image, at_map: Vector2, way: Vector2, start: float,
		spec: Dictionary) -> bool:
	var found: int = 0
	for k in [start - 8.0, start - 6.0, start - 4.0]:
		for side in [-4.0, 0.0, 4.0]:
			var at: Vector2 = at_map + way * k + Vector2(-way.y, way.x) * side
			if _is_path(art, at, spec):
				found += 1
	return found >= 4

## True when the line is still in the way 12 map px to either side of its centre.
## A kerb runs on for tens of px; a pole, a car or a bench rail does not, and he
## walks around those.
func _runs_on(centre: Vector2, way: Vector2, map: Sprite2D) -> bool:
	var across: Vector2 = Vector2(-way.y, way.x) * 12.0
	return _blocked((centre + across) * map.scale) and _blocked((centre - across) * map.scale)

## The first blocked run along `way`, in map px, when it is thin enough to be a
## kerb or a mark. -1 when nothing is in the way or the thing drawn is thick.
func _thin_line_at(from_map: Vector2, way: Vector2, map: Sprite2D) -> float:
	var run_start: float = -1.0
	for d in range(2, 62, 2):
		var blocked: bool = _blocked((from_map + way * float(d)) * map.scale)
		if blocked and run_start < 0.0:
			run_start = float(d)
		elif not blocked and run_start >= 0.0:
			return run_start if float(d) - run_start <= THIN_MAP else -1.0
	return -1.0
