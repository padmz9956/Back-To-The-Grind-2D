class_name DayNight
extends CanvasModulate

## Per-scene day/night tint.
##
## This is a CanvasModulate, so it tints everything drawn under it in the same
## canvas. It is only wanted outdoors, so GameClock builds one at runtime for
## the scenes listed in its TINT_SCENES list: no .tscn has to carry the node,
## and an install never has to replace a scene to change that list. A scene that
## already has a DayNight node keeps its own and gets no second one. Being off
## the list is the per-scene switch; `GameClock.day_night_enabled` (or the debug
## panel's "TINT ON/OFF" button) is the global one, applied on top.
##
## The colour comes from `sky_gradient`, sampled by the fraction of the day that
## has passed: offset 0.0 is midnight, 0.5 is noon, 1.0 is the next midnight.
## Edit res://resources/day_night_gradient.tres, or assign a Gradient of your
## own in the inspector, to redraw dawn, day, dusk and night.
##
## Values above (1,1,1) brighten the scene, so keep daylight at white and let
## the dark hours go blue rather than trying to make noon brighter.

const DEFAULT_GRADIENT := preload("res://resources/day_night_gradient.tres")

@export var sky_gradient: Gradient = DEFAULT_GRADIENT
## Off leaves the scene untinted even though the clock still runs.
@export var enabled: bool = true
## How long the tint takes to ease to a new value, in real seconds. Small
## numbers snap harder; this only smooths the step between in-game minutes.
@export var ease_seconds: float = 2.0

var _clock: Node = null
var _target: Color = Color.WHITE

func _ready() -> void:
	if sky_gradient == null:
		sky_gradient = DEFAULT_GRADIENT

	_clock = get_node_or_null("/root/GameClock")
	if _clock == null:
		push_warning("DayNight: GameClock is missing; leaving the scene untinted.")
		color = Color.WHITE
		set_process(false)
		return

	# minute_changed is enough: the hour and the day both fire through it first.
	_clock.minute_changed.connect(_on_minute_changed)
	_clock.day_night_toggled.connect(_on_toggled)

	# Land on the right tint immediately instead of easing in from white.
	_target = _sample_color()
	color = _target

func _process(delta: float) -> void:
	if color.is_equal_approx(_target):
		return
	# ease_seconds 0 means "snap": useful for tests and for a hard cut.
	var weight: float = 1.0
	if ease_seconds > 0.0:
		weight = clampf(delta / ease_seconds, 0.0, 1.0)
	color = color.lerp(_target, weight)

func _on_minute_changed(_minute: int, _hour: int, _day: int) -> void:
	_target = _sample_color()

func _on_toggled(_enabled: bool) -> void:
	_target = _sample_color()

## The tint for right now: the gradient at the current fraction of the day, or
## white when this node or the whole system is switched off.
func _sample_color() -> Color:
	if not enabled or not bool(_clock.day_night_enabled):
		return Color.WHITE
	return sky_gradient.sample(clampf(float(_clock.day_fraction()), 0.0, 1.0))
