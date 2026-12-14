extends Node

## Holds the speck rule of map_collision.gd against every map: a dab of paint in
## the mask must not block, and every blob bigger than a dab must keep blocking.
## A shelf, a fence post, a lamp post or a bench is such a blob, so one that lost
## its collision fails here, and so does a dab that still stops the hero.
##
## The rule is asked of `built_rects`, the boxes the Walls node built, so the
## check sees the game's own collision and not a second opinion of it.
##
## HOW TO RUN (no display needed):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_dabs.gd tools_probe.gd
##     $GODOT --headless --path .
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid
##
## Prints lines starting with PROBE. Nothing in the game references it.

## The policy this test holds the game to (map_collision.gd): a dab of six mask
## cells or fewer, or a blob that fits the hero's 16 by 8 px feet, must not
## block, and every bigger blob must. The numbers are written here on purpose,
## not read from the game, so a change to the rule fails the test.
const DAB_CELLS: int = 6
const FOOT_SIZE := Vector2(16.0, 8.0)

const SCENES := [
	["office", "res://scenes/office.tscn"],
	["casino", "res://scenes/casino.tscn"],
	["mart", "res://scenes/mart.tscn"],
	["theodore house", "res://scenes/theodore_house.tscn"],
	["city", "res://scenes/city1.tscn"],
	["town", "res://scenes/overworld.tscn"],
]

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	for entry in SCENES:
		await _check(entry[0], entry[1])
	print("PROBE ===== RESULT: %d problems =====" % _fails)
	get_tree().quit()

## Open the map on its own, find every blob of its mask, and compare what the
## rule says should block with the boxes the scene built.
func _check(map_name: String, path: String) -> void:
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	var scene: Node = get_tree().current_scene
	var map: Sprite2D = scene.get_node("Map")
	var walls: Node = scene.get_node("Walls")
	var img: Image = walls.mask.get_image()
	if img == null:
		_fails += 1
		print("PROBE %s *** the mask has no readable image ***" % map_name)
		return
	var cols: int = int(img.get_width() / walls.cell_px)
	var rows: int = int(img.get_height() / walls.cell_px)
	var small: Image = img.duplicate()
	small.resize(cols, rows, Image.INTERPOLATE_BILINEAR)
	var solid: Array = []
	for y in rows:
		var line: Array = []
		for x in cols:
			var c: Color = small.get_pixel(x, y)
			line.append(c.r > walls.solid_ratio and c.b > walls.solid_ratio
					and c.g < walls.solid_ratio * 0.5)
		solid.append(line)

	# The cells the built boxes cover, so the check reads the game's collision.
	var blocked := PackedByteArray()
	blocked.resize(cols * rows)
	blocked.fill(0)
	for r in walls.built_rects:
		for y in range(int(r.position.y), int(r.position.y + r.size.y)):
			for x in range(int(r.position.x), int(r.position.x + r.size.x)):
				blocked[y * cols + x] = 1

	var cell_world: float = float(walls.cell_px) * float(walls.map_scale)
	var done: Array = []
	for y in rows:
		var line: Array = []
		line.resize(cols)
		line.fill(false)
		done.append(line)
	var dabs: int = 0
	var blobs: int = 0
	var map_fails: int = 0
	for y in rows:
		for x in cols:
			if not solid[y][x] or done[y][x]:
				continue
			var cells: Array[Vector2i] = []
			var min_x: int = x
			var max_x: int = x
			var min_y: int = y
			var max_y: int = y
			var queue: Array[Vector2i] = [Vector2i(x, y)]
			done[y][x] = true
			while not queue.is_empty():
				var c: Vector2i = queue.pop_back()
				cells.append(c)
				min_x = mini(min_x, c.x)
				max_x = maxi(max_x, c.x)
				min_y = mini(min_y, c.y)
				max_y = maxi(max_y, c.y)
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = c.x + d.x
					var ny: int = c.y + d.y
					if nx < 0 or ny < 0 or nx >= cols or ny >= rows:
						continue
					if solid[ny][nx] and not done[ny][nx]:
						done[ny][nx] = true
						queue.append(Vector2i(nx, ny))

			var width: float = float(max_x - min_x + 1) * cell_world
			var height: float = float(max_y - min_y + 1) * cell_world
			var is_dab: bool = cells.size() <= DAB_CELLS \
					or (width < FOOT_SIZE.x and height < FOOT_SIZE.y)
			var want: int = 0 if is_dab else 1
			var wrong: int = 0
			for c in cells:
				if blocked[c.y * cols + c.x] != want:
					wrong += 1
			if is_dab:
				dabs += 1
			else:
				blobs += 1
			if wrong > 0:
				_fails += 1
				map_fails += 1
				var art := Vector2((min_x + max_x + 1) * 0.5 * cell_world,
						(min_y + max_y + 1) * 0.5 * cell_world) / map.scale.x
				print("PROBE %s *** %s of %d cells at art %s: %d cells %s ***" % [
					map_name, "a dab" if is_dab else "a blob", cells.size(), art.round(),
					wrong, "still block" if is_dab else "no longer block"])
	if blobs == 0:
		_fails += 1
		map_fails += 1
		print("PROBE %s *** no wall blob at all, the mask did not load ***" % map_name)
	print("PROBE %-14s %d dabs dropped, %d blobs kept, %d problems" % [
		map_name, dabs, blobs, map_fails])
