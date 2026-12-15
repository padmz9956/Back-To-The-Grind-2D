extends Node

## A headless play test of the four areas, in two halves.
##
## NAVIGATION: the walk mask of each area is turned into a grid of free cells
## for the hero's 16x8 foot box, then flooded from his real spawn. Every door,
## exit and NPC the area mentions is then asked for: can the hero reach a spot
## inside its trigger range? A spot that is free but cut off from the spawn is
## reported with the size of the pocket it sits in, which is what a sealed
## doorway or a stray wall box looks like.
##
## INTERACTION: the live scenes are driven with real key events, the way a
## player presses them: greet each NPC, walk the text, take the MART's choices
## and counter, and cross the three doors to check where the hero lands.
##
## HOW TO RUN (there is no display on the build machine):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/playtest.gd tools_probe.gd
##     $GODOT --headless --path .
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid
##
## Prints lines starting with PROBE. Nothing in the game references it.

const SCENES := {
	"overworld": "res://scenes/overworld.tscn",
	"city1": "res://scenes/city1.tscn",
	"mart": "res://scenes/mart.tscn",
	"theodore_house": "res://scenes/theodore_house.tscn",
}

# The walk grid, the flood and the route come from walk_grid.gd, which the
# interior walk uses too, so both tools judge an area by the same rule.
const GRID := preload("res://tools/walk_grid.gd")

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	await _check_all_files()
	_check_outfit_walks()
	_check_start_clock()
	print("PROBE ===== NAVIGATION =====")
	await _nav_report("overworld")
	await _nav_report("city1")
	await _nav_report("mart")
	await _nav_report("theodore_house")

	print("PROBE ===== PHYSICAL WALKS =====")
	await _walk_route("overworld", "MART_DOORSTEP")
	await _walk_route("overworld", "THEODORE_DOORSTEP")
	await _walk_route("overworld", "CITY_ROAD_EXIT")
	await _walk_route("theodore_house", "FRONT_DOORSTEP")
	await _walk_route("city1", "TOWN_ROAD_EXIT")

	print("PROBE ===== NPC AND DOOR INTERACTIONS =====")
	await _test_overworld_npcs()
	await _test_doors()
	await _test_mart_counter()
	await _test_mart_exit()
	print("PROBE ===== BEATEN MARK UNDER ANOTHER NAME =====")
	await _test_beaten_alias()
	await _test_beaten_enemy()
	print("PROBE ===== SAVE AND LOAD OF A BEATEN MARK =====")
	_test_beaten_save_round_trip()
	print("PROBE ===== OLD SAVE THAT STILL HAS A PARTY LIST =====")
	_test_old_save_with_party()
	print("PROBE ===== MOVE TABLE =====")
	_test_move_table()
	print("PROBE ===== SKILL SHEET =====")
	await _test_stats()
	print("PROBE ===== HELD WEAPON =====")
	await _test_weapon()
	print("PROBE ===== WEEKLY BILLS =====")
	_test_bills()
	print("PROBE ===== WEEKLY BILL THROUGH A SAVE FILE =====")
	_test_bills_save()
	print("PROBE ===== NO WEEKLY PAYDAY =====")
	_test_payday()
	# The gameplay music has been playing through these scenes: silence it, stop
	# the autoload starting it again, and let the audio thread let the stream go
	# before quitting, so the play test log stays clean.
	var music: Node = get_node_or_null("/root/Music")
	if music != null:
		music.set_process(false)
		music.stop()
		await get_tree().create_timer(0.4).timeout
	print("PROBE ===== RESULT: %d failed checks =====" % _fails)
	get_tree().quit()

## A new run opens on Sunday at 3:00 PM, so the player has time to learn the
## game before the work week. Read from the live clock's own start values.
func _check_start_clock() -> void:
	var text: String = GameClock.clock_text()
	if GameClock.hour == 15 and GameClock.minute == 0 \
			and GameClock.weekday == GameClock.Weekday.SUNDAY:
		print("PROBE start clock: %s" % text)
	else:
		_fails += 1
		print("PROBE start clock *** %s, want Sunday 3:00 PM ***" % text)

# --- Navigation ------------------------------------------------------------

func _open(scene_path: String) -> Node:
	get_tree().change_scene_to_file(scene_path)
	await get_tree().process_frame
	await get_tree().process_frame
	return get_tree().current_scene

func _nav_report(map_name: String) -> void:
	var scene: Node = await _open(SCENES[map_name])
	scene.set_process(false)
	var map: Sprite2D = scene.get_node("Map")
	var walls: Node = scene.get_node("Walls")
	var scale: float = map.scale.x
	var world: Vector2 = map.texture.get_size() * scale
	walls.build()

	var g: Dictionary = GRID.grid(world, walls)
	var player: CharacterBody2D = scene.get_node("Player")
	var spawn: Vector2 = player.global_position
	var seen: PackedByteArray = GRID.flood(g, spawn)
	print("PROBE [%s] world %dx%d, free cells %d, reachable from %s %d" % [
		map_name, int(world.x), int(world.y),
		GRID.count(g.free, 1), spawn.round(), GRID.count(seen, 1)])

	for target in _targets(map_name, scene):
		var point: Vector2 = target.point
		var radius: float = target.radius
		var near: Vector2 = GRID.nearest(seen, g, point, radius)
		if near != Vector2.INF:
			print("PROBE [%s] %-22s REACHABLE  stand %s  (%.0f px from the point)" % [
				map_name, target.label, near.round(), near.distance_to(point)])
			continue
		_fails += 1
		var free_near: Vector2 = GRID.nearest(g.free, g, point, radius)
		var pocket: int = 0
		if free_near != Vector2.INF:
			pocket = GRID.count(GRID.flood(g, free_near), 1)
		print("PROBE [%s] %-22s *** UNREACHABLE *** nearest free %s (%d cell pocket)  point %s" % [
			map_name, target.label, free_near.round(), pocket, point.round()])

	var pockets: Array = GRID.pockets(g, seen, 40).slice(0, 4)
	var sizes: Array[int] = []
	for pocket in pockets:
		sizes.append(int(pocket.size))
	print("PROBE [%s] cut-off pockets: %d, cells %s" % [map_name, pockets.size(), str(sizes)])
	for pocket in pockets:
		print("PROBE [%s]   pocket at %s, %d cells" % [
			map_name, pocket.center.round(), pocket.size])
	_dump_audit(map_name, g, seen)

func _dump_audit(map_name: String, g: Dictionary, seen: PackedByteArray) -> void:
	var image := Image.create(g.cols, g.rows, false, Image.FORMAT_RGB8)
	for y in g.rows:
		for x in g.cols:
			var i: int = y * g.cols + x
			var colour := Color(0.08, 0.08, 0.1)
			if g.free[i] == 1:
				colour = Color(0.15, 0.65, 0.25) if seen[i] == 1 else Color(0.85, 0.1, 0.1)
			image.set_pixel(x, y, colour)
	image.save_png("res://collision_audit_%s.png" % map_name)

func _targets(map_name: String, scene: Node) -> Array:
	var c: Dictionary = scene.get_script().get_script_constant_map()
	var map: Sprite2D = scene.get_node("Map")
	var s: float = map.scale.x
	var out: Array = []
	match map_name:
		"overworld":
			var mart_door: Rect2 = c.MART_DOORSTEP
			var house_door: Rect2 = c.THEODORE_DOORSTEP
			out.append({"label": "MART door", "point": mart_door.get_center() * s, "radius": mart_door.size.x * s * 0.5})
			out.append({"label": "Theodore door", "point": house_door.get_center() * s, "radius": house_door.size.x * s * 0.5})
			out.append({"label": "road to the city", "point": c.CITY_ROAD_EXIT.get_center(), "radius": 24.0})
			out.append({"label": "Hoodlum", "point": c.HOODLUM_SPAWN_MAP * s, "radius": 44.0})
			out.append({"label": "Street Fighter", "point": c.BRAWLER_SPAWN_MAP * s, "radius": 44.0})
		"city1":
			out.append({"label": "road back to town", "point": c.TOWN_ROAD_EXIT.get_center(), "radius": 12.0})
		"mart":
			var clerk: Node2D = scene.get_node("Shopkeeper")
			out.append({"label": "spawn", "point": c.ENTRY_MAP * s, "radius": 8.0})
			out.append({"label": "clerk counter", "point": clerk.global_position, "radius": 84.0})
		"theodore_house":
			out.append({"label": "spawn", "point": c.ENTRY_MAP * s, "radius": 8.0})
			var front_door: Rect2 = c.FRONT_DOORSTEP
			out.append({"label": "front door", "point": front_door.get_center() * s, "radius": front_door.size.x * s * 0.5})
	return out

# --- Physical walks --------------------------------------------------------

## Walk the hero along the flood's own route to `target_const` with the same
## start_move() the controller uses, and report any frame where he stops moving
## while the route still has ground to cover.
func _walk_route(map_name: String, target_const: String) -> void:
	var scene: Node = await _open(SCENES[map_name])
	var map: Sprite2D = scene.get_node("Map")
	var walls: Node = scene.get_node("Walls")
	var player: CharacterBody2D = scene.get_node("Player")
	var c: Dictionary = scene.get_script().get_script_constant_map()
	var world: Vector2 = map.texture.get_size() * map.scale.x
	walls.build()
	var g: Dictionary = GRID.grid(world, walls)
	var seen: PackedByteArray = GRID.flood(g, player.global_position)
	var goal: Vector2 = Vector2.ZERO
	var radius: float = 90.0
	if target_const == "CLERK":
		# The aisle in front of the counter, not the clerk's own feet and not the
		# nook beside it: a player stops in the open and must be inside the
		# keeper's 90 px reach there.
		goal = scene.get_node("Shopkeeper").global_position + Vector2(0, 26)
		radius = 8.0
	else:
		var raw: Variant = c[target_const]
		if raw is Rect2:
			# A doorway is stated in the art's own pixels, an exit in world pixels.
			goal = (raw as Rect2).get_center()
			if target_const.ends_with("DOORSTEP"):
				goal *= map.scale.x
		else:
			goal = raw
			if target_const.ends_with("_MAP"):
				goal *= map.scale.x
	var spot: Vector2 = GRID.nearest(seen, g, goal, radius)
	print("PROBE walk %s: spawn %s, reachable cells %d, goal %s, nearest stand %s" % [
		map_name, player.global_position.round(), GRID.count(seen, 1),
		goal.round(), spot.round()])
	if spot == Vector2.INF:
		_fails += 1
		print("PROBE walk %s -> %s: no route" % [map_name, target_const])
		return
	var path: Array[Vector2] = GRID.path(g, player.global_position, spot)
	if path.is_empty() and player.global_position.distance_to(spot) > 8.0:
		_fails += 1
		print("PROBE walk %s -> %s: empty path" % [map_name, target_const])
		return

	var start: Vector2 = player.global_position
	Engine.time_scale = 8.0
	Engine.physics_ticks_per_second = 480
	var wp: int = 0
	var frames: int = 0
	var stalled: int = 0
	var last: Vector2 = start
	while wp < path.size() and frames < 9000 and is_instance_valid(player) \
			and get_tree().current_scene == scene:
		if not player.is_moving:
			# Aim at the furthest cell of the next 20 px that has a clear line,
			# so the walk does not zigzag cell by cell.
			var target: Vector2 = path[wp]
			var step: int = wp
			while step + 1 < path.size() and path[step].distance_to(player.global_position) < 20.0 \
					and GRID.line_clear(g, player.global_position, path[step + 1]):
				step += 1
			target = path[step]
			wp = step
			var d: Vector2 = target - player.global_position
			if d.length() < 5.0:
				wp += 1
			else:
				player.start_move(d.normalized())
		await get_tree().physics_frame
		frames += 1
		# The frame the exit fires, the hero and this scene are gone.
		if not is_instance_valid(player) or get_tree().current_scene != scene:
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
	# Crossing an exit changes the scene under the walk: that is the exit
	# working, not the hero getting stuck.
	if not is_instance_valid(player) or get_tree().current_scene != scene:
		print("PROBE walk %s -> %s: LEFT THE AREA through the exit after %d frames" % [
			map_name, target_const, frames])
		return
	var end: Vector2 = player.global_position
	var ok: bool = end.distance_to(spot) < 30.0
	if not ok:
		_fails += 1
	print("PROBE walk %s -> %s: %s  %s -> %s, %d frames%s" % [
		map_name, target_const, "ARRIVED" if ok else "*** STUCK ***",
		start.round(), end.round(), frames,
		"" if ok else "  (blocked near %s)" % end.round()])
	# The clerk walk is the setup for the counter test that follows it, so this
	# scene has to keep running; the map walks are finished with.
	if target_const != "CLERK":
		scene.set_process(false)

# --- Interactions ----------------------------------------------------------

## Every script has to parse and every scene has to instantiate. This is the
## check that a change elsewhere did not break a file the play test never opens.
func _check_all_files() -> void:
	var scripts: Array[String] = []
	var scenes: Array[String] = []
	_collect("res://scripts", ".gd", scripts)
	_collect("res://scenes", ".tscn", scenes)
	var bad: int = 0
	for path in scripts:
		if load(path) == null:
			bad += 1
			print("PROBE file check: *** %s does not load ***" % path)
	for path in scenes:
		var packed: PackedScene = load(path)
		if packed == null:
			bad += 1
			print("PROBE file check: *** %s does not load ***" % path)
			continue
		var node: Node = packed.instantiate()
		if node == null:
			bad += 1
			print("PROBE file check: *** %s does not instantiate ***" % path)
			continue
		add_child(node)
		await get_tree().process_frame
		node.queue_free()
		await get_tree().process_frame
	_fails += bad
	print("PROBE file check: %d scripts, %d scenes, %d broken" % [
		scripts.size(), scenes.size(), bad])

## THE SUIT WALKS: a walk file is a strip, and its own name says how many pictures
## it holds, so the count travels with the art. This is the check that the two
## still agree — the width has to divide into that many whole pictures — and it
## belongs here in the routine test, because a suit's walk is art the player sees
## every step, and a wrong count only shows as a walk that moves too fast or too
## slow. Every folder of suit art is checked, so a new suit is covered as soon as
## its pictures land.
func _check_outfit_walks() -> void:
	var suits: Array[StringName] = Inventory.suits_with_art()
	if suits.is_empty():
		_fails += 1
		print("PROBE outfit walks *** no suit art folders found ***")
	for id in suits:
		var pictures: Dictionary = Inventory.suit_pictures(id)
		for pose in ["side", "front", "back"]:
			# A pose with no file of its own draws today's art, which has no such
			# count to fall out of step.
			if not pictures.has(pose):
				continue
			var picture: Dictionary = pictures[pose]
			var width: int = (picture["texture"] as Texture2D).get_width()
			var frames: int = int(picture["frames"])
			var ok: bool = frames >= 2 and width >= frames and width % frames == 0
			if not ok:
				_fails += 1
			print("PROBE outfit walk: %s %s %d px over %d pictures%s" % [id, pose, width,
				frames, "" if ok else "  *** the file name and the cut disagree ***"])

func _collect(dir_path: String, suffix: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for file in dir.get_files():
		if file.ends_with(suffix):
			out.append(dir_path.path_join(file))
	for sub in dir.get_directories():
		_collect(dir_path.path_join(sub), suffix, out)

## Both street NPCs, one at a time: each conversation is walked to its last line
## with real presses, and a fight that starts is reported with the scene it lands
## in. The town is reopened for the second one, because the first fight leaves it.
func _test_overworld_npcs() -> void:
	for index in 2:
		var scene: Node = await _open(SCENES["overworld"])
		await get_tree().process_frame
		var zone: Node = scene
		var player: CharacterBody2D = scene.get_node("Player")
		var npc: CharacterBody2D = zone.npcs[index]
		var npc_name: String = String(npc.npc_name)
		var spot: Vector2 = npc.global_position + Vector2(0, 26)
		# Stand where the NPC's own reach accepts the hero.
		var test_spot: Vector2 = _stand_near(scene, npc.global_position, 40.0, spot)
		player.global_position = test_spot
		player.facing_direction = (npc.global_position - test_spot).normalized()
		await get_tree().process_frame
		await _press(KEY_SPACE)
		var box: Node = scene.get_node("DialogueBox")
		var lines: Array = box.get("_lines")
		print("PROBE talk %-16s at %s: dialogue %s, %d lines, first '%s'" % [
			npc_name, test_spot.round(), box.is_displaying, lines.size(),
			String((lines[0] as Dictionary).get("text", "")) if lines.size() > 0 else "none"])
		if not box.is_displaying:
			_fails += 1
			continue
		var presses: int = 0
		while is_instance_valid(box) and box.is_displaying and presses < 40:
			await _press(KEY_SPACE)
			presses += 1
		if not is_instance_valid(box):
			print("PROBE talk %-16s ended after %d presses: the fight started, scene '%s'" % [
				npc_name, presses, get_tree().current_scene.scene_file_path])
			await _finish_battle(npc_name)
		else:
			print("PROBE talk %-16s ended after %d presses, queued battle %s" % [
				npc_name, presses, not zone.queued_battle.is_empty()])

## Fight the battle that just started to the end with real presses: FIGHT, then
## the focused move, until one side is down, and check what the game opens after
## a win. Runs at 8x so the turn timers do not hold the test.
func _finish_battle(npc_name: String) -> void:
	var battle: Node = get_tree().current_scene
	Engine.time_scale = 8.0
	var actions: int = 0
	while is_instance_valid(battle) and get_tree().current_scene == battle \
			and battle.battle_active and actions < 60:
		var commands: Control = battle.get_node("UI/CommandPanel")
		var moves: Control = battle.get_node("UI/MovePanel")
		if commands.visible or moves.visible:
			await _press(KEY_SPACE)
			actions += 1
		else:
			await get_tree().physics_frame
	Engine.time_scale = 1.0
	if not is_instance_valid(battle) or get_tree().current_scene != battle:
		print("PROBE battle vs %s: the scene left after %d actions" % [npc_name, actions])
		return
	# The battle's XP bar asks Game for its target, so it cannot show a level the
	# game will not pay out at.
	var bar: ProgressBar = battle.get_node("UI/PlayerPanel/ExpBar")
	if int(bar.max_value) == Game.exp_to_next_level():
		print("PROBE battle exp bar: target %d at Lv.%d, the same as Game" % [
			int(bar.max_value), int(battle.player_fighter.level)])
	else:
		_fails += 1
		print("PROBE battle exp bar *** target %d, Game says %d ***" % [
			int(bar.max_value), Game.exp_to_next_level()])
	var hero_hp: int = int(battle.player_fighter.current_hp)
	var enemy_name: String = String(battle.opponent_fighter.name)
	print("PROBE battle vs %s: over after %d actions, hero hp %d/%d, active %s" % [
		npc_name, actions, hero_hp, int(battle.player_fighter.max_hp), battle.battle_active])
	# A win waits on the victory lines, then hands the town back. A defeat is
	# meant to stay here and show the Game Over panel.
	var frames: int = 0
	while frames < 900:
		await get_tree().physics_frame
		frames += 1
		if get_tree().current_scene != null and get_tree().current_scene != battle:
			break
	var now: Node = get_tree().current_scene
	if now == null or now == battle:
		print("PROBE battle vs %s: stayed in the battle scene (defeat panel: %s)" % [
			npc_name, battle.get_node("UI/GameOverPanel").visible if is_instance_valid(battle) else false])
	else:
		print("PROBE battle vs %s: back in '%s' at %s" % [npc_name,
			now.scene_file_path, now.get_node("Player").global_position.round()])
		print("PROBE battle vs %s: beaten for %d more game minutes" % [npc_name,
			int(Game.flags.get("beaten:" + npc_name, 0)) - GameClock.total_minutes()])
		if now.scene_file_path.ends_with("overworld.tscn"):
			_check_beaten_look(now, enemy_name, true, "right after the win")

## The town must show a beaten enemy dimmed, and show him normally again once
## the clock passes the mark. Matched on the opponent's name, the name the mark
## is keyed on.
func _check_beaten_look(scene: Node, opponent_name: String, want_beaten: bool, when: String) -> void:
	for npc in scene.npcs:
		if String(npc.opponent_name()) != opponent_name:
			continue
		var dim: Color = npc.get_script().get_script_constant_map()["BEATEN_TINT"]
		var want: Color = dim if want_beaten else Color.WHITE
		var seen: Color = npc.get_node("Sprite").modulate
		if seen.is_equal_approx(want):
			print("PROBE look %-16s %s: dimmed %s" % [opponent_name, when, want_beaten])
		else:
			_fails += 1
			print("PROBE look %-16s *** %s: sprite %s, want %s ***" % [
				opponent_name, when, str(seen), str(want)])
		return
	_fails += 1
	print("PROBE look *** no %s standing in the town ***" % opponent_name)

## The battle writes the mark under the opponent's name. An NPC whose world name
## differs must still see it: give the Hoodlum another name, mark the opponent's,
## and check that the talk adds the last line and queues no fight.
func _test_beaten_alias() -> void:
	var scene: Node = await _open(SCENES["overworld"])
	var npc: CharacterBody2D = scene.npcs[0]
	var real_name: String = String(npc.npc_name)
	var opponent_name: String = String(npc.battle_opponent_data.get("name", ""))
	GameClock.advance_to(9, 0)
	npc.npc_name = real_name + " Alias"
	Game.mark_enemy_beaten(opponent_name)
	scene.start_conversation(npc)
	await get_tree().process_frame
	var box: Node = scene.get_node("DialogueBox")
	var lines: Array = box.get("_lines")
	var refused: bool = box.is_displaying and scene.queued_battle.is_empty() \
			and lines.size() == npc.conversation.size() + 1
	if refused:
		print("PROBE alias %-22s with %s beaten: refuses the fight, %d lines" % [
			npc.npc_name, opponent_name, lines.size()])
	else:
		_fails += 1
		print("PROBE alias *** %s with %s beaten: dialogue %s, %d lines, queued %s ***" % [
			npc.npc_name, opponent_name, box.is_displaying, lines.size(),
			not scene.queued_battle.is_empty()])
	npc.npc_name = real_name
	var presses: int = 0
	while is_instance_valid(box) and box.is_displaying and presses < 40:
		await _press(KEY_SPACE)
		presses += 1

## A beaten enemy waits a day. The town comes back after the mark is written,
## the way a won fight leaves it, and he stands there dimmed. Driven with real
## presses: after the mark he talks and no fight starts, at 23 hours the wait
## holds, at 24 hours the sprite is normal and the fight starts again.
func _test_beaten_enemy() -> void:
	GameClock.advance_to(9, 0)
	var now: int = GameClock.total_minutes()
	# The battle writes the mark, then hands the town back, so the town is built
	# after the mark. This is that order, for the Hoodlum of the town.
	Game.mark_enemy_beaten("Hoodlum")
	var scene: Node = await _open(SCENES["overworld"])
	var player: CharacterBody2D = scene.get_node("Player")
	var npc: CharacterBody2D = scene.npcs[0]
	var npc_name: String = String(npc.npc_name)
	var spot: Vector2 = _stand_near(scene, npc.global_position, 40.0, npc.global_position + Vector2(0, 26))
	player.global_position = spot
	player.facing_direction = (npc.global_position - spot).normalized()
	await get_tree().process_frame

	var until: int = int(Game.flags.get("beaten:" + npc_name, 0))
	if until - now == 24 * 60 and not Game.can_fight_enemy(npc_name):
		print("PROBE beaten %s: marked %d minutes ahead, cannot fight" % [npc_name, until - now])
	else:
		_fails += 1
		print("PROBE beaten %s *** marked %d minutes ahead, can fight %s ***" % [
			npc_name, until - now, Game.can_fight_enemy(npc_name)])

	await _talk_to(scene, npc, 40)
	if get_tree().current_scene == scene and scene.queued_battle.is_empty():
		print("PROBE beaten %s: talked, no fight on the street" % npc_name)
	else:
		_fails += 1
		print("PROBE beaten %s *** a fight started while beaten ***" % npc_name)

	GameClock.advance_hours(23)
	var early: bool = Game.can_fight_enemy(npc_name)
	print("PROBE beaten %s: after 23 h can fight %s" % [npc_name, early])
	_check_beaten_look(scene, String(npc.opponent_name()), true, "after 23 h")
	if early:
		_fails += 1

	GameClock.advance_hours(1)
	var free: bool = Game.can_fight_enemy(npc_name)
	print("PROBE beaten %s: after 24 h can fight %s" % [npc_name, free])
	_check_beaten_look(scene, String(npc.opponent_name()), false, "at the mark")
	if not free:
		_fails += 1
		return

	await _talk_to(scene, npc, 40)
	if get_tree().current_scene != scene:
		print("PROBE beaten %s: the fight starts again after 24 h, scene '%s'" % [
			npc_name, get_tree().current_scene.scene_file_path])
	else:
		_fails += 1
		print("PROBE beaten %s *** no fight after 24 h ***" % npc_name)

## The mark rides in Game.flags, which SaveSystem writes as one block. Mark an
## enemy, save, then wipe the live flags and move the clock, as a fresh process
## would look, and check that only the file brings the mark and the clock back:
## still beaten at the saved minute, beaten one minute before, free at the mark.
func _test_beaten_save_round_trip() -> void:
	var enemy_name: String = "Hoodlum"
	var key: String = "beaten:" + enemy_name
	# A save of the player's own is put back afterwards, so the main menu is
	# not left offering to load this test.
	var kept_save: Dictionary = _keep_save()

	GameClock.advance_to(10, 0)
	Game.flags.clear()
	Game.mark_enemy_beaten(enemy_name)
	var now: int = GameClock.total_minutes()
	var until: int = int(Game.flags.get(key, 0))

	if not SaveSystem.save_game():
		_fails += 1
		print("PROBE save *** save_game() failed ***")
	else:
		var raw: String = FileAccess.get_file_as_string(SaveSystem.SAVE_PATH)
		# The flags block is written with this key next to the clock minute.
		if raw.contains("\"%s\":%d" % [key, until]):
			print("PROBE save: file holds %s = %d at clock minute %d" % [key, until, now])
		else:
			_fails += 1
			print("PROBE save *** file has no %s = %d ***" % [key, until])

	# A fresh process: no mark in memory and the clock has moved on.
	Game.flags.clear()
	GameClock.advance_hours(3)
	if not SaveSystem.load_game():
		_fails += 1
		print("PROBE load *** load_game() failed ***")

	var back: int = int(Game.flags.get(key, -1))
	var clock_back: bool = GameClock.total_minutes() == now
	if back == until and clock_back and not Game.can_fight_enemy(enemy_name):
		print("PROBE load: %s reads %s at clock minute %d, cannot fight" % [
			key, str(Game.flags.get(key)), GameClock.total_minutes()])
	else:
		_fails += 1
		print("PROBE load *** %s reads %s, clock %d (want %d), can fight %s ***" % [
			key, str(Game.flags.get(key)), GameClock.total_minutes(), now,
			Game.can_fight_enemy(enemy_name)])

	# The wait is counted from the loaded clock, not from the moment of the load.
	GameClock.advance_minutes(maxi(until - GameClock.total_minutes() - 1, 0))
	var early: bool = Game.can_fight_enemy(enemy_name)
	GameClock.advance_minutes(1)
	var free: bool = Game.can_fight_enemy(enemy_name)
	if early or not free:
		_fails += 1
	print("PROBE load: after the reload, one minute before the mark can fight %s, at the mark %s" % [
		early, free])

	_put_save_back(kept_save)

## Keep the player's own save so a test that writes over it can put it back.
func _keep_save() -> Dictionary:
	var kept: Dictionary = {"had": SaveSystem.has_save(), "text": ""}
	if kept["had"]:
		kept["text"] = FileAccess.get_file_as_string(SaveSystem.SAVE_PATH)
	return kept

## Put back what _keep_save() took, or remove the test's own file when the
## player had no save to lose.
func _put_save_back(kept: Dictionary) -> void:
	if not kept["had"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveSystem.SAVE_PATH))
		return
	var file: FileAccess = FileAccess.open(SaveSystem.SAVE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(String(kept["text"]))
		file.close()

## A save written before the party was cut must still load. It carries a "party"
## list; the loader ignores it now, and the hero comes from player_stats, which
## is the one copy every screen reads.
func _test_old_save_with_party() -> void:
	var kept_save: Dictionary = _keep_save()
	var kept_stats: Dictionary = Game.player_stats
	var kept_position: Vector2 = Game.player_position
	var kept_location: String = Game.current_location
	var kept_flags: Dictionary = Game.flags

	var saved_hero: Dictionary = Game.DEFAULT_PLAYER_STATS.duplicate(true)
	saved_hero["level"] = 7
	saved_hero["exp"] = 20
	saved_hero["max_hp"] = 240
	saved_hero["current_hp"] = 40
	var file: FileAccess = FileAccess.open(SaveSystem.SAVE_PATH, FileAccess.WRITE)
	if file == null:
		_fails += 1
		print("PROBE old save *** the file would not open ***")
		return
	file.store_string(JSON.stringify({
		"version": 2,
		"player_stats": saved_hero,
		"party": [saved_hero.duplicate(true)],
		"position": {"x": 300, "y": 220},
		"location": "overworld",
		"flags": {},
		"systems": {},
	}))
	file.close()

	var loaded: bool = SaveSystem.load_game()
	var level: int = int(Game.player_stats["level"])
	var hp: int = int(Game.player_stats["current_hp"])
	var fighter: Variant = Game.get_active_fighter()
	var same: bool = fighter is Dictionary and is_same(fighter, Game.player_stats)
	print("PROBE old save: loaded %s, Lv.%d at %d HP, the fighter is player_stats %s" % [
		loaded, level, hp, same])
	if not loaded or level != 7 or hp != 40 or not same:
		_fails += 1
		print("PROBE old save *** the hero did not come back from player_stats ***")

	# Put the run back, then the file the player had.
	Game.player_stats = kept_stats
	Game.player_position = kept_position
	Game.current_location = kept_location
	Game.flags = kept_flags
	Game.sync_hero()
	_put_save_back(kept_save)

## Open the conversation with real presses and walk it with presses again. The
## line count is checked against the conversation plus the refusal line.
func _talk_to(scene: Node, npc: CharacterBody2D, max_presses: int) -> void:
	var npc_name: String = String(npc.npc_name)
	await _press(KEY_SPACE)
	var box: Node = scene.get_node("DialogueBox")
	var lines: Array = box.get("_lines")
	var want: int = npc.conversation.size() + (1 if not Game.can_fight_enemy(npc_name) else 0)
	if box.is_displaying and lines.size() == want:
		print("PROBE talk %-16s beaten: %d lines, last '%s'" % [
			npc_name, lines.size(), String((lines[lines.size() - 1] as Dictionary).get("text", ""))])
	else:
		_fails += 1
		print("PROBE talk %-16s *** dialogue %s, %d lines, want %d ***" % [
			npc_name, box.is_displaying, lines.size(), want])
	var presses: int = 0
	while is_instance_valid(box) and box.is_displaying and presses < max_presses:
		# While he is resting there is no FIGHT on the answers, but a blind press
		# would pick a phrase and a lost roll starts the very fight this check is
		# proving cannot start. Leave the answers alone and press again after the
		# rest, when the fight is what the test wants.
		if box.asking and not Game.can_fight_enemy(npc_name):
			# Closed, not left open: the check after the rest starts a new talk
			# with FIGHT back on the answers, and an old menu would swallow it.
			box.close()
			break
		await _press(KEY_SPACE)
		presses += 1

func _test_doors() -> void:
	# MART: walk in, then talk to the clerk with real keys, then walk off the
	# floor edge and check where the hero comes back to the town.
	var town: Node = await _open(SCENES["overworld"])
	var c: Dictionary = town.get_script().get_script_constant_map()
	var player: CharacterBody2D = town.get_node("Player")
	# Doors open on the step now, so he stands below the doorway and walks in.
	var door: Rect2 = c.MART_DOORSTEP
	player.global_position = door.get_center() * town.get_node("Map").scale.x + Vector2(0, 30)
	await get_tree().process_frame
	await _step_until_door(town, player, Vector2.UP)
	var here: String = get_tree().current_scene.scene_file_path
	print("PROBE MART door: scene '%s'" % here)
	if not here.ends_with("mart.tscn"):
		_fails += 1
		return

	var mart: Node = get_tree().current_scene
	var clerk: Node2D = mart.get_node("Shopkeeper")
	var hero: CharacterBody2D = mart.get_node("Player")
	hero.global_position = clerk.global_position + Vector2(0, 60)
	hero.facing_direction = Vector2.UP
	await get_tree().process_frame
	await _press(KEY_SPACE)
	var box: Node = mart.get_node("DialogueBox")
	print("PROBE MART clerk from %s: dialogue %s, first '%s'" % [
		hero.global_position.round(), box.is_displaying,
		String(((box.get("_lines") as Array)[0] as Dictionary).get("text", ""))
			if (box.get("_lines") as Array).size() > 0 else "none"])
	if not box.is_displaying:
		_fails += 1

	# Theodore's house and back.
	town = await _open(SCENES["overworld"])
	c = town.get_script().get_script_constant_map()
	player = town.get_node("Player")
	door = c.THEODORE_DOORSTEP
	player.global_position = door.get_center() * town.get_node("Map").scale.x + Vector2(0, 30)
	await get_tree().process_frame
	await _step_until_door(town, player, Vector2.UP)
	here = get_tree().current_scene.scene_file_path
	var house: Node = get_tree().current_scene
	var house_hero: CharacterBody2D = house.get_node("Player")
	print("PROBE Theodore door: scene '%s', spawn %s" % [here, house_hero.global_position.round()])
	if not here.ends_with("theodore_house.tscn"):
		_fails += 1
		return
	# The way out is the porch: he starts just above it and steps down into it.
	var porch: Rect2 = house.get_script().get_script_constant_map()["FRONT_DOORSTEP"]
	house_hero.global_position = Vector2(
		porch.get_center().x, porch.position.y - 14
	) * house.get_node("Map").scale.x
	await get_tree().process_frame
	await _step_until_door(house, house_hero, Vector2.DOWN)
	here = get_tree().current_scene.scene_file_path
	var back: Node = get_tree().current_scene
	print("PROBE leaving the house: scene '%s', spawn %s (a step down)" % [
		here, back.get_node("Player").global_position.round()])
	if not here.ends_with("overworld.tscn"):
		_fails += 1

	# The city road: cross into the city and come back.
	var city_entry: Rect2 = c.CITY_ROAD_EXIT
	player = back.get_node("Player")
	player.global_position = city_entry.get_center()
	await get_tree().process_frame
	await get_tree().process_frame
	here = get_tree().current_scene.scene_file_path
	print("PROBE road to the city: scene '%s'" % here)
	if here.ends_with("city1.tscn"):
		var city: Node = get_tree().current_scene
		var cc: Dictionary = city.get_script().get_script_constant_map()
		var city_hero: CharacterBody2D = city.get_node("Player")
		print("PROBE city arrival: spawn %s" % city_hero.global_position.round())
		city_hero.global_position = cc.TOWN_ROAD_EXIT.get_center()
		await get_tree().process_frame
		await get_tree().process_frame
		print("PROBE road back to town: scene '%s'" % get_tree().current_scene.scene_file_path)
	else:
		_fails += 1

func _test_mart_counter() -> void:
	# The hero walks to the counter from the door, the way a player does, and
	# everything after this uses where that walk left him.
	await _walk_route("mart", "CLERK")
	var mart: Node = get_tree().current_scene
	Wallet.add(5000, &"playtest")
	var clerk: Node2D = mart.get_node("Shopkeeper")
	var hero: CharacterBody2D = mart.get_node("Player")
	print("PROBE counter: hero at %s, %.0f px from the clerk" % [
		hero.global_position.round(), hero.global_position.distance_to(clerk.global_position)])
	await get_tree().process_frame
	var box: Node = mart.get_node("DialogueBox")
	var presses: int = 0
	while not box.asking and presses < 20:
		await _press(KEY_SPACE)
		presses += 1
	print("PROBE counter: answers after %d presses" % presses)
	print("PROBE counter: answers in the same box %s, box up %s, gate %s" % [box.asking,
		box.is_displaying, preload("res://scripts/ui/ui_modal.gd").is_held()])
	if not box.asking or not box.is_displaying:
		_fails += 1
		return

	# The answers are trading only: talk, buy, sell and leave. No row hands out
	# work, and the line the clerk just said stays beside them.
	var line: Label = box.get_node("Root/Frame/Inner/BottomText")
	var answers: Array[String] = []
	for node in box.find_children("*", "Button", true, false):
		var answer: Button = node
		if answer.is_visible_in_tree():
			answers.append(answer.text.replace("\n", " "))
	print("PROBE counter: answers %s, last line kept \"%s\"" % [str(answers), line.text])
	if answers != ["SMALL TALK", "BUY", "SELL", "LEAVE"] or line.text.is_empty():
		_fails += 1
		print("PROBE counter *** want only SMALL TALK, BUY, SELL and LEAVE ***")

	# Every line he can say fits the box's narrow text field: a longer one would
	# run under the answers.
	var shop_script := preload("res://scripts/world/shopkeeper.gd")
	var longest: int = 0
	for sets: Array in [shop_script.GREETINGS, shop_script.SMALL_TALKS, [shop_script.NIGHT_GREETING]]:
		for one_set: Array in sets:
			for entry: Dictionary in one_set:
				longest = maxi(longest, String(entry.get("text", "")).length())
	print("PROBE clerk: %d greetings, %d small talks, 1 late set, longest line %d" % [
		shop_script.GREETINGS.size(), shop_script.SMALL_TALKS.size(), longest])
	if longest > 60:
		_fails += 1
		print("PROBE clerk *** a line is too long for the box ***")

	# A second visit is not the first one: the greeting takes turns, and one of the
	# turns names the shop it is said in.
	var said: Array[String] = []
	for _visit in 3:
		var said_set: Array = clerk.call("next_greeting")
		said.append(String((said_set[0] as Dictionary).get("text", "")))
	var named: bool = false
	var clerk_shop: String = String(clerk.get("shop_name"))
	for spoken: String in said:
		named = named or spoken.contains(clerk_shop)
	print("PROBE clerk: three visits open %s, one names the %s: %s" % [str(said), clerk_shop, named])
	if said.size() != 3 or said[0] == said[1] or said[1] == said[2] or not named:
		_fails += 1
		print("PROBE clerk *** the greeting does not take turns ***")

	# The shelf only lists items this build has, and it carries a real choice of
	# food and drink: a missing .tres would drop a row without a word.
	var stock_missing: int = 0
	var stocked_food: int = 0
	var stocked_drink: int = 0
	var stock: Array = clerk.get("stock")
	for id: StringName in stock:
		var stocked = ItemDB.item(id)
		if stocked == null:
			stock_missing += 1
			continue
		# Gear on the same shelf has no effect: only the edible rows are counted.
		if stocked.effect != null:
			stocked_food += 1 if stocked.effect.food > 0 else 0
			stocked_drink += 1 if stocked.effect.drink > 0 else 0
	print("PROBE clerk: %d on the shelf, %d missing, %d food, %d drink" % [
		stock.size(), stock_missing, stocked_food, stocked_drink])
	if stock_missing > 0 or stocked_food < 3 or stocked_drink < 3:
		_fails += 1
		print("PROBE clerk *** the shelf is missing food, drink or an item ***")

	# The counter asks him about a sale: a stocked item gets his line, an item he
	# has no line for is sold without one.
	var tupperware_line: String = String(clerk.call("buy_line", &"tupperware"))
	var silent_line: String = String(clerk.call("buy_line", &"stapler"))
	print("PROBE clerk: tupperware '%s', no line for a stapler: %s" % [
		tupperware_line, silent_line.is_empty()])
	if tupperware_line.is_empty() or not silent_line.is_empty():
		_fails += 1
		print("PROBE clerk *** a sale gets no comment, or an unstocked one does ***")
	# He has a word for what the counter bought back too, on the same key.
	var sold_line: String = String(clerk.call("sell_line", &"lukewarm_coffee"))
	print("PROBE clerk: selling the coffee back gets '%s'" % sold_line)
	if sold_line.is_empty():
		_fails += 1
		print("PROBE clerk *** a sale back gets no comment ***")

	# After dark he stops taking turns: every late visit gets the night set, and
	# the hour is asked of him, so the game's own clock is not moved by a test.
	var late: Array = clerk.call("next_greeting", 23)
	var late_line: String = String((late[0] as Dictionary).get("text", ""))
	# The late set is not a turn and does not use one up: the day after the night
	# carries on where the day left off, which is the second greeting said.
	var after_night: String = String((clerk.call("next_greeting", 15) as Array)[0].get("text", ""))
	print("PROBE clerk: at 23:00 he opens %s, at 15:00 again %s" % [late_line, after_night])
	if not late_line.contains("register is asleep") or after_night != said[1]:
		_fails += 1
		print("PROBE clerk *** the night set is wrong or ate a day turn ***")

	var buy: Button = _button(box, "BUY")
	buy.grab_focus()
	await _press(KEY_SPACE)
	var shop: Control = mart.get_node("Menus/ShopScreen")
	print("PROBE counter: shop %s, wallet %d" % [shop.visible, Wallet.get_balance()])
	if not shop.visible:
		_fails += 1
		return
	var row: Button = _first_row(shop)
	if row != null:
		var label: String = row.text
		row.grab_focus()
		await _press(KEY_SPACE)
		var bag_ids: PackedStringArray = []
		for entry in Inventory.entries():
			bag_ids.append(String(entry.item.id))
		print("PROBE counter: after buying '%s', wallet %d, bag %s" % [
			label, Wallet.get_balance(), str(bag_ids)])
		# The clerk has a word about what he just sold: the coffee's own line is
		# under the item on the counter's toast.
		var toast: Label = shop.find_child("Toast", true, false)
		var said_after: String = toast.text if toast != null else ""
		print("PROBE counter: the counter says '%s'" % said_after.replace("\n", " / "))
		if not said_after.contains("on purpose"):
			_fails += 1
			print("PROBE counter *** the clerk said nothing about the coffee ***")
	await _press(KEY_ESCAPE)
	await get_tree().process_frame
	print("PROBE counter: Esc -> shop %s, answers %s" % [shop.visible, box.asking])

	# Selling: the counter lists what the bag holds and pays for one of it.
	Inventory.add_item(ItemDB.item(&"lukewarm_coffee"), 2)
	var sell: Button = _button(box, "SELL")
	sell.grab_focus()
	await _press(KEY_SPACE)
	print("PROBE sell: shop %s, mode rows %d" % [shop.visible, _rows(shop).size()])
	for i in 2:
		var coffee: Button = _row_named(shop, "Lukewarm Coffee")
		if coffee == null:
			print("PROBE sell: no coffee row on press %d" % (i + 1))
			break
		var before: int = Wallet.get_balance()
		coffee.grab_focus()
		await _press(KEY_SPACE)
		print("PROBE sell press %d: wallet +%d, coffee left %d" % [
			i + 1, Wallet.get_balance() - before, Inventory.count_item(&"lukewarm_coffee")])
	# The clerk has a word about buying his own coffee back, under the sale line.
	var sell_toast: Label = shop.find_child("Toast", true, false)
	var sold_said: String = sell_toast.text if sell_toast != null else ""
	print("PROBE sell: the counter says '%s'" % sold_said.replace("\n", " / "))
	if not sold_said.contains("own coffee"):
		_fails += 1
		print("PROBE sell *** the clerk said nothing about buying it back ***")
	await _press(KEY_ESCAPE)
	await get_tree().process_frame

	# No choice on the counter hands out work at any level, so the level the
	# hero has cannot open one. Leave the box, so the next test starts clean.
	await _press(KEY_ESCAPE)
	print("PROBE counter: box closed %s after the sale" % (not box.is_displaying))
	if box.is_displaying:
		_fails += 1

## Walking off the shop floor is the way out of the MART, so this holds the key
## the way a player does and checks the town the hero lands in stays put.
func _test_mart_exit() -> void:
	var scene: Node = await _open(SCENES["mart"])
	var hero: CharacterBody2D = scene.get_node("Player")
	hero.global_position = Vector2(360, 430)
	await get_tree().process_frame
	Input.parse_input_event(_event(KEY_DOWN, true))
	var frames: int = 0
	while get_tree().current_scene == scene and frames < 240:
		await get_tree().physics_frame
		frames += 1
	Input.parse_input_event(_event(KEY_DOWN, false))
	await get_tree().process_frame
	var here: String = get_tree().current_scene.scene_file_path
	print("PROBE mart exit by walking: scene '%s' after %d frames, spawn %s" % [
		here, frames, get_tree().current_scene.get_node("Player").global_position.round()])
	if not here.ends_with("overworld.tscn"):
		_fails += 1
	for i in 30:
		await get_tree().physics_frame
	print("PROBE mart exit: still '%s' 30 frames later" % get_tree().current_scene.scene_file_path)

## The move table is the only place a power is written, and a name it does not
## hold still lands for the old default, so an opponent's unknown move is not a
## crash or a zero. tools/probe_moves.gd owns the rest of the table: the hit
## chances and the learned levels.
func _test_move_table() -> void:
	var registry = load("res://scripts/battle/move_registry.gd")
	var powers: Array[int] = []
	for move_name in ["Punch", "Kick", "Elbow Strike", "Headbutt", "Haymaker", "Shoulder Barge"]:
		powers.append(int(registry.power_of(move_name)))
	print("PROBE moves: Punch, Kick, Elbow Strike, Headbutt, Haymaker, unknown -> %s" % str(powers))
	if powers != [30, 40, 46, 55, 65, 30]:
		_fails += 1
		print("PROBE moves *** want [30, 40, 46, 55, 65, 30] ***")

## The sheet end to end: a task pays XP, Intelligence raises it, a level hands
## out points, the skill screen spends one with a real press, and the numbers the
## battle and the shop read move with it. The saved block round-trips last.
func _test_stats() -> void:
	Stats.reset_sheet()
	Game.player_stats["level"] = 1
	Game.player_stats["exp"] = 0
	Stats.sync_max_hp()
	print("PROBE sheet: %s, free points %d" % [_sheet_text(), Stats.free_points])
	# One source for the fight: the battle formula's two hero numbers come from
	# the sheet now, and the fighter carries no copy of them.
	print("PROBE fight: level 1 -> ATK %d, DEF %d, fighter holds attack %s" % [
		Stats.attack(), Stats.defense(), Game.player_stats.has("attack")])
	if Stats.attack() != 15 or Stats.defense() != 10 or Game.player_stats.has("attack") \
			or Game.player_stats.has("defense") or Game.player_stats.has("speed"):
		_fails += 1
		print("PROBE fight *** the hero still has two sets of numbers ***")

	# A plain task and the same task with two points of Intelligence: a point is
	# +5% XP, and the award rounds up so a small task still shows the bonus.
	var plain: int = Stats.experience_award(10)
	Stats.grant_level_points(1)
	Stats.spend(&"intelligence")
	Stats.spend(&"intelligence")
	var smart: int = Stats.experience_award(10)
	print("PROBE XP: 10 base -> %d plain, %d with INT %d" % [
		plain, smart, Stats.attribute(&"intelligence")])
	if plain != 10 or smart != 11:
		_fails += 1
		print("PROBE XP *** want 10 and 11 ***")

	# The same road a won fight takes. 40 + 11 crosses the 50 the
	# second level asks for and hands out the two points.
	Game.player_stats["exp"] = 40
	var gained: int = int(Game.gain_exp(10))
	var level: int = int(Game.player_stats["level"])
	var max_hp: int = int(Game.player_stats["max_hp"])
	print("PROBE XP: gain_exp(10) paid %d, level %d, exp %d, free points %d, max HP %d" % [
		gained, level, int(Game.player_stats["exp"]), Stats.free_points, max_hp])
	if gained != smart or level != 2 or Stats.free_points != 2 \
			or max_hp != Stats.BASE_MAX_HP + Stats.HP_PER_LEVEL:
		_fails += 1
		print("PROBE XP *** level, points or max HP did not follow ***")

	# A level still grows both fight numbers by what the fighter used to carry,
	# so moving them into the sheet did not move the balance.
	print("PROBE fight: level %d -> ATK %d, DEF %d" % [level, Stats.attack(), Stats.defense()])
	if Stats.attack() != 18 or Stats.defense() != 12:
		_fails += 1
		print("PROBE fight *** a level did not raise attack and defense as before ***")

	# The screen a player uses: seven rows, and the row press is what spends.
	var sheet = preload("res://scripts/ui/skills_screen.gd").new()
	add_child(sheet)
	sheet.open()
	# open() hands the focus to the first row on the next frame; moving it before
	# that would press STRENGTH instead.
	await get_tree().process_frame
	var endurance: Button = _button(sheet, "ENDURANCE")
	var before_hp: int = int(Game.player_stats["max_hp"])
	if endurance == null or not sheet.visible:
		_fails += 1
		print("PROBE sheet *** the skills screen has no ENDURANCE row ***")
	else:
		endurance.grab_focus()
		await _press(KEY_SPACE)
		print("PROBE sheet: ENDURANCE pressed -> %d, max HP %d -> %d, free points %d" % [
			Stats.attribute(&"endurance"), before_hp, int(Game.player_stats["max_hp"]),
			Stats.free_points])
		if Stats.attribute(&"endurance") != Stats.START + 1 \
				or int(Game.player_stats["max_hp"]) != before_hp + Stats.HP_PER_ENDURANCE:
			_fails += 1
	sheet.close()
	sheet.queue_free()

	# The numbers the live systems read: melee, prices, critical hits, stress.
	Stats.grant_level_points(3)
	for id in [&"strength", &"charisma", &"willpower", &"luck"]:
		Stats.spend(id)
	Game.flags[Stats.STRESS_FLAG] = 0
	var stressed: int = int(Stats.add_stress(100))
	var charged: int = int(Stats.buy_price(1000))
	var paid: int = int(Stats.sell_price(500))
	print("PROBE sheet: attack %d, shop 1000 -> %d, sells 500 -> %d, crit %d%%, stress 100 -> %d" % [
		Stats.attack(), charged, paid,
		int(round(Stats.crit_chance() * 100.0)), stressed])
	# Attack is 18 at level 2 with a plain sheet, so 19 means Strength reached the
	# number the battle formula divides instead of only a multiplier beside it.
	if charged >= 1000 or paid <= 500 or Stats.crit_chance() <= 0.0 \
			or stressed >= 100 or Stats.attack() != 19:
		_fails += 1
		print("PROBE sheet *** a spent point did not reach its system ***")

	# The page, the battle and the sheet read one fighter, and that fighter is
	# player_stats itself, not a copy.
	var hero: Variant = Game.get_active_fighter()
	var one_hero: bool = hero is Dictionary and is_same(hero, Game.player_stats)
	print("PROBE hero: the fighter is player_stats %s, Lv.%d" % [
		one_hero, int(Game.player_stats["level"])])
	if not one_hero:
		_fails += 1
		print("PROBE hero *** the battle reads a copy of the hero ***")

	# The status window a player opens: the same two numbers, the level and the
	# attributes, with the three body meters on the same page.
	var page_screen = preload("res://scripts/ui/status_screen.gd").new()
	add_child(page_screen)
	page_screen.open()
	var page: String = String(page_screen.reading_text())
	print("PROBE status page: %s" % page.replace("\n", " | "))
	if not page.contains("ATK  %d   DEF  %d" % [Stats.attack(), Stats.defense()]) \
			or not page.contains("STR %d" % Stats.attribute(&"strength")) \
			or not page.contains("Lv.%d" % int(Game.player_stats["level"])) \
			or not page.contains("BODY") or not page.contains("EFFECTS") \
			or page_screen._meters.size() != Needs.KINDS.size():
		_fails += 1
		print("PROBE status page *** not the sheet's own numbers ***")
	page_screen.close()
	page_screen.queue_free()

	# The readout outside battle: the same level, XP and points, so a point
	# waiting is seen without opening the menu. The battle the beaten test started
	# still holds the clock, so the corner is read in the town.
	await _open(SCENES["overworld"])
	var hud: Node = Stats.hud
	hud.refresh()
	var reading: String = String(hud.reading_text())
	print("PROBE hud: '%s', chip at %s, visible %s" % [
		reading, hud.get_node("Panel").position.round(), hud.visible])
	if not reading.contains("LV 2") or not reading.contains("XP 1/100") \
			or not reading.contains("%d SKILL POINTS" % Stats.free_points):
		_fails += 1
		print("PROBE hud *** the readout does not match the sheet ***")
	if not hud.visible:
		_fails += 1
		print("PROBE hud *** hidden in the town, where nothing holds the clock ***")

	# A menu and a battle take the corner: the battle has its own XP bar.
	EventBus.time_block_requested.emit(&"menu")
	print("PROBE hud: while a menu holds the clock, visible %s" % hud.visible)
	if hud.visible:
		_fails += 1
		print("PROBE hud *** still on screen behind a menu ***")
	EventBus.time_unblock_requested.emit(&"menu")
	if not hud.visible:
		_fails += 1
		print("PROBE hud *** did not come back when the menu closed ***")

	# The STATUS row opens its own window instead of printing into the panel.
	PauseMenu.open()
	PauseMenu.open_status()
	print("PROBE status row: window %s, menu panel %s" % [
		PauseMenu._status.visible, PauseMenu._root.visible])
	if not PauseMenu._status.visible or PauseMenu._root.visible:
		_fails += 1
		print("PROBE status row *** STATUS did not open its window ***")
	PauseMenu.close()
	if PauseMenu._status.visible or PauseMenu.visible:
		_fails += 1
		print("PROBE status row *** closing the menu left the window up ***")

	# The block SaveSystem writes: the whole sheet and the points left over.
	var free_before: int = Stats.free_points
	var block: Dictionary = Stats.save_data()
	Stats.reset_sheet()
	Stats.load_data(block)
	print("PROBE sheet: saved block -> %s, free %d, max HP %d" % [
		_sheet_text(), Stats.free_points, int(Game.player_stats["max_hp"])])
	if Stats.attribute(&"strength") != Stats.START + 1 \
			or Stats.attribute(&"intelligence") != Stats.START + 2 \
			or Stats.attribute(&"endurance") != Stats.START + 1 \
			or Stats.free_points != free_before:
		_fails += 1
		print("PROBE sheet *** the saved block came back different ***")

	# Back to the starting sheet, so the next test run starts level 1.
	Stats.reset_sheet()
	Game.player_stats["level"] = 1
	Game.player_stats["exp"] = 0
	Stats.sync_max_hp()

## THE HELD WEAPON: one at a time, the fight and the status page read the same
## attack, and the save carries the weapon by id and no second copy of it.
func _test_weapon() -> void:
	Stats.reset_sheet()
	Game.player_stats["level"] = 1
	Game.player_stats["exp"] = 0
	Stats.sync_max_hp()
	var bare: int = Stats.attack()
	print("PROBE weapon: bare hands -> ATK %d, held '%s', bonus %d" % [
		bare, Inventory.held_weapon_text(), Inventory.weapon_attack_bonus()])
	if bare != Stats.BASE_ATTACK or Inventory.held_weapon != &"" \
			or Inventory.weapon_attack_bonus() != 0:
		_fails += 1
		print("PROBE weapon *** a fresh hero already holds a weapon ***")

	# Each weapon as its file says: the bonus, the bag losing it while held, and
	# the sheet's attack moving by that bonus and nothing else.
	var want: Array = [
		[&"rolled_newspaper", "Rolled-Up Newspaper", 2],
		[&"wooden_bat", "Wooden Bat", 5],
		[&"sledgehammer", "Sledgehammer", 9],
	]
	for row: Array in want:
		var id: StringName = row[0]
		var item: ItemData = ItemDB.item(id)
		if item == null:
			_fails += 1
			print("PROBE weapon *** no item file for %s ***" % String(id))
			continue
		Inventory.add_item(item, 1)
		var entry: InventoryEntry = null
		for held_entry in Inventory.entries():
			if held_entry.item.id == id:
				entry = held_entry
		var used: bool = entry != null and Inventory.use_entry(entry)
		var want_text: String = "%s (+%d ATK)" % [String(row[1]), int(row[2])]
		print("PROBE weapon: holding %s -> used %s, ATK %d, bonus %d, in the bag %d, page says '%s'" % [
			String(Inventory.held_weapon), used, Stats.attack(), Inventory.weapon_attack_bonus(),
			Inventory.count_item(id), Inventory.held_weapon_text()])
		if not used or String(Inventory.held_weapon) != String(id) \
				or Inventory.weapon_attack_bonus() != int(row[2]) \
				or Stats.attack() != bare + int(row[2]) \
				or Inventory.count_item(id) != 0 \
				or Inventory.held_weapon_text() != want_text:
			_fails += 1
			print("PROBE weapon *** the %s does not do what its file says ***" % String(id))

	# ONE HELD ITEM: each swap hands the old weapon back to the bag.
	print("PROBE weapon: after three swaps the bag holds newspaper %d, bat %d, hammer %d, held %s" % [
		Inventory.count_item(&"rolled_newspaper"), Inventory.count_item(&"wooden_bat"),
		Inventory.count_item(&"sledgehammer"), String(Inventory.held_weapon)])
	if String(Inventory.held_weapon) != "sledgehammer" \
			or Inventory.count_item(&"rolled_newspaper") != 1 \
			or Inventory.count_item(&"wooden_bat") != 1 \
			or Inventory.count_item(&"sledgehammer") != 0:
		_fails += 1
		print("PROBE weapon *** the old weapon did not come back to the bag ***")
	# A weapon he is not carrying cannot be held, and a thing that is not a weapon
	# cannot be held either.
	Inventory.remove_item(&"wooden_bat", 1)
	var uncarried: bool = Inventory.hold_weapon(&"wooden_bat")
	Inventory.add_item(ItemDB.item(&"wooden_bat"), 1)
	var not_weapon: bool = Inventory.hold_weapon(&"stapler") or Inventory.hold_weapon(&"nope")
	print("PROBE weapon: holding an uncarried bat %s, holding a stapler or a bad id %s, still holding %s" % [
		uncarried, not_weapon, String(Inventory.held_weapon)])
	if uncarried or not_weapon or String(Inventory.held_weapon) != "sledgehammer":
		_fails += 1
		print("PROBE weapon *** he held something that is not in his bag ***")

	# The status page: the same ATK the sheet gives, with the weapon named under
	# EFFECTS so the player can see where the extra points come from.
	var page_screen = preload("res://scripts/ui/status_screen.gd").new()
	add_child(page_screen)
	page_screen.open()
	var page: String = String(page_screen.reading_text())
	print("PROBE weapon: the status page shows ATK %d (sheet %d) and '%s'" % [
		bare + 9, Stats.attack(), Inventory.held_weapon_text()])
	if Stats.attack() != bare + 9 \
			or not page.contains("ATK  %d   DEF  %d" % [bare + 9, Stats.defense()]) \
			or not page.contains("HELD  Sledgehammer (+9 ATK)") \
			or not page.contains("ATTACK %d" % (bare + 9)):
		_fails += 1
		print("PROBE weapon *** the status page does not show the held weapon ***")
	page_screen.close()
	page_screen.queue_free()

	# The battle: a real fight opened with the hammer in hand, and the number the
	# damage formula divides is the sheet's own ATK with the weapon inside it.
	Game.start_battle(preload("res://scripts/overworld_controller.gd").HOODLUM_STATS.duplicate(true))
	for _frame in 14:
		await get_tree().process_frame
	var fight: Node = get_tree().current_scene
	var battle_attack: float = -1.0
	if fight != null and fight.has_method("_attack_of"):
		battle_attack = float(fight.call("_attack_of", fight.player_fighter))
	print("PROBE weapon: in the battle the hero's attack is %.0f, the sheet says %d, the hammer adds %d" % [
		battle_attack, Stats.attack(), Inventory.weapon_attack_bonus()])
	if int(battle_attack) != Stats.attack() or int(battle_attack) != bare + 9:
		_fails += 1
		print("PROBE weapon *** the battle and the status page disagree ***")
	if fight != null and bool(fight.get("battle_active")):
		fight.set("battle_active", false)
	await _open(SCENES["overworld"])

	# The save: the weapon travels by id, not as an item in the grid. An old save
	# with no weapon key is bare hands, and the loaded save swings the hammer again.
	var saved: Dictionary = Inventory.save_data()
	var saved_ids: PackedStringArray = []
	for raw in (saved.get("entries", []) as Array):
		if raw is Dictionary:
			saved_ids.append(String((raw as Dictionary).get("id", "")))
	print("PROBE weapon: saved weapon '%s', hammer in the entries %s" % [
		String(saved.get("weapon", "")), saved_ids.has("sledgehammer")])
	if String(saved.get("weapon", "")) != "sledgehammer" or saved_ids.has("sledgehammer"):
		_fails += 1
		print("PROBE weapon *** the save doubles the held weapon ***")
	Inventory.load_data({})
	print("PROBE weapon: an old save with no weapon key -> held '%s', ATK %d" % [
		Inventory.held_weapon_text(), Stats.attack()])
	if Inventory.weapon_attack_bonus() != 0 or Stats.attack() != bare:
		_fails += 1
		print("PROBE weapon *** an old save still swings the old weapon ***")
	Inventory.load_data(saved)
	print("PROBE weapon: loaded back -> held '%s', ATK %d, bag %d entries" % [
		Inventory.held_weapon_text(), Stats.attack(), Inventory.entries().size()])
	if String(Inventory.held_weapon) != "sledgehammer" or Stats.attack() != bare + 9 \
			or Inventory.count_item(&"wooden_bat") != 1:
		_fails += 1
		print("PROBE weapon *** the load lost the held weapon ***")

	# A second copy of the old weapon in the bag is not lost on a swap.
	Inventory.add_item(ItemDB.item(&"sledgehammer"), 1)
	Inventory.hold_weapon(&"wooden_bat")
	print("PROBE weapon: swapping with a second hammer in the bag -> held '%s', bag hammers %d" % [
		String(Inventory.held_weapon), Inventory.count_item(&"sledgehammer")])
	if String(Inventory.held_weapon) != "wooden_bat" \
			or Inventory.count_item(&"sledgehammer") != 2:
		_fails += 1
		print("PROBE weapon *** the swap ate a second copy of the old weapon ***")

	# Back to bare hands and an empty bag for the tests after this one.
	Inventory.load_data({})
	Stats.reset_sheet()
	Game.player_stats["level"] = 1
	Game.player_stats["exp"] = 0
	Stats.sync_max_hp()

## The weekly bill end to end: a new run owes one week at the next Sunday noon,
## a deadline that passes unpaid is carried and called late, a payment clears it,
## and the next week's bill opens when the clock reaches that Sunday. The pause
## menu row pays through the same function as the test.
func _test_bills() -> void:
	Bills.reset_bills()
	var owed: int = int(Bills.owed_cents())
	print("PROBE bills: reset -> %s, %s, owed %s, due in %d minutes" % [
		Bills.bill_text(), Bills.due_text(), Wallet.format(owed), Bills.minutes_left()])
	if owed != Bills.WEEKLY_CENTS or Bills.minutes_left() > Bills.MINUTES_PER_WEEK:
		_fails += 1
		print("PROBE bills *** a new bill is not within one week ***")

	# Land on the deadline itself. Unpaid, so it is carried, and the next one is
	# exactly a week later.
	GameClock.advance_minutes(Bills.minutes_left())
	print("PROBE bills: at %s, late %d week(s), owed %s, next in %d minutes" % [
		GameClock.clock_text(), int(Bills.late_weeks()),
		Wallet.format(int(Bills.owed_cents())), Bills.minutes_left()])
	if GameClock.weekday != GameClock.Weekday.SUNDAY or GameClock.hour != 12 \
			or GameClock.minute != 0:
		_fails += 1
		print("PROBE bills *** the deadline is not Sunday noon ***")
	# A missed Sunday carries that week, adds a $50 late fee and 5% interest on
	# the lot ($28), and opens the next week: $500 + $50 + $28 + $500 = $1,078.
	if Bills.late_weeks() != 1 or int(Bills.owed_cents()) != 107800 \
			or int(Bills.late_fees_cents()) != Bills.LATE_FEE_CENTS \
			or int(Bills.interest_cents()) != 2800 \
			or Bills.minutes_left() != Bills.MINUTES_PER_WEEK:
		_fails += 1
		print("PROBE bills *** a missed week did not carry with its fee and interest ***")

	# Pay what is owed, plus a little spare: the wallet loses exactly the bill.
	Wallet.add(int(Bills.owed_cents()) + Bills.WEEKLY_CENTS, &"probe")
	var before: int = Wallet.get_balance()
	var amount: int = int(Bills.owed_cents())
	var paid: bool = Bills.pay()
	print("PROBE bills: paid %s -> wallet %d, owed %s, %s" % [
		Wallet.format(amount), Wallet.get_balance(),
		Wallet.format(int(Bills.owed_cents())), Bills.due_text()])
	if not paid or Wallet.get_balance() != before - amount \
			or int(Bills.owed_cents()) != 0:
		_fails += 1
		print("PROBE bills *** the payment did not settle the bill ***")
	# A paid bill is not late, even though last Sunday was missed, and the fees
	# and the interest went with the money that settled them.
	if Bills.late_weeks() != 0 or Bills.due_text().contains("LATE") \
			or Bills.is_foreclosed() or not String(Bills.charges_text()).is_empty():
		_fails += 1
		print("PROBE bills *** still called late after paying ***")
	if Bills.pay():
		_fails += 1
		print("PROBE bills *** paid twice with nothing owed ***")

	# The Sunday that was paid for closes, and the next week's bill opens.
	GameClock.advance_minutes(Bills.MINUTES_PER_WEEK)
	print("PROBE bills: one week after paying, owed %s, late %d, %s" % [
		Wallet.format(int(Bills.owed_cents())), int(Bills.late_weeks()), Bills.due_text()])
	if int(Bills.owed_cents()) != Bills.WEEKLY_CENTS or Bills.late_weeks() != 0 \
			or Bills.due_text().contains("LATE"):
		_fails += 1
		print("PROBE bills *** the next week did not open one clean bill ***")

	# The menu no longer pays: the row is gone, and the phone does it instead.
	var menu_rows: PackedStringArray = []
	for entry in PauseMenu.OPTIONS:
		menu_rows.append(String(entry["label"]))
	print("PROBE bills: menu rows %s" % str(menu_rows))
	if menu_rows.has("PAY BILLS"):
		_fails += 1
		print("PROBE bills *** the pause menu still offers PAY BILLS ***")

	# The row a player presses in the phone's bills app, with the money in it.
	Wallet.add(Bills.WEEKLY_CENTS, &"probe")
	var phone: Node = get_node_or_null("/root/Phone")
	if phone == null:
		_fails += 1
		print("PROBE bills *** there is no phone to pay from ***")
	else:
		phone._on_row(&"app:bills")
		phone._on_row(&"bills:pay")
		print("PROBE bills: phone row -> note '%s', owed %s, chip '%s'" % [
			phone._pay_note, Wallet.format(int(Bills.owed_cents())),
			String(Bills.hud.reading_text())])
		if int(Bills.owed_cents()) != 0 or not String(phone._pay_note).begins_with("PAID"):
			_fails += 1
			print("PROBE bills *** the phone's bills app did not pay ***")

## NO WEEKLY PAYDAY: the desk pays for stamped sheets and nothing else. Friday
## at 5 PM, when the week used to pay out, must leave the wallet where it is, the
## bank page must not promise a payday, and the money must still be the same a
## day later.
func _test_payday() -> void:
	var phone: Node = get_node_or_null("/root/Phone")
	var promised: bool = false
	if phone != null:
		phone._on_row(&"app:bank")
		for label in phone._list.find_children("*", "Label", true, false):
			if String(label.text).to_upper().contains("PAYDAY"):
				promised = true

	# One minute before the office shuts on Friday: the next minute is 5 PM, the
	# hour the salary used to land.
	Wallet.set_balance(1000, &"probe")
	GameClock.set_time(16, 59)
	GameClock.advance_minutes(
		posmod(int(GameClock.Weekday.FRIDAY) - int(GameClock.weekday), 7) * 24 * 60)
	GameClock.advance_minutes(1)
	print("PROBE payday: Friday %s, wallet %d, bank promises a payday %s" % [
		GameClock.clock_text(), Wallet.get_balance(), str(promised)])
	if GameClock.hour != 17 or Wallet.get_balance() != 1000 or promised:
		_fails += 1
		print("PROBE payday *** the week was paid without a shift ***")

	# A day later it is Saturday, and still nothing has arrived.
	GameClock.advance_minutes(24 * 60)
	print("PROBE payday: a day later %s, wallet %d" % [GameClock.clock_text(), Wallet.get_balance()])
	if Wallet.get_balance() != 1000:
		_fails += 1
		print("PROBE payday *** money arrived with no work ***")

## The bill through a real file, not just save_data() and load_data() in memory.
## Miss one deadline, so the late state is part of the save, write the file and
## read the numbers back out of it, then move the live bill on and load: the
## money owed, the deadline and the late state must all come from the disk.
func _test_bills_save() -> void:
	# A save of the player's own is put back afterwards, like the beaten-mark test.
	var kept_save: Dictionary = _keep_save()

	Bills.reset_bills()
	GameClock.advance_minutes(Bills.minutes_left())
	var owed: int = int(Bills.owed_cents())
	var late: int = Bills.late_weeks()
	var left: int = Bills.minutes_left()
	var deadline: int = GameClock.total_minutes() + left

	if not SaveSystem.save_game():
		_fails += 1
		print("PROBE bills save *** save_game() failed ***")
	else:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SaveSystem.SAVE_PATH))
		var block: Dictionary = {}
		if data is Dictionary:
			var systems: Variant = (data as Dictionary).get("systems", {})
			if systems is Dictionary:
				var bills_block: Variant = (systems as Dictionary).get("bills", {})
				if bills_block is Dictionary:
					block = bills_block
		# JSON gives numbers back as floats, so the block is read with casts.
		var carried: int = int(block.get("carried_cents", -1))
		var due: int = int(block.get("due_minute", -1))
		var paid: bool = bool(block.get("paid_for_due", true))
		# The missed week, its $50 fee and its $28 of interest: $578 stands owed
		# while the new week's $500 is the bill that is open now.
		var want_carried: int = 57800
		var held: bool = carried == want_carried and due == deadline and not paid \
				and int(block.get("missed_streak", -1)) == 1 \
				and int(block.get("late_fees_cents", -1)) == Bills.LATE_FEE_CENTS
		print("PROBE bills save: the file holds %s owed from last Sunday, due minute %d, paid %s" % [
			Wallet.format(carried), due, str(paid)])
		if not held:
			_fails += 1
			print("PROBE bills save *** the file holds %s / %d / %s, want %s / %d / false ***" % [
				Wallet.format(carried), due, str(paid), Wallet.format(want_carried), deadline])

	# The live bill moves on, so a load that restores nothing cannot pass: a day
	# later the next noon is nearer and no money is carried.
	GameClock.advance_minutes(24 * 60)
	Bills.reset_bills()
	if int(Bills.owed_cents()) != Bills.WEEKLY_CENTS or Bills.minutes_left() == left:
		_fails += 1
		print("PROBE bills save *** the live bill did not move before the load ***")

	if not SaveSystem.load_game():
		_fails += 1
		print("PROBE bills load *** load_game() failed ***")

	var owed_back: int = int(Bills.owed_cents())
	var late_back: int = Bills.late_weeks()
	var left_back: int = Bills.minutes_left()
	print("PROBE bills load: owed %s (want %s), late %d (want %d), due in %d minutes (want %d)" % [
		Wallet.format(owed_back), Wallet.format(owed), late_back, late, left_back, left])
	if owed_back != owed or late_back != late or left_back != left:
		_fails += 1
		print("PROBE bills load *** the file did not bring the bill back ***")

	_put_save_back(kept_save)

## The sheet in one line, for the probe's own prints.
func _sheet_text() -> String:
	var parts: PackedStringArray = []
	for id in Stats.ATTRIBUTES:
		parts.append("%s %d" % [String(Stats.LABELS[id]).substr(0, 3), Stats.attribute(id)])
	return ", ".join(parts)

func _rows(shop: Control) -> Array:
	var rows: Node = shop.find_child("Rows", true, false)
	return rows.get_children() if rows != null else []

func _row_named(shop: Control, text: String) -> Button:
	for node in shop.find_children("*", "Button", true, false):
		var button: Button = node
		if button.text.begins_with(text):
			return button
	return null

## Put the hero on the nearest spot to `point` that is inside `radius` and not
## inside a wall, using the mart's own mask when there is one.
func _stand_near(scene: Node, point: Vector2, radius: float, fallback: Vector2) -> Vector2:
	var map: Sprite2D = scene.get_node_or_null("Map")
	var walls: Node = scene.get_node_or_null("Walls")
	if map == null or walls == null:
		return fallback
	var world: Vector2 = map.texture.get_size() * map.scale.x
	var g: Dictionary = GRID.grid(world, walls)
	var seen: PackedByteArray = GRID.flood(g, point)
	var spot: Vector2 = GRID.nearest(seen, g, point, radius)
	return spot if spot != Vector2.INF else fallback

func _button(menu: Node, label: String) -> Button:
	for node in menu.find_children("*", "Button", true, false):
		var button: Button = node
		if button.text == label:
			return button
	return null

func _first_row(shop: Control) -> Button:
	for node in shop.find_children("*", "Button", true, false):
		var button: Button = node
		if button.text == "BACK":
			continue
		return button
	return null

## Step the hero in `direction` until a doorway takes him to another scene, and
## report how many steps it took. A door opens on the step, so no key is pressed.
func _step_until_door(scene: Node, hero: CharacterBody2D, direction: Vector2) -> int:
	var steps: int = 0
	while steps < 12 and is_instance_valid(hero) and get_tree().current_scene == scene:
		hero.start_move(direction)
		for _frame in 12:
			await get_tree().process_frame
		steps += 1
	return steps

func _press(key: Key) -> void:
	Input.parse_input_event(_event(key, true))
	await get_tree().process_frame
	Input.parse_input_event(_event(key, false))
	await get_tree().process_frame

func _event(key: Key, pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	return event
