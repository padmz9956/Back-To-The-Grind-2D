# By path, not by class name: `extends MapScene` needs the .godot class cache to
# exist before this script can parse, and a fresh copy of the project (or a stale
# cache) fails with "Could not resolve class \"MapScene\"". A path always resolves.
extends "res://scripts/map_scene.gd"

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const InventoryEntry := preload("res://scripts/items/inventory_entry.gd")
const ItemData := preload("res://scripts/items/item_data.gd")

@onready var dialogue_box = $DialogueBox

# The standoff menu and the phrases behind it. Loaded by path for the same
# reason as the map scene above: a path always resolves.
const OPTIONS := preload("res://scripts/world/interaction_options.gd")
const PHRASES := preload("res://scripts/social/phrases.gd")
const SOCIAL := preload("res://scripts/social/social_check.gd")
const STANDOFF_ITEMS := preload("res://scripts/social/standoff_items.gd")
const SAMURAI_QUEST := preload("res://scripts/world/samurai_quest.gd")
const BOSS_ARC := preload("res://scripts/world/boss_arc.gd")

# Every character owns its art: a 21x56 overworld body, a chest-up portrait drawn
# at its own size, and the battle art plus stats that follow it into a fight.
# --- Hoodlum ---
const HOODLUM_BODY := preload("res://assets/sprites/hoodlum_overworld.png")
const HOODLUM_PORTRAIT := preload("res://assets/sprites/hoodlum_portrait.png")
const HOODLUM_STATS := {
	"name": "Hoodlum",
	"level": 2,
	"max_hp": 70,
	"current_hp": 70,
	"attack": 10,
	"defense": 7,
	"speed": 9,
	"moves": ["Punch", "Kick"],
	"texture": preload("res://assets/battle/hoodlum_front.png"),
}

# --- Challenger ---
const BRAWLER_BODY := preload("res://assets/sprites/brawler_overworld.png")
const BRAWLER_PORTRAIT := preload("res://assets/sprites/brawler_portrait.png")
const BRAWLER_STATS := {
	"name": "Street Fighter",
	"level": 3,
	"max_hp": 90,
	"current_hp": 90,
	"attack": 12,
	"defense": 8,
	"speed": 10,
	"moves": ["Punch", "Elbow Strike"],
	"texture": preload("res://assets/battle/brawler_front.png"),
}

# Who stands in the world; an "enemy" block is what they fight with.
const HOODLUM := {"body": HOODLUM_BODY, "portrait": HOODLUM_PORTRAIT, "enemy": HOODLUM_STATS}
const BRAWLER := {"body": BRAWLER_BODY, "portrait": BRAWLER_PORTRAIT, "enemy": BRAWLER_STATS}

# --- Takeda, the samurai with a side mission ---
const TAKEDA_BODY := preload("res://assets/sprites/samurai_overworld.png")
const TAKEDA_PORTRAIT := preload("res://assets/sprites/samurai_portrait.png")

# Takeda has no "enemy" block: no fight follows his talk unless the player
# picks DUEL in his mission. His real lines come from the side mission each
# time he is spoken to; the starter below only makes him someone the interact
# key can find.
const TAKEDA := {"body": TAKEDA_BODY, "portrait": TAKEDA_PORTRAIT}
const TAKEDA_CONVERSATION := [
	{"side": "right", "text": "\"Hold, stranger.\""},
]

# Takeda's duel: the optional boss fight at the end of his mission. A level 4
# boss, a step above the Street Fighter, and he never lets the hero run from a
# matter of honor (no_flee). `win_flag` is written by the battle on a win, and
# SAMURAI_QUEST.settle() finishes the mission when the town loads again.
const TAKEDA_BOSS_STATS := {
	"name": "Takeda",
	"level": 4,
	"max_hp": 130,
	"current_hp": 130,
	"attack": 13,
	"defense": 10,
	"speed": 11,
	"moves": ["Kick", "Elbow Strike"],
	"texture": preload("res://assets/battle/takeda_front.png"),
	"no_flee": true,
	"win_flag": "samurai_duel_won",
}

# --- The company boss ---
const BOSS_BODY := preload("res://assets/sprites/boss_overworld.png")
const BOSS_PORTRAIT := preload("res://assets/sprites/boss_portrait.png")
# The boss is spawned only when his arc calls for him: the stub makes him
# someone the interact key can find, and his real lines come from BOSS_ARC.
const BOSS_LOOK := {"body": BOSS_BODY, "portrait": BOSS_PORTRAIT}
const BOSS_TALK := [
	{"side": "right", "text": "\"Theodore.\""},
]

# The boss fight at the end of the company arc: a level 5 boss with his own
# battle art, in Takeda's battle-view layout, and no way out (no_flee).
# `win_flag` is written by the battle on a win, and BOSS_ARC.settle() closes the
# arc when the town loads again.
const BOSS_STATS := {
	"name": "The Boss",
	"level": 5,
	"max_hp": 150,
	"current_hp": 150,
	"attack": 15,
	"defense": 11,
	"speed": 10,
	"moves": ["Punch", "Elbow Strike"],
	"texture": preload("res://assets/battle/boss_front.png"),
	"no_flee": true,
	"win_flag": "boss_fight_won",
}

# --- The Auditor, the boss arc's mini boss ---
const AUDITOR_BODY := preload("res://assets/sprites/auditor_overworld.png")
const AUDITOR_PORTRAIT := preload("res://assets/sprites/auditor_portrait.png")
# The Auditor waits at the plaza while his step is open: a co-conspirator sent
# to take the stock-removal form back. His real lines come from BOSS_ARC.
const AUDITOR_LOOK := {"body": AUDITOR_BODY, "portrait": AUDITOR_PORTRAIT}
const AUDITOR_TALK := [
	{"side": "right", "text": "\"The form is company property, Theodore.\""},
]

# The Auditor's mini boss fight: level 3, 90 HP, Punch and Kick, no way out
# (no_flee). His win writes `boss_step_auditor` through `win_flag`, which is
# the arc's third step; that makes the Boss show up at the plaza.
const AUDITOR_STATS := {
	"name": "The Auditor",
	"level": 3,
	"max_hp": 90,
	"current_hp": 90,
	"attack": 12,
	"defense": 9,
	"speed": 8,
	"moves": ["Punch", "Kick"],
	"texture": preload("res://assets/battle/auditor_front.png"),
	"no_flee": true,
	"win_flag": "boss_step_auditor",
}

const HOODLUM_CONVERSATION := [
	{"side": "right", "text": "\"Hold it. Past this fountain the streets get ugly.\""},
	{"side": "left", "text": "\"Ugly is my specialty.\""},
	{"side": "right", "text": "\"That's what they all say. I clocked out two hours ago and I'm still standing on this corner, so somebody is paying for that.\""},
	{"side": "left", "text": "\"Not my department.\""},
	{"side": "right", "text": "\"Then it's your problem now. Hands up.\""},
]

const BRAWLER_CONVERSATION := [
	{"side": "right", "text": "\"So, you've been training hard too, huh?\""},
	{"side": "left", "text": "\"Every day. You?\""},
	{"side": "right", "text": "\"Hmph! Don't think you've won just yet. I've gotten much stronger!\""},
	{"side": "left", "text": "\"Then prove it.\""},
]

var npcs: Array[CharacterBody2D] = []

# Battle to start once the current conversation finishes
var queued_battle: Dictionary = {}

# True once the sealed door has been announced, so standing on the step does not
# restart the banner every frame. Cleared when he steps off the doorstep.
var _sealed_notice: bool = false

# The enemy the standoff menu belongs to, while it is open. Empty when nobody is
# being talked to, which is also how a choice that arrives late is ignored.
var _talking: CharacterBody2D = null

# Takeda, while he is in the town, and the mission state his open talk is for.
# The state is -1 when a dialogue that is not Takeda's is open, so closing a
# standoff conversation can never finish his mission by accident. State.BLADE
# while the talk is open is also what marks the answers as his: no other menu
# is open in that state, so the choice handler can route them to the mission.
var _takeda: CharacterBody2D = null
var _quest_state: int = -1

# The company boss, once his arc has him waiting at the plaza or the fight is
# over. Null while he is not in the town.
var _boss: CharacterBody2D = null
# The Auditor, while his mini boss step is open. Null once he is beaten.
var _auditor: CharacterBody2D = null
# Quest badges on the house door and the road to the city, shown while their
# place is the open boss-arc objective.
var _house_marker: Node2D = null
var _road_marker: Node2D = null

# The frame the hero may act on again after a menu closes. The press that picks
# LEAVE or FIGHT is still held on the next frame, and without this it would also
# be read as an interact press on the enemy standing in front of him.
var _resume_frame: int = 0

# How many bag items one page of the USE ITEM list shows. The list is one wide
# column, because a name like TUPPERWARE MYSTERY LEFTOVERS does not fit a 128-wide
# cell, and the answer band holds three rows: two items and the row that walks
# the pages. The rest of the bag is one MORE press away.
const ITEMS_PER_PAGE: int = 2

# Which list is up: the standoff menu, the phrase list or the item list. The box
# reports Esc as "leave" from every list, so the owner needs to know whether
# that means LEAVE the conversation or BACK to the menu.
var _menu: StringName = &"standoff"

## THE WATER BALLOON'S EDGE: the bonus the next phrase roll gets, armed by using
## a water balloon in this standoff and spent on the next roll, whatever it says.
## Zero when no balloon is behind him.
var _phrase_bonus: int = 0

## What a phrase roll is worth before the die: his standing with the enemy plus
## any armed balloon. The phrase list and the roll both ask this, so the odds on
## screen are the odds the die is judged by.
func phrase_bonus(npc) -> int:
	return Relations.roll_bonus(npc.opponent_name()) + _phrase_bonus

# Spawn points in map pixels, the painted art's own grid. They are scaled to
# world space at runtime, so changing the map's draw scale moves the spawns
# along with the art instead of dropping anyone inside a wall.
const PLAYER_SPAWN_MAP := Vector2(600, 500)
const HOODLUM_SPAWN_MAP := Vector2(708, 484)
const BRAWLER_SPAWN_MAP := Vector2(640, 660)
# Takeda stands on the grass beside the plaza bench, right of the fountain.
const TAKEDA_SPAWN_MAP := Vector2(660, 420)
# The boss waits at the plaza by the fountain, on the open paving left of it.
const BOSS_SPAWN_MAP := Vector2(536, 440)
# The Auditor waits on the plaza paving east of the fountain, near Takeda's bench
# and clear of the boss's spot; tools/probe_boss_arc.gd checks it is reachable.
const AUDITOR_SPAWN_MAP := Vector2(654, 470)
# The badge by the road out of town floats on the grass just above the exit,
# clear of the hero's head and on screen before the last step carries him there.
const CITY_ROAD_MARKER_MAP := Vector2(1172, 722)

# --- Night lights -----------------------------------------------------------
# Lamp posts and lit windows the village art already draws, in the painting's own
# pixels. Street lamps burn until dawn; the shopfront and the clock tower keep
# their lights on later, as a shop and a public clock would.
const STREET_LAMPS: Array[Vector2] = [
	Vector2(428, 205),   # outside the MART
	Vector2(857, 242),   # by the blue-roofed house on the east side
	Vector2(512, 356),   # the lamp beside the plaza bench
	Vector2(160, 273),   # by the vegetable garden on the west side
]

const LIT_WINDOWS: Array[Vector2] = [
	Vector2(495, 205),   # the MART's shopfront
	Vector2(680, 175),   # the clock tower's face
]

const WINDOW_RADIUS: float = 80.0

func _ready():
	Game.set_location("overworld")
	show_area_name("The Town")
	dialogue_box.dialogue_finished.connect(_on_dialogue_finished)
	dialogue_box.choice_chosen.connect(_on_option_chosen)

	_enter_map(_map_to_world(PLAYER_SPAWN_MAP))
	_place_night_lights()

	spawn_npc(_map_to_world(HOODLUM_SPAWN_MAP), "Hoodlum", HOODLUM_CONVERSATION, HOODLUM)
	spawn_npc(_map_to_world(BRAWLER_SPAWN_MAP), "Street Fighter", BRAWLER_CONVERSATION, BRAWLER)
	_takeda = spawn_npc(_map_to_world(TAKEDA_SPAWN_MAP), SAMURAI_QUEST.NPC_NAME,
			TAKEDA_CONVERSATION, TAKEDA)
	# A duel won in the battle scene completes the mission the moment the town
	# loads again: the battle only wrote the flag, this hands the blade over.
	SAMURAI_QUEST.settle()
	# A won boss fight closes the company arc the same way. The boss is only in
	# the town once his lead-up mission is done, and stays for the follow-up
	# talk after the win.
	BOSS_ARC.settle()
	var boss_state: int = BOSS_ARC.state()
	# The Auditor waits at the plaza while his step is the open one. Beating
	# him writes the step flag, the arc moves to READY, and the Boss shows up.
	if boss_state == BOSS_ARC.State.MISSION and BOSS_ARC.current_step() == BOSS_ARC.STEP_AUDITOR:
		_auditor = spawn_npc(_map_to_world(AUDITOR_SPAWN_MAP), BOSS_ARC.AUDITOR_NAME,
				AUDITOR_TALK, AUDITOR_LOOK)
	if boss_state == BOSS_ARC.State.READY or boss_state == BOSS_ARC.State.DONE:
		_boss = spawn_npc(_map_to_world(BOSS_SPAWN_MAP), BOSS_ARC.NPC_NAME, BOSS_TALK, BOSS_LOOK)
	_house_marker = add_mission_marker(
			_map_rect_to_world(THEODORE_DOORSTEP).get_center() + Vector2(0.0, -66.0))
	_road_marker = add_mission_marker(_map_to_world(CITY_ROAD_MARKER_MAP))
	_sync_mission_marks()

func _place_night_lights() -> void:
	for point in STREET_LAMPS:
		add_light(point, LIGHT_RADIUS, DAWN_HOUR)
	for point in LIT_WINDOWS:
		add_light(point, WINDOW_RADIUS, CLOSING_HOUR)

# A character's name, art and stats travel together; the presence of an "enemy"
# block is also what makes them fight once the conversation ends. Without one
# (Takeda) the NPC only talks. Returns the NPC so a controller can keep him.
func spawn_npc(pos, name, conversation, look):
	var npc_scene = load("res://scenes/npc.tscn")
	var npc = npc_scene.instantiate()
	npc.position = pos
	npc.npc_name = name
	npc.conversation.assign(conversation)
	npc.sprite = look["body"]
	npc.portrait = look["portrait"]
	npc.battle_opponent_data = look.get("enemy", {}).duplicate(true)

	add_child(npc)
	npcs.append(npc)
	return npc

func _process(_delta):
	_sync_mission_marks()
	# Conversation owns the input while it is open
	if dialogue_box.is_displaying:
		return
	# The frame a menu closed on is not a frame to walk or talk on.
	if Engine.get_process_frames() <= _resume_frame:
		return

	# Handle player input for movement
	player.handle_input()

	# A door opens on the step, not on a key press: walk into a doorway and the
	# room behind it opens, as it does in the games this one follows. The patch
	# stops short of the pavement, so walking past a shop does not take him in.
	# It comes before the interact check: a hero who starts talking on the step
	# would otherwise be taken inside with the conversation still open.
	#
	# The seal notice is armed while he is off his own step, so walking into a
	# sealed door says it once and walking away resets it.
	if not _map_rect_to_world(THEODORE_DOORSTEP).has_point(player.global_position):
		_sealed_notice = false
	if _map_rect_to_world(MART_DOORSTEP).has_point(player.global_position):
		_enter_mart()
		return
	if _map_rect_to_world(THEODORE_DOORSTEP).has_point(player.global_position):
		_enter_theodore_house()
		return

	# Check interaction
	if Input.is_action_just_pressed("interact"):
		handle_interaction()

	# The road out of town, at the map's south-east edge
	if CITY_ROAD_EXIT.has_point(player.global_position):
		_go_to_city(_map_to_world(CITY_ENTRY_MAP))

## Put a quest badge over each place or person the open missions point at: the
## house computer, the office shredder, the Auditor or the Boss, and Takeda's
## side mission. The road out of town is marked while the office is the target,
## and the house door while the computer is.
func _sync_mission_marks() -> void:
	var boss_target: StringName = BOSS_ARC.objective_target()
	if _auditor != null:
		_auditor.set_mission_mark(boss_target == BOSS_ARC.TARGET_AUDITOR)
	if _boss != null:
		_boss.set_mission_mark(boss_target == BOSS_ARC.TARGET_BOSS)
	if _takeda != null:
		_takeda.set_mission_mark(SAMURAI_QUEST.objective_target() == SAMURAI_QUEST.TARGET_NPC)
	_house_marker.set_active(boss_target == BOSS_ARC.TARGET_COMPUTER)
	_road_marker.set_active(boss_target == BOSS_ARC.TARGET_SHREDDER)

func handle_interaction():
	var player_pos = player.global_position
	var facing = player.get_facing_direction()

	# Check each NPC
	for npc in npcs:
		if npc.on_interact(player_pos, facing):
			start_conversation(npc)
			return

# Portraits are whole chest-up art at its own 192x236, so each side is handed
# over at 1x and lands on the same baseline.
func _participant(name, texture) -> Dictionary:
	return {"name": name, "texture": texture, "crop": texture.get_height(), "scale": 1.0}

func start_conversation(npc):
	# The Auditor: his talk queues the mini boss fight while his step is open.
	if npc == _auditor:
		_talk_auditor(npc)
		return
	# The company boss: a READY talk queues the boss fight after its intro
	# lines; a DONE arc shows the follow-up scene only.
	if npc == _boss:
		_talk_boss(npc)
		return
	# Takeda's side mission: his lines follow where the mission stands, and the
	# ask or the hand-in happens when the last line has been read.
	if npc == _takeda:
		_quest_state = SAMURAI_QUEST.state()
		var takeda_talk := {
			"participants": _participants(npc),
			"lines": SAMURAI_QUEST.lines_for(_quest_state),
		}
		# The hand-in ends on Takeda's question, with the endings as the answers.
		if _quest_state == SAMURAI_QUEST.State.BLADE:
			takeda_talk["choices"] = SAMURAI_QUEST.choices()
		dialogue_box.start_conversation(takeda_talk)
		return
	var lines: Array = npc.conversation.duplicate(true)
	# A beaten enemy still talks; only the fight waits for the clock. One last
	# line says why nothing happens when the conversation ends, so the player is
	# not left pressing keys at an enemy who will not fight.
	var has_fight: bool = not npc.battle_opponent_data.is_empty()
	# The mark is keyed on the opponent's name, the one the battle writes, so an
	# NPC whose world name differs still gets his day off.
	var can_fight: bool = has_fight and Game.can_fight_enemy(npc.opponent_name())
	if has_fight and not can_fight:
		lines.append({"side": "right", "text": "\"Not again today. Give me a day to recover.\""})

	var conversation := {"participants": _participants(npc), "lines": lines}
	# An enemy does not go straight to the fight any more: the last line hands
	# over to the standoff menu, and only FIGHT (or a phrase that lands wrong)
	# queues the battle. Everyone else still just talks.
	if has_fight:
		_talking = npc
		_menu = &"standoff"
		conversation["choices"] = _enemy_options(can_fight)
	dialogue_box.start_conversation(conversation)

## The boss's talk. While the arc is READY the fight is queued before the box
## opens, so the intro lines play and the battle follows when they finish. Once
## the arc is DONE nothing is ever queued again: the boss cannot be fought a
## second time, even after the street's one-day beaten mark runs out.
func _talk_boss(npc) -> void:
	var arc_state: int = BOSS_ARC.state()
	if arc_state == BOSS_ARC.State.DONE:
		dialogue_box.start_conversation({"participants": _participants(npc), "lines": BOSS_ARC.followup_lines()})
		return
	if arc_state == BOSS_ARC.State.READY and Game.can_fight_enemy(npc.opponent_name()):
		queued_battle = BOSS_STATS
		dialogue_box.start_conversation({"participants": _participants(npc), "lines": BOSS_ARC.intro_lines()})
		return
	dialogue_box.start_conversation({"participants": _participants(npc), "lines": [
		{"side": "right", "text": "\"Not today, Theodore. I have a meeting.\""},
	]})

## The Auditor's talk. While his step is open the mini boss fight is queued
## before the box opens, so his lines play and the battle follows when they
## finish. The win flag is written by the battle itself (`boss_step_auditor`).
func _talk_auditor(npc) -> void:
	if BOSS_ARC.auditor_open() and Game.can_fight_enemy(npc.opponent_name()):
		queued_battle = AUDITOR_STATS
		dialogue_box.start_conversation({"participants": _participants(npc), "lines": BOSS_ARC.auditor_lines()})
		return
	dialogue_box.start_conversation({"participants": _participants(npc), "lines": [
		{"side": "right", "text": "\"The audit is closed, Theodore.\""},
	]})

func _participants(npc) -> Dictionary:
	# The face in the box follows the suit he wears, like the sprite in the world.
	return {
		"left": _participant(String(Game.player_stats.get("name", "Hero")),
				Inventory.hero_portrait()),
		"right": _participant(npc.npc_name, npc.portrait),
	}

## The four ways a standoff can go. FIGHT is left out while the enemy is resting
## after a beating: an option that cannot work is worse than no option.
func _enemy_options(can_fight: bool) -> Array[Dictionary]:
	var level: int = int(Game.player_stats.get("level", 1))
	var out: Array[Dictionary] = []
	for option in OPTIONS.available(&"enemy", level):
		if not can_fight and option["id"] == &"fight":
			continue
		out.append(option)
	return out

## Back to the four answers, with FIGHT dropped while he is resting.
func _ask_standoff(npc) -> void:
	_menu = &"standoff"
	dialogue_box.ask(_enemy_options(Game.can_fight_enemy(npc.opponent_name())))

## One choice from the standoff menu, the phrase list or the item list.
func _on_option_chosen(id: StringName) -> void:
	_resume_frame = Engine.get_process_frames() + 1
	if _quest_state == SAMURAI_QUEST.State.BLADE:
		_on_takeda_choice(id)
		return
	var npc: CharacterBody2D = _talking
	if npc == null:
		dialogue_box.close()
		return
	# Esc in a submenu is BACK, the way the hint under the answers says; only the
	# standoff menu's own LEAVE ends the conversation.
	if id == &"leave" and _menu != &"standoff":
		_ask_standoff(npc)
		return
	var key: String = String(id)
	if key.begins_with("phrase:"):
		_try_phrase(npc, StringName(key.trim_prefix("phrase:")))
		return
	if key.begins_with("items:"):
		_ask_items(npc, int(key.trim_prefix("items:")))
		return
	if key.begins_with("item:"):
		_use_item(npc, int(key.trim_prefix("item:")))
		return
	match id:
		&"fight":
			_start_fight(npc)
		&"social":
			_ask_phrases(npc)
		&"item":
			_ask_items(npc)
		&"back":
			_ask_standoff(npc)
		&"leave":
			_run_away(npc)
		_:
			dialogue_box.close()

# --- TAKEDA'S ENDINGS ------------------------------------------------------
## One answer from Takeda's BLADE talk. Esc (LEAVE) backs out and leaves the
## mission open, so a talk can happen later. A real ending is applied once, then
## its lines play and the talk closes on its own. The duel queues the boss fight
## and its intro lines run before the battle starts.
func _on_takeda_choice(id: StringName) -> void:
	var npc: CharacterBody2D = _takeda
	if npc == null:
		dialogue_box.close()
		return
	# The answers are done with, whatever comes next: Esc closes the talk and
	# leaves the mission open; an ending plays its lines and closes on its own.
	_quest_state = -1
	if id == &"leave":
		dialogue_box.close()
		return
	var ending: Dictionary = SAMURAI_QUEST.choose_ending(String(id))
	if ending.is_empty():
		dialogue_box.close()
		return
	if bool(ending.get("battle", false)):
		queued_battle = TAKEDA_BOSS_STATS
	_say(npc, ending["lines"])

# --- FIGHT ------------------------------------------------------------------
func _start_fight(npc) -> void:
	if not Game.can_fight_enemy(npc.opponent_name()):
		dialogue_box.close()
		return
	# Queued before the box closes: closing is what starts the battle.
	queued_battle = npc.battle_opponent_data
	dialogue_box.close()

# --- SOCIAL SKILLS ----------------------------------------------------------
## The standoff phrases the hero knows, plus a way back, in the fixed-height
## scrolling list, with the standing note above it.
func _ask_phrases(npc) -> void:
	_menu = &"phrases"
	# The odds are counted with the same rule the roll uses, from the same level,
	# Charisma and goodwill, so the number on the answer is the number the die
	# will be judged by. A tabletop check shows its target; this one shows the
	# chance of passing it.
	var npc_name: String = npc.opponent_name()
	var level: int = int(Game.player_stats.get("level", 1))
	var charisma: int = int(Stats.attribute(&"charisma"))
	var bonus: int = phrase_bonus(npc)
	var options: Array[Dictionary] = []
	# Only the standoff phrases: a request phrase (BEG FOR IT) belongs to a
	# conversation where the NPC holds something the hero wants, not to an enemy
	# with empty pockets.
	for phrase in PHRASES.standoff():
		var odds: int = roundi(SOCIAL.chance(int(phrase["dc"]), level, charisma, bonus) * 100.0)
		options.append({
			"id": StringName("phrase:" + String(phrase["id"])),
			"label": "%s\n%d%% CHANCE" % [String(phrase["label"]), odds],
		})
	options.append({"id": &"back", "label": "BACK"})
	# Where he stands, said with the list: the odds have moved by it, so the player
	# sees why before he picks. The name is left out, because the line below names
	# him and a long name would run under the answers.
	dialogue_box.ask(options, "%s (ROLL %+d)" % [Relations.tier(npc_name), bonus], true)

## Say a phrase and let the die decide. A success ends the standoff and the
## enemy stands down for the day; a failure hands him the fight. `forced_roll`
## is for the probe: 0 rolls the die the way the game does.
func _try_phrase(npc, phrase_id: StringName, forced_roll: int = 0) -> void:
	var phrase: Dictionary = PHRASES.by_id(phrase_id)
	if phrase.is_empty():
		_ask_phrases(npc)
		return
	var npc_name: String = npc.opponent_name()
	var level: int = int(Game.player_stats.get("level", 1))
	var charisma: int = int(Stats.attribute(&"charisma"))
	var roll: int = forced_roll if forced_roll > 0 else randi_range(1, SOCIAL.DIE)
	var result: int = SOCIAL.judge(
		roll, int(phrase["dc"]), level, charisma, phrase_bonus(npc))
	# A water balloon is good for one phrase roll, pass or fail.
	_phrase_bonus = 0

	# A hero who has grown talks his way out of more than a hero who has not:
	# the goodwill a phrase earns grows with the level, a point every three.
	var goodwill: int = int(phrase["goodwill"]) + level / 3
	var delta: int = 0
	var reply: String = ""
	match result:
		SOCIAL.Result.GREAT:
			delta = goodwill + 1
			reply = String(phrase["reply_great"])
		SOCIAL.Result.GOOD:
			delta = goodwill
			reply = String(phrase["reply_good"])
		_:
			delta = -int(phrase["penalty"])
			reply = String(phrase["reply_bad"])
	Relations.adjust(npc_name, delta)

	# The relationship is part of the outcome, so it is said in the same exchange:
	# the band he now stands in and what the phrase moved. A line with no speaker
	# side shows no name, which is how a note from the game reads next to speech.
	var lines: Array = [
		{"side": "left", "text": String(phrase["line"])},
		{"side": "right", "text": reply},
		{"side": "system", "text": "%s: %s (%+d)" % [
			npc.npc_name.to_upper(), Relations.tier(npc_name), delta]},
	]
	if result != SOCIAL.Result.BAD:
		# Talked down: he lets the hero go, and the mark keeps him off the
		# street for the day, the same rest a lost fight gives him.
		Game.mark_enemy_beaten(npc_name)
	else:
		# Taken the wrong way: the fight is on, and the reply is the last word
		# before it starts.
		queued_battle = npc.battle_opponent_data
	_say(npc, lines)

# --- USE ITEM ---------------------------------------------------------------
## The bag's usable items and the two standoff items, two to a page, plus a way
## back. An empty bag says so and returns to the menu rather than opening an
## empty list.
##
## PAGES, NOT A CUT: the answer band holds three rows, so a bag with more than
## two usable items would lose the rest. MORE walks the pages, the last page's
## third row is BACK, and Esc is BACK on every page.
func _ask_items(npc, page: int = 0) -> void:
	_menu = &"items"
	var entries: Array[InventoryEntry] = Inventory.standoff_entries()
	if entries.is_empty():
		_say(npc, [{"side": "left", "text": "You have nothing useful in the bag."}], true)
		return
	var pages: int = ceili(float(entries.size()) / float(ITEMS_PER_PAGE))
	var current: int = clampi(page, 0, pages - 1)
	var first: int = current * ITEMS_PER_PAGE
	var options: Array[Dictionary] = []
	for index in range(first, mini(first + ITEMS_PER_PAGE, entries.size())):
		var entry: InventoryEntry = entries[index]
		var label: String = String(entry.item.display_name).to_upper()
		if entry.quantity > 1:
			label += " x%d" % entry.quantity
		options.append({"id": StringName("item:%d" % entry.uid), "label": label, "wide": true})
	# The third row walks on while there are pages left, and is the way back on
	# the last one. Esc is BACK on every page as well.
	if current + 1 < pages:
		options.append({
			"id": StringName("items:%d" % (current + 1)),
			"label": "MORE %d/%d" % [current + 1, pages],
			"wide": true,
		})
	else:
		options.append({"id": &"back", "label": "BACK", "wide": true})
	dialogue_box.ask(options)

## Spend an item on the standoff. The bag does the work (Inventory.use_entry) for
## an ordinary item, so it behaves here exactly as it does in a fight and leaves
## the same line behind. A standoff item (scripts/social/standoff_items.gd) is
## spent here: the water balloon arms a bonus for the next phrase roll and comes
## back to the menu, while the smoke bomb ends the standoff on its last line with
## no fight queued and no mark written.
func _use_item(npc, uid: int) -> void:
	var entry: InventoryEntry = Inventory.entry_by_uid(uid)
	if entry == null:
		_ask_items(npc)
		return
	var item: ItemData = entry.item
	var ends: bool = STANDOFF_ITEMS.ends_standoff(item)
	var bonus: int = STANDOFF_ITEMS.phrase_bonus(item)
	if ends or bonus > 0:
		Inventory.remove_item(item.id, 1)
		if not ends:
			_phrase_bonus = bonus
		_say(npc, [{"side": "left", "text": STANDOFF_ITEMS.line(item)}], not ends)
		return
	Inventory.use_entry(entry)
	_say(npc, [{"side": "left", "text": Inventory.last_message}], true)

# --- LEAVE ------------------------------------------------------------------
## Close the box and step away from him, so leaving reads as leaving.
func _run_away(npc) -> void:
	dialogue_box.close()
	var away: Vector2 = player.global_position - npc.global_position
	if away.length() < 1.0:
		away = Vector2.DOWN
	player.start_move(away.normalized())

## One line in the same box, then the standoff menu again when the exchange goes
## on. A phrase that ends the standoff passes no menu: its last line closes it.
func _say(npc, lines: Array, back_to_menu: bool = false) -> void:
	var conversation := {"participants": _participants(npc), "lines": lines}
	if back_to_menu:
		_menu = &"standoff"
		conversation["choices"] = _enemy_options(Game.can_fight_enemy(npc.opponent_name()))
	dialogue_box.start_conversation(conversation)

func _on_dialogue_finished():
	_talking = null
	# Takeda's talk is over. A NEW talk starts the mission and a reminder changes
	# nothing; a BLADE talk closed without an answer hands nothing over, so only
	# the ask is finished here. Cleared first so nothing runs twice.
	if _quest_state >= 0:
		if _quest_state != SAMURAI_QUEST.State.BLADE:
			SAMURAI_QUEST.finish(_quest_state)
		_quest_state = -1
	if queued_battle.is_empty():
		return
	var opponent_data = queued_battle
	queued_battle = {}
	transition_to_battle(opponent_data)

func transition_to_battle(opponent_data):
	Game.start_battle(opponent_data)

# --- The city, through the road on the south-east edge -----------------------
# The painted road leaves the map at y 752..795 (2.5x -> 1880..1988 world) and
# the last step the player can take sits on the map's right edge. 21 px wide
# because Rect2.has_point() stops short of its far edge, and x = 2980 is on it.
# The height covers the whole open mouth at the right edge: the grass above and
# below the road too (y 1708..2111, from the tree line above to the tree line
# below). Before, the band was y 1880..2000 only, so walking out on the grass
# beside the road wedged on the invisible map edge.
const CITY_ROAD_EXIT := Rect2(2980, 1708, 21, 403)
const CITY_ENTRY_MAP := Vector2(24, 340)

# --- The MART, building 2 on the north row ----------------------------------
# The doorway, in the art's own pixels: the shopfront's threshold is on y 243
# and its opening spans x 472..509, so the patch he steps into reaches from the
# sill down to y 260. Below that is the pavement he walks along.
const MART_DOORSTEP := Rect2(472, 243, 37, 17)

func _enter_mart() -> void:
	set_process(false)
	get_tree().change_scene_to_file("res://scenes/mart.tscn")

# --- Theodore's house, building 11 on the south edge ------------------------
# The doorway: the painted door spans x 782..797 with its threshold on y 595, so
# the patch reaches from the sill to y 608. The step back out onto the town
# (TOWN_DOORSTEP in the house's own script) sits below it.
const THEODORE_DOORSTEP := Rect2(779, 594, 26, 14)

## FOUR SUNDAYS UNPAID SEAL THE DOOR. The lock is asked of Bills here, so the
## house needs no scene change of its own, and a payment opens the door again
## on the next step: the seal is a number in the account, not a broken scene.
func _enter_theodore_house() -> void:
	if Bills.is_foreclosed():
		if not _sealed_notice:
			_sealed_notice = true
			show_area_name("SEALED BY THE BILL COMPANY")
		return
	set_process(false)
	get_tree().change_scene_to_file("res://scenes/theodore_house.tscn")
