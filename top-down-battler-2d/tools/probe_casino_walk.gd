extends Node

## Plays the casino in a real scene session: loads scenes/casino.tscn, walks the
## hero with real W/A/S/D key events and checks the floor round the roulette,
## blackjack and poker tables and the two brown seat blocks in the sportsbook.
##
## It does three things:
##   1. Walks the open aisles round each table and seat block (loops where the
##      floor allows one, dead-end walks only as far as the floor goes).
##   2. Presses into every reachable side of each table and seat block until the
##      walk refuses; the hero stops where the walls stop him.
##   3. Measures each stop against the drawn edge of the object: the gap in art
##      pixels between the collision face the hero hit and the visible edge.
##      A stop well before a visible edge is an invisible stop; a stop well past
##      it walks over the drawing.
##
## Every step is a real key tap: KEY_W/A/S/D down, wait for the step, key up.
## Prints PROBE lines and a RESULT line. Nothing in the game references it.
##
## HOW TO RUN (headless is enough):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_casino_walk.gd tools_probe.gd
##     $GODOT --headless --path .
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

const ART_W: float = 953.0
const ART_H: float = 811.0
const SCALE: float = 1.5
const FOOT: float = 8.0 / 1.5
## Plan on a 2 art px grid with the foot box grown by this much, so the small
## per-step landing error (up to half a step, 2.8 art px) stays off the walls.
const GRID_STEP: float = 2.0
const CLEAR: float = 3.2
const TOL: float = 2.8
## A stop whose collision face is this many art px from the drawn edge either
## way is flagged. One 4 art px collision cell can shift a face by about 4.
const TOLERANCE: float = 4.5

const KEYS := {"left": KEY_A, "right": KEY_D, "up": KEY_W, "down": KEY_S}
const DIRS := {"left": Vector2(-1, 0), "right": Vector2(1, 0), "up": Vector2(0, -1), "down": Vector2(0, 1)}
const PLAN_DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var walls: Node
var player: Node
var _cols: int = 0
var _rows: int = 0
var _blocked: PackedByteArray = PackedByteArray()
var _gw: int = 0
var _gh: int = 0
var _plan: PackedByteArray = PackedByteArray()
var _problems: Array[String] = []
var _steps: int = 0
var _walks_ok: int = 0
var _push_count: int = 0

func _ready() -> void:
	Engine.time_scale = 3.0
	Engine.physics_ticks_per_second = 180
	await get_tree().process_frame
	await _check()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	get_tree().quit()

func _check() -> void:
	get_tree().change_scene_to_file("res://scenes/casino.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var scene: Node = get_tree().current_scene
	walls = scene.get_node("Walls")
	player = scene.get_node("Player")
	_build_blocked()
	_build_plan()
	var start: Vector2 = _art_pos()
	print("PROBE start at art (%.1f, %.1f)" % [start.x, start.y])

	# 1. Walk in from the entrance to the card room.
	for p: Vector2 in [Vector2(534, 532), Vector2(438, 532), Vector2(438, 375), Vector2(186, 375)]:
		await _walk_to(p, "enter: walk to (%.0f, %.0f)" % [p.x, p.y])

	# 2. Round the east blackjack table: north aisle, east aisle, south aisle,
	# and back up between the two blackjack tables.
	print("PROBE loop round the east blackjack table: %s" % ("ok" if await _loop("blackjack east loop", [
		Vector2(318, 375), Vector2(318, 470), Vector2(186, 470), Vector2(186, 375)]) else "FAILED"))

	# 3. Round the west blackjack table: north side, west stub, south aisle.
	await _walk_to(Vector2(46, 375), "bjW: north side")
	await _walk_to(Vector2(46, 400), "bjW: west stub")
	await _push("blackjack west table, west side", "right", 70)
	await _walk_to(Vector2(46, 375), "bjW: back to north side")
	await _walk_to(Vector2(118, 375), "bjW: north approach")
	await _push("blackjack west table, north side", "down", 386)
	await _walk_to(Vector2(186, 375), "bjW: to gap north")
	await _walk_to(Vector2(186, 470), "bjW: down the gap between tables")
	await _walk_to(Vector2(118, 470), "bjW: south approach")
	await _push("blackjack west table, south side", "up", 452)
	await _walk_to(Vector2(186, 470), "bjW: back to gap south")
	await _walk_to(Vector2(186, 420), "bjW: east approach in the gap")
	await _push("blackjack west table, east side", "left", 177)
	await _walk_to(Vector2(186, 470), "bjW: out of the gap")
	await _walk_to(Vector2(46, 470), "bjW: along the south aisle")
	print("PROBE walk round the west blackjack table: done")

	# 4. Push round the east blackjack table.
	await _walk_to(Vector2(186, 375), "bjE: to north aisle")
	await _walk_to(Vector2(246, 375), "bjE: north approach")
	await _push("blackjack east table, north side", "down", 386)
	await _walk_to(Vector2(186, 375), "bjE: back to gap north")
	await _walk_to(Vector2(186, 470), "bjE: down the gap")
	await _walk_to(Vector2(254, 470), "bjE: south approach")
	await _push("blackjack east table, south side", "up", 452)
	await _walk_to(Vector2(186, 470), "bjE: back to gap south")
	await _walk_to(Vector2(186, 436), "bjE: west approach in the gap")
	await _push("blackjack east table, west side", "right", 216)
	await _walk_to(Vector2(318, 375), "bjE: round to north aisle")
	await _walk_to(Vector2(318, 420), "bjE: east aisle approach")
	await _push("blackjack east table, east side", "left", 301)

	# 5. Poker table: east aisle down, south aisle, and push the three open sides.
	for p: Vector2 in [Vector2(318, 375), Vector2(186, 375), Vector2(186, 470), Vector2(142, 470), Vector2(142, 580), Vector2(142, 600), Vector2(70, 600)]:
		await _walk_to(p, "poker: walk to (%.0f, %.0f)" % [p.x, p.y])
	print("PROBE walk round the poker table: done")
	await _push("poker table, south side", "up", 583)
	await _walk_to(Vector2(142, 600), "poker: after south push")
	await _walk_to(Vector2(142, 516), "poker: east aisle approach")
	await _push("poker table, east side", "left", 124)
	await _walk_to(Vector2(142, 470), "poker: to north aisle")
	await _walk_to(Vector2(70, 470), "poker: north approach")
	await _push("poker table, north side", "down", 485)

	# 6. Roulette table: north side, west aisle, south side; then the east aisle
	# dead end from the north.
	await _walk_to(Vector2(142, 470), "roulette: to north aisle")
	await _walk_to(Vector2(230, 470), "roulette: north approach")
	await _push("roulette table, north side", "down", 488)
	await _walk_to(Vector2(142, 470), "roulette: to west aisle top")
	await _walk_to(Vector2(142, 516), "roulette: west aisle approach")
	await _push("roulette table, west side", "right", 160)
	await _walk_to(Vector2(142, 600), "roulette: down west aisle")
	await _walk_to(Vector2(230, 600), "roulette: south approach")
	await _push("roulette table, south side", "up", 568)
	await _walk_to(Vector2(318, 516), "roulette: round to east aisle")
	await _push("roulette table, east side", "left", 301)
	print("PROBE walk round the roulette table: done")

	# 7. Cross the casino to the sportsbook and walk closed loops round each
	# brown seat block (the middle aisle between them is the tight one).
	await _walk_to(Vector2(598, 220), "to sportsbook")
	print("PROBE loop round the west brown seats: %s" % ("ok" if await _loop("west seats loop", [
		Vector2(502, 220), Vector2(502, 108), Vector2(598, 108), Vector2(598, 220)]) else "FAILED"))
	print("PROBE loop round the east brown seats: %s" % ("ok" if await _loop("east seats loop", [
		Vector2(598, 108), Vector2(710, 108), Vector2(710, 220), Vector2(598, 220)]) else "FAILED"))

	# 8. Push every side of both brown seat blocks.
	await _walk_to(Vector2(502, 156), "seatsW: west approach")
	await _push("west brown seats, west side", "right", 530)
	await _walk_to(Vector2(502, 108), "seatsW: after west push")
	await _walk_to(Vector2(558, 108), "seatsW: north approach")
	await _push("west brown seats, north side", "down", 120)
	await _walk_to(Vector2(558, 220), "seatsW: south approach")
	await _push("west brown seats, south side", "up", 202)
	await _walk_to(Vector2(606, 156), "seats: middle aisle approach")
	await _push("west brown seats, east side", "left", 592)
	await _walk_to(Vector2(606, 156), "seats: middle aisle approach again")
	await _push("east brown seats, west side", "right", 616)
	await _walk_to(Vector2(654, 108), "seatsE: north approach")
	await _push("east brown seats, north side", "down", 120)
	await _walk_to(Vector2(654, 220), "seatsE: south approach")
	await _push("east brown seats, south side", "up", 202)
	await _walk_to(Vector2(702, 156), "seatsE: east approach")
	await _push("east brown seats, east side", "left", 681)
	print("PROBE walk round the brown seats: done")

	var end: Vector2 = _art_pos()
	print("PROBE end at art (%.1f, %.1f), %d steps, %d walk legs ok, %d pushes" % [
		end.x, end.y, _steps, _walks_ok, _push_count])
	if _problems.is_empty():
		print("RESULT casino_walk PASS: 0 problems")
	else:
		print("RESULT casino_walk FAIL: %d problems" % _problems.size())
		for p in _problems:
			print("PROBE *** %s" % p)

# --- Collision model read from the walls ------------------------------------

## One collision cell in art px.
func _cell_art() -> float:
	return float(walls.cell_px) * float(walls.map_scale) / SCALE

func _build_blocked() -> void:
	_cols = int(ART_W)
	_rows = int(ART_H)
	_blocked.resize(_cols * _rows)
	_blocked.fill(0)
	# Built boxes are in mask cells; one cell is cell_px * map_scale world px.
	var cell: float = _cell_art()
	for r: Rect2 in walls.built_rects:
		var x0: int = clampi(int(floor(r.position.x * cell)), 0, _cols)
		var x1: int = clampi(int(ceil((r.position.x + r.size.x) * cell)), 0, _cols)
		var y0: int = clampi(int(floor(r.position.y * cell)), 0, _rows)
		var y1: int = clampi(int(ceil((r.position.y + r.size.y) * cell)), 0, _rows)
		for y in range(y0, y1):
			var base: int = y * _cols
			for x in range(x0, x1):
				_blocked[base + x] = 1

func _blocked_at(x: float, y: float) -> bool:
	var ix: int = int(floor(x))
	var iy: int = int(floor(y))
	if ix < 0 or iy < 0 or ix >= _cols or iy >= _rows:
		return true
	return _blocked[iy * _cols + ix] == 1

func _spot_clear(cx: float, cy: float) -> bool:
	var d: float = FOOT + CLEAR
	for ox: float in [-d, 0.0, d]:
		for oy: float in [-d, -d * 0.5, CLEAR]:
			if _blocked_at(cx + ox, cy + oy):
				return false
	return true

func _build_plan() -> void:
	_gw = int(ART_W / GRID_STEP)
	_gh = int(ART_H / GRID_STEP)
	_plan.resize(_gw * _gh)
	for gy in _gh:
		for gx in _gw:
			var cx: float = (gx + 0.5) * GRID_STEP
			var cy: float = (gy + 0.5) * GRID_STEP
			_plan[gy * _gw + gx] = 1 if _spot_clear(cx, cy) else 0

func _plan_free(gx: int, gy: int) -> bool:
	if gx < 0 or gy < 0 or gx >= _gw or gy >= _gh:
		return false
	return _plan[gy * _gw + gx] == 1

func _nearest_plan_cell(cx: int, cy: int, radius: int) -> Vector2i:
	for r in range(radius + 1):
		for oy in range(-r, r + 1):
			for ox in range(-r, r + 1):
				if r > 0 and absi(ox) != r and absi(oy) != r:
					continue
				if _plan_free(cx + ox, cy + oy):
					return Vector2i(cx + ox, cy + oy)
	return Vector2i(-1, -1)

## Lattice path across the planning grid, as corner waypoints in art px.
func _plan_path(from_art: Vector2, to_art: Vector2) -> Array:
	var s: Vector2i = _nearest_plan_cell(int(floor(from_art.x / GRID_STEP)), int(floor(from_art.y / GRID_STEP)), 7)
	var t: Vector2i = _nearest_plan_cell(int(floor(to_art.x / GRID_STEP)), int(floor(to_art.y / GRID_STEP)), 7)
	if s.x < 0 or t.x < 0:
		return []
	var prev := PackedInt32Array()
	prev.resize(_gw * _gh)
	prev.fill(-1)
	var si: int = s.y * _gw + s.x
	var ti: int = t.y * _gw + t.x
	prev[si] = si
	var queue := PackedInt32Array([si])
	var head: int = 0
	while head < queue.size() and prev[ti] == -1:
		var i: int = queue[head]
		head += 1
		var x: int = i % _gw
		var y: int = i / _gw
		for d: Vector2i in PLAN_DIRS:
			if not _plan_free(x + d.x, y + d.y):
				continue
			var ni: int = (y + d.y) * _gw + x + d.x
			if prev[ni] != -1:
				continue
			prev[ni] = i
			queue.append(ni)
	if prev[ti] == -1:
		return []
	# Walk back from the goal to the start, then keep only the corner cells.
	var cells: Array[Vector2i] = []
	var walk: int = ti
	while walk != si:
		cells.append(Vector2i(walk % _gw, walk / _gw))
		walk = prev[walk]
	cells.append(s)
	cells.reverse()
	var pts: Array = []
	for k in cells.size():
		if k > 0 and k < cells.size() - 1 and cells[k] - cells[k - 1] == cells[k + 1] - cells[k]:
			continue
		pts.append(Vector2((cells[k].x + 0.5) * GRID_STEP, (cells[k].y + 0.5) * GRID_STEP))
	return pts

# --- Real key walking -------------------------------------------------------

func _press(action: String, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEYS[action]
	ev.pressed = down
	Input.parse_input_event(ev)
	# Apply the key at once, so this frame's _process sees it.
	Input.flush_buffered_events()

func _art_pos() -> Vector2:
	return (player.global_position as Vector2) / SCALE

## One real key press: hold the key until the step ends, then let go.
## The key is let go before the scene's _process in the frame the step ends,
## so holding it for a single tap never starts a second step.
## Returns true when the step was refused or never started (blocked).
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
	for guard in 600:
		var pos: Vector2 = _art_pos()
		var dx: float = target.x - pos.x
		var dy: float = target.y - pos.y
		if absf(dx) <= tol and absf(dy) <= tol:
			return {"result": "ok"}
		var action: String = ""
		if absf(dx) >= absf(dy):
			action = "right" if dx > 0.0 else "left"
		else:
			action = "down" if dy > 0.0 else "up"
		if await _tap(action):
			return {"result": "blocked", "action": action}
	return {"result": "stuck"}

func _walk_to(target: Vector2, label: String) -> bool:
	var pts: Array = _plan_path(_art_pos(), target)
	if pts.is_empty():
		_add_problem("no route: %s at art (%.1f, %.1f)" % [label, _art_pos().x, _art_pos().y])
		return false
	pts.append(target)
	for p: Vector2 in pts:
		var r: Dictionary = await _steer(p, TOL)
		if r.result != "ok":
			_report_walk_stop(label, r, p)
			return false
	_walks_ok += 1
	return true

func _report_walk_stop(label: String, r: Dictionary, target: Vector2) -> void:
	var pos: Vector2 = _art_pos()
	if r.result == "blocked":
		var f: Dictionary = _face(r.action)
		var face_txt: String = "no wall found ahead"
		if f.has("face"):
			face_txt = "%s=%.1f" % [f.axis, f.face]
		_add_problem("invisible stop while walking %s: refused %s at art (%.1f, %.1f), heading for (%.1f, %.1f), wall face %s" % [
			label, r.action, pos.x, pos.y, target.x, target.y, face_txt])
	else:
		_add_problem("walk stuck (%s) at art (%.1f, %.1f) heading for (%.1f, %.1f)" % [
			label, pos.x, pos.y, target.x, target.y])

func _loop(label: String, points: Array) -> bool:
	for p: Vector2 in points:
		if not await _walk_to(p, "%s: (%.0f, %.0f)" % [label, p.x, p.y]):
			return false
	return true

# --- Push tests -------------------------------------------------------------

func _add_problem(text: String) -> void:
	_problems.append(text)

## The nearest wall face ahead of the hero's foot edge along `action`, in art px.
## Works straight from the built boxes, so it is the collision the hero hit.
func _face(action: String) -> Dictionary:
	var hero: Vector2 = player.global_position
	var d: Vector2 = DIRS[action]
	var cell: float = _cell_art()
	var horizontal: bool = d.x != 0.0
	var axis: String = "x" if horizontal else "y"
	# The point across the push must lie on the box, and the leading edge is the
	# hero's foot edge along the push, both in art px.
	var across: float = ((hero.y - 4.0) / SCALE) if horizontal else (hero.x / SCALE)
	var lead: float = (hero.x / SCALE + d.x * FOOT) if horizontal else (hero.y / SCALE + minf(0.0, d.y) * FOOT)
	var forward: bool = d.x + d.y > 0.0
	var best: float = INF
	var best_face: float = NAN
	for r: Rect2 in walls.built_rects:
		var near: Vector2 = r.position * cell
		var far: Vector2 = (r.position + r.size) * cell
		var across_lo: float = near.y if horizontal else near.x
		var across_hi: float = far.y if horizontal else far.x
		if across < across_lo or across > across_hi:
			continue
		var lo: float = near.x if horizontal else near.y
		var hi: float = far.x if horizontal else far.y
		var gap: float = (lo - lead) if forward else (lead - hi)
		if gap >= -1.0 and gap < best:
			best = gap
			best_face = lo if forward else hi
	if best == INF:
		return {"axis": axis}
	return {"axis": axis, "face": best_face}

## Hold a key into the object until a step is refused, then measure the stop.
## `drawn` is the near visible edge of the object on that side, in art px.
func _push(label: String, action: String, drawn: float) -> void:
	var blocked: bool = false
	for i in 40:
		if await _tap(action):
			blocked = true
			break
	var pos: Vector2 = _art_pos()
	var f: Dictionary = _face(action)
	if not blocked or not f.has("face"):
		_add_problem("push %s: %s at art (%.1f, %.1f)" % [label, "never refused" if not blocked else "no wall face found", pos.x, pos.y])
		return
	var face: float = f.face
	# Gap in art px between the wall face the hero hit and the drawn edge:
	# positive means the feet stop short of the drawing, negative means the
	# feet overlap it.
	var forward: bool = action == "right" or action == "down"
	var gap_art: float = (drawn - face) * (1.0 if forward else -1.0)
	var gap_world: float = gap_art * SCALE
	var verdict: String = "tight"
	if gap_art > TOLERANCE:
		verdict = "STOPS SHORT"
	elif gap_art < -TOLERANCE:
		verdict = "OVERLAPS DRAWING"
	print("PROBE push %s (%s): stop art (%.1f, %.1f), wall face %s=%.1f, drawn edge %.0f, gap %.1f world px (%.1f art), %s" % [
		label, action, pos.x, pos.y, f.axis, face, drawn, gap_world, gap_art, verdict])
	_push_count += 1
	if verdict != "tight":
		_add_problem("%s: %s (gap %.1f world px from the drawn edge)" % [label, verdict, gap_world])
