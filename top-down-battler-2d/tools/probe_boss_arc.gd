extends Node

## Checks the company boss arc's theft build: the first Friday payday letter,
## the phone and computer mail lists, the three ordered lead-up steps (REPLY ALL
## on the desk computer, THE SHREDDER in the office, THE AUDITOR in the city),
## the office ambience bed, the paid shift staying normal work, the real talks
## through the dialogue box with real key presses, the boss fight lock after a
## win, the arc's one-time reward (XP, a new phrase, an item with an ongoing
## effect while carried), and the voice ruling of at most two Tier 3 words per
## boss scene.
##
## HOW TO RUN, like tools/probe_samurai.gd:
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_boss_arc.gd tools_probe.gd
##     $GODOT --headless --path . > /tmp/probe_boss_arc.log 2>&1
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

const BOSS := preload("res://scripts/world/boss_arc.gd")
const RUN := preload("res://scripts/ui/run_copy.gd")
const PC := preload("res://scripts/ui/pc_screen.gd")
const GRID := preload("res://tools/walk_grid.gd")
const ENEMY_LOOT := preload("res://scripts/battle/enemy_loot.gd")
const OVERWORLD := preload("res://scripts/overworld_controller.gd")
const CITY := preload("res://scripts/city1_controller.gd")
const SAMURAI := preload("res://scripts/world/samurai_quest.gd")
const REPLY_ALL := preload("res://scripts/world/reply_all_job.gd")
const SHREDDER := preload("res://scripts/world/shredder_job.gd")
const SHREDDER_SCREEN := preload("res://scripts/ui/shredder_screen.gd")
const PHRASES := preload("res://scripts/social/phrases.gd")
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")
## The voice ruling: Tier 3 words counted per boss scene.
const TIER3_PATTERN := "\\b(fuck|fucking|fucked|motherfucker|bullshit)\\b"

var _failed: int = 0

func _ready() -> void:
	await get_tree().process_frame
	Game.reset_run()
	await get_tree().process_frame
	await get_tree().process_frame
	_check_rules()
	_check_texts_and_art()
	_check_minigame_jobs()
	await _check_mail()
	await _check_office_and_ambience()
	await _check_town()
	_finish()

func _finish() -> void:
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
	print("PROBE boss: %-48s %s (want %s) %s" % [label, str(got), str(want), "ok" if ok else "FAILED"])

func _ok(label: String, ok: bool) -> void:
	if not ok:
		_failed += 1
	print("PROBE boss: %-48s %s" % [label, "ok" if ok else "FAILED"])

## Move the fresh run's clock to the first Friday payday (17:00).
func _go_to_friday() -> void:
	GameClock.advance_minutes(BOSS.first_payday_minute() - int(GameClock.total_minutes()))

func _joined(texts: Array) -> String:
	var parts: PackedStringArray = []
	for text in texts:
		parts.append(String(text))
	return "\n".join(parts).to_lower()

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

func _tier3_count(lines: Array) -> int:
	var re := RegEx.new()
	re.compile(TIER3_PATTERN)
	return re.search_all(_text_of(lines)).size()

## Leave the run at the office door of the arc: Friday payday, letter open.
func _start_arc() -> void:
	Game.reset_run()
	_go_to_friday()
	BOSS.open_email()

# --- The arc's rules --------------------------------------------------------
func _check_rules() -> void:
	Game.reset_run()
	_want("a new run starts before the letter", BOSS.state(), BOSS.State.NEW)
	_want("on Sunday afternoon", int(GameClock.weekday), int(GameClock.Weekday.SUNDAY))
	_want("the letter is not out yet", BOSS.email_ready(), false)
	_want("the mail starts with three letters", RUN.letters().size(), 3)
	_want("the arc has no outcome yet", BOSS.outcome(), "")
	_want("the letter cannot start the arc early", BOSS.open_email(), false)
	_want("so the arc is still new", BOSS.state(), BOSS.State.NEW)
	_want("no step is open before the letter", BOSS.current_step(), -1)
	_want("REPLY ALL does nothing before the letter", BOSS.note_reply_all(), false)
	_want("THE SHREDDER does nothing before the letter", BOSS.note_shredder(), false)
	_want("the Auditor is not open before the letter", BOSS.auditor_open(), false)

	# One minute before the first Friday payday: still nothing.
	Game.reset_run()
	GameClock.advance_minutes(BOSS.first_payday_minute() - 1 - int(GameClock.total_minutes()))
	_want("one minute before payday it is Friday", int(GameClock.weekday), int(GameClock.Weekday.FRIDAY))
	_want("and the clock reads 16:59", [int(GameClock.hour), int(GameClock.minute)], [16, 59])
	_want("at 16:59 the letter is not out", BOSS.email_ready(), false)
	_want("still three letters at 16:59", RUN.letters().size(), 3)
	GameClock.advance_minutes(1)
	_want("at Friday 17:00 the clock reaches payday", int(GameClock.hour), BOSS.PAYDAY_HOUR)
	_want("the letter is out", BOSS.email_ready(), true)
	_want("the arc waits on the unopened letter", BOSS.state(), BOSS.State.MAIL)
	_want("the mail gains the boss letter", RUN.letters().size(), 4)
	var boss_letter: Dictionary = RUN.letters()[3]
	_want("the boss letter is the fourth", boss_letter["id"], &"mail:boss")
	_want("from the boss", boss_letter["from"], "THE BOSS")
	_want("with its subject kept", boss_letter["subject"], "A word about your future")
	var letter_pre: String = String(RUN.body(boss_letter)).to_lower()
	_ok("the unopened letter accuses Desk 4 of the theft",
		letter_pre.contains("office supplies") and letter_pre.contains("petty-cash box")
		and letter_pre.contains("your desk is on the list"))
	_ok("and sets the two tasks before Monday",
		letter_pre.contains("not a thief") and letter_pre.contains("clear the company thread")
		and letter_pre.contains("sort the pending forms"))

	# Opening it starts the arc once.
	_want("opening the letter starts the arc", BOSS.open_email(), true)
	_want("the arc is on", BOSS.state(), BOSS.State.MISSION)
	_want("the open flag is saved", Game.get_flag(BOSS.EMAIL_FLAG), true)
	_want("a second open changes nothing", BOSS.open_email(), false)
	_want("REPLY ALL is the first open step", BOSS.current_step(), BOSS.STEP_REPLY_ALL)
	_want("the arc has three ordered steps", BOSS.STEP_FLAGS,
		["boss_step_replyall", "boss_step_shredder", "boss_step_auditor"])
	var letter_1: String = String(RUN.body(boss_letter)).to_lower()
	_ok("the open letter names the thread task",
		letter_1.contains("clear the company thread") and letter_1.contains("sort the pending forms"))
	_want("THE SHREDDER cannot jump the order", BOSS.note_shredder(), false)
	_want("no step is done early", BOSS.steps_done(), 0)

	# Step 1: REPLY ALL.
	_want("clearing the thread completes REPLY ALL", BOSS.note_reply_all(), true)
	_want("one step is done", BOSS.steps_done(), 1)
	_want("the thread flag is saved", Game.get_flag(BOSS.STEP_FLAGS[0]), true)
	_want("a second clear changes nothing", BOSS.note_reply_all(), false)
	_want("THE SHREDDER is the next open step", BOSS.current_step(), BOSS.STEP_SHREDDER)
	_want("the Auditor is not open yet", BOSS.auditor_open(), false)
	var letter_2: String = String(RUN.body(boss_letter)).to_lower()
	_ok("the letter moves on to the forms",
		letter_2.contains("thread is quiet") and letter_2.contains("sort the pending forms"))
	_want("sorting the forms completes THE SHREDDER", BOSS.note_shredder(), true)
	_want("two steps are done", BOSS.steps_done(), 2)
	_want("the Auditor is now the open step", BOSS.current_step(), BOSS.STEP_AUDITOR)
	_want("and waits in the city", BOSS.auditor_open(), true)
	_want("a second shred changes nothing", BOSS.note_shredder(), false)
	var letter_3: String = String(RUN.body(boss_letter)).to_lower()
	_ok("the letter sends him to the city",
		letter_3.contains("bring what you found to the city") and letter_3.contains("someone there wants a word"))
	_want("the arc is still a mission run", BOSS.state(), BOSS.State.MISSION)

	# Step 3: the Auditor win writes his step flag through the battle's win_flag.
	Game.set_flag(BOSS.STEP_FLAGS[2], true)
	_want("the Auditor's win completes the last step", BOSS.steps_done(), 3)
	_want("the boss is ready to see him", BOSS.state(), BOSS.State.READY)
	_want("no step is open once all are done", BOSS.current_step(), -1)
	_want("the Auditor is no longer open", BOSS.auditor_open(), false)
	var letter_4: String = String(RUN.body(boss_letter)).to_lower()
	_ok("the letter now says the boss is waiting",
		letter_4.contains("waiting at the plaza") and letter_4.contains("you have the form"))

	# The fight: a win flag closes the arc once and pays the reward once.
	_want("settling before a win changes nothing", BOSS.settle(), false)
	_want("no reward before the fight is won", PHRASES.is_learned(BOSS.REWARD_PHRASE), false)
	_want("and no item before the fight is won", Inventory.has_item(BOSS.REWARD_ITEM), false)
	Game.set_flag(BOSS.FIGHT_WON_FLAG, true)
	_want("a won fight reads as done at once", BOSS.state(), BOSS.State.DONE)
	_want("and names the win", BOSS.outcome(), BOSS.WIN_OUTCOME)
	_want("settling closes the arc", BOSS.settle(), true)
	_want("the done flag is saved", Game.get_flag(BOSS.DONE_FLAG), true)
	_want("settling twice changes nothing", BOSS.settle(), false)
	_want("the outcome stays the win", BOSS.outcome(), BOSS.WIN_OUTCOME)
	_want("REPLY ALL after the win cannot reopen the arc", BOSS.note_reply_all(), false)
	_want("THE SHREDDER after the win cannot reopen the arc", BOSS.note_shredder(), false)

	# The reward: XP, the new phrase, and the item with an ongoing effect.
	_want("the reward phrase is learned", PHRASES.is_learned(BOSS.REWARD_PHRASE), true)
	_want("it joins the known phrases", PHRASES.all().size(), 3)
	_want("it is a standoff phrase", PHRASES.standoff().size(), 3)
	var phrase: Dictionary = PHRASES.by_id(BOSS.REWARD_PHRASE)
	_want("the new phrase is PER MY LAST EMAIL", String(phrase.get("label", "")), "PER MY LAST EMAIL")
	_want("the reward item is in the bag", Inventory.has_item(BOSS.REWARD_ITEM), true)
	_want("exactly one signed form arrives", Inventory.count_item(BOSS.REWARD_ITEM), 1)
	_want("the arc's 150 XP takes a fresh hero to level 3",
		[int(Game.player_stats.get("level", 1)), int(Game.player_stats.get("exp", 0))], [3, 0])
	var attack_with: int = int(Stats.attack())
	Inventory.remove_item(BOSS.REWARD_ITEM, 1)
	var attack_without: int = int(Stats.attack())
	_want("the form adds 2 attack while carried", attack_with - attack_without, 2)
	Inventory.add_item(ItemDB.item(BOSS.REWARD_ITEM), 1)
	_want("the bonus returns when it is carried again", int(Stats.attack()), attack_with)
	var letter_5: String = String(RUN.body(boss_letter)).to_lower()
	_ok("the letter says the record is corrected and sends him to work",
		letter_5.contains("record has been corrected") and letter_5.contains("get back to your desk on monday"))

	# The flags and the reward ride in the save with every other flag and item.
	SaveSystem.save_game()
	Game.reset_run()
	_want("a new run forgets the arc", BOSS.state(), BOSS.State.NEW)
	_want("and the outcome", BOSS.outcome(), "")
	_want("and the learned phrase", PHRASES.is_learned(BOSS.REWARD_PHRASE), false)
	_want("and the signed form", Inventory.has_item(BOSS.REWARD_ITEM), false)
	SaveSystem.load_game()
	_want("the save remembers the finished arc", BOSS.state(), BOSS.State.DONE)
	_want("and the win", BOSS.outcome(), BOSS.WIN_OUTCOME)
	_want("and the learned phrase", PHRASES.is_learned(BOSS.REWARD_PHRASE), true)
	_want("and the signed form", Inventory.has_item(BOSS.REWARD_ITEM), true)
	_want("and the form's bonus after a load", int(Stats.attack()) - attack_without, 2)
	Game.reset_run()

# --- Lines, stats, loot and art ----------------------------------------------
func _check_texts_and_art() -> void:
	var intro: Array = BOSS.intro_lines()
	var auditor: Array = BOSS.auditor_lines()
	var followup: Array = BOSS.followup_lines()
	_ok("the intro scene has lines", _all_lines_well_formed(intro))
	_ok("the Auditor talk has lines", _all_lines_well_formed(auditor))
	_ok("the follow-up scene has lines", _all_lines_well_formed(followup))
	var intro_text: String = _text_of(intro)
	_ok("the intro is the form showdown",
		intro_text.contains("supposed to sort the forms") and intro_text.contains("the auditor signed")
		and intro_text.contains("internal property"))
	_ok("the intro calls out the frame-up",
		intro_text.contains("put my name on it") and intro_text.contains("pawn"))
	_ok("the intro keeps the company and the old hook",
		intro_text.contains("per my last email, inc.") and intro_text.contains("letting you go"))
	var auditor_text: String = _text_of(auditor)
	_ok("the Auditor admits the two-man job",
		auditor_text.contains("you signed it") and auditor_text.contains("cheapest name on the list")
		and auditor_text.contains("the boss would like it back"))
	_ok("the Auditor demands the form back", auditor_text.contains("hand it over"))
	var followup_text: String = _text_of(followup)
	_ok("the follow-up buries the stock as a clerical error",
		followup_text.contains("clerical error") and followup_text.contains("form says so"))
	_ok("the follow-up fires the Boss and the Auditor",
		followup_text.contains("the auditor and i are done") and followup_text.contains("new faces are yet to be seen"))
	_ok("the follow-up clears Theodore's name", followup_text.contains("clean"))
	_ok("the follow-up keeps the bill hook", followup_text.contains("sunday's problem"))
	_ok("the follow-up names the reward",
		followup_text.contains("new phrase: per my last email") and followup_text.contains("item: signed stock form")
		and followup_text.contains("+150 xp"))
	_want("the intro keeps to two Tier 3 words", _tier3_count(intro) <= 2, true)
	_want("the Auditor talk keeps to two Tier 3 words", _tier3_count(auditor) <= 2, true)
	_want("the follow-up keeps to two Tier 3 words", _tier3_count(followup) <= 2, true)
	print("PROBE boss: Tier 3 words intro %d, Auditor %d, follow-up %d" % [
		_tier3_count(intro), _tier3_count(auditor), _tier3_count(followup)])

	# The Boss fight is unchanged.
	var stats: Dictionary = OVERWORLD.BOSS_STATS
	_want("the boss is The Boss", String(stats.get("name", "")), BOSS.NPC_NAME)
	_want("he is a level 5 boss", int(stats.get("level", 0)), 5)
	_want("with 150 HP", int(stats.get("max_hp", 0)), 150)
	_want("he hits harder than the street", int(stats.get("attack", 0)), 15)
	_want("he will not let the hero run", bool(stats.get("no_flee", false)), true)
	_want("the win writes the arc's flag", String(stats.get("win_flag", "")), BOSS.FIGHT_WON_FLAG)
	var boss_texture: Texture2D = stats.get("texture")
	_ok("he carries his own battle art", boss_texture != null)
	_want("from the boss battle file", boss_texture.resource_path if boss_texture != null else "",
		"res://assets/battle/boss_front.png")
	_want("in Takeda's 195 px layout", boss_texture.get_height() if boss_texture != null else 0, 195)
	_want("the town body is his own art", OVERWORLD.BOSS_BODY.get_size(), Vector2(20, 56))
	_want("the talk portrait is the box's size", OVERWORLD.BOSS_PORTRAIT.get_size(), Vector2(192, 236))
	_want("his moves include Elbow Strike", (stats.get("moves", []) as Array).has("Elbow Strike"), true)

	# The Auditor mini boss: scoped stats, art, win flag and loot.
	var aud: Dictionary = CITY.AUDITOR_STATS
	_want("the Auditor is The Auditor", String(aud.get("name", "")), BOSS.AUDITOR_NAME)
	_want("he is a level 3 mini boss", int(aud.get("level", 0)), 3)
	_want("with 90 HP", int(aud.get("max_hp", 0)), 90)
	_want("with 12 attack", int(aud.get("attack", 0)), 12)
	_want("with 9 defense", int(aud.get("defense", 0)), 9)
	_want("with 8 speed", int(aud.get("speed", 0)), 8)
	_want("with Punch and Kick", aud.get("moves", []), ["Punch", "Kick"])
	_want("he will not let the hero run", bool(aud.get("no_flee", false)), true)
	_want("his win writes the Auditor step flag", String(aud.get("win_flag", "")), BOSS.STEP_FLAGS[2])
	var aud_texture: Texture2D = aud.get("texture")
	_ok("he carries his own battle art", aud_texture != null)
	_want("from the Auditor battle file", aud_texture.resource_path if aud_texture != null else "",
		"res://assets/battle/auditor_front.png")
	_want("in Takeda's 195 px layout", aud_texture.get_height() if aud_texture != null else 0, 195)
	_ok("and it is not the boss's or Takeda's sprite",
		aud_texture != boss_texture and aud_texture != OVERWORLD.TAKEDA_BOSS_STATS.get("texture"))
	_want("the street body is his own art", CITY.AUDITOR_BODY.get_size(), Vector2(16, 56))
	_want("the talk portrait is the box's size", CITY.AUDITOR_PORTRAIT.get_size(), Vector2(192, 236))
	var loot: Dictionary = ENEMY_LOOT.table_for(BOSS.NPC_NAME, 5)
	_want("the boss pays $60 at least", int(loot.get("min_cents", 0)), 6000)
	_want("and $90 at most", int(loot.get("max_cents", 0)), 9000)
	_want("and drops no item", float(loot.get("item_chance", 1.0)), 0.0)
	var aud_loot: Dictionary = ENEMY_LOOT.table_for(BOSS.AUDITOR_NAME, 3)
	_want("the Auditor pays $25 at least", int(aud_loot.get("min_cents", 0)), 2500)
	_want("and $40 at most", int(aud_loot.get("max_cents", 0)), 4000)
	_want("and drops no item", float(aud_loot.get("item_chance", 1.0)), 0.0)

	# The reward item and phrase data.
	var form: ItemData = ItemDB.item(BOSS.REWARD_ITEM)
	_ok("the signed form is an item in the database", form != null)
	if form != null:
		_want("with its display name", form.display_name, "Signed Stock Form")
		_want("it is a key item", form.key_item, true)
		_want("it cannot be used up", form.usable, false)
		_want("it carries the ongoing attack bonus", int(form.custom_data.get("inventory_attack_bonus", 0)), 2)
		_ok("its description names the ongoing effect", form.description.to_lower().contains("while you carry"))
	var arc_phrase: Dictionary = PHRASES.ARC_PHRASE
	_want("the reward phrase is a standoff phrase", StringName(arc_phrase.get("use", &"")), &"standoff")
	for key in ["label", "line", "reply_great", "reply_good", "reply_bad"]:
		_ok("the reward phrase has %s" % key, not String(arc_phrase.get(key, "")).is_empty())
	var academy_gives_away: bool = false
	for entry in PHRASES.locked():
		if String(entry["id"]) == "last_email":
			academy_gives_away = true
	_ok("the academy does not give the reward phrase away",
		PHRASES.lesson(PHRASES.LAST_EMAIL).is_empty() and not academy_gives_away)

# --- The two minigame rule sets ---------------------------------------------
func _check_minigame_jobs() -> void:
	# REPLY ALL.
	var thread = REPLY_ALL.new()
	_want("the thread has four mails", thread.total(), 4)
	_want("the thread starts with no cleared mail", thread.cleared_count(), 0)
	_want("the CC list starts empty", thread.cc_text(), "CC: NONE")
	var mail_shape_ok: bool = true
	var one_correct_ok: bool = true
	var gap_slip: bool = false
	for entry in thread.mails():
		var opts: Array = entry.get("options", [])
		if String(entry.get("from", "")) == "" or String(entry.get("subject", "")) == "" \
				or String(entry.get("body", "")) == "" or opts.size() != 3:
			mail_shape_ok = false
		var correct_count: int = 0
		for option in opts:
			if bool(option.get("correct", false)):
				correct_count += 1
		if correct_count != 1:
			one_correct_ok = false
		var mail_body: String = String(entry["body"]).to_lower()
		if mail_body.contains("supply-room log") and mail_body.contains("gap"):
			gap_slip = true
	_ok("every mail has a sender, a subject, a body and three replies", mail_shape_ok)
	_ok("every mail has exactly one right reply", one_correct_ok)
	_ok("one mail lets slip the gap in the supply-room log", gap_slip)
	var first_mail: Dictionary = thread.mails()[0]
	var wrong_index: int = -1
	var right_index: int = -1
	for i in (first_mail["options"] as Array).size():
		if bool(first_mail["options"][i]["correct"]):
			right_index = i
		elif wrong_index < 0:
			wrong_index = i
	var wrong: Dictionary = thread.reply(StringName(first_mail["id"]), wrong_index)
	_want("a wrong reply is accepted", bool(wrong["ok"]), true)
	_want("but does not clear the mail", bool(wrong["cleared"]), false)
	_want("and eats ten minutes", int(wrong["minutes"]), REPLY_ALL.TIME_PENALTY_MINUTES)
	_want("and adds a desk to CC", thread.cc_text() != "CC: NONE", true)
	_want("the mail stays in the thread", thread.pending().size(), 4)
	_want("the wrong reply is counted", thread.wrong_replies, 1)
	var right: Dictionary = thread.reply(StringName(first_mail["id"]), right_index)
	_want("a right reply clears the mail", bool(right["cleared"]), true)
	_want("one mail is cleared", thread.cleared_count(), 1)
	_want("the cleared mail leaves the thread", thread.pending().size(), 3)
	var again: Dictionary = thread.reply(StringName(first_mail["id"]), right_index)
	_want("a cleared mail ignores another reply", bool(again["ok"]), false)
	_want("a bad option index is ignored", bool(thread.reply(StringName(thread.pending()[0]["id"]), 9)["ok"]), false)
	while not thread.cleared_all():
		var pending: Array[Dictionary] = thread.pending()
		var mail: Dictionary = pending[0]
		var correct_index: int = -1
		for i in (mail["options"] as Array).size():
			if bool(mail["options"][i]["correct"]):
				correct_index = i
		thread.reply(StringName(mail["id"]), correct_index)
	_want("clearing every mail finishes the thread", thread.cleared_all(), true)
	_want("the cleared count reads four of four", [thread.cleared_count(), thread.total()], [4, 4])
	_ok("the thread job only counts time for wrong replies", thread.penalty_minutes == 10 and thread.wrong_replies == 1)

	# THE SHREDDER.
	var shred = SHREDDER.new()
	_want("the shredder stack has six forms", shred.total(), 6)
	var forms: Array[Dictionary] = SHREDDER.FORMS
	_want("the first three forms are routine shredding",
		[forms[0]["action"], forms[1]["action"], forms[2]["action"]],
		[&"shred", &"shred", &"shred"])
	_want("two forms matter before the reveal",
		[forms[3]["action"], forms[4]["action"]], [&"keep", &"keep"])
	var last_form: Dictionary = forms[forms.size() - 1]
	_want("the last form is the reveal", bool(last_form.get("reveal", false)), true)
	_want("and it is titled STOCK REMOVAL", String(last_form["title"]), "STOCK REMOVAL")
	var reveal_text: String = shred.reveal_text()
	_ok("the reveal names both signatures",
		reveal_text.contains("Authorized by: THE AUDITOR") and reveal_text.contains("Approved by: THE BOSS"))
	_ok("the reveal names the stolen stock",
		reveal_text.contains("OFFICE SUPPLIES + PETTY-CASH BOX"))
	_ok("the reveal blames Desk 4", reveal_text.contains("Responsible party: Desk 4 — Theodore."))
	var bad_sort: Dictionary = shred.choose(SHREDDER.ACTION_KEEP)
	_want("keeping a routine form is a wrong tray", bool(bad_sort["correct"]), false)
	_want("and eats ten minutes", int(bad_sort["minutes"]), SHREDDER.TIME_PENALTY_MINUTES)
	_want("and leaves the form in the tray", shred.index, 0)
	_want("the wrong tray is counted", shred.wrong_sorts, 1)
	var kept: Array[StringName] = []
	while not shred.is_done():
		var form: Dictionary = shred.current()
		var action: StringName = StringName(form["action"])
		var result: Dictionary = shred.choose(action)
		if bool(result["correct"]) and action == SHREDDER.ACTION_KEEP:
			kept.append(StringName(form["id"]))
		if bool(form.get("reveal", false)):
			_want("the reveal is flagged on the last form", bool(result["reveal"]), true)
			_want("and it is the last form", bool(result["done"]), true)
	_want("sorting every form finishes the stack", shred.is_done(), true)
	_want("the kept forms are logged", kept, [&"stamp_log", &"supply_log", &"stock_removal"])
	_want("the stock removal form was seen", shred.reveal_seen, true)
	_want("no time was lost on right sorts", shred.penalty_minutes, 10)
	_want("sorting after the end is ignored", bool(shred.choose(SHREDDER.ACTION_SHRED)["ok"]), false)

# --- The mail apps -----------------------------------------------------------
func _count_buttons(node: Node) -> int:
	var count: int = 0
	for child in node.get_children():
		if child is Button:
			count += 1
		count += _count_buttons(child)
	return count

func _texts(node: Node) -> Array[String]:
	var out: Array[String] = []
	for child in node.get_children():
		if child is Label:
			out.append(String(child.text))
		out += _texts(child)
	return out

func _find_button(node: Node, button_name: String) -> Button:
	for child in node.get_children():
		if child is Button and String(child.name) == button_name:
			return child
		var found: Button = _find_button(child, button_name)
		if found != null:
			return found
	return null

func _check_mail() -> void:
	Game.reset_run()
	await _open("res://scenes/overworld.tscn")
	var phone: Node = get_node_or_null("/root/Phone")
	_ok("the phone is an autoload", phone != null)
	if phone == null:
		return
	phone.open()
	phone._on_row(&"app:mail")
	_want("before payday the phone lists three mails and BACK", _count_buttons(phone._list), 4)
	phone._on_row(&"mail:boss")
	_want("the boss mail cannot open before payday", BOSS.state(), BOSS.State.NEW)
	phone._back()
	phone._back()
	phone.close()

	Game.reset_run()
	_go_to_friday()
	phone.open()
	phone._on_row(&"app:mail")
	_want("after payday the phone lists four mails and BACK", _count_buttons(phone._list), 5)
	var texts: Array[String] = _texts(phone._list)
	_ok("the list names the boss", texts.has("THE BOSS"))
	_ok("and his subject", texts.has("A word about your future"))
	phone._on_row(&"mail:boss")
	_want("opening it on the phone starts the arc", BOSS.state(), BOSS.State.MISSION)
	var body: String = String(phone._detail.get("body", ""))
	_ok("the opened page accuses and sets the thread task",
		body.contains("office supplies") and body.contains("petty-cash box")
		and body.contains("Clear the company thread") and body.contains("sort the pending forms"))
	phone._back()
	phone._back()
	phone.close()

	# The computer's MAIL lists the same letters and starts the arc too, and the
	# company thread opens REPLY ALL while that step is the open one.
	Game.reset_run()
	_go_to_friday()
	var house: Node = await _open("res://scenes/theodore_house.tscn")
	var screen: Control = house._pc_screen
	_ok("the house builds the computer", screen != null)
	if screen == null:
		return
	var mail_app: Dictionary = {}
	for app in PC.APPS:
		if app["id"] == &"mail":
			mail_app = app
	_ok("the desktop has a MAIL app", not mail_app.is_empty())
	if mail_app.is_empty():
		return
	screen._on_icon(mail_app)
	_want("before the letter opens the computer lists four letters", screen._app_body.get_child_count(), 4)
	_want("and no thread row is offered yet", _find_button(screen._app_body, "ThreadRow"), null)
	var boss_row: Button = null
	for child in screen._app_body.get_children():
		if child is Button and String((child as Button).text).contains("THE BOSS"):
			boss_row = child
	_ok("one letter row is the boss's", boss_row != null)
	if boss_row == null:
		return
	_ok("the row names the subject", boss_row.text.contains("A word about your future"))
	boss_row.pressed.emit()
	await get_tree().process_frame
	_want("opening it on the computer starts the arc", BOSS.state(), BOSS.State.MISSION)
	var letter_text: String = _joined(_texts(screen._app_body))
	_ok("the letter names the thread and the forms",
		letter_text.contains("clear the company thread") and letter_text.contains("sort the pending forms"))
	var back: Button = _find_button(screen._app_body, "Back")
	_ok("the letter has a BACK button", back != null)
	if back != null:
		back.pressed.emit()
		await get_tree().process_frame
	var thread_row: Button = _find_button(screen._app_body, "ThreadRow")
	_ok("the mail list now offers the REPLY ALL thread", thread_row != null)
	if thread_row == null:
		return
	thread_row.pressed.emit()
	await get_tree().process_frame
	_want("the thread window is named REPLY ALL", screen._app_window.visible, true)
	var thread = screen._thread
	_ok("the thread job starts with four mails", thread != null and thread.total() == 4)
	if thread == null:
		return
	var before_minutes: int = int(GameClock.total_minutes())
	var pending: Array[Dictionary] = thread.pending()
	var mail: Dictionary = pending[0]
	var wrong_index: int = -1
	var right_index: int = -1
	for i in (mail["options"] as Array).size():
		if bool(mail["options"][i]["correct"]):
			right_index = i
		elif wrong_index < 0:
			wrong_index = i
	var wrong_button: Button = _find_button(screen._app_body, "Option%d" % wrong_index)
	_ok("the wrong reply is a button in the window", wrong_button != null)
	if wrong_button != null:
		wrong_button.pressed.emit()
	_want("a wrong reply moves the clock ten minutes",
		int(GameClock.total_minutes()) - before_minutes, REPLY_ALL.TIME_PENALTY_MINUTES)
	_want("and leaves the mail in the thread", thread.cleared_count(), 0)
	_ok("the window says wrong tone and names the CC desk",
		_joined(_texts(screen._app_body)).contains("wrong tone") and _joined(_texts(screen._app_body)).contains("added to cc"))
	var right_button: Button = _find_button(screen._app_body, "Option%d" % right_index)
	_ok("the right reply is a button in the window", right_button != null)
	if right_button != null:
		right_button.pressed.emit()
	_want("a right reply clears the first mail", thread.cleared_count(), 1)
	var guard: int = 0
	while not thread.cleared_all() and guard < 10:
		guard += 1
		var next_mail: Dictionary = thread.pending()[0]
		var correct_index: int = -1
		for i in (next_mail["options"] as Array).size():
			if bool(next_mail["options"][i]["correct"]):
				correct_index = i
		var option_button: Button = _find_button(screen._app_body, "Option%d" % correct_index)
		if option_button == null:
			break
		option_button.pressed.emit()
		await get_tree().process_frame
	_want("clearing the thread finishes REPLY ALL", thread.cleared_all(), true)
	_want("the arc moves to the office step", BOSS.current_step(), BOSS.STEP_SHREDDER)
	_want("the step flag is saved", Game.get_flag(BOSS.STEP_FLAGS[0]), true)
	var cleared_text: String = _joined(_texts(screen._app_body))
	_ok("the window says the thread is cleared and sends him to the office",
		cleared_text.contains("thread cleared") and cleared_text.contains("report to the office"))
	var thread_back: Button = _find_button(screen._app_body, "ThreadBack")
	if thread_back != null:
		thread_back.pressed.emit()
		await get_tree().process_frame
	_want("the thread row leaves the mail list once cleared", _find_button(screen._app_body, "ThreadRow"), null)
	screen._close_app()
	# The boss letter now names the office step in both apps.
	Game.reset_run()
	_go_to_friday()
	BOSS.open_email()
	BOSS.note_reply_all()
	var letter_after: String = String(RUN.body(RUN.BOSS_LETTER)).to_lower()
	_ok("the letter now sends him to the forms",
		letter_after.contains("thread is quiet") and letter_after.contains("sort the pending forms"))

# --- The office: the paid shift and the shredder -----------------------------
func _check_office_and_ambience() -> void:
	# The ambience bed stays as built, and the shredder screen is present.
	_start_arc()
	var office: Node = await _open("res://scenes/office.tscn")
	_want("the office opens with the arc on", BOSS.state(), BOSS.State.MISSION)
	var ambience: AudioStreamPlayer = office.get_node_or_null("Ambience")
	_ok("the office builds its ambience player", ambience != null)
	if ambience != null:
		_want("the ambience is playing", ambience.playing, true)
		_want("under full volume", ambience.volume_db < 0.0, true)
		var stream = ambience.stream
		_ok("the ambience is a WAV", stream is AudioStreamWAV)
		if stream is AudioStreamWAV:
			var wav: AudioStreamWAV = stream
			_want("the ambience loops over its whole length", wav.loop_mode, AudioStreamWAV.LOOP_FORWARD)
			_ok("the ambience is several seconds long", wav.get_length() > 5.0)
		_ok("it is the office ambience file",
			String(stream.resource_path if stream != null else "").ends_with("office_ambience.wav"))
	_ok("the office adds no second music track", office.get_node_or_null("Music") == null)
	var shredder_screen: Control = office._shredder_screen
	_ok("the office builds the shredder screen", shredder_screen != null)
	if shredder_screen == null:
		return
	_want("the shredder screen starts shut", shredder_screen.visible, false)
	_ok("it uses the shredder screen script", shredder_screen.get_script() == SHREDDER_SCREEN)
	_want("it is the office's own screen", office.find_child("ShredderScreen", true, false) == shredder_screen, true)

	# The shredder station is standable and reachable from the hero's start.
	var map: Sprite2D = office.get_node("Map")
	var world: Vector2 = map.texture.get_size() * map.scale.x
	var grid: Dictionary = GRID.grid(world, office.get_node("Walls"))
	var seen: PackedByteArray = GRID.flood(grid, office.get_node("Player").global_position)
	var station: Vector2 = office._map_to_world(office.SHREDDER_MAP)
	var cell: Vector2i = GRID.cell_of(station, grid)
	_ok("the shredder spot is free and reachable from the office door",
		GRID.free_at(grid, cell.x, cell.y) and seen[cell.y * grid.cols + cell.x] == 1)

	# The stamp desk stays normal work: a paid shift never moves the boss arc.
	office._stamp_screen._paid = true
	office._on_stamp_closed()
	_want("a paid shift does not complete REPLY ALL", Game.get_flag(BOSS.STEP_FLAGS[0]), false)
	_want("a paid shift does not complete THE SHREDDER", Game.get_flag(BOSS.STEP_FLAGS[1]), false)
	_want("a paid shift leaves the arc on its first step", BOSS.current_step(), BOSS.STEP_REPLY_ALL)
	_want("and still on the mission run", BOSS.state(), BOSS.State.MISSION)

	# The shredder will not open before its step is the open one.
	office.player.global_position = station
	await get_tree().process_frame
	office._use_shredder()
	_want("the shredder stays shut while its step is not open", shredder_screen.visible, false)

	# A paid shift before the letter changes nothing.
	Game.reset_run()
	var early: Node = await _open("res://scenes/office.tscn")
	early._stamp_screen._paid = true
	early._on_stamp_closed()
	_want("a paid shift before the letter does not start the arc", BOSS.state(), BOSS.State.NEW)
	_want("and leaves every step open", BOSS.steps_done(), 0)
	early._use_shredder()
	_want("the shredder stays shut before the letter", early._shredder_screen.visible, false)

	# THE SHREDDER through the office's own interact: open, sort, reveal.
	_start_arc()
	BOSS.note_reply_all()
	office = await _open("res://scenes/office.tscn")
	shredder_screen = office._shredder_screen
	_want("the arc waits on THE SHREDDER", BOSS.current_step(), BOSS.STEP_SHREDDER)
	office.player.global_position = office._map_to_world(office.SHREDDER_MAP)
	await get_tree().process_frame
	Input.action_press("interact")
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	_want("interact at the shredder opens the minigame", shredder_screen.visible, true)
	_ok("the minigame holds the one-menu gate", UI_MODAL.is_held())
	if not shredder_screen.visible:
		return
	var job = shredder_screen._job
	_ok("a fresh shredder job starts at the first form", job != null and job.index == 0)
	if job == null:
		return
	# A wrong tray costs time and stays on the same form; the buttons do the work.
	var before_shred_minutes: int = int(GameClock.total_minutes())
	shredder_screen._keep_button.pressed.emit()
	_want("a wrong tray moves the clock ten minutes",
		int(GameClock.total_minutes()) - before_shred_minutes, SHREDDER.TIME_PENALTY_MINUTES)
	_want("and leaves the form in the tray", job.index, 0)
	_ok("the screen says wrong tray", String(shredder_screen._feedback_label.text).to_lower().contains("wrong tray"))
	shredder_screen._shred_button.pressed.emit()
	_want("the right tray moves to the next form", job.index, 1)
	_want("and does not complete the step early", BOSS.current_step(), BOSS.STEP_SHREDDER)
	# Sort the rest: routine forms shredded, the two that matter and the reveal kept.
	var loops: int = 0
	while not job.is_done() and loops < 12:
		loops += 1
		var form: Dictionary = job.current()
		if StringName(form["action"]) == SHREDDER.ACTION_SHRED:
			shredder_screen._shred_button.pressed.emit()
		else:
			shredder_screen._keep_button.pressed.emit()
		await get_tree().process_frame
	_want("sorting the stack finishes THE SHREDDER", job.is_done(), true)
	_want("the office step completes when the forms are sorted", BOSS.current_step(), BOSS.STEP_AUDITOR)
	_want("the shredder step flag is saved", Game.get_flag(BOSS.STEP_FLAGS[1]), true)
	_want("the arc is still on a mission run", BOSS.state(), BOSS.State.MISSION)
	var done_text: String = String(shredder_screen._body_label.text)
	_ok("the reveal is titled STOCK REMOVAL", done_text.contains("STOCK REMOVAL"))
	_ok("the reveal shows both signatures",
		done_text.contains("Authorized by: THE AUDITOR") and done_text.contains("Approved by: THE BOSS"))
	_ok("the reveal names the stolen stock", done_text.contains("OFFICE SUPPLIES + PETTY-CASH BOX"))
	_ok("the reveal names Desk 4 as responsible",
		done_text.contains("Responsible party: Desk 4 — Theodore."))
	_ok("the reveal sends him to the city", done_text.to_lower().contains("city"))
	_want("the shred and keep buttons lock after the stack", shredder_screen._shred_button.disabled, true)
	_want("the keep button locks too", shredder_screen._keep_button.disabled, true)
	shredder_screen.close()
	_want("the shredder screen closes back to the office", shredder_screen.visible, false)

# --- The city and the plaza: the Auditor, the Boss and the reward -------------
func _open(path: String) -> Node:
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	return get_tree().current_scene

func _stand_spot(scene: Node, target: Vector2) -> Vector2:
	var map: Sprite2D = scene.get_node("Map")
	var world: Vector2 = map.texture.get_size() * map.scale.x
	for offset in [Vector2(0, 30), Vector2(30, 0), Vector2(0, -30), Vector2(-30, 0),
			Vector2(0, 22), Vector2(22, 0)]:
		var spot: Vector2 = target + offset
		if scene._can_stand_at(spot, world):
			return spot
	return target

func _talk_with_space(scene: Node, npc: CharacterBody2D) -> Node:
	var player: CharacterBody2D = scene.get_node("Player")
	player.global_position = _stand_spot(scene, npc.global_position)
	player.facing_direction = (npc.global_position - player.global_position).normalized()
	await get_tree().process_frame
	await _press(KEY_SPACE)
	return scene.get_node("DialogueBox")

## Press through the lines until the answers are up. A talk that ends without
## answers closes the box instead.
func _to_answers(box: Node, limit: int = 80) -> int:
	var presses: int = 0
	while is_instance_valid(box) and box.is_displaying and not box.asking and presses < limit:
		await _press(KEY_SPACE)
		presses += 1
	return presses

func _check_town() -> void:
	# Before any step is done no one from the office is in the town or the city.
	_start_arc()
	var town: Node = await _open("res://scenes/overworld.tscn")
	_want("the boss is not in town while the tasks are open", town._boss, null)
	_want("the town still has three people", town.npcs.size(), 3)
	_want("Takeda is still one of them", town._takeda != null, true)
	var city: Node = await _open("res://scenes/city1.tscn")
	_want("the Auditor is not in the city while the tasks are open", city._auditor, null)
	_want("the city still has no people", city.npcs.size(), 0)

	# The first mini mission alone does not open the Auditor's step.
	_start_arc()
	BOSS.note_reply_all()
	city = await _open("res://scenes/city1.tscn")
	_want("the Auditor is not in the city after the thread only", city._auditor, null)

	# Both mini missions done: the Auditor waits in the city.
	_start_arc()
	BOSS.note_reply_all()
	BOSS.note_shredder()
	city = await _open("res://scenes/city1.tscn")
	var auditor: CharacterBody2D = city._auditor
	_want("the Auditor waits in the city once both missions are done", auditor != null, true)
	if auditor == null:
		return
	_want("his step is the open one", BOSS.current_step(), BOSS.STEP_AUDITOR)
	_want("the city gains a person", city.npcs.size(), 1)
	_want("the Auditor's name", String(auditor.npc_name), BOSS.AUDITOR_NAME)
	_ok("he has a body and a face", auditor.sprite != null and auditor.portrait != null)
	_want("the body is his art", auditor.get_node("Sprite").texture, CITY.AUDITOR_BODY)
	_ok("and his step badge points at him", auditor.get_node_or_null("MissionMarker") != null)
	var map: Sprite2D = city.get_node("Map")
	var world: Vector2 = map.texture.get_size() * map.scale.x
	_ok("he stands on open ground", city._can_stand_at(auditor.global_position, world))
	var map_pos: Vector2 = auditor.global_position / map.scale.x
	_ok("outside the office in the city", map_pos.distance_to(CITY.AUDITOR_SPAWN_MAP) < 1.0)
	var grid: Dictionary = GRID.grid(world, city.get_node("Walls"))
	var seen: PackedByteArray = GRID.flood(grid, city.get_node("Player").global_position)
	var cell: Vector2i = GRID.cell_of(auditor.global_position, grid)
	_ok("his spot is reachable from the hero",
		GRID.free_at(grid, cell.x, cell.y) and seen[cell.y * grid.cols + cell.x] == 1)

	# The Auditor's talk is the mini boss fight: his lines play, the fight queues.
	var box: Node = city.get_node("DialogueBox")
	await _talk_with_space(city, auditor)
	_want("SPACE talks to the Auditor", box.is_displaying, true)
	_want("his talk is the Auditor scene", box.get("_lines"), BOSS.auditor_lines())
	_ok("the talk says he wants the form back",
		_text_of(box.get("_lines")).contains("the boss would like it back"))
	_want("the mini boss fight is queued behind the lines", String(city.queued_battle.get("name", "")), BOSS.AUDITOR_NAME)
	_want("the queued fight has 90 HP", int(city.queued_battle.get("max_hp", 0)), 90)
	_want("and he will not let the hero run", bool(city.queued_battle.get("no_flee", false)), true)
	_want("and his win writes the arc step", String(city.queued_battle.get("win_flag", "")), BOSS.STEP_FLAGS[2])
	await _to_answers(box)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok("the Auditor fight opens the battle scene",
		get_tree().current_scene.scene_file_path.ends_with("battle.tscn"))
	# Losing or walking away leaves him in the city: no flag, no Boss.
	city = await _open("res://scenes/city1.tscn")
	_want("the Auditor is still in the city without his win flag", city._auditor != null, true)
	town = await _open("res://scenes/overworld.tscn")
	_want("the town still has no boss", town._boss, null)
	_want("and stays at three people", town.npcs.size(), 3)
	_want("Takeda's mission is untouched", SAMURAI.state(), SAMURAI.State.NEW)

	# With the Auditor beaten, he leaves the city and the Boss waits at the plaza.
	_start_arc()
	BOSS.note_reply_all()
	BOSS.note_shredder()
	Game.set_flag(BOSS.STEP_FLAGS[2], true)
	city = await _open("res://scenes/city1.tscn")
	_want("the Auditor leaves the city once beaten", city._auditor, null)
	_want("and the city is empty again", city.npcs.size(), 0)
	town = await _open("res://scenes/overworld.tscn")
	# The new town is a new scene: refetch its map, walls and flood fill.
	map = town.get_node("Map")
	world = map.texture.get_size() * map.scale.x
	grid = GRID.grid(world, town.get_node("Walls"))
	seen = GRID.flood(grid, town.get_node("Player").global_position)
	_want("the boss waits in town when ready", town._boss != null, true)
	_want("the town gains a fourth person", town.npcs.size(), 4)
	var boss: CharacterBody2D = town._boss
	if boss == null:
		return
	_want("the boss's name", String(boss.npc_name), BOSS.NPC_NAME)
	_ok("he has a body and a face", boss.sprite != null and boss.portrait != null)
	_want("the body is his art", boss.get_node("Sprite").texture, OVERWORLD.BOSS_BODY)
	_want("Takeda still stands in the town", town._takeda != null, true)
	_ok("he stands on open ground", town._can_stand_at(boss.global_position, world))
	map_pos = boss.global_position / map.scale.x
	_ok("at the plaza by the fountain", map_pos.distance_to(OVERWORLD.BOSS_SPAWN_MAP) < 1.0)
	cell = GRID.cell_of(boss.global_position, grid)
	_ok("his spot is reachable from the hero",
		GRID.free_at(grid, cell.x, cell.y) and seen[cell.y * grid.cols + cell.x] == 1)

	# The talk is the boss fight: the rewritten intro plays first, the fight queues.
	box = town.get_node("DialogueBox")
	await _talk_with_space(town, boss)
	_want("SPACE talks to the boss", box.is_displaying, true)
	_want("his talk is the intro scene", box.get("_lines"), BOSS.intro_lines())
	_ok("the intro says he was supposed to sort the forms",
		_text_of(box.get("_lines")).contains("supposed to sort the forms"))
	_want("the fight is queued behind the lines", String(town.queued_battle.get("name", "")), BOSS.NPC_NAME)
	_want("and he will not let the hero run", bool(town.queued_battle.get("no_flee", false)), true)
	await _to_answers(box)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok("the boss fight opens the battle scene",
		get_tree().current_scene.scene_file_path.ends_with("battle.tscn"))

	# A won fight closes the arc when the town loads, pays the reward once, and
	# the follow-up plays.
	Game.reset_run()
	_go_to_friday()
	BOSS.open_email()
	BOSS.note_reply_all()
	BOSS.note_shredder()
	Game.set_flag(BOSS.STEP_FLAGS[2], true)
	var base_level: int = int(Game.player_stats.get("level", 1))
	Game.set_flag(BOSS.FIGHT_WON_FLAG, true)
	town = await _open("res://scenes/overworld.tscn")
	_want("a won fight settles when the town loads", BOSS.state(), BOSS.State.DONE)
	_want("with the won outcome", BOSS.outcome(), BOSS.WIN_OUTCOME)
	_want("and the done flag set", Game.get_flag(BOSS.DONE_FLAG), true)
	_want("the reward phrase is learned on settle", PHRASES.is_learned(BOSS.REWARD_PHRASE), true)
	_want("the signed form lands in the bag on settle", Inventory.count_item(BOSS.REWARD_ITEM), 1)
	_want("the reward XP levels the hero", int(Game.player_stats.get("level", 1)) > base_level, true)
	var attack_with_form: int = int(Stats.attack())
	Inventory.remove_item(BOSS.REWARD_ITEM, 1)
	var attack_without_form: int = int(Stats.attack())
	Inventory.add_item(ItemDB.item(BOSS.REWARD_ITEM), 1)
	_want("the carried form raises attack by 2", attack_with_form - attack_without_form, 2)
	boss = town._boss
	_want("the boss stays for the follow-up talk", boss != null, true)
	if boss == null:
		return
	box = town.get_node("DialogueBox")
	await _talk_with_space(town, boss)
	_want("the follow-up scene is his talk", box.get("_lines"), BOSS.followup_lines())
	_ok("the follow-up buries the stock and fires the two men",
		_text_of(box.get("_lines")).contains("clerical error")
		and _text_of(box.get("_lines")).contains("new faces are yet to be seen"))
	await _to_answers(box)
	_want("the follow-up offers no answers", box.asking, false)
	_want("and queues no fight", town.queued_battle.is_empty(), true)
	_ok("and leaves the hero in the town", get_tree().current_scene == town)

	# Beaten once is beaten for good: even after the street's one-day beaten
	# mark runs out, the boss never queues a fight again and never pays twice.
	Game.mark_enemy_beaten(BOSS.NPC_NAME)
	GameClock.advance_hours(25)
	_want("the street mark has run out", Game.can_fight_enemy(BOSS.NPC_NAME), true)
	town = await _open("res://scenes/overworld.tscn")
	_want("another town load does not settle or reward twice", Game.get_flag(BOSS.DONE_FLAG), true)
	_want("still exactly one signed form", Inventory.count_item(BOSS.REWARD_ITEM), 1)
	boss = town._boss
	_ok("the boss is still in town for the follow-up", boss != null)
	if boss == null:
		return
	box = town.get_node("DialogueBox")
	await _talk_with_space(town, boss)
	_want("he still only gives the follow-up", box.get("_lines"), BOSS.followup_lines())
	await _to_answers(box)
	await get_tree().process_frame
	await get_tree().process_frame
	_want("and still queues no fight", town.queued_battle.is_empty(), true)
	_ok("the hero stays in the town", get_tree().current_scene == town)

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
