extends CanvasLayer

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const UiSound := preload("res://scripts/ui/ui_sound.gd")

## The pause menu: a Pokémon-style column of options with a cursor arrow beside
## whichever one is selected, and a panel showing the clock, the money, the
## weekly bill and where the player is.
##
## NO PAY BILLS ROW: the bill is paid from a screen with a keypad — the phone's
## BILLS app or the computer on his desk — so this menu only says what is owed.
##
## Opened with `menu_open` (Esc / Tab / pad Start by default, rebindable in the
## options screen) in any gameplay scene, and it freezes both the game and the
## clock: the tree is paused, and &"menu" is blocked on GameClock so the small
## clock and money widgets step aside for the menu's own bigger readout.
##
## An autoload, so every area gets it without a node in each scene, and it stays
## out of the title screen's way: with no run to pause, the open key does nothing
## there and the title menu's own buttons keep the focus. Battle counts as
## gameplay, but its own menus consume Esc before it reaches here.
##
## STYLE: the whole menu takes resources/ui/retro_theme.tres — buttons, panels,
## labels, the popup and the dim behind it (the theme's DimOverlay variation, the
## same one the bag and the options panel dim with) all come from that one file,
## so restyling the menu is editing the theme, not this script.
##
## PROCESS_MODE_ALWAYS is load-bearing: a paused tree stops processing for
## everything else, and without it this menu could neither take input nor draw.

const OPTIONS_MENU := preload("res://scripts/ui/options_menu.gd")
const INVENTORY_SCREEN := preload("res://scripts/ui/inventory_screen.gd")
const SKILLS_SCREEN := preload("res://scripts/ui/skills_screen.gd")
const MOVES_SCREEN := preload("res://scripts/ui/moves_screen.gd")
const STATUS_SCREEN := preload("res://scripts/ui/status_screen.gd")
const THEME := preload("res://resources/ui/retro_theme.tres")
## The one-menu rule: while a shop counter, an NPC's choices or a conversation
## is up, this menu must not open on top of it.
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")

const MAIN_MENU_SCENE: String = "res://scenes/main_menu.tscn"
## The time-block reason a menu uses; the clock HUD and money HUD both read it.
const MENU_REASON: StringName = &"menu"

const OPTION_SIZE: int = 15
const INFO_WIDTH: float = 210.0

## In visual order. `id` is what the press handler switches on, so the labels and
## the order can change without touching the wiring.
const OPTIONS: Array[Dictionary] = [
	{"id": &"bag", "label": "BAG"},
	{"id": &"status", "label": "STATUS"},
	{"id": &"skills", "label": "SKILLS"},
	{"id": &"moves", "label": "MOVES"},
	{"id": &"save", "label": "SAVE"},
	{"id": &"settings", "label": "SETTINGS"},
	{"id": &"title", "label": "MAIN MENU"},
	{"id": &"close", "label": "CLOSE"},
]

var _root: Control = null
var _options: Control = null
var _bag: Control = null
var _skills: Control = null
## The four equipped moves and the learned pool, as the MOVES window draws them.
var _moves: Control = null
## The row that opened the window on show, so closing it puts the focus back.
var _screen_from: Button = null
var _status: Control = null
var _toast: Label = null
var _arrow_labels: Array[Label] = []
var _buttons: Array[Button] = []
var _open: bool = false
## The right-hand readout: the clock, the money, the bill, the meters and the
## place. STATUS opens its own window over the menu, the way BAG and SKILLS do.
var _info_clock: Label = null
var _info_money: Label = null
var _info_bills: Label = null
var _info_place: Label = null
## FOOD / DRINK / REST, on the same panel: the menu is where a player plans the
## week, so the numbers that decide it sit beside the money.
var _info_needs: Label = null
## The red a late bill is printed in, the theme's own "money going out" colour.
var _late_tint: Color = THEME.get_color(&"spend_color", &"WalletHud")

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false

# --- Building -----------------------------------------------------------
func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = THEME
	add_child(_root)

	# A Panel, not a ColorRect, so the dim's colour comes from the theme like
	# everything else on this menu.
	var dim := Panel.new()
	dim.name = "Dim"
	dim.theme_type_variation = &"DimOverlay"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	var centre := CenterContainer.new()
	centre.name = "Centre"
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_PASS
	_root.add_child(centre)

	var row := HBoxContainer.new()
	row.name = "Row"
	row.add_theme_constant_override("separation", 10)
	centre.add_child(row)

	_build_menu_panel(row)
	_build_info_panel(row)

	_toast = Label.new()
	_toast.name = "Toast"
	_toast.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_toast.offset_top = -34.0
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 12)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_toast)

	# Both screens are built once and hidden until asked for. They are siblings of
	# the menu root, so they draw over it on this same layer.
	_options = OPTIONS_MENU.new()
	_options.name = "OptionsMenu"
	_options.opened_from = _buttons[0]
	add_child(_options)

	_bag = INVENTORY_SCREEN.new()
	_bag.name = "Bag"
	_bag.closed.connect(_on_screen_closed)
	add_child(_bag)

	_skills = SKILLS_SCREEN.new()
	_skills.name = "Skills"
	_skills.closed.connect(_on_screen_closed)
	add_child(_skills)

	_moves = MOVES_SCREEN.new()
	_moves.name = "Moves"
	_moves.closed.connect(_on_screen_closed)
	add_child(_moves)

	_status = STATUS_SCREEN.new()
	_status.name = "Status"
	_status.closed.connect(_on_screen_closed)
	add_child(_status)

	_chain_focus()

func _build_menu_panel(parent: Node) -> void:
	var panel := PanelContainer.new()
	panel.name = "MenuPanel"
	panel.custom_minimum_size = Vector2(232, 0)
	parent.add_child(panel)

	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)

	var title := Label.new()
	title.name = "Title"
	title.text = "MENU"
	# The theme's gold title, the same variation the options panel and the bag
	# use, so every overlay announces itself in the same colour and size.
	title.theme_type_variation = &"MenuTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	for entry in OPTIONS:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 4)
		column.add_child(line)

		# The cursor arrow: one label per row, shown only beside the focused
		# option. It sits outside the button so pressing a row cannot move it.
		var arrow := Label.new()
		arrow.text = "▶"
		arrow.custom_minimum_size = Vector2(14, 0)
		arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		arrow.visible = false
		line.add_child(arrow)
		_arrow_labels.append(arrow)

		var button := Button.new()
		button.name = "%sButton" % String(entry["id"]).capitalize()
		button.text = String(entry["label"])
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 31)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", OPTION_SIZE)
		var index: int = _buttons.size()
		button.pressed.connect(_on_option_pressed.bind(entry["id"]))
		button.focus_entered.connect(_on_row_focused.bind(index))
		# Focus follows the mouse on hover, the way a console menu feels: moving
		# the pointer moves the arrow.
		button.mouse_entered.connect(button.grab_focus)
		line.add_child(button)
		_buttons.append(button)

	var hint := Label.new()
	hint.text = "ESC  CLOSE"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 10)
	column.add_child(hint)

func _build_info_panel(parent: Node) -> void:
	var panel := PanelContainer.new()
	panel.name = "InfoPanel"
	panel.custom_minimum_size = Vector2(INFO_WIDTH, 0)
	parent.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)

	_info_clock = Label.new()
	_info_clock.name = "Clock"
	_info_clock.add_theme_font_size_override("font_size", 17)
	column.add_child(_info_clock)

	_info_money = Label.new()
	_info_money.name = "Money"
	_info_money.add_theme_font_size_override("font_size", 13)
	column.add_child(_info_money)

	# The weekly bill lives beside the money: it is the reason to keep earning.
	_info_bills = Label.new()
	_info_bills.name = "Bills"
	_info_bills.add_theme_font_size_override("font_size", 11)
	_info_bills.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_info_bills)

	_info_needs = Label.new()
	_info_needs.name = "Needs"
	_info_needs.add_theme_font_size_override("font_size", 11)
	_info_needs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_info_needs)

	_info_place = Label.new()
	_info_place.name = "Place"
	_info_place.add_theme_font_size_override("font_size", 11)
	_info_place.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_info_place)

func _chain_focus() -> void:
	for index in _buttons.size():
		var button: Button = _buttons[index]
		button.focus_next = _buttons[(index + 1) % _buttons.size()].get_path()
		button.focus_previous = _buttons[(index - 1 + _buttons.size()) % _buttons.size()].get_path()

# --- Opening and closing ------------------------------------------------
## True everywhere except the title screen, which has nothing to pause and whose
## open key belongs to the title menu itself, and except while another menu is
## holding the screen — only one menu is ever up.
func _can_pause() -> bool:
	if UI_MODAL.is_held():
		return false
	var scene: Node = get_tree().current_scene
	if scene == null:
		return false
	return scene.scene_file_path != MAIN_MENU_SCENE

func open() -> void:
	if _open or not _can_pause():
		return
	_open = true
	visible = true
	_root.visible = true
	get_tree().paused = true
	# The small HUDs step aside for this menu's own clock and money readout.
	EventBus.time_block_requested.emit(MENU_REASON)
	_refresh_info()
	_toast.text = ""
	_buttons[0].grab_focus()

func close() -> void:
	if not _open:
		return
	_open = false
	if _options.visible:
		_options.close()
	if _bag.visible:
		# close(), not visible = false: the bag puts a carried item back when it
		# closes, and hiding it from here would leave that item in limbo.
		_bag.close()
	if _skills.visible:
		_skills.close()
	if _status.visible:
		_status.close()
	visible = false
	get_tree().paused = false
	EventBus.time_unblock_requested.emit(MENU_REASON)
	UiSound.play(UiSound.CANCEL)

func _on_row_focused(index: int) -> void:
	for i in _arrow_labels.size():
		_arrow_labels[i].visible = i == index
	UiSound.play(UiSound.CURSOR)

# --- The right-hand readout ---------------------------------------------
func _refresh_info() -> void:
	var clock: Node = get_node_or_null("/root/GameClock")
	_info_clock.text = String(clock.clock_text()) if clock != null else "—"
	var wallet: Node = get_node_or_null("/root/Wallet")
	_info_money.text = String(wallet.money_text()) if wallet != null else "—"
	var game: Node = get_node_or_null("/root/Game")
	_info_place.text = String(game.current_location).capitalize() if game != null else ""
	var needs: Node = get_node_or_null("/root/Needs")
	if needs != null:
		_info_needs.text = String(needs.summary())
		# The same red a late bill gets, so a meter that needs feeding is read
		# from this page without comparing three numbers.
		_info_needs.modulate = _late_tint if bool(needs.any_low()) else Color.WHITE
	else:
		_info_needs.text = ""
	var bills: Node = get_node_or_null("/root/Bills")
	if bills != null:
		_info_bills.text = String(bills.bill_text()) + "\n" + String(bills.due_text())
		_info_bills.modulate = _late_tint if bills.is_late() else Color.WHITE

# --- Options ------------------------------------------------------------
func _on_option_pressed(id: StringName) -> void:
	UiSound.play(UiSound.SELECT)
	match id:
		&"bag":
			open_bag()
		&"status":
			open_status()
		&"skills":
			open_skills()
		&"moves":
			open_moves()
		&"save":
			_save()
		&"settings":
			open_options()
		&"title":
			_on_main_menu_pressed()
		&"close":
			close()

func open_bag() -> void:
	_show_screen(_bag, &"bag")

func open_skills() -> void:
	_show_screen(_skills, &"skills")

func open_moves() -> void:
	_show_screen(_moves, &"moves")

func open_status() -> void:
	_show_screen(_status, &"status")

## ONE WAY IN AND ONE WAY BACK for every full-screen window: the menu steps
## back while a window is up, and a closed window hands the focus to the row that
## opened it, so a second press reopens it.
func _show_screen(screen: Control, row_id: StringName) -> void:
	if not _open:
		return
	_root.visible = false
	_screen_from = _row_button(row_id)
	screen.call("open")

func _on_screen_closed() -> void:
	if not _open:
		return
	_root.visible = true
	_refresh_info()
	if _screen_from != null and is_instance_valid(_screen_from):
		_screen_from.grab_focus()

## The button a row id belongs to, asked of the one list that names them, so a
## row added or moved cannot leave a handler pointing at its neighbour.
func _row_button(row_id: StringName) -> Button:
	for index in OPTIONS.size():
		if StringName(OPTIONS[index]["id"]) == row_id:
			return _buttons[index]
	return null

func open_options() -> void:
	if not _open:
		return
	_options.open()

func _save() -> void:
	var save_system: Node = get_node_or_null("/root/SaveSystem")
	if save_system == null:
		_toast.text = "SAVING IS NOT SET UP"
		return
	var ok: bool = bool(save_system.save_game())
	_toast.text = "GAME SAVED" if ok else "COULD NOT SAVE"

func _on_main_menu_pressed() -> void:
	# Leave the tree unpaused first: the title menu must not inherit a frozen
	# tree from the area that was being played.
	close()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)

# --- Input --------------------------------------------------------------
## The open key (Tab, pad Start, or whatever it is rebound to) has to be taken
## here, before the GUI: Tab is the engine's "next control" key, and the focus
## system would eat it before _unhandled_input ever ran. Esc is left to
## _unhandled_input on purpose, so a battle submenu or the options panel still
## gets its chance to close first.
func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("menu_open"):
		return
	if event.is_action_pressed("ui_cancel"):
		return
	if _options.visible or _bag.visible or _skills.visible or _status.visible:
		return
	if _open:
		close()
	elif _can_pause():
		open()
	else:
		return
	get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	var wants_menu: bool = event.is_action_pressed("menu_open") \
		or event.is_action_pressed("ui_cancel")
	if not wants_menu:
		return
	# The bag and the options panel close themselves on the same key in _input
	# and mark the press handled, so by the time this runs it is only ever this
	# menu's turn. The visible checks are a second guard in case that order
	# changes.
	if _options.visible or _bag.visible or _skills.visible or _status.visible:
		return
	if not _open and not _can_pause():
		return
	if _open:
		close()
	else:
		open()
	get_viewport().set_input_as_handled()

