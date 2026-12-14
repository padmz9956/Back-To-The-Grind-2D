class_name MapCollision
extends StaticBody2D

## Builds collision boxes from the level's magenta/black mask.
##
## The mask is the same pixel size as the map art and is drawn at `map_scale`,
## so one mask pixel is `map_scale` world pixels. Magenta means blocked,
## everything else (in practice black) means walkable. Neighbouring cells are
## merged into larger boxes so a wall is a handful of shapes rather than one
## per cell. The mask is pixel-exact, so 4 px cells keep narrow paths open.

@export var mask: Texture2D
@export var map_scale: float = 2.5
@export var cell_px: int = 4
@export var solid_ratio: float = 0.35
@export var boundary_thickness: float = 64.0

## A blob of this many mask cells or fewer is a dab of paint, not an object: at
## the mask's 2 or 4 px cells that is a few painted pixels, while everything a
## map blocks on purpose — a shelf, a desk, a fence, a lamp post — covers many
## more.
const SPECK_CELLS: int = 6
## The hero's foot box, 16 by 8 world px (scenes/player.tscn, CollisionShape2D
## at 0, -4). A blob that fits inside it cannot be a wall either: he stands over
## it, and then every step off it pushes his feet deeper in.
const FOOT_SIZE := Vector2(16.0, 8.0)
## The same box as it is placed: 8 px each side of his x, and 8 px up from his
## y (his CollisionShape2D sits at 0, -4).
const FOOT_HALF_WIDTH: float = 8.0
const FOOT_HEIGHT: float = 8.0

# Every box built, in cell coordinates. Handy for debugging and tests.
var built_rects: Array[Rect2] = []

func _ready() -> void:
	build()

func build() -> void:
	built_rects.clear()
	for child in get_children():
		remove_child(child)
		child.free()

	if mask == null:
		push_warning("MapCollision: no mask texture assigned")
		return
	var img: Image = mask.get_image()
	if img == null:
		push_warning("MapCollision: mask has no readable image, check its import settings")
		return

	var mask_size := Vector2(img.get_width(), img.get_height())
	var world_size := mask_size * map_scale
	var cols := int(mask_size.x / cell_px)
	var rows := int(mask_size.y / cell_px)
	if cols <= 0 or rows <= 0:
		return

	# Average each cell down to a single pixel, then treat it as solid once
	# enough of it is magenta.
	var small: Image = img.duplicate() as Image
	small.resize(cols, rows, Image.INTERPOLATE_BILINEAR)

	var solid := []
	solid.resize(rows)
	for y in rows:
		var line := []
		line.resize(cols)
		for x in cols:
			var c: Color = small.get_pixel(x, y)
			line[x] = c.r > solid_ratio and c.b > solid_ratio and c.g < solid_ratio * 0.5
		solid[y] = line

	# Stray mask pixels: the hand-painted masks carry magenta specks on open floor,
	# on paving and on bushes (the office floor had dozens, the town street more).
	# A dab that small is not a wall: the hero walks into it in the middle of open
	# floor and stops dead with nothing drawn there, and on the maps drawn small
	# (the office, at 0.7x) he could even stand over one and then not step off it.
	var cell_world := float(cell_px) * map_scale
	_drop_specks(solid, cols, rows, cell_world)

	var used := []
	used.resize(rows)
	for y in rows:
		var line := []
		line.resize(cols)
		line.fill(false)
		used[y] = line

	# Greedy merge: stretch right as far as possible, then down while the whole
	# row still fits. Keeps the shape count low.
	for y in rows:
		for x in cols:
			if not solid[y][x] or used[y][x]:
				continue
			var w := 0
			while x + w < cols and solid[y][x + w] and not used[y][x + w]:
				w += 1
			var hh := 1
			while y + hh < rows:
				var fits := true
				for i in w:
					if not solid[y + hh][x + i] or used[y + hh][x + i]:
						fits = false
						break
				if not fits:
					break
				hh += 1
			for yy in range(y, y + hh):
				for xx in range(x, x + w):
					used[yy][xx] = true
			built_rects.append(Rect2(x, y, w, hh))

	for r in built_rects:
		_add_box(
			Vector2((r.position.x + r.size.x * 0.5) * cell_world, (r.position.y + r.size.y * 0.5) * cell_world),
			Vector2(r.size.x * cell_world, r.size.y * cell_world)
		)

	# Fence the world in, in case the mask stops short of the map edge
	var t := boundary_thickness
	_add_box(Vector2(-t * 0.5, world_size.y * 0.5), Vector2(t, world_size.y + t * 2.0))
	_add_box(Vector2(world_size.x + t * 0.5, world_size.y * 0.5), Vector2(t, world_size.y + t * 2.0))
	_add_box(Vector2(world_size.x * 0.5, -t * 0.5), Vector2(world_size.x + t * 2.0, t))
	_add_box(Vector2(world_size.x * 0.5, world_size.y + t * 0.5), Vector2(world_size.x + t * 2.0, t))

## Erase every four-connected blob of solid cells that is a dab of paint or fits
## inside the hero's feet, in place. Anything bigger keeps its collision.
func _drop_specks(solid: Array, cols: int, rows: int, cell_world: float) -> void:
	var done: Array = []
	for y in rows:
		var line: Array = []
		line.resize(cols)
		line.fill(false)
		done.append(line)
	for y in rows:
		for x in cols:
			if not solid[y][x] or done[y][x]:
				continue
			# Walk the whole blob: stopping early would leave part of a big one to
			# be found again as a small one, and erased out of a wall.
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
			if cells.size() <= SPECK_CELLS or (width < FOOT_SIZE.x and height < FOOT_SIZE.y):
				for c in cells:
					solid[c.y][c.x] = false

## True when `world_point` falls inside a box this mask built. It answers the
## same question as a physics point query, but straight from the built boxes, so
## it also works during the frame they were created in.
func is_blocked(world_point: Vector2) -> bool:
	var cell_world := float(cell_px) * map_scale
	var cell := world_point / cell_world
	for r in built_rects:
		if cell.x >= r.position.x and cell.x < r.end.x and cell.y >= r.position.y and cell.y < r.end.y:
			return true
	return false

## True when the hero's whole foot box at `world_point` overlaps a box, not just
## his centre. A spot he is handed over to (a save, another area's doorstep, the
## start of a map) is vetted with this: standing with his feet in a kerb leaves
## him unable to step out, because nothing in the game pushes a body off a wall.
func is_foot_blocked(world_point: Vector2) -> bool:
	for corner in [Vector2(-FOOT_HALF_WIDTH, -FOOT_HEIGHT), Vector2(FOOT_HALF_WIDTH, -FOOT_HEIGHT),
			Vector2(-FOOT_HALF_WIDTH, 0.0), Vector2(FOOT_HALF_WIDTH, 0.0)]:
		if is_blocked(world_point + corner):
			return true
	return is_blocked(world_point)

func _add_box(center: Vector2, size: Vector2) -> void:
	var rect := RectangleShape2D.new()
	rect.size = size
	var shape := CollisionShape2D.new()
	shape.shape = rect
	shape.position = center
	add_child(shape)
