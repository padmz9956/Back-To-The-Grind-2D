extends Node2D

## A gold "!" badge that floats over a mission giver or an objective target.
## It hides while a menu, conversation or minigame holds the screen, and it is
## drawn here so it needs no texture.

const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")

const INK := Color(0.075, 0.07, 0.06, 1.0)
const GOLD := Color(1.0, 0.82, 0.32, 1.0)
const HALF_WIDTH: float = 12.0
const HALF_HEIGHT: float = 13.0
## The inner diamond is this much smaller than the ink outline, leaving a
## dark border around the gold.
const INNER_SCALE: float = 0.78
const BOB_HEIGHT: float = 2.5
const BOB_SPEED: float = 3.2

var _active: bool = false
var _time: float = 0.0

func _ready() -> void:
	# Keep checking the modal gate while the tree is paused by a menu or phone.
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	set_process(false)

## Turn the badge on or off. Inactive markers cost nothing: their process stops
## and they draw nothing.
func set_active(active: bool) -> void:
	_active = active
	set_process(active)
	visible = _shown()

func _shown() -> bool:
	return _active and not UI_MODAL.is_held() and not get_tree().paused

func _process(delta: float) -> void:
	_time += delta
	visible = _shown()
	queue_redraw()

func _draw() -> void:
	var centre := Vector2(0.0, sin(_time * BOB_SPEED) * BOB_HEIGHT)
	draw_colored_polygon(_diamond(centre, HALF_WIDTH, HALF_HEIGHT), INK)
	draw_colored_polygon(_diamond(centre, HALF_WIDTH * INNER_SCALE, HALF_HEIGHT * INNER_SCALE), GOLD)
	# The exclamation mark: a bar and a dot, both in ink so they read on gold.
	draw_rect(Rect2(centre + Vector2(-1.9, -6.6), Vector2(3.8, 7.6)), INK)
	draw_circle(centre + Vector2(0.0, 5.0), 2.0, INK)

func _diamond(centre: Vector2, half_width: float, half_height: float) -> PackedVector2Array:
	return PackedVector2Array([
		centre + Vector2(0.0, -half_height),
		centre + Vector2(half_width, 0.0),
		centre + Vector2(0.0, half_height),
		centre + Vector2(-half_width, 0.0),
	])
