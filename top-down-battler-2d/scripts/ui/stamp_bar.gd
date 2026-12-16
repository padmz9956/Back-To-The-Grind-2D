extends Control

## The stamp desk's timing bar: the band a stamp should land in, the bullseye in
## the middle of it, and the stamp-head marker running under the player's finger.
##
## WHY IT DRAWS ITSELF: the bar is a set of shapes that move every frame. Nodes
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

## The band is the theme's gold at a quarter and the bullseye at about half, so
## the two never look alike and the marker reads solid beside them.
const BAND_ALPHA: float = 0.26
const BULLSEYE_ALPHA: float = 0.55

## How many small ticks mark the bar's length, and how long the press flash
## lasts, in seconds.
const TICKS: int = 10
const FLASH_SECONDS: float = 0.22

var _centre: float = 0.5
var _marker: float = 0.0
var _flash: float = 0.0

func _init() -> void:
	custom_minimum_size = Vector2(WIDTH, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Where the band stands, from 0 at the left edge to 1 at the right.
func set_band(centre: float) -> void:
	_centre = centre
	_flash = 0.0
	queue_redraw()

## Where the marker stands now, from 0 at the left edge to 1 at the right.
func set_marker(fraction: float) -> void:
	_marker = clampf(fraction, 0.0, 1.0)
	queue_redraw()

## A short white flash on the stamp head when the stamp lands. A picture cue
## only: the judge is already done before this is called.
func flash_press() -> void:
	_flash = FLASH_SECONDS
	queue_redraw()

func _process(delta: float) -> void:
	if _flash <= 0.0:
		return
	_flash = maxf(_flash - delta, 0.0)
	queue_redraw()

func _draw() -> void:
	var ink: Color = get_theme_color(&"font_color", &"AccentLabel")
	var width: float = size.x - FRAME * 2.0
	var inner_h: float = size.y - FRAME * 2.0
	draw_rect(Rect2(Vector2.ZERO, size), GLASS_COLOR)

	# The band: a gold fill with a bright edge, then the bullseye in the middle
	# with a bright centre line, so the three zones read at a glance.
	var band: Rect2 = _strip(_centre, JOB.BAND, width)
	draw_rect(band, ink * Color(1.0, 1.0, 1.0, BAND_ALPHA))
	draw_rect(band, ink * Color(1.0, 1.0, 1.0, 0.8), false, 1.5)

	var bull: Rect2 = _strip(_centre, JOB.BULLSEYE, width)
	draw_rect(bull, ink * Color(1.0, 1.0, 1.0, BULLSEYE_ALPHA))
	var centre_x: float = floorf(FRAME + width * _centre)
	draw_rect(Rect2(Vector2(centre_x - 1.0, bull.position.y), Vector2(2.0, bull.size.y)),
		Color(1.0, 0.97, 0.85, 0.9))

	# Small ticks under the bar, every tenth of its length, so the sweep has a
	# scale behind the band.
	for i in range(1, TICKS):
		var tick_x: float = floorf(FRAME + width * float(i) / float(TICKS))
		draw_rect(Rect2(Vector2(tick_x, size.y - FRAME - 5.0), Vector2(1.0, 5.0)),
			ink * Color(1.0, 1.0, 1.0, 0.22))

	# The marker: a stamp head, not a plain line. A bright edge line runs down
	# the bar, with a handle and a block on it so it reads as the stamp that
	# comes down on the sheet.
	var x: float = floorf(FRAME + width * _marker)
	var flash_t: float = _flash / FLASH_SECONDS if _flash > 0.0 else 0.0
	if flash_t > 0.0:
		draw_rect(Rect2(Vector2(x - 8.0, FRAME), Vector2(16.0, inner_h)),
			Color(1.0, 1.0, 1.0, 0.55 * flash_t))
	draw_rect(Rect2(Vector2(x - 2.0, 0.0), Vector2(4.0, size.y)),
		ink.lerp(Color(1.0, 1.0, 1.0), flash_t))
	_draw_stamp_head(x, ink)

	draw_rect(Rect2(Vector2(FRAME, FRAME), Vector2(width, inner_h)), ink, false, FRAME)

## The stamp head riding the marker line: a small rubber stamp in the theme's
## gold, with its knob at the top and its block near the bottom of the bar.
func _draw_stamp_head(x: float, ink: Color) -> void:
	var top: float = FRAME + 3.0
	# Knob and stem.
	draw_rect(Rect2(Vector2(x - 6.0, top), Vector2(12.0, 7.0)), ink)
	draw_rect(Rect2(Vector2(x - 3.0, top + 7.0), Vector2(6.0, 8.0)), ink)
	# The block that carries the ink, a little wider than the stem.
	var block_y: float = size.y - FRAME - 14.0
	draw_rect(Rect2(Vector2(x - 8.0, block_y), Vector2(16.0, 10.0)), ink)
	draw_rect(Rect2(Vector2(x - 6.0, block_y + 3.0), Vector2(12.0, 4.0)),
		Color(GLASS_COLOR, 0.55))

## The box of a band of `band` of the bar's length, centred at `centre`. Whole
## pixels, so a band always has its full width to stand on.
func _strip(centre: float, band: float, width: float) -> Rect2:
	var left: float = floorf(FRAME + width * (centre - band * 0.5))
	var right: float = ceilf(FRAME + width * (centre + band * 0.5))
	return Rect2(Vector2(left, FRAME), Vector2(right - left, size.y - FRAME * 2.0))
