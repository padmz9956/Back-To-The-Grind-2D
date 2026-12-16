extends Node

## Walks the hero through every map with the game's own movement, place by place,
## and reports every frame his feet touch a wall box. A route that stops short of
## its spot is a place he cannot reach; a frame with his feet inside a box is a
## wall he crossed. The outside maps also walk to each painted door and step into
## it, so every doorway into a room is walked, not only played.
##
## It also leaves a picture per area: cyan where the feet fit and the spawn can
## reach, red where they fit but no way leads there, and the route each walk took
## in yellow. Cyan over a table or a chair is furniture the mask forgot to block.
##
## HOW TO RUN (no display needed):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/walk_interiors.gd tools_probe.gd
##     $GODOT --headless --path .
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid
##
## Prints lines starting with PROBE. Nothing in the game references it.

## The grid, the flood and the route, shared with the play test.
const GRID := preload("res://tools/walk_grid.gd")

const SHOT_DIR := "/tmp/grind-walk"

## How far from a spot its floor may be, in art px: a room is reached when its
## nearest standing spot is this close. World px scale with the map, so the same
## reach covers a different number of drawn pixels on a 2.5x map.
const SPOT_REACH_ART: float = 37.0

## Each spot is a room the hero should be able to walk to, in the art's pixels.
const AREAS := [
	{
		"name": "casino",
		"scene": "res://scenes/casino.tscn",
		"spots": [
			["hall", Vector2(534, 650)],
			["cage counter", Vector2(510, 620)],
			# The aisle in front of the upper banks, and the same on the right: both
			# stand clear of the machines, which are solid.
			            ["slot aisle", Vector2(525, 422)],
            ["jackpot bank", Vector2(722, 422)],
            # The walkways the old mask walled off: between the lower banks, right
            # of the upper right bank, in the sports book, beside the booths, in
            # front of the cage and the cash machines.
            ["between lower banks", Vector2(622, 470)],
            ["bank east aisle", Vector2(804, 340)],
            ["sports book aisle", Vector2(615, 165)],
            ["sports book south", Vector2(620, 215)],
            ["booth aisle", Vector2(204, 240)],
            ["cage front", Vector2(740, 695)],
            ["cash machines", Vector2(860, 680)],
            # Floor the trimmed card-table boxes used to cover, and the aisle
            # between the teal and brown sports book seats.
            ["card tables aisle", Vector2(135, 530)],
            ["south of the card tables", Vector2(180, 585)],
            ["sports book seat aisle", Vector2(608, 160)],
			["west carpet", Vector2(300, 480)],
			["roulette", Vector2(240, 430)],
			["poker room", Vector2(120, 250)],
			["bar", Vector2(250, 150)],
			["north slots", Vector2(570, 230)],
			["sports book", Vector2(620, 85)],
			["hotel corridor", Vector2(850, 200)],
			["east wing", Vector2(860, 400)],
		],
	},
	{
		"name": "mart",
		"scene": "res://scenes/mart.tscn",
		"spots": [
			["entrance", Vector2(240, 280)],
			["aisle west", Vector2(165, 150)],
			["aisle east", Vector2(365, 150)],
			["coffee bar", Vector2(120, 160)],
			["counter", Vector2(180, 255)],
			["back door", Vector2(395, 200)],
		],
	},
	{
		"name": "theodore_house",
		"scene": "res://scenes/theodore_house.tscn",
		"spots": [
			["hall", Vector2(200, 250)],
			["bedroom", Vector2(70, 130)],
			["bathroom", Vector2(330, 140)],
			["living room", Vector2(100, 315)],
			["kitchen", Vector2(320, 280)],
			["dining", Vector2(350, 290)],
		],
		# Spots owned by scripts/theodore_house.gd, read from its constants in
		# _walk_area so a moved BED_MAP, PC_MAP or ENTRY_MAP moves the walk too.
		"script_spots": [
			["entry", "ENTRY_MAP"],
			["bedside rug", "BED_MAP"],
			["computer rug", "PC_MAP"],
		],
	},
	{
		"name": "overworld",
		"scene": "res://scenes/overworld.tscn",
		# Each door: a point on the pavement below it, and the room a step into the
		# doorway has to open. These are walked by the doors pass, so they are not
		# spots as well.
		"doors": [
			["mart door", Vector2(490, 270), "Mart"],
			["theodore door", Vector2(790, 612), "TheodoreHouse"],
		],
		"spots": [
			["fountain", Vector2(605, 470)],
			["town hall", Vector2(680, 265)],
			["red-roof house", Vector2(215, 285)],
			["bench north", Vector2(525, 350)],
			["greenhouse", Vector2(405, 612)],
			["pond", Vector2(575, 620)],
			["blue-roof house", Vector2(985, 500)],
			["lower houses", Vector2(985, 615)],
			["street fighter", Vector2(655, 655)],
			["road to the city", Vector2(1150, 775)],
		],
	},
	{
		"name": "city1",
		"scene": "res://scenes/city1.tscn",
		"doors": [
			["casino door", Vector2(750, 305), "Casino"],
			["office door", Vector2(988, 310), "Office"],
		],
		"spots": [
			["gas pumps", Vector2(215, 205)],
			["diner", Vector2(445, 495)],
			["cafe", Vector2(825, 495)],
			["fountain", Vector2(520, 615)],
			["corner shop", Vector2(825, 645)],
			["blue shop", Vector2(940, 650)],
			["office car park", Vector2(1030, 390)],
			["cafe car park", Vector2(1030, 500)],
			["west pavement", Vector2(250, 655)],
			["south pavement", Vector2(895, 700)],
		],
	},
	{
		"name": "office",
		"scene": "res://scenes/office.tscn",
		"spots": [
			["lobby", Vector2(485, 720)],
			["reception", Vector2(520, 610)],
			# The stamp desk's own station (office.gd STAMP_DESK), so the way to a
			# desk he can work at is walked and not only flooded.
			["stamp desk", Vector2(586, 443)],
			            # Real floor: the old point (620, 420) sat on the right desk cluster.
            ["main floor", Vector2(620, 470)],
            ["main floor south", Vector2(440, 500)],
            ["desk row aisle", Vector2(560, 326)],
            # The floor the old mask boxes covered: above the bottom desks, in
            # the east aisle by the printers, and the side of the boss's sofa.
            ["desk aisle", Vector2(700, 495)],
            ["east aisle", Vector2(800, 470)],
            ["boss sofa side", Vector2(80, 240)],
            ["kitchen doorway", Vector2(330, 450)],
            ["west floor", Vector2(380, 500)],
			["kitchen", Vector2(150, 480)],
			# The alcove floor in front of the printer, not the desk cluster below it.
			["printers", Vector2(900, 245)],
			["east desks", Vector2(804, 570)],
			["manager office", Vector2(255, 240)],
			["meeting room", Vector2(620, 193)],
			["bath left", Vector2(800, 110)],
			["bath right", Vector2(868, 110)],
			# And back down to the door, so the last walk crosses the main floor
			# rather than ending in a corner.
			["back to the door", Vector2(485, 720)],
		],
	},
]

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	for area in AREAS:
		await _walk_area(area)
	print("PROBE ===== RESULT: %d problems =====" % _fails)
	get_tree().quit()

func _open(path: String) -> Node:
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	return get_tree().current_scene

## Load an area on its own and return its nodes, its grid and the flood from its
## spawn. The doors pass and the spots pass each start from a fresh load.
func _load_area(area: Dictionary) -> Dictionary:
	var scene: Node = await _open(area["scene"])
	var map: Sprite2D = scene.get_node("Map")
	var walls: Node = scene.get_node("Walls")
	var player: CharacterBody2D = scene.get_node("Player")
	var g: Dictionary = GRID.grid(map.texture.get_size() * map.scale, walls)
	return {
		"scene": scene, "map": map, "walls": walls, "player": player,
		"g": g, "seen": GRID.flood(g, player.global_position),
		"scale": map.scale.x,
	}

func _walk_area(area: Dictionary) -> void:
	var routes: Array = []
	# Every door on an outside map is walked to and opened before the places, so a
	# step out of the walk covers the doorway itself.
	for door in area.get("doors", []):
		await _walk_door(area, door, routes)
	var a: Dictionary = await _load_area(area)
	var map: Sprite2D = a["map"]
	var player: CharacterBody2D = a["player"]
	var draw_scale: float = a["scale"]
	var g: Dictionary = a["g"]
	var seen: PackedByteArray = a["seen"]
	var scene: Node = a["scene"]
	var spots: Array = (area["spots"] as Array).duplicate()
	var constants: Dictionary = scene.get_script().get_script_constant_map()
	for entry in area.get("script_spots", []):
		spots.append([entry[0], constants[entry[1]]])
	var pockets: Array = GRID.pockets(g, seen, 20)
	print("PROBE %s: spawn %s, %d free cells, %d reachable, %d pockets" % [
		area["name"], player.global_position.round(), GRID.count(g.free, 1),
		GRID.count(seen, 1), pockets.size()])
	# The picture shows every pocket; the log lists only the ones big enough to
	# hold a room, so a street map does not bury the walks in slivers.
	for pocket in pockets.slice(0, 6):
		print("PROBE %s   pocket of %d cells round map %s" % [
			area["name"], pocket.size, (pocket.center / draw_scale).round()])
	if pockets.size() > 6:
		print("PROBE %s   and %d smaller pockets" % [area["name"], pockets.size() - 6])
	for spot in spots:
		await _walk_to(area["name"], spot[0], a, spot[1], routes)
	_save_picture(area["name"], map, g, seen, routes)

## Walk to the pavement below a door with the game's movement, then step him up
## into it and report the room the step opened, so the doorway is covered by a
## real walk and no key press.
func _walk_door(area: Dictionary, door: Array, routes: Array) -> void:
	var a: Dictionary = await _load_area(area)
	if not await _walk_to(area["name"], door[0], a, door[1], routes):
		return
	var scene: Node = a["scene"]
	var player: CharacterBody2D = a["player"]
	# One step at a time towards the door. A step takes 12 world px at 125 px a
	# second, so a fifth of a second covers it and the next one starts clear.
	var steps: int = 0
	while steps < 12 and is_instance_valid(scene) and get_tree().current_scene == scene:
		player.start_move(Vector2.UP)
		for _frame in 12:
			await get_tree().process_frame
		steps += 1
	var landed: Node = get_tree().current_scene
	var ok: bool = landed.name == door[2]
	if not ok:
		_fails += 1
	print("PROBE %s %-15s %s  a step into it opened %s after %d steps, wanted %s" % [
		area["name"], door[0], "DOOR OK" if ok else "*** WRONG ROOM ***",
		landed.name, steps, door[2]])

## Put the hero on the nearest free spot to `art_point` he can reach, in the
## art's own pixels, then walk the route with start_move() and hold him to it
## until he arrives or stops moving. True when he arrived and stayed on the
## floor: the door pass steps into the doorway from there, the places pass stops.
func _walk_to(area: String, label: String, state: Dictionary, art_point: Vector2,
		routes: Array) -> bool:
	var scale: float = state["scale"]
	var player: CharacterBody2D = state["player"]
	var walls: Node = state["walls"]
	var scene: Node = state["scene"]
	var g: Dictionary = state["g"]
	var seen: PackedByteArray = state["seen"]
	var aim: Vector2 = art_point * scale
	var reach: float = SPOT_REACH_ART * scale
	var stand: Vector2 = GRID.nearest(seen, g, aim, reach)
	if stand == Vector2.INF:
		_fails += 1
		print("PROBE %s %-15s *** NO ROUTE *** (nothing reachable within %.0f px of %s)" % [
			area, label, reach, aim.round()])
		return false
	var route: Array[Vector2] = GRID.path(g, player.global_position, stand)
	if route.is_empty():
		_fails += 1
		print("PROBE %s %-15s *** NO PATH *** from %s to %s" % [
			area, label, player.global_position.round(), stand.round()])
		return false
	routes.append(route)

	var start: Vector2 = player.global_position
	Engine.time_scale = 8.0
	Engine.physics_ticks_per_second = 480
	var wp: int = 0
	var frames: int = 0
	var in_wall: int = 0
	var first_in_wall := Vector2.INF
	var stalled: int = 0
	var last: Vector2 = start
	while wp < route.size() and frames < 9000 and is_instance_valid(player) \
			and get_tree().current_scene == scene:
		if not player.is_moving:
			# Aim at the furthest point of the next 20 px with a clear line, so
			# the walk does not zigzag cell by cell.
			var step: int = wp
			while step + 1 < route.size() and route[step].distance_to(player.global_position) < 20.0 \
					and GRID.line_clear(g, player.global_position, route[step + 1]):
				step += 1
			wp = step
			var d: Vector2 = route[step] - player.global_position
			if d.length() < 5.0:
				wp += 1
			else:
				player.start_move(d.normalized())
		await get_tree().physics_frame
		frames += 1
		# The exit fires the frame his feet cross the front edge: the walk is
		# over and the scene under it is gone.
		if not is_instance_valid(player) or get_tree().current_scene != scene:
			break
		for q in _feet_points(player.global_position):
			if walls.is_blocked(q):
				in_wall += 1
				if first_in_wall == Vector2.INF:
					first_in_wall = q
				break
		if frames % 20 == 0:
			if player.global_position.distance_to(last) < 1.0:
				stalled += 1
			else:
				stalled = 0
			last = player.global_position
			if stalled >= 4:
				break
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60

	if not is_instance_valid(player) or get_tree().current_scene != scene:
		_fails += 1
		print("PROBE %s %-15s *** LEFT THE ROOM *** after %d frames" % [area, label, frames])
		return false
	var end: Vector2 = player.global_position
	var arrived: bool = end.distance_to(stand) < 30.0
	if not arrived:
		_fails += 1
	if in_wall > 0:
		_fails += 1
	print("PROBE %s %-15s %s  %s -> %s, %d frames, feet in a wall %d frames%s" % [
		area, label, "ARRIVED" if arrived else "*** STUCK ***",
		start.round(), end.round(), frames, in_wall,
		"" if first_in_wall == Vector2.INF else " (first at %s)" % first_in_wall.round()])
	return arrived

## The nine points of the hero's foot box, in world pixels.
func _feet_points(feet: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for dy in [0.0, -4.0, -GRID.FOOT_UP]:
		for dx in [-GRID.FOOT_HALF_W, 0.0, GRID.FOOT_HALF_W]:
			out.append(feet + Vector2(dx, dy))
	return out

## The reachable floor and the routes drawn over the art, so a cyan patch on a
## table or a red room behind an open door is plain to see.
func _save_picture(area: String, map: Sprite2D, g: Dictionary, seen: PackedByteArray, routes: Array) -> void:
	var art: Image = map.texture.get_image().duplicate() as Image
	art.convert(Image.FORMAT_RGBA8)
	var small := Image.create(g.cols, g.rows, false, Image.FORMAT_RGBA8)
	small.fill(Color(0, 0, 0, 0))
	for y in g.rows:
		for x in g.cols:
			var i: int = y * g.cols + x
			if g.free[i] != 1:
				continue
			if seen[i] == 1:
				small.set_pixel(x, y, Color(0.1, 0.85, 1.0, 0.4))
			else:
				small.set_pixel(x, y, Color(1.0, 0.1, 0.1, 0.55))
	for route in routes:
		for p in route:
			var cx: int = int(p.x / GRID.STEP)
			var cy: int = int(p.y / GRID.STEP)
			for oy in range(-1, 2):
				for ox in range(-1, 2):
					if cx + ox < 0 or cy + oy < 0 or cx + ox >= g.cols or cy + oy >= g.rows:
						continue
					small.set_pixel(cx + ox, cy + oy, Color(1.0, 0.85, 0.1, 0.9))
	small.resize(art.get_width(), art.get_height(), Image.INTERPOLATE_NEAREST)
	art.blend_rect(small, Rect2i(0, 0, art.get_width(), art.get_height()), Vector2i.ZERO)
	var path: String = "%s/walk_%s.png" % [SHOT_DIR, area]
	art.save_png(path)
	print("PROBE %s picture %s" % [area, path])
