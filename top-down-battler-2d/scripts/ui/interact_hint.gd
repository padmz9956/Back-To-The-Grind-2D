class_name InteractHint
extends CanvasLayer

## A small chip at the bottom of the screen that says what the interact key will
## do where the hero stands, so a bed or a computer is not guessed at.
##
## WHY IT NAMES THE KEY: interact is rebindable in the options screen, so the
## chip reads the binding the player gave it from InputMap rather than printing a
## letter that a rebind would make wrong.
##
## WHY IT IS A CHIP, NOT A PROMPT: it never takes input and never stops the
## hero. It is a sign under the picture, like the area name above it, and it
## follows the same theme chip so the two read as one set.
##
## An area owns one and shows it by walking up to a thing: this script only says
## how the sign looks and how to put a line on it.

const THEME := preload("res://resources/ui/retro_theme.tres")

## Up from the bottom edge, clear of the XP chip in the corner.
const BOTTOM_OFFSET: float = 54.0
const ACTION: StringName = &"interact"

var _panel: PanelContainer = null
var _label: Label = null
## The line already on the chip: a second call with the same line does nothing,
## so an area may ask every frame without rebuilding the text.
var _shown: String = ""

func _ready() -> void:
	# Above the world and the corner chips (90), below the menus (110 and up).
	layer = 96
	visible = false
	_build()

func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.theme = THEME
	# The chip the money, clock and area name use, so the set matches.
	_panel.theme_type_variation = &"MoneyChip"
	# Anchored on the centre line with no width of its own, like the area name:
	# the container takes the line's width and grows both ways.
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_top = -BOTTOM_OFFSET
	_panel.offset_bottom = -BOTTOM_OFFSET
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_panel)

	_label = Label.new()
	_label.name = "Action"
	_label.theme_type_variation = &"AccentLabel"
	_label.add_theme_font_size_override("font_size", 12)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_label)

## Put `action` on the chip as "E  SLEEP IN BED". An empty `action` hides it, so
## an area can pass the thing in reach or nothing at all.
func show_action(action: String) -> void:
	if action.is_empty():
		hide_action()
		return
	var line: String = "%s  %s" % [_key_name(), action.to_upper()]
	if line == _shown and visible:
		return
	_shown = line
	_label.text = line
	visible = true

func hide_action() -> void:
	if not visible and _shown.is_empty():
		return
	_shown = ""
	visible = false

## The key the interact action is bound to, keyboard first because that is what
## most players look at, and a pad button when there is no key. "INTERACT" is
## the last resort, so the chip never reads as an empty box.
func _key_name() -> String:
	if not InputMap.has_action(ACTION):
		return "INTERACT"
	for event in InputMap.action_get_events(ACTION):
		if event is InputEventKey:
			var key: InputEventKey = event
			var code: Key = key.physical_keycode if key.physical_keycode != 0 else key.keycode
			return _key_label(code)
	for event in InputMap.action_get_events(ACTION):
		if event is InputEventJoypadButton:
			return "PAD %d" % int((event as InputEventJoypadButton).button_index)
	return "INTERACT"

## The key's own name, in the words the options screen uses, rather than the
## engine's: "Space" and "Enter" read badly on a chip beside the action.
func _key_label(code: Key) -> String:
	match code:
		KEY_SPACE:
			return "SPACE"
		KEY_ENTER, KEY_KP_ENTER:
			return "ENTER"
		KEY_ESCAPE:
			return "ESC"
	return OS.get_keycode_string(code).to_upper()
