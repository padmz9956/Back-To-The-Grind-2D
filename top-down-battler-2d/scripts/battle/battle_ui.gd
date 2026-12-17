extends Node

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const InventoryEntry := preload("res://scripts/items/inventory_entry.gd")

## The battle's screen: the message line, both health bars, the command menu, the
## move list, the bag list and the game-over panel that live in battle.tscn.
##
## IT HOLDS NO RULE AND NO TIMER. It reports what the player picked —
## fight_requested, bag_requested, run_requested, run_focused, move_chosen,
## item_chosen, title_requested — and battle_controller decides what that means.
## Every wait, the turn order, the damage and the XP stay in the controller, so
## there is never a second clock running the fight.
##
## THE NODE PATHS ARE WRITTEN ONCE, in bind(): the controller builds one instance
## and hands it the scene's UI root, so this file is the only place that knows
## what the panels are called.
##
## STYLE: the flat gold focus row that battle.tscn's command buttons use. The
## move list and the bag list read as one panel because both are built by the
## same _menu_button(), which is also the one copy of that styling.

signal fight_requested
signal bag_requested
signal run_requested
## RUN took the focus: the controller says the odds, which only it knows.
signal run_focused
signal move_chosen(move_name)
signal item_chosen(entry)
signal title_requested

## The focus highlight and the ink on the move and bag rows, from battle.tscn's
## command buttons.
const FOCUS_GOLD: Color = Color(0.99, 0.9, 0.55)
const INK: Color = Color(0.145, 0.141, 0.125)
## A move's power and hit chance are printed by the message line, because the
## move panel is 234 px wide and a name with its numbers does not fit in it.
const MOVE_REGISTRY := preload("res://scripts/battle/move_registry.gd")

var _opponent_name: Label = null
var _opponent_level: Label = null
var _opponent_hp: ProgressBar = null

var _player_name: Label = null
var _player_level: Label = null
var _player_hp: ProgressBar = null
var _player_hp_text: Label = null
var _exp: ProgressBar = null

var _message: Label = null
var _command_panel: Control = null
var _command_grid: GridContainer = null
var _fight: Button = null
var _bag: Button = null
var _run: Button = null
var _move_panel: Control = null
var _move_grid: GridContainer = null
# The bag list is filled from Inventory when it opens: a ScrollContainer because
# an 8x6 bag can hold more usable items than one 112-pixel-tall panel shows, and
# follow_focus so the arrow keys / D-pad scroll to whatever they moved onto.
var _bag_panel: Control = null
var _bag_list: VBoxContainer = null
var _game_over: Control = null
var _title: Button = null

## Hand over the scene's UI root and take the panels from it. Called once, before
## the first fight: the panels start as the fight needs them, and every command
## button is wired here.
func bind(ui_root: Control) -> void:
	_opponent_name = ui_root.get_node("OpponentPanel/OpponentName")
	_opponent_level = ui_root.get_node("OpponentPanel/OpponentLevel")
	_opponent_hp = ui_root.get_node("OpponentPanel/OpponentHP")

	_player_name = ui_root.get_node("PlayerPanel/PlayerName")
	_player_level = ui_root.get_node("PlayerPanel/PlayerLevel")
	_player_hp = ui_root.get_node("PlayerPanel/PlayerHP")
	_player_hp_text = ui_root.get_node("PlayerPanel/PlayerHPText")
	_exp = ui_root.get_node("PlayerPanel/ExpBar")

	_message = ui_root.get_node("MessagePanel/Message")
	_command_panel = ui_root.get_node("CommandPanel")
	_command_grid = ui_root.get_node("CommandPanel/CommandGrid")
	_fight = ui_root.get_node("CommandPanel/CommandGrid/FightButton")
	_bag = ui_root.get_node("CommandPanel/CommandGrid/BagButton")
	_run = ui_root.get_node("CommandPanel/CommandGrid/RunButton")
	_move_panel = ui_root.get_node("MovePanel")
	_move_grid = ui_root.get_node("MovePanel/MoveGrid")
	_bag_panel = ui_root.get_node("BagPanel")
	_bag_list = ui_root.get_node("BagPanel/Scroll/BagList")
	_game_over = ui_root.get_node("GameOverPanel")
	_title = ui_root.get_node("GameOverPanel/TitleButton")

	# The fight opens on the command menu, so the rest start hidden. The panels
	# are only ever hidden, never freed: a second turn rebuilds their rows.
	_game_over.visible = false
	_move_panel.visible = false
	_bag_panel.visible = false
	_command_panel.visible = true

	_fight.pressed.connect(_on_fight_pressed)
	_bag.pressed.connect(_on_bag_pressed)
	_run.pressed.connect(_on_run_pressed)
	# The row says its odds the moment it is under the cursor or the D-pad.
	_run.focus_entered.connect(run_focused.emit)
	_run.mouse_entered.connect(_run.grab_focus)
	_title.pressed.connect(_on_title_pressed)

# --- Message ------------------------------------------------------------

func say(text: String) -> void:
	_message.text = text

## The hero's name as the panels print it.
static func display_name(fighter) -> String:
	return str(fighter.name).to_upper()

# --- Menus --------------------------------------------------------------

## The command menu, with the player's turn question in the message line. Both
## grids are enabled here: leaving the moves disabled would grey out every
## attack on the turn after a resolved one.
func show_commands(fighter) -> void:
	_move_panel.visible = false
	hide_bag()
	_command_panel.visible = true
	set_menus_enabled(true)
	_fight.grab_focus()
	say("What will " + display_name(fighter) + " do?")

func show_moves() -> void:
	hide_bag()
	_command_panel.visible = false
	_move_panel.visible = true
	focus_first_move()

func hide_moves() -> void:
	_move_panel.visible = false

## Made visible before the rows are built, so grabbing the focus lands on a
## control that is in a visible tree.
func show_bag(entries: Array[InventoryEntry]) -> void:
	_bag_panel.visible = true
	_command_panel.visible = false
	_fill_bag(entries)

func hide_bag() -> void:
	_bag_panel.visible = false

## True while a menu the player can back out of is up.
func is_menu_open() -> bool:
	return _move_panel.visible or _bag_panel.visible

# --- Rows ---------------------------------------------------------------

## One button per move the player's fighter can use, rebuilt for each fight.
## The focus line says the numbers, so a name is never all a player gets.
func create_move_buttons(moves) -> void:
	for child in _move_grid.get_children():
		_move_grid.remove_child(child)
		child.queue_free()

	for move_name in moves:
		var button := _menu_button(move_name)
		button.pressed.connect(_choose_move.bind(move_name))
		button.focus_entered.connect(show_move_info.bind(move_name))
		button.mouse_entered.connect(button.grab_focus)
		_move_grid.add_child(button)

## The focused move's power and chance, in the one panel wide enough for it:
## "KICK - POWER 40 - HIT 85%".
func show_move_info(move_name) -> void:
	say("%s - %s" % [String(move_name).to_upper(), MOVE_REGISTRY.summary(move_name)])

## One button per usable stack, rebuilt on every opening: an item used last turn
## may be gone, and a button must never point at a stale entry.
func _fill_bag(entries: Array[InventoryEntry]) -> void:
	for child in _bag_list.get_children():
		_bag_list.remove_child(child)
		child.queue_free()

	for entry in entries:
		var button := _menu_button(entry.label())
		# A long item name is clipped rather than widening the panel.
		button.clip_text = true
		button.pressed.connect(_choose_item.bind(entry))
		_bag_list.add_child(button)

	var first := _bag_list.get_child(0) as Button
	if first != null:
		first.grab_focus()

func _choose_move(move_name) -> void:
	move_chosen.emit(move_name)

func _choose_item(entry: InventoryEntry) -> void:
	item_chosen.emit(entry)

## The flat gold row both lists use, so the two menus read as one panel.
func _menu_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 16)
	for slot in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(slot, INK)
	button.flat = true
	var focus_style: StyleBoxFlat = _button_style(FOCUS_GOLD)
	for slot in ["hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(slot, focus_style)
	return button

# Matches the focus highlight on the command buttons in battle.tscn.
func _button_style(bg: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = INK
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	return style

# Disabling a button drops focus, so it has to be handed back whenever the
# player's turn returns or the D-pad / arrow keys stop working mid-fight.
func focus_first_move() -> void:
	for child in _move_grid.get_children():
		if child is Button and not child.disabled:
			child.grab_focus()
			return

## Grey out every command while a turn resolves: a press during the opponent's
## answer must not start a second one.
func set_menus_enabled(enabled: bool) -> void:
	_set_grid_enabled(_command_grid, enabled)
	_set_grid_enabled(_move_grid, enabled)
	# Item buttons are built per opening, but a turn that started while the list
	# was open would otherwise leave clickable buttons behind it.
	for child in _bag_list.get_children():
		if child is Button:
			child.disabled = not enabled

func _set_grid_enabled(grid: GridContainer, enabled: bool) -> void:
	for child in grid.get_children():
		if child is Button:
			child.disabled = not enabled

# --- Numbers and panels -------------------------------------------------

func refresh_player(fighter) -> void:
	var hp: int = max(0, int(fighter.current_hp))
	_player_name.text = display_name(fighter)
	_player_level.text = "Lv." + str(fighter.level)
	_player_hp.max_value = float(fighter.max_hp)
	_player_hp.value = float(hp)
	_player_hp_text.text = str(hp) + "/" + str(fighter.max_hp)
	# The one XP target in the game: Game's level-up loop asks the same function,
	# so the bar can never fill to a number the game does not pay out at.
	var exp_needed: int = int(Game.exp_to_next_level())
	_exp.max_value = float(exp_needed)
	_exp.value = float(clampi(int(fighter.exp), 0, exp_needed))

func refresh_opponent(fighter) -> void:
	_opponent_name.text = display_name(fighter)
	_opponent_level.text = "Lv." + str(fighter.level)
	_opponent_hp.max_value = float(fighter.max_hp)
	_opponent_hp.value = float(max(0, int(fighter.current_hp)))

## Only the bar moves here: the hit itself and the line about it are the
## controller's, so the message a player reads is written in one place.
func show_hero_hp(fighter) -> void:
	_player_hp.value = float(max(0, int(fighter.current_hp)))
	_player_hp_text.text = str(max(0, int(fighter.current_hp))) + "/" + str(fighter.max_hp)

func show_opponent_hp(fighter) -> void:
	_opponent_hp.value = float(max(0, int(fighter.current_hp)))

func show_game_over() -> void:
	_command_panel.visible = false
	_move_panel.visible = false
	hide_bag()
	_game_over.visible = true
	_title.grab_focus()

# --- Command buttons ----------------------------------------------------

func _on_fight_pressed() -> void:
	fight_requested.emit()

func _on_bag_pressed() -> void:
	bag_requested.emit()

func _on_run_pressed() -> void:
	run_requested.emit()

func _on_title_pressed() -> void:
	title_requested.emit()
