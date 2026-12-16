extends Node

## Finds where the hero can stand at the bed in Theodore's House: free of the
## mask, and reachable from the front door's entry point. Prints the best few
## spots in the art's own pixels, which is what the house script states.

const GRID := preload("res://tools/walk_grid.gd")

## The bed's solid box, in the art's own pixels: the bed entry in FURNITURE of
## tools/house_mask.py.
const BED_ART := Rect2(4, 56, 48, 75)

func _ready() -> void:
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://scenes/theodore_house.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	var scene: Node = get_tree().current_scene
	var walls: Node = scene.walls
	var world: Vector2 = scene.map_sprite.texture.get_size() * scene.map_sprite.scale
	var grid: Dictionary = GRID.grid(world, walls)
	var seen: PackedByteArray = GRID.flood(grid, scene.player.global_position)
	var scale: Vector2 = scene.map_sprite.scale
	print("PROBE bed: map %s, scale %s, entry %s" % [world, scale, scene.player.global_position])

	# The three spots a stride below the bed, which is where the hero should stand.
	for probe_art in [Vector2(36, 145), Vector2(36, 150), Vector2(36, 155), Vector2(36, 160)]:
		var point: Vector2 = probe_art * scale
		var cell: Vector2i = GRID.cell_of(point, grid)
		print("PROBE bed: art %s free %s reachable %s" % [str(probe_art),
			str(GRID.free_at(grid, cell.x, cell.y)),
			str(GRID.free_at(grid, cell.x, cell.y) and seen[cell.y * grid.cols + cell.x] == 1)])

	var foot: Vector2 = Vector2(BED_ART.get_center().x, BED_ART.end.y)
	var found: Array = []
	for art_y in range(int(BED_ART.end.y), int(BED_ART.end.y) + 40, 2):
		for art_x in range(int(BED_ART.position.x), int(BED_ART.end.x), 2):
			var point: Vector2 = Vector2(art_x, art_y) * scale
			var cell: Vector2i = GRID.cell_of(point, grid)
			if not GRID.free_at(grid, cell.x, cell.y) or seen[cell.y * grid.cols + cell.x] != 1:
				continue
			found.append([point.distance_to(foot * scale), Vector2(art_x, art_y)])
	found.sort_custom(func(a, b): return a[0] < b[0])
	for i in mini(found.size(), 6):
		print("PROBE bed: art %s free and reachable, %.1f px from the bed's foot in the art" % [
			str(found[i][1]), found[i][0] / scale.x])
	print("PROBE bed: %d reachable spots under the bed" % found.size())
	get_tree().quit()
