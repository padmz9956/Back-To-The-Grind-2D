extends CharacterBody2D

# A conversation is a list of turns, each owned by one side:
#   {"side": "left", "text": "\"Every day. You?\""}
# "left" is the player, "right" is this NPC.
@export var npc_name: String = "Person"
@export var conversation: Array[Dictionary] = []
@export var sprite: Texture2D
@export var portrait: Texture2D
# Empty means "talks only"; anything in here is fought once the conversation ends.
@export var battle_opponent_data: Dictionary = {}

# A beaten enemy is dimmed in the world, so the player can see before talking
# that no fight will start.
const BEATEN_TINT := Color(0.55, 0.55, 0.55)
## The quest badge floats this far above the feet, clear of the tallest head.
const MISSION_MARK_OFFSET := Vector2(0.0, -86.0)
const MISSION_MARKER := preload("res://scripts/world/mission_marker.gd")

@onready var _sprite: Sprite2D = $Sprite

var interaction_range: float = 48.0
var _mission_marker: Node2D = null

func _ready() -> void:
	_sprite.texture = sprite
	# A talk-only NPC never dims, so only an enemy needs the look and the clock.
	if battle_opponent_data.is_empty():
		return
	_refresh_beaten_look()
	# The mark is a clock minute, so the sprite comes back on its own when the 24
	# hours are over, without the area being reloaded.
	var clock: Node = get_node_or_null("/root/GameClock")
	if clock != null:
		clock.minute_changed.connect(_on_minute_changed)

func _on_minute_changed(_minute: int, _hour: int, _day: int) -> void:
	_refresh_beaten_look()

## The name the battle marks as beaten: the opponent's own name, which can
## differ from the name shown in the world.
func opponent_name() -> String:
	return String(battle_opponent_data.get("name", npc_name))

## Dim while the fight waits for the clock. The area builds this NPC after a win,
## so the mark is already in the flags when he appears.
func _refresh_beaten_look() -> void:
	_sprite.modulate = Color.WHITE if Game.can_fight_enemy(opponent_name()) else BEATEN_TINT

## Show or hide the quest badge over this NPC. The marker is made on first use,
## so an NPC with no mission carries no extra node.
func set_mission_mark(active: bool) -> void:
	if active and _mission_marker == null:
		_mission_marker = MISSION_MARKER.new()
		_mission_marker.name = "MissionMarker"
		_mission_marker.position = MISSION_MARK_OFFSET
		add_child(_mission_marker)
	if _mission_marker != null:
		_mission_marker.set_active(active)

func on_interact(player_position, _player_facing) -> bool:
	var distance = global_position.distance_to(player_position)
	if distance > interaction_range:
		return false
	return not conversation.is_empty()
