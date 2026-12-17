class_name ClockHud
extends CanvasLayer

## The on-screen clock: a small panel reading "Mon 8:45 AM" with a day/night
## icon, top right of the screen.
##
## GameClock builds this itself (it owns one instance), so no scene needs to add
## it. Show or hide it with GameClock.set_hud_visible() / toggle_hud(), and pick
## 12- or 24-hour with GameClock.set_twelve_hour().
##
## It listens to two signals only: minute_changed (which also covers the hour and
## the day, because it fires first at both) and time_paused (which is when the
## widget may need to hide, e.g. on the title screen).
##
## PLACEHOLDER ART: the icon is drawn with primitives (circles, lines) in
## PeriodIcon below. It reads fine at 640x480 but is not final art — swap the
## PeriodIcon for a TextureRect with real sun/moon sprites when you have them,
## and delete the inner class.

## The chip's rounded box, its gold edge, the text inside it and the icon's ink
## all come from the theme, so the HUD is restyled with the menus rather than in
## this script.
const THEME := preload("res://resources/ui/retro_theme.tres")

# GameClock.Period order, so the icon follows the clock's own boundaries
# instead of re-deriving them here: 0 morning, 1 afternoon, 2 evening, 3 night.
const PERIOD_EVENING: int = 2
const PERIOD_NIGHT: int = 3

var _clock: Node = null
var _label: Label = null
var _icon: PeriodIcon = null

# --- Placeholder icon ---------------------------------------------------
## Sun, dusk or moon, drawn in code: no textures, no import settings.
class PeriodIcon extends Control:
	var mode: int = 0  # 0 sun, 1 dusk, 2 moon

	func set_mode(new_mode: int) -> void:
		mode = new_mode
		queue_redraw()

	func _draw() -> void:
		# Read through the chip this icon sits in, so the icon is retinted with the
		# rest of the UI: the accent for the sun and moon, the chip's own
		# background to carve the crescent out of it.
		var ink: Color = get_theme_color(&"font_color", &"AccentLabel")
		var backdrop: Color = (get_theme_stylebox(&"panel", &"ClockChip") as StyleBoxFlat).bg_color
		var centre: Vector2 = size * 0.5
		var radius: float = minf(size.x, size.y) * 0.26
		match mode:
			0:  # sun
				draw_circle(centre, radius, ink)
				for ray in 8:
					var angle: float = float(ray) * TAU / 8.0
					var direction := Vector2(cos(angle), sin(angle))
					draw_line(centre + direction * (radius + 2.0),
						centre + direction * (radius + 5.0), ink, 1.5)
			1:  # dusk: half a sun over a horizon
				draw_colored_polygon(PackedVector2Array([
					centre + Vector2(-radius, radius * 0.35),
					centre + Vector2(radius, radius * 0.35),
					centre + Vector2(radius, radius * 0.35) + Vector2(0, -radius),
				]), ink)
				draw_arc(centre + Vector2(0, radius * 0.35), radius, PI, TAU, 16, ink, 1.5)
				draw_line(centre + Vector2(-radius - 2.0, radius * 0.35),
					centre + Vector2(radius + 2.0, radius * 0.35), ink, 1.5)
			2:  # moon: a disc with a bite taken out of it
				draw_circle(centre, radius, ink)
				draw_circle(centre + Vector2(radius * 0.62, -radius * 0.48), radius * 0.95, backdrop)
				draw_circle(centre + Vector2(-radius * 1.1, radius * 1.0), 1.2,
					Color(1, 1, 1, 0.55))

func _ready() -> void:
	layer = 90
	_build()
	_clock = get_node_or_null("/root/GameClock")
	if _clock == null:
		push_warning("ClockHud: GameClock is missing; the clock will not update.")
		return
	_clock.minute_changed.connect(_on_minute_changed)
	_clock.time_paused.connect(_on_time_paused)
	refresh()

func _build() -> void:
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Pinned to the top-right corner of the 640x480 canvas, and grown from the
	# right so a longer string ("Wed 11:45 PM") pushes outwards, not inwards.
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -186.0
	panel.offset_right = -10.0
	panel.offset_top = 10.0
	panel.offset_bottom = 40.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	# The theme on the panel is what the label inside it inherits, so the chip's
	# box and its text size and colour are one edit in one file.
	panel.theme = THEME
	panel.theme_type_variation = &"ClockChip"
	add_child(panel)

	var row := HBoxContainer.new()
	row.name = "Row"
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)

	_icon = PeriodIcon.new()
	_icon.name = "Icon"
	_icon.custom_minimum_size = Vector2(18, 18)
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_icon)

	_label = Label.new()
	_label.name = "Time"
	_label.text = "Mon 7:00 AM"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_label)

## Redraw from the clock. Safe to call at any time; GameClock calls it on load
## and whenever the display settings change.
func refresh() -> void:
	if _label == null:
		return
	if _clock == null:
		_clock = get_node_or_null("/root/GameClock")
	if _clock == null:
		return
	_label.text = String(_clock.clock_text())
	_icon.set_mode(_icon_mode_for_period(int(_clock.period())))
	# The title screen has no run to report yet, so a menu holding time hides
	# the widget, and so do the opening cutscene and an open conversation.
	# Everywhere else it follows GameClock.hud_visible.
	var holds: Array[StringName] = _clock.blocked_reasons()
	visible = bool(_clock.hud_visible) and not holds.has(&"menu") \
			and not holds.has(&"cutscene") and not holds.has(&"dialogue")

func _icon_mode_for_period(period: int) -> int:
	if period == PERIOD_NIGHT:
		return 2
	if period == PERIOD_EVENING:
		return 1
	return 0

func _on_minute_changed(_minute: int, _hour: int, _day: int) -> void:
	refresh()

func _on_time_paused(_paused: bool) -> void:
	refresh()
