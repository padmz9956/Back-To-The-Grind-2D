extends Control

## One reel of the slot machine: the glass, the strip of symbols turning behind
## it, and the payline through the middle row.
##
## WHY A REGION ON ONE SPRITE, NOT SYMBOL NODES: the strip is the machine's reel
## built into one tall image (see slot_screen._strip_texture), and the window is
## a window onto that image. Turning the reel is one number: the region's y.
## No nodes are built or freed while it spins, and the symbol standing on the
## payline is exactly the stop the machine paid on.

const FRAME_COLOR := Color(1.0, 0.85, 0.42)
const GLASS_COLOR := Color(0.02, 0.02, 0.035)
const PAYLINE_COLOR := Color(1.0, 0.85, 0.42, 0.30)

var _strip: Sprite2D = null
var _strip_px: float = 0.0

func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## `strip_px` is one full turn of the reel, in pixels: what the region may be
## moved by before it is back where it started.
func setup(strip_texture: Texture2D, cell_px: int, window_height: int, strip_px: float) -> void:
	size = Vector2(cell_px, window_height)
	custom_minimum_size = size
	_strip_px = strip_px
	_strip = Sprite2D.new()
	_strip.name = "Strip"
	_strip.centered = false
	_strip.texture = strip_texture
	_strip.region_enabled = true
	_strip.region_rect = Rect2(0.0, 0.0, size.x, size.y)
	_strip.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_strip)
	# The payline marker sits over the strip: the line under it is only a tint on
	# the glass, and a symbol covers it.
	_add_marker(Vector2(0.0, size.y * 0.5), 1.0)
	_add_marker(Vector2(size.x, size.y * 0.5), -1.0)
	queue_redraw()

## A gold arrow at the side of the glass, pointing at the payline. `towards` is
## 1.0 for the left side and -1.0 for the right, so it points into the window.
func _add_marker(at: Vector2, towards: float) -> void:
	var marker := Polygon2D.new()
	marker.color = FRAME_COLOR
	marker.polygon = PackedVector2Array([
		at + Vector2(0.0, -5.0), at + Vector2(0.0, 5.0),
		at + Vector2(9.0 * towards, 0.0),
	])
	add_child(marker)

## How far down its own image the strip has been turned, in pixels. The image
## holds two turns, so this may run up to two of them while a reel is landing.
func set_scroll(offset: float) -> void:
	if _strip != null:
		_strip.region_rect.position.y = clampf(offset, 0.0, _strip_px * 2.0)

func scroll() -> float:
	return _strip.region_rect.position.y if _strip != null else 0.0

# The glass and the payline are drawn under the strip, so the symbols cover the
# line instead of the line covering them.
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), GLASS_COLOR)
	var line_y: float = floorf(size.y * 0.5)
	draw_line(Vector2(0.0, line_y), Vector2(size.x, line_y), PAYLINE_COLOR, 2.0)
	draw_rect(Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0)), FRAME_COLOR, false, 2.0)
