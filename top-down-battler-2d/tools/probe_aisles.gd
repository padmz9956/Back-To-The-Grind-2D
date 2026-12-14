extends Node

## Play-tests the mart, Theodore's house and the office in the running game.
##
## For each room it prints whether the floor is open and reachable from the
## entrance, walks the hero at a piece of furniture in that room, and saves a
## picture when he stops. The picture shows the aisle and the hero held out of
## the furniture.
##
## Each entry: the picture's name, the floor point to stand on, the furniture
## rectangle as the mask tools paint it (in the art's own pixels), and the key
## that walks at it.
##
## HOW TO RUN: copy to tools_probe.gd as the SysProbe autoload, as the other
## probes say.

const GRID := preload("res://tools/walk_grid.gd")
const SHOT_DIR := "/workspace/chats/d51f7dc8157b364d2a6a4c34/snapshots"
const PUSH_FRAMES := 160

## The hero is drawn taller than he is wide, so a still picture alone leaves it
## open whether he stands on a desk or in the aisle below it. The pictures carry a
## magenta box on the furniture and a green cross on his feet.
class Marks extends Node2D:
	var box := Rect2()
	var feet := Vector2()

	func _draw() -> void:
		draw_rect(box, Color(1.0, 0.1, 1.0), false, 2.0)
		draw_line(feet + Vector2(-7, 0), feet + Vector2(7, 0), Color(0.1, 1.0, 0.2), 2.0)
		draw_line(feet + Vector2(0, -7), feet + Vector2(0, 7), Color(0.1, 1.0, 0.2), 2.0)

const MAPS := [
	{"scene": "res://scenes/mart.tscn", "tests": [
		{"name": "mart_aisle_west", "room": Vector2(170, 150), "rect": Rect2(190, 110, 152, 72), "key": "right"},
		{"name": "mart_aisle_east", "room": Vector2(360, 150), "rect": Rect2(190, 110, 152, 72), "key": "left"},
		{"name": "mart_counter", "room": Vector2(250, 285), "rect": Rect2(190, 186, 153, 72), "key": "up"},
	]},
	{"scene": "res://scenes/theodore_house.tscn", "tests": [
		{"name": "house_bedroom_bed", "room": Vector2(60, 150), "rect": Rect2(2, 58, 70, 64), "key": "up"},
		{"name": "house_living_room_sofa", "room": Vector2(125, 320), "rect": Rect2(0, 250, 48, 90), "key": "left"},
		{"name": "house_kitchen_counter", "room": Vector2(340, 272), "rect": Rect2(262, 210, 150, 46), "key": "up"},
	]},
	{"scene": "res://scenes/office.tscn", "tests": [
		{"name": "office_main_floor_desks", "room": Vector2(640, 460), "rect": Rect2(595, 330, 90, 95), "key": "up"},
		{"name": "office_kitchen_table", "room": Vector2(150, 470), "rect": Rect2(115, 514, 80, 46), "key": "down"},
		{"name": "office_lobby_reception", "room": Vector2(480, 690), "rect": Rect2(440, 505, 120, 55), "key": "up"},
	]},
]

func _ready() -> void:
	await get_tree().process_frame
	for map: Dictionary in MAPS:
		await _test_map(map)
	get_tree().quit()

func _test_map(map: Dictionary) -> void:
	get_tree().change_scene_to_file(map["scene"])
	await get_tree().process_frame
	await get_tree().process_frame
	var scene: Node = get_tree().current_scene
	var sprite: Sprite2D = scene.get_node("Map")
	var walls: Node = scene.get_node("Walls")
	var player: Node2D = scene.get_node("Player")
	var world: Vector2 = (sprite.texture.get_size() as Vector2) * sprite.scale
	var g: Dictionary = GRID.grid(world, walls)
	var marks := Marks.new()
	marks.z_index = 100
	scene.add_child(marks)
	# Flooded from the door, before any teleport: a room counts as reachable only
	# if the walk from the entrance arrives there.
	var seen: PackedByteArray = GRID.flood(g, player.global_position)
	print("PROBE %s" % scene.name)
	for test: Dictionary in map["tests"]:
		var room: Vector2 = test["room"] * sprite.scale
		var cell: Vector2i = GRID.cell_of(room, g)
		var free: bool = GRID.free_at(g, cell.x, cell.y)
		var reach: bool = free and seen[cell.y * g.cols + cell.x] == 1
		print("PROBE   %-26s floor free %s, reachable from the door %s" % [
			test["name"], free, reach])
		player.global_position = room
		await get_tree().process_frame
		Input.action_press(StringName(test["key"]))
		for _frame in PUSH_FRAMES:
			await get_tree().process_frame
		Input.action_release(StringName(test["key"]))
		await get_tree().process_frame
		var stood: Vector2 = player.global_position / sprite.scale
		var box: Rect2 = test["rect"]
		var inside: bool = box.has_point(stood)
		# How far short of the furniture he stopped, along the way he walked: the
		# edge he walked at is the one facing his start point.
		var gap: float = 0.0
		match test["key"]:
			"up": gap = stood.y - box.end.y
			"down": gap = box.position.y - stood.y
			"left": gap = stood.x - box.end.x
			_: gap = box.position.x - stood.x
		print("PROBE   %-26s stopped at %s, %s the furniture, %d px short %s" % [
			test["name"], stood, "INSIDE" if inside else "clear of", int(gap),
			"*** FAIL ***" if inside or gap < 0.0 else ""])
		marks.box = Rect2(box.position * sprite.scale, box.size * sprite.scale)
		marks.feet = player.global_position
		marks.queue_redraw()
		await _shoot(test["name"], 2)

func _shoot(shot_name: String, settle: int) -> void:
	for _i in settle:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [SHOT_DIR, shot_name])
