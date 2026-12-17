extends Node

## Checks the standoff menu that now stands in front of a fight: the four
## answers, the phrase roll and its odds, the scrolling phrase list, the
## relationship the phrases move, the item path, the way out, and that a phrase
## that lands wrong still starts the battle.
##
## HOW TO RUN, like tools/playtest.gd:
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_social.gd tools_probe.gd
##     $GODOT --headless --path .
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

var _failed: int = 0

const OPTIONS := preload("res://scripts/world/interaction_options.gd")
const PHRASES := preload("res://scripts/social/phrases.gd")
const SOCIAL := preload("res://scripts/social/social_check.gd")

const ENEMY_NAME := "Hoodlum"

func _ready() -> void:
	await get_tree().process_frame
	Game.reset_run()
	await get_tree().process_frame
	await get_tree().process_frame
	_check_menu()
	_check_phrases()
	_check_roll()
	_check_relations()
	await _check_standoff()
	await _check_item()
	await _check_many_items()
	await _check_standoff_items()
	await _check_leave()
	await _check_fight()
	await _check_failure()
	# The gameplay music played through these scenes: silence it, stop the autoload
	# starting it again, and let the audio thread let the stream go before
	# quitting, so the log stays clean.
	var music: Node = get_node_or_null("/root/Music")
	if music != null:
		music.set_process(false)
		music.stop()
		await get_tree().create_timer(0.4).timeout
	print("PROBE ===== RESULT: %d failed %s =====" % [_failed, "check" if _failed == 1 else "checks"])
	get_tree().quit()

func _want(label: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("PROBE social: %-40s %s (want %s) %s" % [label, str(got), str(want), "ok" if ok else "FAILED"])

func _ok(label: String, ok: bool) -> void:
	if not ok:
		_failed += 1
	print("PROBE social: %-40s %s" % [label, "ok" if ok else "FAILED"])

# --- The menu itself --------------------------------------------------------
func _check_menu() -> void:
	var ids: Array[String] = []
	var labels: Array[String] = []
	for option in OPTIONS.available(&"enemy", 1):
		ids.append(String(option["id"]))
		labels.append(String(option["label"]))
	_want("the standoff answers", ids, ["fight", "social", "item", "leave"])
	_want("their labels", labels, ["FIGHT", "SOCIAL SKILLS", "USE ITEM", "LEAVE"])
	# A passer-by keeps the old list: the standoff is for enemies only.
	_want("a person still offers", OPTIONS.available(&"person", 1).size(), 2)

func _check_phrases() -> void:
	var all: Array[Dictionary] = PHRASES.all()
	_want("phrases known by default", all.size(), 2)
	_want("the first is", String(all[0]["id"]), "calm")
	_want("the second is", String(all[1]["id"]), "impress")
	_ok("the hard phrase is harder", int(all[1]["dc"]) > int(all[0]["dc"]))
	_ok("the hard phrase pays more", int(all[1]["goodwill"]) > int(all[0]["goodwill"]))
	_ok("the hard phrase costs more", int(all[1]["penalty"]) > int(all[0]["penalty"]))
	for phrase in all:
		for key in ["label", "line", "reply_great", "reply_good", "reply_bad"]:
			if String(phrase.get(key, "")).is_empty():
				_failed += 1
				print("PROBE social *** phrase %s has no %s ***" % [phrase["id"], key])
	_ok("an unknown id is empty", PHRASES.by_id(&"nope").is_empty())

	# A learned lesson joins the known list but never the standoff list: BEG FOR
	# IT is a request phrase, said only when the NPC holds something he wants.
	_want("BEG FOR IT starts unknown", PHRASES.is_learned(PHRASES.BEG), false)
	_want("the lesson teaches it", PHRASES.learn(PHRASES.BEG), true)
	_want("a learned phrase joins the known list", PHRASES.all().size(), 3)
	_want("but not the standoff list", PHRASES.standoff().size(), 2)
	_want("and leaves the locked list", PHRASES.locked().size(), 2)
	_ok("the learned phrase is found by id", not PHRASES.by_id(PHRASES.BEG).is_empty())
	Game.flags.clear()
	_want("a cleared flag forgets the lesson", PHRASES.is_learned(PHRASES.BEG), false)

# --- The roll ---------------------------------------------------------------
func _check_roll() -> void:
	_want("a level-1 hero adds nothing", SOCIAL.modifier(1, 3), 0)
	_want("level 3 and Charisma 5 add", SOCIAL.modifier(3, 5), 10)
	_want("a natural 20 on the easy phrase", SOCIAL.judge(20, 10, 1, 3), SOCIAL.Result.GREAT)
	_want("a 10 on the easy phrase", SOCIAL.judge(10, 10, 1, 3), SOCIAL.Result.GOOD)
	_want("a 9 on the easy phrase", SOCIAL.judge(9, 10, 1, 3), SOCIAL.Result.BAD)
	_want("a 14 on the hard phrase", SOCIAL.judge(14, 14, 1, 3), SOCIAL.Result.GOOD)
	_want("a 13 on the hard phrase", SOCIAL.judge(13, 14, 1, 3), SOCIAL.Result.BAD)
	# Goodwill is worth points on the roll: a friend turns that 13 into a pass.
	_want("goodwill turns a 13 into a pass", SOCIAL.judge(13, 14, 1, 3, 3), SOCIAL.Result.GOOD)
	var low: float = SOCIAL.chance(14, 1, 3)
	var high: float = SOCIAL.chance(14, 4, 6)
	_ok("a higher level and Charisma help", high > low)
	print("PROBE social: the hard phrase at level 1 Charisma 3: %d%%, at level 4 Charisma 6: %d%%" % [
		roundi(low * 100.0), roundi(high * 100.0)])
	_want("the easy phrase at level 1", roundi(SOCIAL.chance(10, 1, 3) * 100.0), 55)

# --- Relationships ----------------------------------------------------------
func _check_relations() -> void:
	Relations.reset_all()
	_want("a stranger starts at", Relations.affinity(ENEMY_NAME), 0)
	_want("a stranger is", Relations.tier(ENEMY_NAME), "NEUTRAL")
	_want("a phrase that lands adds", Relations.adjust(ENEMY_NAME, 20), 20)
	_want("20 is", Relations.tier(ENEMY_NAME), "WARM")
	_want("20 is worth on a roll", Relations.roll_bonus(ENEMY_NAME), 2)
	_want("a bad phrase takes away", Relations.adjust(ENEMY_NAME, -100), -80)
	_want("-80 is", Relations.tier(ENEMY_NAME), "HOSTILE")
	_want("the roll bonus is capped", Relations.roll_bonus(ENEMY_NAME), -3)

	# The number rides in the save file, like the rest of the run.
	Relations.reset_all()
	Relations.adjust(ENEMY_NAME, 25)
	SaveSystem.save_game()
	Relations.reset_all()
	SaveSystem.load_game()
	_want("save keeps the relationship", Relations.affinity(ENEMY_NAME), 25)
	Relations.reset_all()

# --- The standoff, in the real town ----------------------------------------
func _open() -> Node:
	get_tree().change_scene_to_file("res://scenes/overworld.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	return get_tree().current_scene

## Press through the greeting until the answers are up, the way a player does.
func _to_answers(scene: Node, max_presses: int = 30) -> Node:
	var box: Node = scene.get_node("DialogueBox")
	var presses: int = 0
	while box.is_displaying and not box.asking and presses < max_presses:
		await _press(KEY_SPACE)
		presses += 1
	return box

func _labels(box: Node) -> Array[String]:
	var out: Array[String] = []
	for button in box.get("_choice_buttons"):
		out.append(String(button.text))
	return out

func _check_standoff() -> void:
	Game.flags.clear()
	Relations.reset_all()
	var scene: Node = await _open()
	var npc: CharacterBody2D = scene.npcs[0]
	_want("the first enemy is", String(npc.npc_name), ENEMY_NAME)
	scene.start_conversation(npc)
	var box: Node = await _to_answers(scene)
	_want("the box is asking", box.asking, true)
	_want("the answers on screen", _labels(box), ["FIGHT", "SOCIAL SKILLS", "USE ITEM", "LEAVE"])
	_want("talking queues no fight", scene.queued_battle.is_empty(), true)

	# SOCIAL SKILLS opens the phrase list, and BACK returns to the menu. Picked
	# through the box, the way a press picks it, so the answers are taken down
	# before the next list goes up.
	box._choose(&"social")
	_want("the phrase list", _labels(box),
		["CALM HIM\n55% CHANCE", "IMPRESS HIM\n35% CHANCE", "BACK"])
	# The list is the fixed-height scrolling list, one wide row per standoff
	# phrase, not a 2 x 2 grid.
	_want("the phrase list is a scrolling list",
		[box._scrolling, box._list_scroll.visible, box._choices.visible], [true, true, false])
	_want("every standoff phrase is listed with BACK", _labels(box).size(),
		PHRASES.standoff().size() + 1)
	# Where he stands is said with the list, before a phrase is picked: the odds
	# only tell the player something once he can see the standing behind them.
	_want("the standing heads the list", box.top_name.text, "STANDING")
	_want("and is said", box.top_text.text, "NEUTRAL (ROLL +0)")
	box._choose(&"back")
	_want("BACK returns to the menu", _labels(box), ["FIGHT", "SOCIAL SKILLS", "USE ITEM", "LEAVE"])
	# The line the note took comes back as it was, in place of the note.
	_want("the standing leaves with the list", [box.top_name.text, box.top_text.text],
		["HERO", "\"Not my department.\""])

	# The scrolling list with more rows than its window holds.
	await _check_phrase_scroll(box)

	# The odds are the roll's own rule, so goodwill shows in them: the same two
	# phrases are easier with a friend.
	Relations.adjust(ENEMY_NAME, 20)
	box._choose(&"social")
	_want("goodwill raises the shown odds", _labels(box),
		["CALM HIM\n65% CHANCE", "IMPRESS HIM\n45% CHANCE", "BACK"])
	_want("and the standing says so", box.top_text.text, "WARM (ROLL +2)")
	Relations.reset_all()
	box._choose(&"back")

	# A phrase that lands: he lets the hero go, and the mark keeps him off the
	# street for the day.
	box._choose(&"social")
	scene._try_phrase(npc, PHRASES.CALM, 20)
	var lines: Array = box.get("_lines")
	_want("the phrase is said", String((lines[0] as Dictionary)["text"]), String(PHRASES.by_id(PHRASES.CALM)["line"]))
	_want("and answered", String((lines[1] as Dictionary)["text"]),
		String(PHRASES.by_id(PHRASES.CALM)["reply_great"]))
	_want("the standing is said", String((lines[2] as Dictionary)["text"]),
		"HOODLUM: NEUTRAL (+2)")
	_want("a good phrase queues no fight", scene.queued_battle.is_empty(), true)
	_want("he stands down for the day", Game.can_fight_enemy(ENEMY_NAME), false)
	_want("and likes the hero more", Relations.affinity(ENEMY_NAME), 2)
	_want("his band", Relations.tier(ENEMY_NAME), "NEUTRAL")

	# A beaten enemy offers no FIGHT: an answer that cannot work is not offered.
	scene.start_conversation(npc)
	await _to_answers(scene)
	_want("a beaten enemy's answers", _labels(box), ["SOCIAL SKILLS", "USE ITEM", "LEAVE"])

## A list longer than the scrolling window: Up and Down walk every row, the
## window scrolls to keep the focused row in view, the cursor follows the row,
## the height and the standing note stay put, and the ends stop instead of
## wrapping. Reopening resets the scroll, and Enter picks the last row. The rows
## are synthetic here so the test does not change the real phrase table; the
## standoff's own list above uses the same mode.
func _check_phrase_scroll(box: Node) -> void:
	var options: Array[Dictionary] = []
	for i in 6:
		options.append({
			"id": StringName("phrase:test%d" % i),
			"label": "TEST PHRASE %d\n55%% CHANCE" % (i + 1),
		})
	options.append({"id": &"back", "label": "BACK"})
	box._hide_answers()
	box.ask(options, "NEUTRAL (ROLL +0)", true)
	await get_tree().process_frame
	await get_tree().process_frame
	var scroll: ScrollContainer = box._list_scroll
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	var height: float = scroll.size.y
	var view_rect: Rect2 = scroll.get_global_rect()
	print("PROBE social: scroll list window %.0f px, list %.0f px, scroll %.0f of %.0f" % [
		bar.page, bar.max_value, bar.value, bar.max_value - bar.page])
	_want("the scrolling list shows all its rows", _labels(box).size(), options.size())
	_ok("the scrolling list keeps its fixed height", is_equal_approx(height, 160.0))
	_ok("a list longer than the window scrolls", bar.max_value > bar.page)
	_want("the list opens on the first row", _focused_row(box), 0)
	_ok("the first row starts in view", _in_view(_row_rect(box, 0), view_rect))
	_ok("the scroll hint is clear of the list",
		box._choice_hint.visible and not box._choice_hint.get_global_rect().intersects(view_rect))
	_ok("the scroll hint fits its box",
		box._choice_hint.get_minimum_size().x <= box._choice_hint.size.x + 0.5)
	_ok("the cursor marks the first row", _cursor_on_row(box, 0))

	# Down walks row by row and scrolls the window when the row leaves the view.
	for i in 4:
		await _press(KEY_DOWN)
	_want("DOWN moves the focus four rows", _focused_row(box), 4)
	print("PROBE social: after four DOWN scroll %.0f, focused row %.0f..%.0f in view %.0f..%.0f" % [
		bar.value, _row_rect(box, 4).position.y, _row_rect(box, 4).end.y,
		view_rect.position.y, view_rect.end.y])
	_ok("DOWN scrolls the window down", bar.value > 0.0)
	_ok("the focused row is in view", _in_view(_row_rect(box, 4), view_rect))
	_ok("the list height is unchanged", is_equal_approx(scroll.size.y, height))
	_ok("the cursor follows the focused row", _cursor_on_row(box, 4))
	_want("the standing note stays while the list scrolls",
		[box.top_name.text, box.top_text.text], ["STANDING", "NEUTRAL (ROLL +0)"])

	# Up walks back and brings the top back into sight; the top stops the walk.
	for i in 4:
		await _press(KEY_UP)
	_want("UP moves the focus back to the first row", _focused_row(box), 0)
	await _press(KEY_UP)
	_want("UP at the top stays on the first row", _focused_row(box), 0)
	_ok("UP scrolls the window back", bar.value <= 0.5)
	_ok("the cursor is back on the first row", _cursor_on_row(box, 0))

	# Down at the end stops on the last row, not past it. A reopened list starts
	# again at the top with its scroll reset.
	for i in 12:
		await _press(KEY_DOWN)
	var last: int = options.size() - 1
	_want("DOWN stops on the last row", _focused_row(box), last)
	_ok("the last row is in view", _in_view(_row_rect(box, last), view_rect))
	_ok("the cursor marks the last row", _cursor_on_row(box, last))
	await _press(KEY_DOWN)
	_want("DOWN at the end stays on the last row", _focused_row(box), last)
	box._hide_answers()
	box.ask(options, "NEUTRAL (ROLL +0)", true)
	await get_tree().process_frame
	await get_tree().process_frame
	_want("a reopened list starts on the first row", _focused_row(box), 0)
	_ok("a reopened list resets its scroll", bar.value <= 0.5)

	# Enter picks BACK through the list and brings the standoff menu back.
	for i in 12:
		await _press(KEY_DOWN)
	await _press(KEY_ENTER)
	_want("ENTER picks BACK from the scroll list", _labels(box),
		["FIGHT", "SOCIAL SKILLS", "USE ITEM", "LEAVE"])
	_ok("the scroll list closes with its list",
		not box._scrolling and not box._list_scroll.visible and box._choices.visible)

func _focused_row(box: Node) -> int:
	return box._choice_buttons.find(box.get_viewport().gui_get_focus_owner())

func _row_rect(box: Node, row: int) -> Rect2:
	return (box._choice_buttons[row] as Button).get_global_rect()

func _in_view(rect: Rect2, view: Rect2) -> bool:
	return rect.position.y >= view.position.y - 0.5 and rect.end.y <= view.end.y + 0.5

func _cursor_on_row(box: Node, row: int) -> bool:
	if not box._cursor.visible or row < 0 or row >= box._choice_buttons.size():
		return false
	var rect: Rect2 = _row_rect(box, row)
	var center: Vector2 = box._cursor.get_global_rect().get_center()
	if not rect.grow(1.0).has_point(center):
		print("PROBE social: cursor at %s, row %d is %s" % [center, row, rect])
		return false
	return true

func _check_item() -> void:
	Game.flags.clear()
	Relations.reset_all()
	var scene: Node = await _open()
	var npc: CharacterBody2D = scene.npcs[0]
	var coffee: ItemData = ItemDB.item(&"lukewarm_coffee")
	Inventory.add_item(coffee)
	var before: int = Inventory.count_item(&"lukewarm_coffee")
	scene.start_conversation(npc)
	var box: Node = await _to_answers(scene)
	box._choose(&"item")
	var labels: Array[String] = _labels(box)
	_ok("the bag lists the coffee", labels.has("LUKEWARM COFFEE"))
	_want("and a way back", labels[labels.size() - 1], "BACK")

	var entry: InventoryEntry = null
	for candidate in Inventory.usable_entries():
		if candidate.item.id == &"lukewarm_coffee":
			entry = candidate
	if entry == null:
		_failed += 1
		print("PROBE social *** the coffee is not a usable entry ***")
		return
	box._choose(StringName("item:%d" % entry.uid))
	_want("the coffee is spent", Inventory.count_item(&"lukewarm_coffee"), before - 1)
	var lines: Array = box.get("_lines")
	_want("the box says what happened", String((lines[0] as Dictionary)["text"]), Inventory.last_message)
	# The line is read first, then the menu comes back under it.
	await _to_answers(scene)
	_want("and the menu is back", _labels(box), ["FIGHT", "SOCIAL SKILLS", "USE ITEM", "LEAVE"])

## A bag with more usable items than one page holds: the list must reach every
## one of them, and the fourth must be usable from the second page.
func _check_many_items() -> void:
	Game.flags.clear()
	var scene: Node = await _open()
	var npc: CharacterBody2D = scene.npcs[0]
	var bag: Array[StringName] = [&"lukewarm_coffee", &"stale_donut", &"energy_drink", &"questionable_mix"]
	for id in bag:
		Inventory.add_item(ItemDB.item(id))
	_want("the bag holds four usable items", Inventory.usable_entries().size(), 4)

	scene.start_conversation(npc)
	var box: Node = await _to_answers(scene)
	box._choose(&"item")
	_want("page one lists the first two", _labels(box),
		["LUKEWARM COFFEE", "STALE DONUT", "MORE 1/2"])

	box._choose(&"items:1")
	_want("page two lists the rest", _labels(box),
		["ENERGY DRINK", "QUESTIONABLE MIX", "BACK"])

	var entry: InventoryEntry = null
	for candidate in Inventory.usable_entries():
		if candidate.item.id == &"questionable_mix":
			entry = candidate
	if entry == null:
		_failed += 1
		print("PROBE social *** the fourth item is not in the bag ***")
		return
	box._choose(StringName("item:%d" % entry.uid))
	_want("the fourth item is spent", Inventory.count_item(&"questionable_mix"), 0)

	# BACK on the last page returns to the standoff menu, and a long name is not
	# cut: the list is one wide column.
	Inventory.add_item(ItemDB.item(&"tupperware"))
	await _to_answers(scene)
	box._choose(&"item")
	box._choose(&"items:1")
	_want("the long name is whole", _labels(box)[1], "TUPPERWARE MYSTERY LEFTOVERS")
	_want("the last page has the way back", _labels(box)[2], "BACK")
	box._choose(&"back")
	_want("BACK returns to the menu", _labels(box), ["FIGHT", "SOCIAL SKILLS", "USE ITEM", "LEAVE"])

## THE TWO STANDOFF ITEMS, planned as the quirky pair: the water balloon adds its
## bonus to the next phrase roll only, and the smoke bomb ends the standoff with
## no fight and no mark.
func _entry_of(id: StringName) -> InventoryEntry:
	for entry in Inventory.entries():
		if entry.item.id == id:
			return entry
	return null

func _check_standoff_items() -> void:
	Game.flags.clear()
	Relations.reset_all()
	Inventory.clear()
	var scene: Node = await _open()
	var npc: CharacterBody2D = scene.npcs[0]
	var balloon: ItemData = ItemDB.item(&"water_balloon")
	var smoke: ItemData = ItemDB.item(&"smoke_bomb")
	_want("the water balloon is an item", balloon != null, true)
	_want("the smoke bomb is an item", smoke != null, true)
	if balloon == null or smoke == null:
		return
	# THE WATER BALLOON. It is listed in the standoff's item list, spent there, and
	# the next phrase roll is easier by its bonus: a 7 that would fail CALM alone
	# passes with the balloon behind it.
	Inventory.add_item(balloon)
	Inventory.add_item(smoke)
	var usable_ids: Array[String] = []
	for entry in Inventory.usable_entries():
		usable_ids.append(String(entry.item.id))
	print("PROBE social: bag USE ITEM is %s" % str(usable_ids))
	_ok("neither is in the bag's or battle's usable list",
		not usable_ids.has("water_balloon") and not usable_ids.has("smoke_bomb"))

	scene.start_conversation(npc)
	var box: Node = await _to_answers(scene)
	box._choose(&"item")
	_want("the standoff lists both standoff items", _labels(box),
		["WATER BALLOON", "SMOKE BOMB", "BACK"])
	var balloon_entry: InventoryEntry = _entry_of(&"water_balloon")
	if balloon_entry == null:
		_failed += 1
		print("PROBE social *** the balloon is not in the bag ***")
		return
	box._choose(StringName("item:%d" % balloon_entry.uid))
	_want("the balloon is spent", Inventory.count_item(&"water_balloon"), 0)
	_want("the box says what the balloon did", String((box.get("_lines") as Array)[0]["text"]),
		String(balloon.effect.message))
	_want("the bonus is armed", scene.phrase_bonus(npc), 3)
	# The line is read first, then the menu comes back under it.
	await _to_answers(scene)
	box._choose(&"social")
	_want("the odds on the phrase list rise with it", _labels(box),
		["CALM HIM\n70% CHANCE", "IMPRESS HIM\n50% CHANCE", "BACK"])
	_want("and the roll line shows the balloon", box.top_text.text, "NEUTRAL (ROLL +3)")
	scene._try_phrase(npc, PHRASES.CALM, 7)
	_want("a 7 passes CALM with the balloon", Relations.affinity(ENEMY_NAME), 1)
	_want("the phrase ends the standoff, no fight", scene.queued_battle.is_empty(), true)
	_want("the bonus is spent on that roll", scene.phrase_bonus(npc), 0)
	_want("the enemy stands down after the phrase", Game.can_fight_enemy(ENEMY_NAME), false)

	# THE SMOKE BOMB. A fresh town and a fresh standoff with the same enemy, who is
	# fightable again after the day turns: the bomb is spent, the standoff ends on
	# its line, no battle is queued and no mark is written.
	Game.flags.clear()
	Relations.reset_all()
	Inventory.clear()
	Inventory.add_item(smoke)
	scene = await _open()
	npc = scene.npcs[0]
	_want("the enemy can be fought again", Game.can_fight_enemy(ENEMY_NAME), true)
	scene.start_conversation(npc)
	box = await _to_answers(scene)
	box._choose(&"item")
	_want("the bag lists the smoke bomb", _labels(box), ["SMOKE BOMB", "BACK"])
	var smoke_entry: InventoryEntry = _entry_of(&"smoke_bomb")
	if smoke_entry == null:
		_failed += 1
		print("PROBE social *** the smoke bomb is not in the bag ***")
		return
	box._choose(StringName("item:%d" % smoke_entry.uid))
	_want("the smoke bomb is spent", Inventory.count_item(&"smoke_bomb"), 0)
	_want("the box says what the bomb did", String((box.get("_lines") as Array)[0]["text"]),
		String(smoke.effect.message))
	var presses: int = 0
	while is_instance_valid(box) and box.is_displaying and presses < 10:
		await _press(KEY_SPACE)
		presses += 1
	await get_tree().process_frame
	await get_tree().process_frame
	var here: String = get_tree().current_scene.scene_file_path
	print("PROBE social: after the smoke bomb the box is %s, queued fight %s, here '%s'" % [
		box.is_displaying, scene.queued_battle.is_empty(), here])
	_want("the standoff ends with no fight", scene.queued_battle.is_empty(), true)
	_want("the enemy is not marked", Game.can_fight_enemy(ENEMY_NAME), true)
	_want("the standoff moved nothing in the relationship", Relations.affinity(ENEMY_NAME), 0)
	_ok("the hero stays in the town, not a battle", here.ends_with("overworld.tscn"))

func _check_leave() -> void:
	Game.flags.clear()
	var scene: Node = await _open()
	var npc: CharacterBody2D = scene.npcs[0]
	var player: CharacterBody2D = scene.get_node("Player")
	scene.start_conversation(npc)
	var box: Node = await _to_answers(scene)
	var before: Vector2 = player.global_position
	box._choose(&"leave")
	_want("LEAVE closes the box", box.is_displaying, false)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	_ok("and steps the hero away", player.global_position.distance_to(before) > 1.0)
	_want("with no fight", scene.queued_battle.is_empty(), true)

func _check_fight() -> void:
	Game.flags.clear()
	var scene: Node = await _open()
	var npc: CharacterBody2D = scene.npcs[0]
	scene.start_conversation(npc)
	var box: Node = await _to_answers(scene)
	box._choose(&"fight")
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var here: String = get_tree().current_scene.scene_file_path
	_ok("FIGHT starts the battle", here.ends_with("battle.tscn"))

func _check_failure() -> void:
	Game.flags.clear()
	Relations.reset_all()
	var scene: Node = await _open()
	var npc: CharacterBody2D = scene.npcs[0]
	scene.start_conversation(npc)
	var box: Node = await _to_answers(scene)
	box._choose(&"social")
	scene._try_phrase(npc, PHRASES.CALM, 1)
	_want("a phrase taken wrong queues the fight", scene.queued_battle.is_empty(), false)
	_want("and costs goodwill", Relations.affinity(ENEMY_NAME), -1)
	_want("his band", Relations.tier(ENEMY_NAME), "COLD")
	var lines: Array = box.get("_lines")
	_want("the standing is said", String((lines[2] as Dictionary)["text"]),
		"HOODLUM: COLD (-1)")
	# The reply is the last word before the fight.
	var presses: int = 0
	while is_instance_valid(box) and box.is_displaying and presses < 10:
		await _press(KEY_SPACE)
		presses += 1
	await get_tree().process_frame
	await get_tree().process_frame
	var here: String = get_tree().current_scene.scene_file_path
	_ok("the fight starts after the reply", here.ends_with("battle.tscn"))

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
