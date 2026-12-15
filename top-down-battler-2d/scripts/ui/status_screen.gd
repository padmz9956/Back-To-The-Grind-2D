extends Control

## The status window: the hero's name and level, his health and XP, the three
## body meters, the seven attributes with what each one does, and what is acting
## on him right now.
##
## Opened by the pause menu (STATUS), which owns the pausing: this screen pauses
## nothing itself, so a level-up notice can open it later without fighting over
## the pause state.
##
## NOTHING HERE KEEPS A NUMBER. The level, the XP and the health are Game's, the
## meters are Needs', the sheet and the fight numbers are Stats', the outfit and
## the held weapon are the bag's. Every value is read at refresh time, so this
## window, the street chips and the battle can never show different copies of the
## hero. The ATK in the fight line already includes the held weapon's bonus.
##
## EFFECTS are read from the rules, not written here: a meter under the warning
## line names the food, the drink or the bed that fixes it, and an empty one says
## what the walk and the health lose, at the numbers Needs itself uses.

signal closed

const THEME := preload("res://resources/ui/retro_theme.tres")
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")
const METER := preload("res://scripts/ui/need_meter.gd")

const PANEL_WIDTH: float = 468.0
const LEFT_WIDTH: float = 200.0
const RIGHT_WIDTH: float = 218.0
const METER_WIDTH: float = 132.0
const METER_HEIGHT: float = 13.0
const NAME_WIDTH: float = 42.0
const VALUE_WIDTH: float = 24.0
const EFFECT_WIDTH: float = 140.0

## The three meters, in the order they are shown, with the words a player uses
## and the thing that fills each one.
const METERS: Array[Dictionary] = [
	{"kind": &"food", "label": "FOOD", "fix": "EAT SOMETHING"},
	{"kind": &"drink", "label": "DRINK", "fix": "DRINK SOMETHING"},
	{"kind": &"rest", "label": "REST", "fix": "SLEEP IN THE BED"},
]

var _name: Label = null
var _hp: Label = null
var _xp: Label = null
var _fight: Label = null
var _effects: Label = null
var _back: Button = null
## kind -> the meter and its number, so a refresh writes the three rows twice.
var _meters: Dictionary = {}
var _readings: Dictionary = {}
## attribute id -> the two labels of its row.
var _values: Dictionary = {}
var _effects_for: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Fixed top-left anchors with the viewport's size, the same shape as the bag
	# and the skills sheet: a full-rect preset on a Control parented to a
	# CanvasLayer does not reliably get a size.
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = THEME
	_build()
	visible = false
	_fill_viewport()
	get_viewport().size_changed.connect(_fill_viewport)

func _fill_viewport() -> void:
	size = get_viewport_rect().size

# --- Building -----------------------------------------------------------
func _build() -> void:
	var dim := Panel.new()
	dim.name = "Dim"
	dim.theme_type_variation = &"DimOverlay"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var centre := CenterContainer.new()
	centre.name = "Centre"
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(centre)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	centre.add_child(panel)

	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)

	var header := HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 10)
	column.add_child(header)

	var title := Label.new()
	title.name = "Title"
	title.text = "STATUS"
	title.theme_type_variation = &"MenuTitle"
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	_name = Label.new()
	_name.name = "Hero"
	_name.theme_type_variation = &"AccentLabel"
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_name)

	var hint := Label.new()
	hint.name = "Hint"
	hint.theme_type_variation = &"MutedLabel"
	hint.text = "ESC  BACK"
	hint.add_theme_font_size_override("font_size", 11)
	column.add_child(hint)

	var body := HBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 14)
	column.add_child(body)
	_build_body(body)
	_build_sheet(body)

	var effects_head := Label.new()
	effects_head.name = "EffectsHead"
	effects_head.theme_type_variation = &"AccentLabel"
	effects_head.text = "EFFECTS"
	column.add_child(effects_head)

	_effects = Label.new()
	_effects.name = "Effects"
	_effects.theme_type_variation = &"MutedLabel"
	_effects.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_effects.custom_minimum_size = Vector2(PANEL_WIDTH - 36.0, 0)
	column.add_child(_effects)

	_back = Button.new()
	_back.name = "BackButton"
	_back.text = "BACK"
	_back.custom_minimum_size = Vector2(0, 30)
	_back.pressed.connect(close)
	column.add_child(_back)

## The left column: the body meters and the three numbers that decide a fight.
func _build_body(parent: Node) -> void:
	var column := VBoxContainer.new()
	column.name = "BodyColumn"
	column.custom_minimum_size = Vector2(LEFT_WIDTH, 0)
	column.add_theme_constant_override("separation", 4)
	parent.add_child(column)

	var head := Label.new()
	head.theme_type_variation = &"AccentLabel"
	head.text = "BODY"
	column.add_child(head)

	for entry in METERS:
		var kind: StringName = entry["kind"]
		var row := HBoxContainer.new()
		row.name = "%sRow" % String(entry["label"])
		row.add_theme_constant_override("separation", 6)
		column.add_child(row)

		var meter: Control = METER.new()
		meter.name = "Meter"
		meter.kind = kind
		meter.custom_minimum_size = Vector2(METER_WIDTH, METER_HEIGHT)
		meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(meter)
		_meters[kind] = meter

		var reading := Label.new()
		reading.name = "Value"
		reading.custom_minimum_size = Vector2(VALUE_WIDTH, 0.0)
		reading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		reading.add_theme_font_size_override("font_size", 12)
		row.add_child(reading)
		_readings[kind] = reading

	# The three numbers the sheet and the battle both use, under the meters.
	_hp = Label.new()
	_hp.name = "Health"
	_hp.add_theme_font_size_override("font_size", 13)
	column.add_child(_hp)

	_xp = Label.new()
	_xp.name = "Experience"
	_xp.add_theme_font_size_override("font_size", 13)
	column.add_child(_xp)

	_fight = Label.new()
	_fight.name = "Fight"
	_fight.add_theme_font_size_override("font_size", 13)
	column.add_child(_fight)

## The right column: the seven attributes, each with the rule it feeds, asked of
## Stats so the window explains exactly what the battle and the shop do.
func _build_sheet(parent: Node) -> void:
	var column := VBoxContainer.new()
	column.name = "SheetColumn"
	column.custom_minimum_size = Vector2(RIGHT_WIDTH, 0)
	column.add_theme_constant_override("separation", 3)
	parent.add_child(column)

	var head := Label.new()
	head.theme_type_variation = &"AccentLabel"
	head.text = "ATTRIBUTES"
	column.add_child(head)

	for id in Stats.ATTRIBUTES:
		var row := HBoxContainer.new()
		row.name = "%sRow" % String(id).capitalize()
		row.add_theme_constant_override("separation", 4)
		column.add_child(row)

		var name_label := Label.new()
		name_label.custom_minimum_size = Vector2(NAME_WIDTH, 0.0)
		name_label.add_theme_font_size_override("font_size", 13)
		name_label.text = String(Stats.SHORT_LABELS[id])
		row.add_child(name_label)

		var value := Label.new()
		value.custom_minimum_size = Vector2(VALUE_WIDTH, 0.0)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.add_theme_font_size_override("font_size", 13)
		row.add_child(value)
		_values[id] = value

		var effect := Label.new()
		effect.theme_type_variation = &"MutedLabel"
		effect.custom_minimum_size = Vector2(EFFECT_WIDTH, 0.0)
		effect.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		effect.add_theme_font_size_override("font_size", 10)
		effect.text = String(Stats.effect_text(id))
		row.add_child(effect)
		_effects_for[id] = effect

# --- Opening and closing -------------------------------------------------
func open() -> void:
	refresh()
	visible = true
	UI_MODAL.claim(self)
	_back.grab_focus.call_deferred()

func close() -> void:
	if not visible:
		return
	visible = false
	UI_MODAL.release(self)
	closed.emit()

# --- Drawing -------------------------------------------------------------
func refresh() -> void:
	if _name == null:
		return
	var game: Node = get_node_or_null("/root/Game")
	if game == null:
		return
	var hero: Dictionary = game.player_stats
	_name.text = "%s   Lv.%d" % [String(hero.get("name", "THEODORE")).to_upper(),
		int(hero.get("level", 1))]
	_hp.text = "HP   %d/%d" % [int(hero.get("current_hp", 0)), int(hero.get("max_hp", 0))]
	var needed: int = int(game.exp_to_next_level())
	_xp.text = "XP   %d/%d" % [clampi(int(hero.get("exp", 0)), 0, needed), needed]
	_fight.text = "ATK  %d   DEF  %d" % [Stats.attack(), Stats.defense()]

	for entry in METERS:
		var kind: StringName = entry["kind"]
		var points: int = Needs.value(kind)
		var tint: Color = _tint_for(points)
		_meters[kind].set_reading(points, tint)
		_readings[kind].text = str(points)
		_readings[kind].modulate = tint

	for id in Stats.ATTRIBUTES:
		_values[id].text = str(Stats.attribute(id))
		_effects_for[id].text = String(Stats.effect_text(id))

	_effects.text = _effects_text()

## Gold while a meter is fine, the late-bill red under the warning line, so a
## meter that needs feeding is read here without comparing three numbers.
func _tint_for(points: int) -> Color:
	return THEME.get_color(&"spend_color", &"WalletHud") if points < int(Needs.LOW_AT) \
			else THEME.get_color(&"accent", &"Phone")

## What is acting on him, from the rules that would act on him: a low meter names
## the thing that fills it, and an empty one says what the walk and the health
## lose. The rest are the numbers of the sheet that are always on.
func _effects_text() -> String:
	var lines: PackedStringArray = []
	for entry in METERS:
		var kind: StringName = entry["kind"]
		var points: int = int(Needs.value(kind))
		if points <= 0:
			lines.append("%s EMPTY: %s." % [String(entry["label"]), String(entry["fix"])])
		elif points < int(Needs.LOW_AT):
			lines.append("%s LOW: %s." % [String(entry["label"]), String(entry["fix"])])
	if lines.is_empty():
		lines.append("NOTHING IS DRAGGING HIM DOWN.")
	elif Needs.any_empty():
		# The cost of an empty meter is one rule, so it is said once rather than
		# three times under three empty bars.
		lines.append("AN EMPTY METER SLOWS THE WALK TO %d%% AND COSTS %d HP AN HOUR." % [
			int(round(Needs.SLOW_SCALE * 100.0)), int(Needs.STARVE_HP)])
	lines.append("STRESS %d/%d" % [int(Stats.stress()), int(Stats.STRESS_MAX)])
	lines.append("WALK SPEED %d%% OF FULL" % int(round(Needs.speed_scale() * 100.0)))
	lines.append("OUTFIT  %s" % Inventory.outfit_name())
	lines.append("HELD  %s" % Inventory.held_weapon_text())
	return "\n".join(lines)

## Everything the window says, in the order it is drawn, as one string: what a
## player reads, for the play test.
func reading_text() -> String:
	var parts: PackedStringArray = []
	for label in _labels(self):
		if not label.text.is_empty():
			parts.append(String(label.text))
	return " ".join(parts)

func _labels(node: Node) -> Array[Label]:
	var out: Array[Label] = []
	for child in node.get_children():
		if child is Label:
			out.append(child as Label)
		out.append_array(_labels(child))
	return out

# --- Input ---------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
