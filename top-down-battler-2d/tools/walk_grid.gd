extends RefCounted

## The walk grid the tools share: the hero's 16x8 foot box on a 4 px grid over a
## map's wall mask, the flood that finds what he can reach from a spot, and the
## route across to another spot.
##
## The play test and the interior walk ask the same questions of an area, so they
## ask them here once. A change to the rule changes both tools, which is the point.
##
## Every function is static, so a tool preloads this script and calls it by name:
##
##     const GRID := preload("res://tools/walk_grid.gd")
##     var g: Dictionary = GRID.grid(world, walls)
##     var seen: PackedByteArray = GRID.flood(g, spawn)

const STEP: float = 4.0
# The hero's feet: CollisionShape2D 16x8 at (0, -4), so 8 px each side of his
# own x and from 8 px above his y to his y.
const FOOT_HALF_W: float = 8.0
const FOOT_UP: float = 8.0

## A grid of STEP px cells over the map: `free` marks where the hero's feet fit,
## `blocked` is the raw wall mask. The boundary fence is not in `built_rects`, so
## cells on the very edge stay free and a flood can reach the exits there.
static func grid(world: Vector2, walls: Node) -> Dictionary:
	var cols: int = int(ceil(world.x / STEP))
	var rows: int = int(ceil(world.y / STEP))
	var blocked := PackedByteArray()
	blocked.resize(cols * rows)
	blocked.fill(0)
	var cell_world: float = float(walls.cell_px) * float(walls.map_scale)
	for r in walls.built_rects:
		var wr := Rect2(r.position * cell_world, r.size * cell_world)
		var x0: int = clampi(int(floor(wr.position.x / STEP)), 0, cols - 1)
		var x1: int = clampi(int(ceil(wr.end.x / STEP)), 0, cols)
		var y0: int = clampi(int(floor(wr.position.y / STEP)), 0, rows - 1)
		var y1: int = clampi(int(ceil(wr.end.y / STEP)), 0, rows)
		for gy in range(y0, y1):
			for gx in range(x0, x1):
				blocked[gy * cols + gx] = 1

	var free := PackedByteArray()
	free.resize(cols * rows)
	for gy in rows:
		for gx in cols:
			var p := Vector2((gx + 0.5) * STEP, (gy + 0.5) * STEP)
			free[gy * cols + gx] = 1 if foot_clear(blocked, cols, rows, p) else 0
	return {"cols": cols, "rows": rows, "blocked": blocked, "free": free}

## True when all nine sampled points of the foot box stand clear of the mask.
static func foot_clear(blocked: PackedByteArray, cols: int, rows: int, p: Vector2) -> bool:
	for dy in [0.0, -4.0, -FOOT_UP]:
		for dx in [-FOOT_HALF_W, 0.0, FOOT_HALF_W]:
			var q: Vector2 = p + Vector2(dx, dy)
			var gx: int = int(floor(q.x / STEP))
			var gy: int = int(floor(q.y / STEP))
			if gx < 0 or gy < 0 or gx >= cols or gy >= rows:
				return false
			if blocked[gy * cols + gx] == 1:
				return false
	return true

## Flood the free cells from `from`, four-connected. Returns one mark per cell.
## A spawn that sits in a wall is moved to the nearest free cell first, so a bad
## start point reports what it can reach rather than nothing.
static func flood(g: Dictionary, from: Vector2) -> PackedByteArray:
	var cols: int = g.cols
	var seen := PackedByteArray()
	seen.resize(cols * g.rows)
	seen.fill(0)
	var start: Vector2i = cell_of(from, g)
	if not free_at(g, start.x, start.y):
		start = nearest_cell(g, start, 12)
		if start.x < 0:
			return seen
	var queue := PackedInt32Array([start.y * cols + start.x])
	seen[start.y * cols + start.x] = 1
	var head: int = 0
	while head < queue.size():
		var i: int = queue[head]
		head += 1
		var x: int = i % cols
		var y: int = i / cols
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = x + d.x
			var ny: int = y + d.y
			if not free_at(g, nx, ny):
				continue
			var ni: int = ny * cols + nx
			if seen[ni] == 1:
				continue
			seen[ni] = 1
			queue.append(ni)
	return seen

static func free_at(g: Dictionary, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= g.cols or y >= g.rows:
		return false
	return g.free[y * g.cols + x] == 1

static func cell_of(p: Vector2, g: Dictionary) -> Vector2i:
	return Vector2i(clampi(int(floor(p.x / STEP)), 0, g.cols - 1),
		clampi(int(floor(p.y / STEP)), 0, g.rows - 1))

## The free cell closest to `from` in a square of `radius` cells, or (-1, -1).
static func nearest_cell(g: Dictionary, from: Vector2i, radius: int) -> Vector2i:
	for r in range(0, radius + 1):
		for oy in range(-r, r + 1):
			for ox in range(-r, r + 1):
				if absi(ox) != r and absi(oy) != r:
					continue
				if free_at(g, from.x + ox, from.y + oy):
					return Vector2i(from.x + ox, from.y + oy)
	return Vector2i(-1, -1)

## The closest cell with `mark` set inside `radius` world px of `point`.
static func nearest(mark: PackedByteArray, g: Dictionary, point: Vector2, radius: float) -> Vector2:
	var cols: int = g.cols
	var r: int = int(ceil(radius / STEP))
	var c: Vector2i = Vector2i(int(floor(point.x / STEP)), int(floor(point.y / STEP)))
	var best := Vector2.INF
	var best_distance: float = radius
	for oy in range(-r, r + 1):
		for ox in range(-r, r + 1):
			var x: int = c.x + ox
			var y: int = c.y + oy
			if x < 0 or y < 0 or x >= cols or y >= g.rows:
				continue
			if mark[y * cols + x] != 1:
				continue
			var p := Vector2((x + 0.5) * STEP, (y + 0.5) * STEP)
			var d: float = p.distance_to(point)
			if d <= best_distance:
				best_distance = d
				best = p
	return best

## True when a straight line from `a` to `b` stays on free cells.
static func line_clear(g: Dictionary, a: Vector2, b: Vector2) -> bool:
	var n: int = int(ceil(a.distance_to(b) / STEP))
	for i in range(1, n + 1):
		var p: Vector2 = a.lerp(b, float(i) / float(n))
		if not free_at(g, int(floor(p.x / STEP)), int(floor(p.y / STEP))):
			return false
	return true

## BFS from the hero to the nearest reachable cell of `to`, as world points.
static func path(g: Dictionary, from: Vector2, to: Vector2) -> Array[Vector2]:
	var cols: int = g.cols
	var start: Vector2i = cell_of(from, g)
	var goal: Vector2i = cell_of(to, g)
	if not free_at(g, goal.x, goal.y):
		goal = nearest_cell(g, goal, 8)
		if goal.x < 0:
			return []
	var parent := PackedInt32Array()
	parent.resize(cols * g.rows)
	parent.fill(-1)
	var si: int = start.y * cols + start.x
	var gi: int = goal.y * cols + goal.x
	parent[si] = si
	var queue := PackedInt32Array([si])
	var head: int = 0
	while head < queue.size() and parent[gi] == -1:
		var i: int = queue[head]
		head += 1
		var x: int = i % cols
		var y: int = i / cols
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not free_at(g, x + d.x, y + d.y):
				continue
			var ni: int = (y + d.y) * cols + x + d.x
			if parent[ni] != -1:
				continue
			parent[ni] = i
			queue.append(ni)
	if parent[gi] == -1:
		return []
	var out: Array[Vector2] = []
	var walk: int = gi
	while walk != si:
		out.append(Vector2((walk % cols + 0.5) * STEP, (walk / cols + 0.5) * STEP))
		walk = parent[walk]
	out.reverse()
	return out

static func count(mark: PackedByteArray, value: int) -> int:
	var n: int = 0
	for v in mark:
		if v == value:
			n += 1
	return n

## Free cells the flood cannot reach, grouped, largest first: one pocket is a
## sealed room, so its size says whether a room was cut off or just a gap.
## Pockets smaller than `min_cells` are left out.
static func pockets(g: Dictionary, mark: PackedByteArray, min_cells: int) -> Array:
	var cols: int = g.cols
	var rows: int = g.rows
	var done := PackedByteArray()
	done.resize(cols * rows)
	done.fill(0)
	var out: Array = []
	for y in rows:
		for x in cols:
			var i: int = y * cols + x
			if g.free[i] != 1 or mark[i] == 1 or done[i] == 1:
				continue
			var queue := PackedInt32Array([i])
			done[i] = 1
			var head: int = 0
			var min_x: int = x
			var max_x: int = x
			var min_y: int = y
			var max_y: int = y
			while head < queue.size():
				var j: int = queue[head]
				head += 1
				var jx: int = j % cols
				var jy: int = j / cols
				min_x = mini(min_x, jx)
				max_x = maxi(max_x, jx)
				min_y = mini(min_y, jy)
				max_y = maxi(max_y, jy)
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = jx + d.x
					var ny: int = jy + d.y
					if nx < 0 or ny < 0 or nx >= cols or ny >= rows:
						continue
					var ni: int = ny * cols + nx
					if g.free[ni] != 1 or mark[ni] == 1 or done[ni] == 1:
						continue
					done[ni] = 1
					queue.append(ni)
			if queue.size() >= min_cells:
				out.append({
					"size": queue.size(),
					"center": Vector2((min_x + max_x) * 0.5 * STEP,
						(min_y + max_y) * 0.5 * STEP),
				})
	out.sort_custom(func(a, b): return a.size > b.size)
	return out
