class_name NeedsHud
extends "res://scripts/ui/hud_chip.gd"

## The three body meters on the street: FOOD, DRINK and REST as one narrow strip
## of icon, bar and number, in the left margin under the money and the weekly
## bill.
##
## ICONS, NOT WORDS: the chip sits over the street, so each meter is named by the
## little sprite beside its bar and the pause menu's status window names it in
## full. Needs builds this itself (it owns the numbers), the way Wallet owns the
## money chip, so no scene has to add a node. The box, the theme and the hiding
## come from HudChip; a row is the meter and its number.
##
## COLOUR IS THE WARNING: the icon and the fill are the theme's gold while a
## meter is fine and its red under Needs.LOW_AT, so a player reads the chip
## without reading the numbers.

const METER := preload("res://scripts/ui/need_meter.gd")

## The chip's rows, top to bottom, and the meter each one prints. The label names
## the row for a reader of the code and of reading_text(): the chip itself shows
## only the icon.
const ROWS: Array[Dictionary] = [
	{"kind": &"food", "label": "FOOD"},
	{"kind": &"drink", "label": "DRINK"},
	{"kind": &"rest", "label": "REST"},
]

## Narrower than the money and bill chips: three rows of icon and bar need no
## words. 126 = margins and border (26) + icon, gap and bar (74) + gap and number
## (22), with 4 px to spare, so nothing is squeezed out.
const CHIP_WIDTH_NARROW: float = 126.0
const METER_SIZE := Vector2(74.0, 9.0)
const VALUE_WIDTH: float = 18.0

var _needs: Node = null
var _meters: Dictionary = {}
var _values: Dictionary = {}
## The theme's own colours: gold for a meter that is fine, the "money going out"
## red for one under the warning line.
var _ok_tint: Color = Color(1.0, 0.85, 0.42)
var _low_tint: Color = THEME.get_color(&"spend_color", &"WalletHud")

func _build() -> void:
	# Third row of the left margin: the money chip holds 10, the bills chip 44,
	# and its two lines end at 85.
	var panel := _build_panel(89.0, false, CHIP_WIDTH_NARROW)
	var column := _build_column(panel)
	for entry in ROWS:
		var kind: StringName = entry["kind"]
		var row := HBoxContainer.new()
		row.name = "%sRow" % String(entry["label"])
		row.add_theme_constant_override("separation", 4)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(row)

		var meter: Control = METER.new()
		meter.name = "Meter"
		meter.kind = kind
		meter.custom_minimum_size = METER_SIZE
		meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(meter)
		_meters[kind] = meter

		var value_label := Label.new()
		value_label.name = "Value"
		value_label.custom_minimum_size = Vector2(VALUE_WIDTH, 0.0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.add_theme_font_size_override("font_size", 8)
		value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(value_label)
		_values[kind] = value_label

func _connect_sources() -> void:
	_needs = get_node_or_null("/root/Needs")
	if _needs == null:
		push_warning("NeedsHud: the Needs autoload is missing; the meters will not update.")
		return
	_needs.changed.connect(refresh)

func refresh() -> void:
	if _needs == null:
		return
	for kind: StringName in _meters:
		var points: int = int(_needs.value(kind))
		var tint: Color = _low_tint if points < int(_needs.LOW_AT) else _ok_tint
		_meters[kind].set_reading(points, tint)
		_values[kind].text = str(points)
		_values[kind].modulate = tint
	_sync_visibility()

## The three meters a player would read, for the play test.
func reading_text() -> String:
	var parts: PackedStringArray = []
	for entry in ROWS:
		var kind: StringName = entry["kind"]
		if _values.has(kind):
			parts.append("%s %s" % [String(entry["label"]), _values[kind].text])
	return "  ".join(parts)
