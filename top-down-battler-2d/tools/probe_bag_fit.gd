extends Node

## Measures the bag screen at the game's 640x480 page: the panel, the board, the
## footer buttons and the side column. A layout that grew past the edge then
## shows as a number instead of a guess.
##
## Run like the other probes: copy this file over tools_probe.gd, add it as the
## SysProbe autoload, and run Godot headless.

const SCREEN := preload("res://scripts/ui/inventory_screen.gd")

var _failed: int = 0
var _screen: Control = null

func _ready() -> void:
	await get_tree().process_frame
	Game.reset_run()
	await get_tree().process_frame
	_screen = SCREEN.new()
	add_child(_screen)
	_screen.open()
	# Two frames: one to build, one for the containers to lay the rows out.
	await get_tree().process_frame
	await get_tree().process_frame
	_measure()
	print("PROBE bag fit: %d failed" % _failed)
	get_tree().quit()

func _ok(label: String, ok: bool) -> void:
	if not ok:
		_failed += 1
	print("PROBE bag fit: %-46s %s" % [label, "ok" if ok else "FAILED"])

func _measure() -> void:
	var page: Vector2 = get_viewport().get_visible_rect().size
	print("PROBE bag fit: page %s" % str(page))

	var panel: Control = _screen.find_child("Panel", true, false)
	var body: Control = _screen.find_child("Body", true, false)
	var footer: Control = _screen.find_child("Footer", true, false)
	var side: Control = _screen.find_child("Side", true, false)
	var grid: Control = _screen._grid
	print("PROBE bag fit: panel %s at %s, bottom %.0f, right %.0f" % [
		str(panel.size), str(panel.position), panel.position.y + panel.size.y,
		panel.position.x + panel.size.x])
	print("PROBE bag fit: body %s, grid %s, side %s, footer %s" % [
		str(body.size), str(grid.size), str(side.size), str(footer.size)])

	_ok("the panel starts on the page", panel.position.x >= 0.0 and panel.position.y >= 0.0)
	_ok("the panel ends inside 640x480",
		panel.position.x + panel.size.x <= page.x and panel.position.y + panel.size.y <= page.y)
	_ok("the panel is centred", absf(panel.position.x * 2.0 + panel.size.x - page.x) <= 2.0)

	var cells: Vector2i = Vector2i(Inventory.columns, Inventory.rows)
	print("PROBE bag fit: %d x %d cells, %d free of %d with the suit's box" % [
		cells.x, cells.y, cells.x * cells.y - 1, cells.x * cells.y])
	_ok("the board fits the bag", grid.size.x >= cells.x * grid.CELL and grid.size.y >= cells.y * grid.CELL)
	# Both are in the body's own space: the board is a child of that row, so its
	# position is measured from the row's corner, not from the panel.
	_ok("the board sits inside the body",
		grid.position.x >= 0.0 and grid.position.y >= 0.0
		and grid.position.x + grid.size.x <= body.size.x + 0.5
		and grid.position.y + grid.size.y <= body.size.y + 0.5)
	_ok("the side column is the size it asks for", side.size.x >= side.custom_minimum_size.x)

	var footer_used: float = 0.0
	for button in _screen._footer_buttons:
		var font: Font = button.get_theme_font("font")
		var size: int = button.get_theme_font_size("font_size")
		var text_width: float = font.get_string_size(String(button.text),
			HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		# The button's own style box holds 10 px on each side (theme, btn_normal).
		var room: float = button.size.x - 20.0
		print("PROBE bag fit: button %-5s %.0f wide, text %.0f, room %.0f" % [
			String(button.text), button.size.x, text_width, room])
		_ok("  %s fits its button" % String(button.text), text_width <= room)
		footer_used += button.size.x
	_ok("the footer buttons stay on their row",
		footer_used + 6.0 * float(_screen._footer_buttons.size() - 1) <= footer.size.x + 0.5)
	print("PROBE bag fit: footer buttons take %.0f of %.0f" % [footer_used, footer.size.x])

	var oldest: InventoryEntry = null
	for entry in Inventory.entries():
		if String(entry.item.id).begins_with(Inventory.OUTFIT_ID_PREFIX):
			oldest = entry
	_ok("the suit has a cell of the board", oldest != null)
	if oldest != null:
		print("PROBE bag fit: the suit's box at %s, %d cells" % [
			str(oldest.origin), oldest.size().x * oldest.size().y])
		_ok("its box is drawn on the board",
			grid.size.x >= (oldest.origin.x + oldest.size().x) * grid.CELL)
