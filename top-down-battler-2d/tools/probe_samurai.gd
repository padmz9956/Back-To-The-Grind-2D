extends Node

## Checks Takeda's side mission: the Family Blade item, the four mission states,
## the four endings (play along, the truth, BEG FOR IT, the duel), the pickup by
## the city fountain, and the real talks in the town through the dialogue box
## with real key presses and real answers.
##
## HOW TO RUN, like tools/probe_social.gd:
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_samurai.gd tools_probe.gd
##     $GODOT --headless --path .
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

var _failed: int = 0

const SAMURAI := preload("res://scripts/world/samurai_quest.gd")
const PHRASES := preload("res://scripts/social/phrases.gd")
const SOCIAL := preload("res://scripts/social/social_check.gd")
const ENEMY_LOOT := preload("res://scripts/battle/enemy_loot.gd")
const NPC_NAME := "Takeda"
const PICKUP_NODE := "FamilyBlade"
## The city's plaza fountain, in the art's own pixels: the blade lies a few steps
## from it on the paving.
const FOUNTAIN_MAP := Vector2(500, 580)

func _ready() -> void:
	await get_tree().process_frame
	Game.reset_run()
	await get_tree().process_frame
	await get_tree().process_frame
	_check_item()
	_check_mission()
	await _check_city_pickup()
	await _check_town()
	# The gameplay music has been playing through these scenes: silence it, stop
	# the autoload starting it again, and let the audio thread let the stream go
	# before quitting, so the probe log stays clean.
	var music: Node = get_node_or_null("/root/Music")
	if music != null:
		music.set_process(false)
		music.stop()
		await get_tree().create_timer(0.4).timeout
	print("PROBE ===== RESULT: %d failed %s ======" % [_failed, "check" if _failed == 1 else "checks"])
	get_tree().quit()

func _want(label: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("PROBE samurai: %-40s %s (want %s) %s" % [label, str(got), str(want), "ok" if ok else "FAILED"])

func _ok(label: String, ok: bool) -> void:
	if not ok:
		_failed += 1
	print("PROBE samurai: %-40s %s" % [label, "ok" if ok else "FAILED"])

# --- The item ---------------------------------------------------------------
func _check_item() -> void:
	var blade: ItemData = ItemDB.item(SAMURAI.ITEM_ID)
	_want("the family blade is an item", blade != null, true)
	if blade == null:
		return
	_want("its name", blade.display_name, "Family Blade")
	_want("it is a key item", blade.key_item, true)
	_want("it cannot be used", blade.usable, false)
	_want("it takes 2x1 cells", blade.size(), Vector2i(2, 1))
	_want("it does not stack", blade.is_stackable(), false)
	var description: String = blade.description.to_lower()
	_ok("the bag says it is a butter knife", description.contains("butter knife"))
	_ok("and that the handle is named in marker", description.contains("marker"))
	Inventory.clear()
	_want("it fits in the bag", Inventory.add_item(blade, 1), 0)
	_want("the bag counts it", Inventory.count_item(SAMURAI.ITEM_ID), 1)
	_want("Takeda can take it back", Inventory.remove_item(SAMURAI.ITEM_ID, 1), 1)
	_want("the bag is empty again", Inventory.count_item(SAMURAI.ITEM_ID), 0)

# --- The mission rules ------------------------------------------------------
func _text_of(lines: Array) -> String:
	var parts: PackedStringArray = []
	for line in lines:
		parts.append(String((line as Dictionary).get("text", "")))
	return "\n".join(parts).to_lower()

func _all_lines_well_formed(lines: Array) -> bool:
	if lines.is_empty():
		return false
	for line in lines:
		if not line is Dictionary:
			return false
		var entry: Dictionary = line
		if String(entry.get("text", "")).is_empty():
			return false
		if not ["left", "right", "system"].has(String(entry.get("side", ""))):
			return false
	return true

func _fresh(blade: bool = false) -> void:
	Game.reset_run()
	Inventory.clear()
	Relations.reset_all()
	if blade:
		Inventory.add_item(ItemDB.item(SAMURAI.ITEM_ID), 1)

func _choice_ids() -> Array[String]:
	var out: Array[String] = []
	for option in SAMURAI.choices():
		out.append(String(option["id"]))
	return out

func _check_mission() -> void:
	_fresh()
	_want("a new run starts before Takeda asks", SAMURAI.state(), SAMURAI.State.NEW)
	_want("his name", SAMURAI.NPC_NAME, NPC_NAME)
	_want("no ending is remembered yet", SAMURAI.outcome(), "")

	var money: int = Wallet.get_balance()
	var new_lines: Array = SAMURAI.lines_for(SAMURAI.State.NEW)
	_ok("the first talk has lines", _all_lines_well_formed(new_lines))
	_ok("the first talk asks for the blade", _text_of(new_lines).contains("family blade"))

	_want("the first talk starts the mission", SAMURAI.finish(SAMURAI.State.NEW), "asked")
	_want("the asked flag is set", Game.get_flag(SAMURAI.ASKED_FLAG), true)
	_want("the state is now asked", SAMURAI.state(), SAMURAI.State.ASKED)
	_want("asking pays nothing", Wallet.get_balance(), money)
	var asked_lines: Array = SAMURAI.lines_for(SAMURAI.State.ASKED)
	_ok("the reminder has lines", _all_lines_well_formed(asked_lines))
	_ok("the reminder differs from the ask", _text_of(asked_lines) != _text_of(new_lines))
	_want("a reminder changes nothing", SAMURAI.finish(SAMURAI.State.ASKED), "")
	_want("still nothing paid", Wallet.get_balance(), money)

	# The blade in the bag: Takeda sees what it really is, then keeps believing.
	_fresh(true)
	_want("carrying the blade is its own state", SAMURAI.state(), SAMURAI.State.BLADE)
	var blade_lines: Array = SAMURAI.lines_for(SAMURAI.State.BLADE)
	_ok("the hand-in has lines", _all_lines_well_formed(blade_lines))
	var text: String = _text_of(blade_lines)
	_ok("Takeda sees it is a butter knife", text.contains("butter knife"))
	_ok("with TAKEDA written in marker", text.contains("takeda") and text.contains("marker"))
	_ok("he calls the marker a sacred Sharpie", text.contains("sharpie"))
	_ok("and still calls it his blade and his family's honor",
		text.contains("my blade") and text.contains("family's honor"))
	_ok("the hand-in ends on his question", text.contains("repay you"))

	# A closed box cannot pay by itself: the hand-in must pick an ending.
	_want("a closed box hands nothing over", SAMURAI.finish(SAMURAI.State.BLADE), "")
	_want("so the blade stays in the bag", Inventory.count_item(SAMURAI.ITEM_ID), 1)
	_want("the endings before the lesson", _choice_ids(), ["play_along", "truth", "duel"])
	_want("BEG FOR IT is refused before the lesson", SAMURAI.choose_ending(SAMURAI.BEG), {})
	_want("and the mission is still open", SAMURAI.state(), SAMURAI.State.BLADE)

	# --- PLAY ALONG ---
	var play: Dictionary = SAMURAI.choose_ending(SAMURAI.PLAY_ALONG)
	_want("play along is an ending", String(play.get("outcome", "")), SAMURAI.PLAY_ALONG)
	_want("the blade leaves the bag", Inventory.count_item(SAMURAI.ITEM_ID), 0)
	_want("the $40 is paid in cents", Wallet.get_balance(), money + SAMURAI.REWARD_CENTS)
	_want("Takeda warms up to Theodore", Relations.affinity(NPC_NAME), SAMURAI.GOODWILL)
	_want("the state is done", SAMURAI.state(), SAMURAI.State.DONE)
	_want("the outcome is remembered", SAMURAI.outcome(), SAMURAI.PLAY_ALONG)
	var play_text: String = _text_of(play.get("lines", []))
	_ok("he hangs it above the toaster", play_text.contains("toaster"))
	_ok("and calls it his family's honor", play_text.contains("family's honor"))
	_ok("and the payment is announced", play_text.contains("$40.00"))
	var done_lines: Array = SAMURAI.lines_for(SAMURAI.State.DONE)
	var play_done: String = _text_of(done_lines)
	_ok("the thank-you has lines", _all_lines_well_formed(done_lines))
	_ok("and he still believes in the family blade",
		play_done.contains("family blade") and play_done.contains("toaster"))
	_want("talking again changes nothing", SAMURAI.finish(SAMURAI.State.DONE), "")
	_want("an ending cannot be picked twice", SAMURAI.choose_ending(SAMURAI.TRUTH), {})
	_want("the reward is paid once", Wallet.get_balance(), money + SAMURAI.REWARD_CENTS)

	# The mission and its ending ride in the save with every other flag.
	SaveSystem.save_game()
	Game.reset_run()
	_want("a new run forgets the mission", SAMURAI.state(), SAMURAI.State.NEW)
	_want("and the ending", SAMURAI.outcome(), "")
	SaveSystem.load_game()
	_want("the save remembers the mission", SAMURAI.state(), SAMURAI.State.DONE)
	_want("and which ending it took", SAMURAI.outcome(), SAMURAI.PLAY_ALONG)

	# --- TELL THE TRUTH ---
	_fresh(true)
	var truth: Dictionary = SAMURAI.choose_ending(SAMURAI.TRUTH)
	_want("the truth is an ending", String(truth.get("outcome", "")), SAMURAI.TRUTH)
	_want("it pays less", Wallet.get_balance(), Wallet.STARTING_BALANCE_CENTS + SAMURAI.TRUTH_CENTS)
	_want("and warms him less", Relations.affinity(NPC_NAME), SAMURAI.TRUTH_GOODWILL)
	_want("the state is done", SAMURAI.state(), SAMURAI.State.DONE)
	_ok("Takeda already knew", _text_of(truth.get("lines", [])).contains("i know"))
	_want("the blade is gone", Inventory.count_item(SAMURAI.ITEM_ID), 0)
	var truth_done: String = _text_of(SAMURAI.lines_for(SAMURAI.State.DONE))
	_ok("the truth thank-you is its own", truth_done.contains("regional manager"))
	_ok("and differs from the play-along one", truth_done != play_done)

	# --- BEG FOR IT ---
	_fresh(true)
	_want("the lesson starts unknown", PHRASES.is_learned(PHRASES.BEG), false)
	_want("the academy can teach it", PHRASES.learn(PHRASES.BEG), true)
	_want("a second lesson changes nothing", PHRASES.learn(PHRASES.BEG), false)
	_want("BEG FOR IT joins the endings", _choice_ids(), ["play_along", "truth", "beg", "duel"])
	var great: Dictionary = SAMURAI.choose_ending(SAMURAI.BEG, 20)
	_want("a natural 20 begs great", int(great.get("result", -1)), SOCIAL.Result.GREAT)
	_want("and pays $80", Wallet.get_balance(), Wallet.STARTING_BALANCE_CENTS + 8000)
	_want("and warms him", Relations.affinity(NPC_NAME), 5)
	_want("the beg ending is remembered", SAMURAI.outcome(), SAMURAI.BEG)
	_ok("the plea is said", _text_of(great.get("lines", [])).contains("begging"))
	_ok("and the payment is announced", _text_of(great.get("lines", [])).contains("$80.00"))
	_want("the state is done", SAMURAI.state(), SAMURAI.State.DONE)
	_want("the blade is gone", Inventory.count_item(SAMURAI.ITEM_ID), 0)

	_fresh(true)
	PHRASES.learn(PHRASES.BEG)
	var good: Dictionary = SAMURAI.choose_ending(SAMURAI.BEG, 12)
	_want("a 12 begs good", int(good.get("result", -1)), SOCIAL.Result.GOOD)
	_want("and pays $50", Wallet.get_balance(), Wallet.STARTING_BALANCE_CENTS + 5000)
	_want("and warms him less", Relations.affinity(NPC_NAME), 4)

	_fresh(true)
	PHRASES.learn(PHRASES.BEG)
	var bad: Dictionary = SAMURAI.choose_ending(SAMURAI.BEG, 1)
	_want("a 1 begs badly", int(bad.get("result", -1)), SOCIAL.Result.BAD)
	_want("and pays $20", Wallet.get_balance(), Wallet.STARTING_BALANCE_CENTS + 2000)
	_want("and cools him", Relations.affinity(NPC_NAME), -2)

	# --- DUEL ---
	_fresh(true)
	var duel: Dictionary = SAMURAI.choose_ending(SAMURAI.DUEL)
	_ok("the duel is a fight", bool(duel.get("battle", false)))
	_want("the duel is named", String(duel.get("outcome", "")), SAMURAI.DUEL)
	_want("the blade stays in the bag until it is won", Inventory.count_item(SAMURAI.ITEM_ID), 1)
	_want("no money changes hands yet", Wallet.get_balance(), Wallet.STARTING_BALANCE_CENTS)
	_want("the mission stays open", SAMURAI.state(), SAMURAI.State.BLADE)
	_ok("the challenge is said", _text_of(duel.get("lines", [])).contains("guard yourself"))

	# The battle writes the win flag on a won duel; the town settles it on load.
	Game.set_flag(SAMURAI.DUEL_WON_FLAG, true)
	_want("a won duel reads as done", SAMURAI.state(), SAMURAI.State.DONE)
	_want("and names its ending", SAMURAI.outcome(), SAMURAI.DUEL)
	_want("settling finishes the mission", SAMURAI.settle(), true)
	_want("the blade leaves the bag", Inventory.count_item(SAMURAI.ITEM_ID), 0)
	_want("the duel pays no extra cash here", Wallet.get_balance(), Wallet.STARTING_BALANCE_CENTS)
	_want("Takeda respects the win", Relations.affinity(NPC_NAME), SAMURAI.DUEL_GOODWILL)
	_want("settling twice changes nothing", SAMURAI.settle(), false)
	# Beaten once is beaten for good: a spare blade cannot reopen the mission or
	# the duel.
	Inventory.add_item(ItemDB.item(SAMURAI.ITEM_ID), 1)
	_want("a spare blade does not reopen the mission", SAMURAI.state(), SAMURAI.State.DONE)
	_want("the duel cannot be picked again", SAMURAI.choose_ending(SAMURAI.DUEL), {})
	_want("and the spare blade is left alone", Inventory.count_item(SAMURAI.ITEM_ID), 1)
	Inventory.clear()
	var duel_done: String = _text_of(SAMURAI.lines_for(SAMURAI.State.DONE))
	_ok("the duel thank-you is its own", duel_done.contains("respect"))
	_ok("and differs from the other endings", duel_done != truth_done and duel_done != play_done)

	var takeda_loot: Dictionary = ENEMY_LOOT.table_for("Takeda", 4)
	_want("the duel purse is its own table", int(takeda_loot.get("min_cents", 0)), 3000)
	_want("and it tops out at $50", int(takeda_loot.get("max_cents", 0)), 5000)
	Game.reset_run()

# --- The pickup by the city fountain ----------------------------------------
func _open(path: String) -> Node:
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	return get_tree().current_scene

## A spot within talk reach of `target` where the hero may stand, starting with
## the patch below it: the same foot-box check a save uses.
func _stand_spot(scene: Node, target: Vector2) -> Vector2:
	var map: Sprite2D = scene.get_node("Map")
	var world: Vector2 = map.texture.get_size() * map.scale.x
	for offset in [Vector2(0, 30), Vector2(30, 0), Vector2(0, -30), Vector2(-30, 0),
			Vector2(0, 22), Vector2(22, 0)]:
		var spot: Vector2 = target + offset
		if scene._can_stand_at(spot, world):
			return spot
	return target

func _check_city_pickup() -> void:
	Game.reset_run()
	Inventory.clear()
	var scene: Node = await _open("res://scenes/city1.tscn")
	var pickup: Node = scene.get_node_or_null(PICKUP_NODE)
	_want("the blade pickup stands in the city", pickup != null, true)
	if pickup == null:
		return
	_want("it is the family blade", pickup.item_id, SAMURAI.ITEM_ID)
	_want("it does not come back", pickup.respawn, false)
	var map: Sprite2D = scene.get_node("Map")
	var world: Vector2 = map.texture.get_size() * map.scale.x
	_ok("it lies on open ground", scene._can_stand_at(pickup.global_position, world))
	var map_pos: Vector2 = pickup.global_position / map.scale.x
	_ok("it lies by the fountain", map_pos.distance_to(FOUNTAIN_MAP) < 110.0)

	# Pick it up the way the player does: stand near it and press the key.
	var player: CharacterBody2D = scene.get_node("Player")
	player.global_position = _stand_spot(scene, pickup.global_position)
	await get_tree().process_frame
	await _press(KEY_SPACE)
	await get_tree().process_frame
	await get_tree().process_frame
	_want("SPACE picks the blade up", Inventory.count_item(SAMURAI.ITEM_ID), 1)
	_want("the pickup flag is saved", Game.get_flag("pickup_family_blade"), true)
	_want("the mission sees it carried", SAMURAI.state(), SAMURAI.State.BLADE)
	_ok("the pickup leaves the ground", not pickup.visible)

	# A fresh city: the taken pickup is gone, so it cannot be picked twice.
	scene = await _open("res://scenes/city1.tscn")
	await get_tree().process_frame
	_want("the taken blade does not return", scene.get_node_or_null(PICKUP_NODE) == null, true)
	_want("and the bag still holds it", Inventory.count_item(SAMURAI.ITEM_ID), 1)

# --- Takeda in the town -----------------------------------------------------
func _talk_with_space(scene: Node, npc: CharacterBody2D) -> Node:
	var player: CharacterBody2D = scene.get_node("Player")
	player.global_position = _stand_spot(scene, npc.global_position)
	player.facing_direction = (npc.global_position - player.global_position).normalized()
	await get_tree().process_frame
	await _press(KEY_SPACE)
	return scene.get_node("DialogueBox")

func _read_to_end(box: Node, limit: int = 80) -> int:
	var presses: int = 0
	while is_instance_valid(box) and box.is_displaying and presses < limit:
		await _press(KEY_SPACE)
		presses += 1
	return presses

## Press through the lines until the answers are up, the way a player does. A
## talk that ends without answers closes the box instead.
func _to_answers(box: Node, limit: int = 80) -> int:
	var presses: int = 0
	while is_instance_valid(box) and box.is_displaying and not box.asking and presses < limit:
		await _press(KEY_SPACE)
		presses += 1
	return presses

func _choice_labels(box: Node) -> Array[String]:
	var out: Array[String] = []
	for button in box.get("_choice_buttons"):
		out.append(String(button.text))
	return out

func _check_town() -> void:
	Game.reset_run()
	Inventory.clear()
	Relations.reset_all()
	var scene: Node = await _open("res://scenes/overworld.tscn")
	var takeda: CharacterBody2D = scene._takeda
	_want("Takeda stands in the town", takeda != null, true)
	if takeda == null:
		return
	_want("the town has three people", scene.npcs.size(), 3)
	_want("the hoodlum is still first", String(scene.npcs[0].npc_name), "Hoodlum")
	_want("the fighter is still second", String(scene.npcs[1].npc_name), "Street Fighter")
	_want("his name", String(takeda.npc_name), NPC_NAME)
	_want("he has no street fight of his own", takeda.battle_opponent_data.is_empty(), true)
	_ok("he has a body and a face", takeda.sprite != null and takeda.portrait != null)
	_want("the body is his sprite", takeda.get_node("Sprite").texture, takeda.sprite)
	var map: Sprite2D = scene.get_node("Map")
	var world: Vector2 = map.texture.get_size() * map.scale.x
	_ok("he stands on open ground", scene._can_stand_at(takeda.global_position, world))
	var box: Node = scene.get_node("DialogueBox")

	# First talk, through the dialogue box with real presses.
	await _talk_with_space(scene, takeda)
	_want("SPACE talks to Takeda", box.is_displaying, true)
	_want("he asks on the first talk", box.get("_lines"), SAMURAI.lines_for(SAMURAI.State.NEW))
	await _read_to_end(box)
	_want("the first talk starts the mission", SAMURAI.state(), SAMURAI.State.ASKED)
	_want("Takeda's talk starts no fight", scene.queued_battle.is_empty(), true)
	_ok("and leaves the hero in the town", get_tree().current_scene == scene)

	# A reminder while the blade is still missing.
	await _talk_with_space(scene, takeda)
	_want("the reminder is his next talk", box.get("_lines"), SAMURAI.lines_for(SAMURAI.State.ASKED))
	await _read_to_end(box)
	_want("no reward before the blade", Wallet.get_balance(), Wallet.STARTING_BALANCE_CENTS)

	# With the blade in the bag the reveal plays, then Takeda asks his question.
	var money: int = Wallet.get_balance()
	Inventory.add_item(ItemDB.item(SAMURAI.ITEM_ID), 1)
	await _talk_with_space(scene, takeda)
	_want("the hand-in is his next talk", box.get("_lines"), SAMURAI.lines_for(SAMURAI.State.BLADE))
	_ok("the butter knife line is said", _text_of(box.get("_lines")).contains("butter knife"))
	await _to_answers(box)
	_want("the hand-in ends on the answers", box.asking, true)
	_want("the endings without the lesson", _choice_labels(box),
		["PLAY ALONG", "TELL THE TRUTH", "DUEL"])
	# Esc backs out of the answers and leaves the mission open.
	box._choose(&"leave")
	_want("Esc closes the box", box.is_displaying, false)
	_want("and leaves the mission open", SAMURAI.state(), SAMURAI.State.BLADE)
	# Talk again: the hand-in plays again and the answers come back.
	await _talk_with_space(scene, takeda)
	await _to_answers(box)
	_want("the answers come back", _choice_labels(box),
		["PLAY ALONG", "TELL THE TRUTH", "DUEL"])
	# Play along through the real box.
	box._choose(&"play_along")
	_ok("playing along announces the payment", _text_of(box.get("_lines")).contains("$40.00"))
	await _read_to_end(box)
	_want("the blade is handed over", Inventory.count_item(SAMURAI.ITEM_ID), 0)
	_want("the $40 is paid", Wallet.get_balance(), money + SAMURAI.REWARD_CENTS)
	_want("the mission is done", SAMURAI.state(), SAMURAI.State.DONE)
	_want("he liked that", Relations.affinity(NPC_NAME), SAMURAI.GOODWILL)
	_want("still no fight", scene.queued_battle.is_empty(), true)

	# After the hand-in: thanks only, no second payment.
	await _talk_with_space(scene, takeda)
	_want("the thank-you is his next talk", box.get("_lines"), SAMURAI.lines_for(SAMURAI.State.DONE))
	await _read_to_end(box)
	_want("the reward is paid once", Wallet.get_balance(), money + SAMURAI.REWARD_CENTS)

	# Finding the blade before the first talk: the hand-in plays straight away;
	# now beg for more, with the lesson learned first.
	Game.reset_run()
	Inventory.clear()
	Relations.reset_all()
	scene = await _open("res://scenes/overworld.tscn")
	takeda = scene._takeda
	box = scene.get_node("DialogueBox")
	PHRASES.learn(PHRASES.BEG)
	Inventory.add_item(ItemDB.item(SAMURAI.ITEM_ID), 1)
	await _talk_with_space(scene, takeda)
	_want("a found blade goes straight to the hand-in",
		box.get("_lines"), SAMURAI.lines_for(SAMURAI.State.BLADE))
	await _to_answers(box)
	_want("the learned phrase joins the endings", _choice_labels(box),
		["PLAY ALONG", "TELL THE TRUTH", "BEG FOR IT", "DUEL"])
	box._choose(&"beg")
	_ok("the plea is said", _text_of(box.get("_lines")).contains("begging"))
	await _read_to_end(box)
	_want("the beg ends the mission", SAMURAI.state(), SAMURAI.State.DONE)
	_want("with the beg ending", SAMURAI.outcome(), SAMURAI.BEG)
	var paid: int = Wallet.get_balance() - Wallet.STARTING_BALANCE_CENTS
	_ok("the purse paid one of the three bands", [2000, 5000, 8000].has(paid))
	_want("and the blade is gone", Inventory.count_item(SAMURAI.ITEM_ID), 0)
	_want("no fight for a beg", scene.queued_battle.is_empty(), true)

	# The duel: the answers are asked, then the mission's boss fight starts.
	Game.reset_run()
	Inventory.clear()
	Relations.reset_all()
	scene = await _open("res://scenes/overworld.tscn")
	takeda = scene._takeda
	box = scene.get_node("DialogueBox")
	Inventory.add_item(ItemDB.item(SAMURAI.ITEM_ID), 1)
	await _talk_with_space(scene, takeda)
	await _to_answers(box)
	box._choose(&"duel")
	_want("the duel queues the boss", String(scene.queued_battle.get("name", "")), "Takeda")
	_want("who will not let him run", bool(scene.queued_battle.get("no_flee", false)), true)
	_want("the blade is still his until the win", Inventory.count_item(SAMURAI.ITEM_ID), 1)
	_ok("the challenge is said", _text_of(box.get("_lines")).contains("guard yourself"))
	await _read_to_end(box)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok("the duel opens the battle scene",
		get_tree().current_scene.scene_file_path.ends_with("battle.tscn"))

	# Once the duel is won, Takeda cannot be fought again. A won flag and even a
	# spare blade in the bag leave only his thank-you talk: no answers, no fight.
	Game.reset_run()
	Inventory.clear()
	Relations.reset_all()
	Game.set_flag(SAMURAI.DUEL_WON_FLAG, true)
	Inventory.add_item(ItemDB.item(SAMURAI.ITEM_ID), 1)
	scene = await _open("res://scenes/overworld.tscn")
	takeda = scene._takeda
	box = scene.get_node("DialogueBox")
	_want("a won duel settles when the town loads", SAMURAI.state(), SAMURAI.State.DONE)
	_want("and takes the spare blade with it", Inventory.count_item(SAMURAI.ITEM_ID), 0)
	await _talk_with_space(scene, takeda)
	_want("the duel thank-you is his talk", box.get("_lines"), SAMURAI.lines_for(SAMURAI.State.DONE))
	await _to_answers(box)
	_want("the beaten Takeda offers no answers", box.asking, false)
	_want("his talk closes with no fight queued", scene.queued_battle.is_empty(), true)

func _press(key: Key) -> void:
	var down := InputEventKey.new()
	down.keycode = key
	down.physical_keycode = key
	down.pressed = true
	Input.parse_input_event(down)
	await get_tree().process_frame
	var up := InputEventKey.new()
	up.keycode = key
	up.physical_keycode = key
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().process_frame
	await get_tree().process_frame
