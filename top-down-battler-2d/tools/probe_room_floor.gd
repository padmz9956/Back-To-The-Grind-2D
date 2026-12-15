extends Node

## Reports whether a floor point in each room of Theodore's house and of the
## office is free and reachable from the entrance, in the map's own pixels. Used
## to check that closing the mask over the furniture did not shut a room off.
## Each point must be open floor: a point on a chair or a desk only says that the
## furniture is solid, which the mask tools already print.
##
## Run like the other tools: copied to tools_probe.gd, loaded as the SysProbe
## autoload, read with `grep PROBE`.

const GRID := preload("res://tools/walk_grid.gd")

const ROOMS := [
	{"scene": "res://scenes/theodore_house.tscn", "points": {
		"hall": Vector2(200, 250), "bedroom": Vector2(60, 150), "study": Vector2(175, 178),
		"bathroom": Vector2(300, 170), "living room": Vector2(125, 300),
		"hall by kitchen": Vector2(270, 320), "kitchen": Vector2(340, 272), "kitchen door": Vector2(320, 290),
		"dining, left of the table": Vector2(260, 320), "doorway to the street": Vector2(160, 345),
	}},
	{"scene": "res://scenes/office.tscn", "points": {
		"lobby": Vector2(480, 690), "reception": Vector2(500, 600),
		"main floor": Vector2(640, 470), "meeting room floor": Vector2(430, 195),
		"kitchen floor": Vector2(150, 470), "office kitchen east": Vector2(260, 470),
	}},
]

func _ready() -> void:
	await get_tree().process_frame
	for room in ROOMS:
		await _check(room)
	get_tree().quit()

func _check(room: Dictionary) -> void:
	if (room["points"] as Dictionary).is_empty():
		return
	get_tree().change_scene_to_file(room["scene"])
	await get_tree().process_frame
	await get_tree().process_frame
	var scene: Node = get_tree().current_scene
	var map: Sprite2D = scene.get_node("Map")
	var walls: Node = scene.get_node("Walls")
	var player: Node2D = scene.get_node("Player")
	var world: Vector2 = (map.texture.get_size() as Vector2) * map.scale
	var g: Dictionary = GRID.grid(world, walls)
	var seen: PackedByteArray = GRID.flood(g, player.global_position)
	for name: String in room["points"]:
		var spot: Vector2 = (room["points"][name] as Vector2) * map.scale
		var cell: Vector2i = GRID.cell_of(spot, g)
		var free: bool = GRID.free_at(g, cell.x, cell.y)
		var reach: bool = free and seen[cell.y * g.cols + cell.x] == 1
		print("PROBE %s %-28s free %s reachable %s" % [scene.name, name, free, reach])
