extends Control

## The stamp desk's timing bar: the band a stamp should land in, the bullseye in
## the middle of it, and the marker running under the player's finger.
##
## WHY IT DRAWS ITSELF: the bar is three rectangles that move every frame. Nodes
## for them would be built and freed for a shift that lasts a minute, and a
## tween or a scene would add nothing. Every colour comes from the theme, so the
## bar sits with the counter and the machine.

## The bar's own picture of the band comes from the job's rules, so the gold
## stripe can never show a band the judge does not pay for.
const JOB := preload("res://scripts/economy/stamp_job.gd")

const WIDTH: int = 320
const HEIGHT: int = 54
const FRAME: float = 2.0

## The glass, the same dark as the slot reels', so the bar reads as a window set
## in the panel rather than a bright stripe on it.
const GLASS_COLOR := Color(0.02, 0.02, 0.035)

## The band is the theme's gold at a third and the bullseye at four fifths, so
## the two never look alike and the marker reads solid beside them.
const BAND_ALPHA: float = 0.32
const BULLSEYE_ALPHA: float = 0.8

var _centre: float = 0.5
var _marker: float = 0.0

func _init() -> void:
	custom_minimum_size = Vector2(WIDTH, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Where the band stands, from 0 at the left edge to 1 at the right.
func set_band(centre: float) -> void:
	_centre = centre
	queue_redraw()

## Where the marker stands now, from 0 at the left edge to 1 at the right.
func set_marker(fraction: float) -> void:
	_marker = clampf(fraction, 0.0, 1.0)
	queue_redraw()

func _draw() -> void:
	var ink: Color = get_theme_color(&"font_color", &"AccentLabel")
	var width: float = size.x - FRAME * 2.0
	draw_rect(Rect2(Vector2.ZERO, size), GLASS_COLOR)
	draw_rect(_strip(_centre, JOB.BAND, width), ink * Color(1.0, 1.0, 1.0, BAND_ALPHA))
	draw_rect(_strip(_centre, JOB.BULLSEYE, width), ink * Color(1.0, 1.0, 1.0, BULLSEYE_ALPHA))
	var x: float = floorf(FRAME + width * _marker)
	draw_rect(Rect2(Vector2(x - 2.0, 0.0), Vector2(4.0, size.y)), ink)
	draw_rect(Rect2(Vector2(FRAME, FRAME), Vector2(width, size.y - FRAME * 2.0)), ink, false, FRAME)

## The box of a band of `band` of the bar's length, centred at `centre`. Whole
## pixels, so a band always has its full width to stand on.
func _strip(centre: float, band: float, width: float) -> Rect2:
	var left: float = floorf(FRAME + width * (centre - band * 0.5))
	var right: float = ceilf(FRAME + width * (centre + band * 0.5))
	return Rect2(Vector2(left, FRAME), Vector2(right - left, size.y - FRAME * 2.0))
