extends Control

## One body meter as the street chip and the pause menu's status window draw it:
## the small sprite icon of its kind, then the bar. The number beside it is a
## Label the caller owns, so it takes the theme's font like every other readout.
##
## THE ICON IS DRAWN, NOT SHIPPED: three 10 px bitmaps are not worth an import
## step, and drawn shapes take the caller's tint, so an icon turns red with its
## bar when the meter runs low.
##
## Preloaded by path, not by a class name: a headless run reads the class names
## the editor wrote last, so a new name would be unknown until the project is
## opened in the editor.

## The drawing space the icons are laid out in, so one shape serves a 9 px chip
## icon and a 13 px window icon.
const BOX: float = 10.0
const GAP: float = 4.0

var kind: StringName = &"food"
var points: int = 100
var tint: Color = Color(1.0, 0.85, 0.42)

const TRACK: Color = Color(0.05, 0.06, 0.08, 0.92)

func set_reading(new_points: int, new_tint: Color) -> void:
	if new_points == points and new_tint == tint:
		return
	points = new_points
	tint = new_tint
	queue_redraw()

func _draw() -> void:
	var side: float = minf(BOX, size.y)
	_icon(Rect2(0.0, (size.y - side) * 0.5, side, side))
	var bar := Rect2(side + GAP, 0.0, maxf(size.x - side - GAP, 1.0), size.y)
	_bar(bar)

## The slot, the filled part and a thin frame, the same shape the meters had
## before they moved here.
func _bar(area: Rect2) -> void:
	draw_rect(area, TRACK)
	var filled: float = (area.size.x - 2.0) * clampf(float(points) / 100.0, 0.0, 1.0)
	if filled > 0.0:
		draw_rect(Rect2(area.position + Vector2(1.0, 1.0),
				Vector2(filled, area.size.y - 2.0)), tint)
	draw_rect(area, Color(tint.r, tint.g, tint.b, 0.45), false, 1.0)

## An apple for food, a cup for drink and a Z for rest: one shape each, sized
## from the control so the same three serve every place the meters are shown.
func _icon(area: Rect2) -> void:
	var u: float = area.size.x / BOX
	var at: Vector2 = area.position
	match kind:
		&"drink":
			draw_colored_polygon(PackedVector2Array([
				at + Vector2(2.4, 3.1) * u,
				at + Vector2(7.6, 3.1) * u,
				at + Vector2(6.7, 9.2) * u,
				at + Vector2(3.3, 9.2) * u]), tint)
			draw_rect(Rect2(at + Vector2(2.0, 1.9) * u, Vector2(6.0, 1.3) * u), tint)
		&"rest":
			draw_polyline(PackedVector2Array([
				at + Vector2(2.8, 2.2) * u,
				at + Vector2(7.2, 2.2) * u,
				at + Vector2(2.8, 7.8) * u,
				at + Vector2(7.2, 7.8) * u]), tint, maxf(1.4 * u, 1.0), false)
		_:
			draw_circle(at + Vector2(5.0, 6.2) * u, 3.3 * u, tint)
			draw_rect(Rect2(at + Vector2(4.6, 1.3) * u, Vector2(1.1, 2.5) * u), tint)
