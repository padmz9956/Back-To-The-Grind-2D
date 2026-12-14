extends CanvasLayer

## The shared body of the street chips: the money, the weekly bill and the level
## and XP. Each one is a row of the theme's chip box in the left margin, on a
## layer above the world and below the pause menu, and each comes off the screen
## while a menu or a battle holds the clock.
##
## A subclass says what it prints and where its row sits, then redraws its text:
## _build() makes the panel and its labels, _connect_sources() follows the
## autoload that owns the numbers, and refresh() writes the words. The box, the
## theme, the layer and the hiding are not repeated in the three chips.
##
## The chips extend this by path, not by a class name: a headless run reads the
## class names the editor wrote last, so a new name would be unknown until the
## project is opened in the editor.

## The chip's box, the labels' sizes and colours and the flash tints all come
## from the theme, so every chip is restyled with the menus.
const THEME := preload("res://resources/ui/retro_theme.tres")

## Above the world, below the pause menu (120) and the battle's own walks.
const LAYER: int = 90

## Clock holds that take a chip off the screen: a menu prints its own numbers, a
## battle draws its bars over these corners, the shop counter dims them, and the
## opening cutscene has no run to report yet (scripts/intro.gd).
const HIDDEN_WHILE: Array[StringName] = [&"menu", &"battle", &"shop_menu", &"cutscene"]

## The chip's box in the left margin: 10 px in, 158 px wide, and a 30 px row that
## a chip with more lines pushes out from its edge (the bills' two lines make 41).
## Rows in the top corner start at 10 and 44, so they keep a 4 px gap; the level
## chip measures the same 44 up from the bottom edge.
const CHIP_LEFT: float = 10.0
const CHIP_WIDTH: float = 158.0
const CHIP_HEIGHT: float = 30.0

func _ready() -> void:
	layer = LAYER
	# A chip that animates has to keep going in a paused shop menu.
	process_mode = Node.PROCESS_MODE_ALWAYS if _runs_while_paused() else Node.PROCESS_MODE_INHERIT
	_build()
	_connect_sources()
	var clock: Node = _clock()
	if clock != null:
		clock.time_paused.connect(_on_time_paused)
	refresh()

## The chip's panel: the theme's chip box in the left margin. `top` is the
## distance from the screen edge to the top of the row. With `from_bottom` the
## chip hangs on the bottom edge instead, and grows upwards, so a line added
## later stays on screen rather than running past the edge. `width` lets a chip
## with less to say take less of the street: the meters draw icons, not words.
func _build_panel(top: float, from_bottom: bool = false,
		width: float = CHIP_WIDTH) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.offset_left = CHIP_LEFT
	panel.offset_right = CHIP_LEFT + width
	panel.theme = THEME
	panel.theme_type_variation = &"MoneyChip"
	# A chip on the bottom edge measures the same numbers up from it, so its box is
	# the top chip's with the sign flipped.
	var step: float = -1.0 if from_bottom else 1.0
	panel.offset_top = step * top
	panel.offset_bottom = panel.offset_top + CHIP_HEIGHT
	if from_bottom:
		panel.anchor_top = 1.0
		panel.anchor_bottom = 1.0
		# The top chips grow downwards, which is the default.
		panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(panel)
	return panel

## The stack a chip's lines sit in: no gap, because each label carries its own
## height through the theme's line spacing.
func _build_column(panel: PanelContainer) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)
	return column

## On screen unless a hold that claims the corner is open, and unless the chip's
## owner has switched it off (the money chip can be turned off).
func _sync_visibility() -> void:
	visible = _chip_allowed() and not _corner_is_busy()

## True while a menu or a battle holds the clock. The battle scene's TimeBlock
## names itself "battle", so a fight needs no code here: the chip comes back when
## that hold is released on the way to the overworld.
func _corner_is_busy() -> bool:
	var clock: Node = _clock()
	if clock == null:
		return false
	for reason in clock.blocked_reasons():
		if HIDDEN_WHILE.has(reason):
			return true
	return false

func _clock() -> Node:
	return get_node_or_null("/root/GameClock")

func _on_time_paused(_paused: bool) -> void:
	# A menu or a battle opening or closing is what changes whether it belongs.
	_sync_visibility()

# --- What a subclass fills in -------------------------------------------

## Make the panel with _build_panel and put its labels in it.
func _build() -> void:
	pass

## Follow the autoload that owns the numbers. A missing one leaves the chip
## empty, so this warns instead of failing.
func _connect_sources() -> void:
	pass

## Write the words, then call _sync_visibility.
func refresh() -> void:
	pass

## Override to keep a chip that animates running while a menu pauses the tree.
func _runs_while_paused() -> bool:
	return false

## Override to let the chip's owner switch it off.
func _chip_allowed() -> bool:
	return true
