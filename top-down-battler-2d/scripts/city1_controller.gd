# Inherited by path so this file parses without the global class cache (see
# overworld_controller.gd).
extends "res://scripts/map_scene.gd"

const BOSS_ARC := preload("res://scripts/world/boss_arc.gd")
const SAMURAI_QUEST := preload("res://scripts/world/samurai_quest.gd")

@onready var dialogue_box = $DialogueBox

# --- The Auditor, the boss arc's mini boss ----------------------------------
const AUDITOR_BODY := preload("res://assets/sprites/auditor_overworld.png")
const AUDITOR_PORTRAIT := preload("res://assets/sprites/auditor_portrait.png")
const AUDITOR_LOOK := {"body": AUDITOR_BODY, "portrait": AUDITOR_PORTRAIT}

# The Auditor's mini boss fight: level 3, 90 HP, Punch and Kick, no way out
# (no_flee). His win writes `boss_step_auditor` through `win_flag`, which is
# the arc's third step; that makes the Boss show up at the town plaza.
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

# The Auditor waits on the pavement outside the office door, in map pixels,
# clear of the doorway so stepping out of the office does not land on him.
const AUDITOR_SPAWN_MAP := Vector2(930, 310)

# Arrive on the road that comes in from the town's south-east corner. Only used
# when this scene is opened on its own: normal arrivals take the town's point.
const ENTRY_MAP := Vector2(24, 340)

# Walking back over the west end of that road returns to the town. 21 px wide
# because the last step lands exactly on x = 20 and Rect2.has_point() stops
# short of its far edge. The height covers the whole open mouth of the road
# (y 738..1026: top pavement, both lanes and bottom pavement). Before, the band
# was y 800..900 only, so a hero who walked out on the pavement wedged on the
# invisible map edge.
const TOWN_ROAD_EXIT := Rect2(0, 738, 21, 288)

# One 40 px step in from the town's edge, so arriving does not re-trigger the exit.
const TOWN_RETURN_POINT := Vector2(2940, 1930)

# --- Night lights -----------------------------------------------------------
# The lamp posts, stoplights and lit signs the art already draws, in the painting's
# own pixels. Street lamps and signals burn until dawn; the signs belong to shops,
# so they go out when the shops shut and the town changes face at eleven.
# Each point is the middle of the lamp's own glazed panel, so the pool of light
# sits on the lamp and not beside it.
const STREET_LAMPS: Array[Vector2] = [
	Vector2(93, 239),    # the west end of the road, by the trees
	Vector2(325, 229),   # the garage forecourt
	Vector2(505, 239),   # the north road, east side, where it meets the main road
	Vector2(273, 614),   # the west street, south end
	Vector2(953, 335),   # the cafe car park
	Vector2(1114, 376),  # the far end of the office car park
	Vector2(857, 241),   # the office entrance, both sides of the door
	Vector2(1040, 243),
]

# The three pairs of lamps that face each other across a road, one pair per road.
const PAIRED_LAMPS: Array[Vector2] = [
	Vector2(451, 49), Vector2(503, 49),     # the north road, at the top of the map
	Vector2(268, 446), Vector2(325, 443),   # the west street
	Vector2(672, 602), Vector2(723, 614),   # the south street, by the corner shop
]

# The two stoplights the art draws at the junctions.
const STOPLIGHTS: Array[Vector2] = [
	Vector2(459, 245),   # the north road at the main road
	Vector2(322, 620),   # the west street at the south road
]

# The four short ornamental lamps round the fountain. A street lamp's pool would
# run into its neighbour's and the four would read as one bright blob over the
# plaza, so they get a smaller pool of their own.
const ORNAMENT_LAMPS: Array[Vector2] = [
	Vector2(465, 497),
	Vector2(532, 497),
	Vector2(456, 614),
	Vector2(537, 614),
]

const SHOP_SIGNS: Array[Vector2] = [
	Vector2(832, 412),    # CAFE
	Vector2(390, 415),    # DINER
	Vector2(715, 150),    # the CASINO marquee
	Vector2(820, 592),    # the corner shop
	Vector2(957, 595),    # the blue-fronted shop next to it
	Vector2(195, 170),    # the forecourt canopy over the pumps
]

## A sign throws a smaller pool than a street lamp. 72 world px is enough for a
## shopfront's glow and keeps the DINER's pool clear of the west street lamp's.
const SIGN_RADIUS: float = 72.0
## A lamp in a pair across a road throws a smaller pool than a lone one: 80 world
## px is 32 art px, so the road between the two keeps a dip in the light instead
## of one flat wash.
const PAIRED_RADIUS: float = 80.0
## A short ornamental lamp throws a smaller pool than a street lamp: 70 world px is
## 28 art px, so the two fountain lamps 67 art px apart keep 11 art px of dark
## between their rims.
const ORNAMENT_RADIUS: float = 70.0
## A signal's lens is small and red, so its pool is small and red too: 55 world px
## makes a lit signal beside the street lamp's warm pool, not a red smear over the
## junction.
const STOPLIGHT_RADIUS: float = 55.0
const STOPLIGHT_COLOR := Color(1.0, 0.45, 0.32)

var _office_marker: Node2D = null
var _blade_marker: Node2D = null
# Battle to start once the current conversation finishes.
var queued_battle: Dictionary = {}
# The Auditor, while his mini boss step is open. Null once he is beaten.
var _auditor: CharacterBody2D = null

func _ready():
	Game.set_location("city1")
	show_area_name("The City")
	dialogue_box.dialogue_finished.connect(_on_dialogue_finished)
	_enter_map(_map_to_world(ENTRY_MAP))
	_place_night_lights()
	# The Auditor waits here only while his step is open: REPLY ALL and
	# THE SHREDDER are done and he is not beaten yet. His win writes the step
	# flag, the arc moves to READY, and the Boss shows up at the town plaza.
	if BOSS_ARC.auditor_open():
		_auditor = spawn_npc(_map_to_world(AUDITOR_SPAWN_MAP), BOSS_ARC.AUDITOR_NAME,
				BOSS_ARC.auditor_lines(), AUDITOR_LOOK)
	var office_door: Rect2 = DOORS.find_key("res://scenes/office.tscn")
	_office_marker = add_mission_marker(
			_map_rect_to_world(office_door).get_center() + Vector2(0.0, -64.0))
	var pickup := $FamilyBlade as Node2D
	_blade_marker = add_mission_marker(pickup.position + Vector2(0.0, -34.0))
	_sync_mission_marks()

## The office door carries the badge while THE SHREDDER is open; the blade
## pickup carries it while Takeda is waiting for it to be found; the Auditor
## carries it while his step is the open one.
func _sync_mission_marks() -> void:
	var boss_target: StringName = BOSS_ARC.objective_target()
	if _auditor != null:
		_auditor.set_mission_mark(boss_target == BOSS_ARC.TARGET_AUDITOR)
	_office_marker.set_active(boss_target == BOSS_ARC.TARGET_SHREDDER)
	_blade_marker.set_active(SAMURAI_QUEST.objective_target() == SAMURAI_QUEST.TARGET_BLADE)

func handle_interaction():
	for npc in npcs:
		if npc.on_interact(player.global_position, player.get_facing_direction()):
			_talk_auditor(npc)
			return

## The Auditor's talk: his lines play, then the mini boss fight follows. He
## only stands here while his step is open, and his win writes the step flag.
func _talk_auditor(npc) -> void:
	queued_battle = AUDITOR_STATS
	dialogue_box.start_conversation({"participants": _participants(npc), "lines": BOSS_ARC.auditor_lines()})

func _on_dialogue_finished():
	if queued_battle.is_empty():
		return
	var opponent_data: Dictionary = queued_battle
	queued_battle = {}
	Game.start_battle(opponent_data)

func _place_night_lights() -> void:
	for point in STREET_LAMPS:
		add_light(point, LIGHT_RADIUS, DAWN_HOUR)
	for point in PAIRED_LAMPS:
		add_light(point, PAIRED_RADIUS, DAWN_HOUR)
	for point in ORNAMENT_LAMPS:
		add_light(point, ORNAMENT_RADIUS, DAWN_HOUR)
	for point in STOPLIGHTS:
		add_light(point, STOPLIGHT_RADIUS, DAWN_HOUR).color = STOPLIGHT_COLOR
	for point in SHOP_SIGNS:
		add_light(point, SIGN_RADIUS, CLOSING_HOUR)

# --- The casino and the office, buildings 2 and 3 on the north row ----------
# Each doorway and the scene behind it, in the painting's own pixels like every
# spawn here. A doorway is the patch he steps into, from the sill out onto the
# rug or the pavement, and it opens on the step: no key press. The casino's red
# carpet is walkable (tools/city_mask_fix.py), so his step carries him up to the
# doors. A third building on the row is one more line.
const DOORS := {
	Rect2(731, 256, 38, 24): "res://scenes/casino.tscn",
	Rect2(965, 282, 40, 12): "res://scenes/office.tscn",
}

func _process(_delta):
	_sync_mission_marks()
	# Conversation owns the input while it is open.
	if dialogue_box.is_displaying:
		return
	player.handle_input()

	for door in DOORS:
		if _map_rect_to_world(door).has_point(player.global_position):
			_enter(DOORS[door])
			return

	if Input.is_action_just_pressed("interact"):
		handle_interaction()

	if TOWN_ROAD_EXIT.has_point(player.global_position):
		set_process(false)
		Game.entry_point = TOWN_RETURN_POINT
		Game.set_location("overworld")
		get_tree().change_scene_to_file("res://scenes/overworld.tscn")

## Walk in through a painted door. No spot is handed to the interior: it spawns
## the hero inside its own doors, which is where a caller expects him.
func _enter(scene_path: String) -> void:
	set_process(false)
	Game.entry_point = Vector2.INF
	get_tree().change_scene_to_file(scene_path)
