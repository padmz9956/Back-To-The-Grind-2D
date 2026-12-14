extends Node

## Saves the run to user://savegame.json.
##
## Two things go in the file: Game's own fields (stats, party, position,
## location, flags) under their own keys, and a `systems` block holding whatever
## every other system asked to save.
##
## ADDING SAVING TO A NEW SYSTEM — implement three methods on the autoload (or
## any node parented to the scene tree root):
##
##     func save_key() -> StringName: return &"my_system"
##     func save_data() -> Dictionary: return {"some": value}
##     func load_data(data: Dictionary) -> void: ...
##
## Nothing needs registering: save_game() collects every root child that has
## those three methods, and load_game() hands each one its own block back. A
## system that is missing from a save file simply keeps its defaults, and an old
## save (version 1, no `systems` block) still loads.

const SAVE_PATH := "user://savegame.json"
const SAVE_VERSION := 2

# Game is reached through the scene tree instead of the autoload global, so
# this script does not depend on another autoload being registered before it
# is compiled (the cause of "Identifier Game not declared in the current scope").
func _game():
	var node := get_node_or_null("/root/Game")
	if node == null:
		push_error("SaveSystem: the Game autoload is missing.")
	return node

func save_game():
	var game = _game()
	if game == null:
		return false
	var data = {
		"version": SAVE_VERSION,
		"player_stats": game.player_stats,
		"party": game.party,
		"position": {"x": game.player_position.x, "y": game.player_position.y},
		"location": game.current_location,
		"flags": game.flags,
		"systems": _collect_systems(),
	}

	var file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Could not open save file for writing (error %s)" % FileAccess.get_open_error())
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	print("Game saved!")
	return true

func load_game():
	if not FileAccess.file_exists(SAVE_PATH):
		return false

	var file = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_error("Could not open save file for reading (error %s)" % FileAccess.get_open_error())
		return false
	var json_str = file.get_as_text()
	file.close()

	var data = JSON.parse_string(json_str)
	if typeof(data) != TYPE_DICTIONARY:
		push_error("Save file is corrupt or unreadable.")
		return false

	var game = _game()
	if game == null:
		return false

	if data.has("player_stats"):
		game.player_stats = data["player_stats"]
	if data.has("party"):
		game.party = data["party"]
	# The saved party holds a copy of the saved hero, not the hero itself. Without
	# this the battle and the status page would read level 1 and full health while
	# the sheet applied a level, a point or a wound to player_stats.
	game.bind_hero_to_party()
	if data.has("position"):
		game.player_position = Vector2(data["position"]["x"], data["position"]["y"])
	if data.has("location"):
		game.current_location = data["location"]
	if data.has("flags"):
		game.flags = data["flags"]

	_apply_systems(data.get("systems", {}))

	print("Game loaded!")
	return true

func has_save():
	return FileAccess.file_exists(SAVE_PATH)

# --- The systems block --------------------------------------------------
## Every direct child of the tree root that opted in by implementing
## save_key()/save_data()/load_data(). That is the autoloads, which is where
## long-lived state lives.
func _collect_systems() -> Dictionary:
	var out: Dictionary = {}
	for node in _system_nodes():
		var key: String = String(node.save_key())
		if key.is_empty():
			continue
		var block: Variant = node.save_data()
		if block is Dictionary:
			out[key] = block
	return out

func _apply_systems(blocks: Variant) -> void:
	if blocks is not Dictionary:
		return
	var by_key: Dictionary = blocks
	for node in _system_nodes():
		var key: String = String(node.save_key())
		if not by_key.has(key):
			continue
		var block: Variant = by_key[key]
		if block is Dictionary:
			node.load_data(block)

func _system_nodes() -> Array[Node]:
	var nodes: Array[Node] = []
	for node in get_tree().root.get_children():
		if node == self:
			continue
		if node.has_method("save_key") and node.has_method("save_data") \
				and node.has_method("load_data"):
			nodes.append(node)
	return nodes
