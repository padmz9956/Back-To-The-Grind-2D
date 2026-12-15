extends Node

const OVERWORLD_SCENE = "res://scenes/overworld.tscn"
const BATTLE_SCENE = "res://scenes/battle.tscn"
const CITY1_SCENE = "res://scenes/city1.tscn"
const THEODORE_HOUSE_SCENE = "res://scenes/theodore_house.tscn"
const MART_SCENE = "res://scenes/mart.tscn"
const CASINO_SCENE = "res://scenes/casino.tscn"
const OFFICE_SCENE = "res://scenes/office.tscn"

# Every area a save can name. A save from an area this build no longer has (a
# room that was cut, say) resumes in the town rather than opening nothing.
const AREAS := {
	"overworld": OVERWORLD_SCENE,
	"city1": CITY1_SCENE,
	"theodore_house": THEODORE_HOUSE_SCENE,
	"mart": MART_SCENE,
	"casino": CASINO_SCENE,
	"office": OFFICE_SCENE,
}

func _game():
	return get_node_or_null("/root/Game")

func _ready():
	var game = _game()
	if game == null:
		push_error("SceneManager: the Game autoload is missing.")
		return
	game.battle_started.connect(_on_battle_started)
	game.battle_ended.connect(_on_battle_ended)
	game.battle_fled.connect(_on_battle_fled)

func _current_scene_path():
	var scene = get_tree().current_scene
	if scene == null:
		return ""
	return scene.scene_file_path

func _on_battle_started(_opponent_data):
	if _current_scene_path() == BATTLE_SCENE:
		return
	get_tree().change_scene_to_file(BATTLE_SCENE)

func _on_battle_ended(victory, _xp_gained):
	if _current_scene_path() != BATTLE_SCENE:
		return
	if victory:
		_leave_battle()
	# Defeat stays in the battle scene so it can show the Game Over panel.

## A run out of a fight: no win, no XP and no loot, but he is out of the battle
## scene and back in the area he picked the fight in. The enemy was never marked
## beaten, so he is still standing there and the hero can walk off.
func _on_battle_fled():
	if _current_scene_path() == BATTLE_SCENE:
		_leave_battle()

## Out of the battle scene and back into the area it was picked in. The battle
## scene never sets a location, so Game.current_location still names that area.
## The name banner stays quiet: he walked into the area already and never left it.
func _leave_battle() -> void:
	_game().skip_area_banner = true
	open_current_area()

## Open the area Game.current_location names, with the player put back on their
## own spot. Used by a loaded save and by the end of a fight. An area this build
## has no scene for falls back to the town, and drops the stored spot with it:
## the coordinates belong to the missing area's map, not to the town.
func open_current_area() -> void:
	var game = _game()
	if game == null:
		return
	var location: String = game.current_location
	if AREAS.has(location):
		game.entry_point = game.player_position
	else:
		push_warning("No scene for \"%s\"; opening the town." % location)
	get_tree().change_scene_to_file(AREAS.get(location, OVERWORLD_SCENE))
