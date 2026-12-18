class_name MapScene
extends Node2D

## Shared plumbing for the painted map areas. Every area puts its art in a
## Sprite2D called Map drawn at 2.5x, and the hero in Player, so the camera, the
## map-to-world scale and the walk-in spawn are written once instead of per area.

# Loaded by path rather than relying on `class_name MapCollision`, for the same
# reason the controllers inherit by path: nothing here should need the .godot
# global class cache to parse.
const MAP_COLLISION := preload("res://scripts/map_collision.gd")
const LIGHT_SCRIPT := preload("res://scripts/world/light_source.gd")
const LEVEL_TITLE := preload("res://scripts/ui/level_title.gd")
const MISSION_MARKER := preload("res://scripts/world/mission_marker.gd")
const NPC_SCENE := preload("res://scenes/npc.tscn")

## How wide a street lamp's pool of light is in world pixels, and the two hours
## the maps say their lights go out at: street lamps at dawn, the ones that
## belong to a shop or a public clock when the town shuts. How bright a lamp
## burns and what colour its glow is come from LightSource itself.
const LIGHT_RADIUS: float = 110.0
const DAWN_HOUR: int = 6
const CLOSING_HOUR: int = 23

@onready var player: CharacterBody2D = $Player
@onready var map_sprite: Sprite2D = $Map
@onready var walls: MAP_COLLISION = get_node_or_null("Walls")

## Everyone this area spawned, in the order they were made.
var npcs: Array[CharacterBody2D] = []

## The area name banner. Made on the first show rather than in _ready: every
## controller overrides _ready, so a base _ready here would not run for them.
var _level_title = null

func _physics_process(_delta):
	# A save writes Game.player_position, so it has to follow the hero around
	# rather than only being set when a scene starts.
	Game.player_position = player.global_position

func _map_to_world(map_pos: Vector2) -> Vector2:
	return map_pos * map_sprite.scale

## The world y of one row of the art. An area's way out is a row in the painting
## (the front edge of its floor), so each area states that row and this turns it
## into the world height his feet are compared against.
func _map_row_y(map_y: float) -> float:
	return map_y * map_sprite.scale.y

## A patch of the art — a doorstep, say — in world pixels, the way
## `_map_to_world` turns one point over. Every door is stated in the art's own
## pixels, so redrawing the map at another scale moves the door with it.
func _map_rect_to_world(map_rect: Rect2) -> Rect2:
	return Rect2(map_rect.position * map_sprite.scale, map_rect.size * map_sprite.scale)

## Hand the hero over to the city, stood on `doorstep` in the city's world
## pixels. Every way into the city ends here: the road out of the town, and the
## front edge of an interior, which has no door of its own to walk out of.
##
## Stops _process before the deferred scene change, so the way out is taken once
## and not again while the city loads.
func _go_to_city(doorstep: Vector2) -> void:
	set_process(false)
	Game.entry_point = doorstep
	Game.set_location("city1")
	get_tree().change_scene_to_file("res://scenes/city1.tscn")

## Show the area's name at the top of the screen for a few seconds. Every area
## calls this in _ready with its own name, so a new interior names itself in one
## line. Reopening an area after a won fight stays quiet: the hero never left,
## and Game sets skip_area_banner for that one load.
func show_area_name(area_name: String) -> void:
	if Game.skip_area_banner:
		Game.skip_area_banner = false
		return
	if _level_title == null:
		_level_title = LEVEL_TITLE.new()
		_level_title.name = "LevelTitle"
		add_child(_level_title)
	_level_title.show_name(area_name)

## Put a lamp at a point in the art's own pixels, the way the controllers place
## spawns and doors: the map is drawn at 2.5x, so a light placed in map pixels
## lands on the lamp post in the painting whatever the draw scale becomes.
## It switches itself on and off with the clock (see LightSource).
##
## Only the two things a map varies per lamp are arguments; brightness, colour
## and the hour it comes on are LightSource's own defaults, so they are stated
## once. The node comes back for the odd lamp that wants its own hour or tint.
func add_light(map_pos: Vector2, radius: float, off_hour: int) -> PointLight2D:
	# Untyped, like the NPC spawns: the properties set here live on the script,
	# not on PointLight2D, and a typed local would refuse them at parse time.
	var light = LIGHT_SCRIPT.new()
	light.position = _map_to_world(map_pos)
	light.radius = radius
	light.off_hour = off_hour
	add_child(light)
	return light

## A character's name, art and stats travel together; the presence of an "enemy"
## block is also what makes them fight once the conversation ends. Without one
## (Takeda) the NPC only talks. Returns the NPC so a controller can keep him.
func spawn_npc(pos: Vector2, npc_title: String, conversation: Array, look: Dictionary) -> CharacterBody2D:
	# Untyped: the NPC's own properties live on its script, not on CharacterBody2D.
	var npc = NPC_SCENE.instantiate()
	npc.position = pos
	npc.npc_name = npc_title
	npc.conversation.assign(conversation)
	npc.sprite = look["body"]
	npc.portrait = look["portrait"]
	npc.battle_opponent_data = look.get("enemy", {}).duplicate(true)

	add_child(npc)
	npcs.append(npc)
	return npc

## The two faces in a talk box: the hero on the left and `npc` on the right.
## Portraits are whole chest-up art at its own size, so each side is handed
## over at 1x and lands on the same baseline.
func _participants(npc) -> Dictionary:
	# The face in the box follows the suit he wears, like the sprite in the world.
	return {
		"left": _participant(String(Game.player_stats.get("name", "Hero")),
				Inventory.hero_portrait()),
		"right": _participant(npc.npc_name, npc.portrait),
	}

func _participant(name: String, texture: Texture2D) -> Dictionary:
	return {"name": name, "texture": texture, "crop": texture.get_height(), "scale": 1.0}

## Float a mission badge in the world at `world_pos`. The badge owns its look
## and its menu hiding; the area only turns it on while its objective is open.
func add_mission_marker(world_pos: Vector2) -> Node2D:
	var marker = MISSION_MARKER.new()
	marker.name = "MissionMarker"
	marker.position = world_pos
	add_child(marker)
	return marker

## Lock the camera to the whole map and stand the player where the last area
## handed them over, falling back to `default_spawn` (world pixels) when this
## scene was opened on its own.
func _enter_map(default_spawn: Vector2) -> void:
	if map_sprite == null or map_sprite.texture == null:
		return

	# The art is painted at 30 px per grid cell and drawn at 2.5x, so a doorway
	# stands ~43 px against the 56 px hero: he reads slightly taller than a door,
	# and the map and the hero were scaled together so nothing needed redrawing.
	var world_size: Vector2 = map_sprite.texture.get_size() * map_sprite.scale

	var cam: Camera2D = player.get_node_or_null("Camera")
	if cam != null:
		cam.limit_left = 0
		cam.limit_top = 0
		cam.limit_right = int(world_size.x)
		cam.limit_bottom = int(world_size.y)
		cam.make_current()
	_apply_view_zoom()
	# The player can change the window size from the pause menu, so the zoom has
	# to follow it while the area is open, not only when it loads.
	if not Settings.changed.is_connected(_apply_view_zoom):
		Settings.changed.connect(_apply_view_zoom)

	# A hand-off from a save or another area is only used when it lands on this
	# map and out of the walls. Vector2.INF (nothing was handed over) fails both,
	# so that needs no separate check.
	var handed_off: Vector2 = Game.take_entry_point()
	player.global_position = handed_off if _can_stand_at(handed_off, world_size) else default_spawn

## Follow the window's stretch factor, so a bigger window shows more of the map
## at the same pixel size rather than the same picture enlarged, then come in by
## VIEW_CLOSE_IN so the view is not left sitting far away. Settings decides the
## window factor; this applies it.
func _apply_view_zoom() -> void:
	var cam: Camera2D = player.get_node_or_null("Camera")
	if cam == null:
		return
	cam.zoom = Vector2.ONE * Settings.camera_zoom()

## True when `point` is inside the map and clear of collision. A save made
## before the map was redrawn can name a spot that has since been sealed, and
## standing the hero there would leave him stuck inside a wall. Asked of the
## mask's own boxes rather than the physics space, because this runs in _ready,
## before the physics server has picked up the walls built this frame.
func _can_stand_at(point: Vector2, world_size: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, world_size).has_point(point):
		return false
	# The whole foot box, not his centre: a spot with his feet in a kerb would
	# trap him, and the answer then is the area's own doorstep.
	return walls == null or not walls.is_foot_blocked(point)
