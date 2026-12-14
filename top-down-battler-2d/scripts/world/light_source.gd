class_name LightSource
extends PointLight2D

## A lamp that comes on at night: lit between `on_hour` and `off_hour`, dark for
## the rest of the day, and dark too whenever GameClock's day/night tint is
## switched off, because a bright afternoon does not want glow blobs in it.
##
## The window wraps midnight, so the default 18:00 -> 06:00 covers an evening and
## the night after it. on_hour == off_hour is a lamp that never comes on, which
## is how a placed lamp can be left unwired without deleting it.
##
## Maps place these with MapScene.add_light() in the painting's own pixels, so
## redrawing the art at another scale moves the pools of light with it.
##
## A lamp does not switch, it eases: it ramps up or down over `fade_seconds` the
## way the day/night tint eases its colour, and each lamp starts that ramp up to
## `stagger_seconds` later than the next one, so a street does not pop on in one
## frame or pulse together. The offset comes from the lamp's own position, so the
## same lamp is always the same fraction of a second behind its neighbour, and a
## reload looks like the night before.
##
## PLACEHOLDER ART: the glow is a procedural radial gradient, like the clock HUD's
## sun and moon, so no texture file ships for it. Assign a Texture2D to `texture`
## (in a scene, or after add_light) for a shaped pool later; `radius` still means
## world pixels whatever the texture.
##
## Nothing here is saved: which lamp is lit is a fact about the clock, not about
## the run, so a load re-reads the clock and the lamps follow.

## The radial gradient and its falloff, shared by every lamp in the game.
const TEXTURE_SIZE: int = 128

static var _shared_glow: GradientTexture2D = null

## When the lamp comes on and when it goes out, in whole hours: dusk and dawn by
## default, the same hours the day/night gradient darkens and brightens.
@export_range(0, 23) var on_hour: int = 18
@export_range(0, 23) var off_hour: int = 6
## Radius of the pool of light, in world pixels.
@export var radius: float = 110.0
## How long the lamp takes to come up to full strength or go out, in real
## seconds. 0 snaps; the default is near the tint's own 2 s ease.
@export_range(0.0, 10.0, 0.1) var fade_seconds: float = 1.5
## How much later than its neighbour a lamp may start its fade, in real seconds.
## 0 puts every lamp on the same beat.
@export_range(0.0, 5.0, 0.1) var stagger_seconds: float = 0.6

var _clock: Node = null
## The strength `energy` was authored with. The lamp fades to this, not to 1, so
## a weaker lamp stays weaker however it is switched.
var _lit_energy: float = 0.0
## The strength the clock asks for right now: what `energy` eases towards.
var _target_energy: float = 0.0
## Real seconds still to wait before this lamp's next fade begins.
var _delay: float = 0.0

func _init() -> void:
	# The dark half of the day/night gradient is a deep blue, so a warm light at
	# under full strength reads as lamplight rather than washing the pixel art
	# out. Set here rather than in _ready() so a lamp placed by hand in a scene
	# can override either value in the inspector and keep it.
	# energy is also the strength the fade ramps to (see _lit_energy in _ready).
	energy = 0.85
	color = Color(1.0, 0.86, 0.62, 1)

func _ready() -> void:
	if texture == null:
		texture = _glow_texture()
	# `radius` is measured to the edge of the pool, and the gradient's middle is
	# half its width away from that edge.
	texture_scale = radius / (float(texture.get_width()) * 0.5)

	# The authored strength becomes the target; the lamp itself starts dark.
	_lit_energy = energy
	energy = 0.0

	_clock = get_node_or_null("/root/GameClock")
	if _clock == null:
		push_warning("LightSource: GameClock is missing; the lamp stays off.")
		enabled = false
		return
	# minute_changed covers the hour too, and the tint switch is the same global
	# one DayNight listens to.
	_clock.minute_changed.connect(_on_minute_changed)
	_clock.day_night_toggled.connect(_on_day_night_toggled)
	# Land on the clock's state in the frame the scene loads instead of fading up
	# from nothing: a lamp that is lit at 22:00 is lit when the map appears, and
	# one that is not costs no entry in the light pass.
	_target_energy = _wanted_energy()
	energy = _target_energy
	enabled = _target_energy > 0.0

## True when the clock's hour is inside this lamp's window.
func is_lit_now() -> bool:
	if _clock == null:
		return false
	if on_hour == off_hour:
		return false
	var hour_now: int = int(_clock.hour)
	if on_hour < off_hour:
		return hour_now >= on_hour and hour_now < off_hour
	return hour_now >= on_hour or hour_now < off_hour

## Re-read the clock and start easing towards the state it asks for. Called by
## the clock's two signals, and safe to call before _ready(): a lamp with no
## clock stays dark.
func refresh() -> void:
	var wanted: float = _wanted_energy()
	# minute_changed fires every in-game minute, so this has to do nothing when
	# the answer has not changed: restarting the delay on every tick would stall
	# a fade that is already running.
	if is_equal_approx(wanted, _target_energy):
		return
	_target_energy = wanted
	_delay = _stagger_seconds()
	# Come on at once at zero strength: the ramp is the visible part, and a lamp
	# left disabled would have nothing to ramp from.
	if _target_energy > 0.0:
		enabled = true
	set_process(true)

## Step the pool towards the strength the clock asks for, after this lamp's
## share of the stagger. Only runs while a fade is in progress.
func _process(delta: float) -> void:
	if is_equal_approx(energy, _target_energy):
		set_process(false)
		# A lamp at zero leaves the light pass; a lit one stays in it.
		enabled = _target_energy > 0.0
		return
	if _delay > 0.0:
		_delay = maxf(_delay - delta, 0.0)
		return
	# Linear, not the tint's lerp: a straight ramp reads as a lamp warming up,
	# while a lerp makes the last of the fade crawl. fade_seconds 0 steps it.
	var step: float = _lit_energy / maxf(fade_seconds, 0.001) * delta
	energy = move_toward(energy, _target_energy, step)

## The strength the clock asks for: the authored one while the lamp is inside
## its hours and the tint is on, otherwise dark. is_lit_now() already answers
## false with no clock, which is what keeps this safe before _ready().
func _wanted_energy() -> float:
	if not is_lit_now() or not bool(_clock.day_night_enabled):
		return 0.0
	return _lit_energy

## This lamp's own slice of `stagger_seconds`, taken from where it stands so the
## order is fixed: same lamp, same offset, every night and after a load.
func _stagger_seconds() -> float:
	if stagger_seconds <= 0.0:
		return 0.0
	# Position in world pixels, rounded so the draw scale cannot drift it.
	var seed: int = int(round(position.x)) * 73856093 ^ int(round(position.y)) * 19349663
	return float(absi(seed) % 1000) / 1000.0 * stagger_seconds

func _on_minute_changed(_minute: int, _hour: int, _day: int) -> void:
	refresh()

func _on_day_night_toggled(_enabled: bool) -> void:
	refresh()

## White in the middle, easing out to nothing at the rim, so a pool of light has
## no hard edge against the pixel art.
static func _glow_texture() -> GradientTexture2D:
	if _shared_glow != null:
		return _shared_glow
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	gradient.colors = PackedColorArray([
		Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0),
	])
	var glow := GradientTexture2D.new()
	glow.gradient = gradient
	glow.width = TEXTURE_SIZE
	glow.height = TEXTURE_SIZE
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)
	_shared_glow = glow
	return glow
