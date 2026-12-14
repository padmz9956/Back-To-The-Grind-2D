class_name LevelTitle
extends CanvasLayer

## The area's name, shown near the top of the screen for a few seconds when the
## hero walks into a map or an interior, then faded away.
##
## MapScene builds one of these for every area, so a new interior gets the
## banner without adding a node to its scene: the area only hands over the name
## it wants read (see MapScene.show_area_name).
##
## STYLE: the chip's box, border and the name's gold come from
## resources/ui/retro_theme.tres, so the banner is restyled with the rest of the
## UI. It sits below the money and clock chips, so a long name never covers
## them, and above the world but under every menu.

const THEME := preload("res://resources/ui/retro_theme.tres")

## Fast in, a beat to read, slow out: the name is a signpost, not a screen.
const FADE_IN: float = 0.25
const HOLD: float = 2.2
const FADE_OUT: float = 0.7

## Under the money chip (top 10..40), centred on the canvas.
const TOP_OFFSET: float = 48.0

var _panel: PanelContainer = null
var _label: Label = null
var _tween: Tween = null

func _ready() -> void:
	# Above the world and the two corner chips (90), below the dialogue box and
	# the menus (110 and up).
	layer = 95
	visible = false
	_build()

func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.theme = THEME
	# The same chip the money and clock use, so the three read as one set.
	_panel.theme_type_variation = &"MoneyChip"
	# Anchored on the centre line with no width of its own: the container takes
	# the name's own width and grows both ways, so the banner stays centred
	# whatever the name's length.
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.offset_top = TOP_OFFSET
	_panel.offset_bottom = TOP_OFFSET
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_END
	add_child(_panel)

	_label = Label.new()
	_label.name = "Name"
	_label.theme_type_variation = &"MenuTitle"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_label)

## Show one name. A second call while the first is still up replaces the text
## and starts the fade again, so two quick doorways never stack banners.
func show_name(area_name: String) -> void:
	if area_name.is_empty() or _label == null:
		return
	_label.text = area_name.to_upper()
	if _tween != null and _tween.is_valid():
		_tween.kill()
	visible = true
	_panel.modulate = Color(1, 1, 1, 0)
	_tween = create_tween()
	_tween.tween_property(_panel, "modulate", Color.WHITE, FADE_IN)
	_tween.tween_interval(HOLD)
	_tween.tween_property(_panel, "modulate", Color(1, 1, 1, 0), FADE_OUT)
	_tween.tween_callback(hide)
