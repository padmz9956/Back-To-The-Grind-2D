extends Node

## Checks the move list: the five moves and their numbers, the learned pool by
## level, the four slots, the put-away rule, the save file and the MOVES row in
## the pause menu.
##
## HOW TO RUN, like the other probes in this folder:
##
##     cp project.godot ../.tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_moves.gd tools_probe.gd
##     timeout 200 ../.bin/godot --headless --path .
##     cp ../.tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

const MOVE_REGISTRY := preload("res://scripts/battle/move_registry.gd")

## Power, hit chance and learn level, as approved.
const WANTED: Dictionary = {
	"Punch": [30, 95, 1],
	"Kick": [40, 85, 1],
	"Elbow Strike": [46, 80, 3],
	"Headbutt": [55, 72, 5],
	"Haymaker": [65, 55, 8],
}

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	Game.reset_run()
	await get_tree().process_frame

	_check_table()
	_check_average_damage()
	_check_learning()
	_check_slots()
	_check_put_away()
	_check_save()
	_check_menu()

	print("PROBE ===== RESULT: %d failed %s =====" % [
		_fails, "check" if _fails == 1 else "checks"])
	get_tree().quit()

## The table itself: five moves, each with the power, the hit chance and the
## level that teaches it.
func _check_table() -> void:
	for name: String in WANTED.keys():
		var want: Array = WANTED[name]
		var learn: int = int(MOVE_REGISTRY.get_move_data(name)["learn_level"])
		var got: String = "P%d H%d%% L%d" % [MOVE_REGISTRY.power_of(name),
			MOVE_REGISTRY.hit_percent(name), learn]
		_want("%s is %s" % [name, got],
			MOVE_REGISTRY.power_of(name) == want[0]
			and MOVE_REGISTRY.hit_percent(name) == want[1]
			and learn == want[2])
	_want("an unknown move still lands", not MOVE_REGISTRY.is_move("Trip")
		and MOVE_REGISTRY.power_of("Trip") == MOVE_REGISTRY.DEFAULT_POWER)

## Power against chance: Kick beats Punch on average at level 1, and Haymaker is
## a gamble rather than a straight upgrade on Headbutt.
func _check_average_damage() -> void:
	var level: float = 1.0
	var factor: float = (2.0 * level) / 5.0 + 2.0
	var attack: float = float(Stats.attack())
	var defense: float = 7.0
	var average: Dictionary = {}
	for name: String in WANTED.keys():
		var raw: float = factor * float(MOVE_REGISTRY.power_of(name)) \
			* (attack / defense) * 0.925 / MOVE_REGISTRY.DAMAGE_SCALE
		average[name] = raw * MOVE_REGISTRY.accuracy_of(name)
		print("PROBE moves: %s averages %.1f a turn" % [name, float(average[name])])
	_want("Kick beats Punch on average", float(average["Kick"]) > float(average["Punch"]))
	_want("Haymaker is a gamble, not an upgrade",
		float(average["Haymaker"]) < float(average["Headbutt"]))

## Levelling: the pool grows, the free slot takes the new move, and a level 8
## hero ends up with five learned but four equipped.
func _check_learning() -> void:
	_want("level 1 learns Punch and Kick",
		str(MOVE_REGISTRY.learned_for_level(1)) == '["Punch", "Kick"]')
	_want("level 3 learns Elbow Strike", MOVE_REGISTRY.learned_for_level(3).has("Elbow Strike"))
	_want("level 3 has no Headbutt yet", not MOVE_REGISTRY.learned_for_level(3).has("Headbutt"))
	_want("level 8 learns all five", MOVE_REGISTRY.learned_for_level(8).size() == 5)

	# Reaching level 3 through a real level-up, the way a won fight does it.
	Game.player_stats["level"] = 2
	Game.player_stats["exp"] = Game.exp_to_next_level()
	Game.check_level_up()
	print("PROBE moves: after the level -> level %d, known %s, equipped %s" % [
		int(Game.player_stats["level"]), str(Game.known_moves()), str(Game.equipped_moves())])
	_want("the level-up teaches Elbow Strike", Game.knows_move("Elbow Strike"))
	_want("the new move takes a free slot", Game.equipped_moves().has("Elbow Strike"))

	# Level 8 without levelling up: the pool follows the level, the slots stay at
	# four until the player picks.
	Game.player_stats["level"] = 8
	Game.sync_moves()
	_want("level 8 knows all five", Game.known_moves().size() == 5)
	_want("the slots never pass four", Game.equipped_moves().size() <= Game.MAX_MOVES)

func _check_slots() -> void:
	_want("a move that is not learned cannot be equipped", not Game.equip_move("Trip"))
	Game.equip_move("Headbutt")
	_want("Haymaker has no free slot", not Game.equip_move("Haymaker"))
	_want("a swap puts Haymaker in slot 1", Game.equip_move_in_slot("Haymaker", 0))
	print("PROBE moves: after the swap -> %s" % str(Game.equipped_moves()))
	_want("the swapped-out move is still learned", Game.knows_move("Punch"))
	_want("the slot really holds Haymaker", Game.equipped_moves()[0] == "Haymaker")
	_want("a swap does not add a fifth slot", Game.equipped_moves().size() == Game.MAX_MOVES)
	_want("one move never holds two slots",
		Game.equipped_moves().count("Haymaker") == 1)

## PUT AWAY, NEVER FORGOTTEN: the slots can empty down to one, and the last move
## cannot leave, because a fight with no move has nothing to offer.
func _check_put_away() -> void:
	var guard: int = 0
	while Game.equipped_moves().size() > 1 and guard < 8:
		Game.unequip_move(Game.equipped_moves()[0])
		guard += 1
	var last: String = String(Game.equipped_moves()[0]) if not Game.equipped_moves().is_empty() else ""
	_want("the slots empty down to one", Game.equipped_moves().size() == 1)
	_want("the last move cannot be put away", last != "" and not Game.unequip_move(last))
	_want("the put-away move is still learned", Game.known_moves().size() >= 4)

## The learned pool and the slots are inside player_stats, so the save file holds
## them and a load brings them back.
func _check_save() -> void:
	var had_save: bool = SaveSystem.has_save()
	var old_save: String = FileAccess.get_file_as_string(SaveSystem.SAVE_PATH) if had_save else ""

	Game.equip_move("Headbutt")
	Game.equip_move("Haymaker")
	if not SaveSystem.save_game():
		_want("the run can be saved", false)
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SaveSystem.SAVE_PATH))
	var known: Array = []
	var equipped: Array = []
	if data is Dictionary:
		var stats: Variant = (data as Dictionary).get("player_stats", {})
		if stats is Dictionary:
			known = (stats as Dictionary).get("known", [])
			equipped = (stats as Dictionary).get("moves", [])
	print("PROBE moves save: the file holds known %s, equipped %s" % [str(known), str(equipped)])
	_want("the file holds the learned pool", known.has("Haymaker"))
	_want("the file holds at most four slots", equipped.size() <= Game.MAX_MOVES)

	Game.reset_run()
	_want("a new run starts with two moves", Game.equipped_moves().size() == 2)
	SaveSystem.load_game()
	_want("a load brings the learned pool back", Game.knows_move("Haymaker"))
	_want("a load brings the slots back", Game.equipped_moves().size() == equipped.size())

	if had_save:
		var file: FileAccess = FileAccess.open(SaveSystem.SAVE_PATH, FileAccess.WRITE)
		if file != null:
			file.store_string(old_save)
			file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveSystem.SAVE_PATH))

## The window: a MOVES row in the pause menu, slots that print a move's numbers,
## and a press that fills the picked slot.
func _check_menu() -> void:
	var ids := PackedStringArray()
	for entry: Dictionary in PauseMenu.OPTIONS:
		ids.append(String(entry["id"]))
	print("PROBE moves menu: %s" % str(ids))
	_want("the pause menu has a MOVES row", ids.has("moves"))

	PauseMenu._moves.open()
	_want("the MOVES window opens", PauseMenu._moves.visible)
	var first: String = String(PauseMenu._moves._slot_buttons[0].text)
	print("PROBE moves menu: slot 1 reads '%s'" % first)
	_want("a slot prints its move and its numbers",
		first.contains("POWER") and first.contains("HIT"))
	_want("the pool lists every learned move", PauseMenu._moves._pool_buttons.size() == Game.known_moves().size())

	PauseMenu._moves._select_slot(2)
	PauseMenu._moves._equip("Kick")
	_want("a press fills the picked slot", Game.equipped_moves().size() >= 3 and Game.equipped_moves()[2] == "Kick")

	# The slot can be emptied from the window, and the move stays learned.
	PauseMenu._moves._select_slot(2)
	PauseMenu._moves._put_away_selected()
	_want("the picked slot can be emptied", not Game.equipped_moves().has("Kick"))
	_want("a put-away move is still learned", Game.knows_move("Kick"))
	PauseMenu._moves.close()
	_want("the MOVES window closes", not PauseMenu._moves.visible)

func _want(label: String, ok: bool) -> void:
	if ok:
		print("PROBE ok: %s" % label)
		return
	_fails += 1
	print("PROBE *** %s ***" % label)
