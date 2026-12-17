class_name InventoryGrid
extends Control

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const InventoryEntry := preload("res://scripts/items/inventory_entry.gd")
const UiSound := preload("res://scripts/ui/ui_sound.gd")

## The bag's grid, drawn and hit-tested. A view only: it owns no items, it is
## handed the entries to draw and reports which cell the mouse is on or clicked.
## Everything that changes the bag happens in Inventory through the screen, which
## is what keeps the model and the picture from disagreeing.
##
## Drawing rather than a Control per cell: a Resident Evil grid wants one
## painted board with items spanning cells, a cursor, and a translucent ghost of
## whatever is in hand. Forty-eight Labels and ColorRects would be slower and
## would still need this _draw() for the ghost.

signal cell_clicked(cell: Vector2i, button: int)
## -1,-1 when the pointer left the grid.
signal cell_hovered(cell: Vector2i)
signal pointer_left

const CELL: int = 34
const PAD: int = 3
const NO_CELL: Vector2i = Vector2i(-1, -1)

const BG: Color = Color(0.04, 0.05, 0.06, 0.9)
const CELL_DARK: Color = Color(0.09, 0.10, 0.12, 1.0)
const CELL_LIGHT: Color = Color(0.11, 0.12, 0.15, 1.0)
const BORDER: Color = Color(1.0, 0.85, 0.42, 0.55)
const CURSOR_COLOR: Color = Color(1.0, 0.85, 0.42, 1.0)
const GHOST_OK: Color = Color(0.45, 0.95, 0.55, 0.45)
const GHOST_BAD: Color = Color(1.0, 0.35, 0.35, 0.45)
## Non-matching entries under a filter tab keep their place but fade back.
const DIMMED_ALPHA: float = 0.25

var entries: Array[InventoryEntry] = []
var columns: int = 8
var rows: int = 6
## Keyboard/gamepad cursor, in cells.
var cursor: Vector2i = Vector2i.ZERO
var hover: Vector2i = NO_CELL
## Entries faded by the active filter tab, by uid.
var dimmed: Dictionary = {}
## What is being carried, where it would land, and whether that is allowed.
var ghost: InventoryEntry = null
var ghost_origin: Vector2i = NO_CELL
var ghost_valid: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# The grid is the keyboard cursor's home: without FOCUS_ALL it can never hold
	# focus, and the screen only moves the cursor while the grid has it.
	focus_mode = Control.FOCUS_ALL

## Size the board to the bag. Called on every refresh, so a capacity upgrade or a
## load with a different grid size resizes the drawing instead of overflowing it.
func setup(new_columns: int, new_rows: int) -> void:
	columns = maxi(new_columns, 1)
	rows = maxi(new_rows, 1)
	custom_minimum_size = Vector2(columns * CELL + PAD * 2, rows * CELL + PAD * 2)
	queue_redraw()

func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(PAD + cell.x * CELL, PAD + cell.y * CELL), Vector2(CELL, CELL))

## Which cell a point in this node's space is in, or NO_CELL outside the board.
func cell_at(local: Vector2) -> Vector2i:
	var inner: Vector2 = local - Vector2(PAD, PAD)
	if inner.x < 0.0 or inner.y < 0.0:
		return NO_CELL
	var cell := Vector2i(int(inner.x) / CELL, int(inner.y) / CELL)
	if cell.x >= columns or cell.y >= rows:
		return NO_CELL
	return cell

func set_cursor(cell: Vector2i) -> void:
	var clamped := Vector2i(clampi(cell.x, 0, columns - 1), clampi(cell.y, 0, rows - 1))
	if clamped == cursor:
		return
	cursor = clamped
	UiSound.play(UiSound.CURSOR)
	queue_redraw()

func set_ghost(entry: InventoryEntry, origin: Vector2i, valid: bool) -> void:
	ghost = entry
	ghost_origin = origin
	ghost_valid = valid
	queue_redraw()

func clear_ghost() -> void:
	ghost = null
	ghost_origin = NO_CELL
	queue_redraw()

# --- Drawing ------------------------------------------------------------
func _draw() -> void:
	var board := Rect2(Vector2(PAD, PAD), Vector2(columns * CELL, rows * CELL))
	draw_rect(board, BG, true)
	for y in rows:
		for x in columns:
			var rect := cell_rect(Vector2i(x, y)).grow(-1)
			# A faint checkerboard: it makes counting cells ("that is three
			# wide") possible at a glance, which is the whole game here.
			draw_rect(rect, CELL_DARK if (x + y) % 2 == 0 else CELL_LIGHT, true)
	draw_rect(board, BORDER, false, 2.0)

	for entry in entries:
		_draw_entry(entry)

	if ghost != null and ghost_origin != NO_CELL:
		_draw_ghost()

	var cursor_rect := cell_rect(cursor)
	cursor_rect.position -= Vector2(1, 1)
	cursor_rect.size += Vector2(2, 2)
	draw_rect(cursor_rect, CURSOR_COLOR, false, 2.0)

func _draw_entry(entry: InventoryEntry) -> void:
	if entry == null or entry.item == null:
		return
	var span: Vector2i = entry.size()
	var rect := Rect2(cell_rect(entry.origin).position - Vector2(1, 1), Vector2(span.x * CELL - 2, span.y * CELL - 2))
	var alpha: float = DIMMED_ALPHA if dimmed.has(entry.uid) else 1.0
	var tint: Color = entry.item.tint
	# The outfit is its own picture: a box drawn on the cell, not a coloured tile
	# with a second box inside it.
	if bool(entry.item.custom_data.get("box", false)):
		_draw_box(rect, tint, alpha)
	else:
		draw_rect(rect, Color(tint.r * 0.7, tint.g * 0.7, tint.b * 0.7, 0.95 * alpha), true)
		draw_rect(rect, Color(tint.r, tint.g, tint.b, 0.9 * alpha), false, 1.0)
		var icon: Texture2D = entry.item.icon_texture(32)
		if icon != null:
			var side: float = minf(rect.size.x, rect.size.y) * 0.5
			var icon_rect := Rect2(
				rect.position + Vector2((rect.size.x - side) * 0.5, (rect.size.y - side) * 0.5 - 3.0),
				Vector2(side, side))
			draw_texture_rect(icon, icon_rect, false, Color(1, 1, 1, alpha))

	if entry.item.glyph != "":
		draw_string(ThemeDB.fallback_font, rect.position + Vector2(3, 11),
			entry.item.glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.9 * alpha))

	if entry.quantity > 1:
		var label := "x%d" % entry.quantity
		draw_string(ThemeDB.fallback_font, rect.end - Vector2(3, 4),
			label, HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x - 6, 10, Color(1, 1, 1, alpha))

## The outfit's sprite: a small box with a lid line and a strip of tape, so the
## suit in the bag reads as a package he carries rather than as a thing to use.
## Drawn, not a texture, the way the rest of this board is.
func _draw_box(area: Rect2, tint: Color, alpha: float) -> void:
	var box := Rect2(area.position + Vector2(5, 7), area.size - Vector2(10, 14))
	# A faint tile under it, so an occupied cell still reads as occupied when the
	# pointer moves away from the box.
	draw_rect(area, Color(tint.r * 0.7, tint.g * 0.7, tint.b * 0.7, 0.5 * alpha), true)
	draw_rect(box, Color(tint.r, tint.g, tint.b, alpha), true)
	draw_rect(box, Color(0, 0, 0, 0.6 * alpha), false, 1.0)
	var lid: float = box.position.y + box.size.y * 0.3
	draw_line(Vector2(box.position.x, lid), Vector2(box.end.x, lid),
			Color(0, 0, 0, 0.45 * alpha), 1.0)
	draw_rect(Rect2(Vector2(box.position.x + box.size.x * 0.5 - 2.0, box.position.y),
			Vector2(4.0, box.size.y)), Color(1.0, 0.85, 0.42, 0.8 * alpha))

func _draw_ghost() -> void:
	var span: Vector2i = ghost.size()
	var rect := Rect2(cell_rect(ghost_origin).position, Vector2(span.x * CELL, span.y * CELL))
	draw_rect(rect, GHOST_OK if ghost_valid else GHOST_BAD, true)
	draw_rect(rect, Color(1, 1, 1, 0.8) if ghost_valid else Color(1, 0.4, 0.4, 0.9), false, 2.0)
	if ghost.item != null:
		draw_string(ThemeDB.fallback_font, rect.position + Vector2(3, rect.size.y - 4),
			ghost.item.display_name, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 6, 9, Color(1, 1, 1, 0.9))

# --- Mouse --------------------------------------------------------------
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var cell := cell_at((event as InputEventMouseMotion).position)
		if cell != hover:
			hover = cell
			cell_hovered.emit(cell)
			queue_redraw()
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var button := cell_at((event as InputEventMouseButton).position)
		if button != NO_CELL:
			cell_clicked.emit(button, (event as InputEventMouseButton).button_index)
		accept_event()

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		hover = NO_CELL
		pointer_left.emit()
		queue_redraw()
