extends Control

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const UiSound := preload("res://scripts/ui/ui_sound.gd")

## The computer on Theodore's bedroom desk: a pixel screen that fills the page
## like a monitor, with a desktop on it.
##
## THREE APPS SO FAR: NOTES opens in a window on the desktop and closes back to
## it, MAIL lists the run's letters and opens one, and BILLS pays what is owed.
## Each reads the run at the moment it opens, from run_copy.gd — the same file
## the phone reads — plus Wallet, Bills, Game and the phrase table, so the
## screens cannot say different things. Every other icon still only names itself
## in the status bar, and each new app is one branch in _on_icon().
##
## ONE DESKTOP, DRAWN: the wallpaper, the icons and the case are drawn here with
## the theme's colours, so the screen has a pixel look without carrying bitmaps
## that the real design would replace.
##
## THE CLOCK IS THE RUN'S: the time on the desktop comes from GameClock, the same
## clock the town walks on, so the computer and the street never disagree. Time
## is stopped while the screen is up, so the line is written once when it opens.
##
## PAUSES THE CLOCK ONLY: the screen holds TimeBlock with its own reason, so the
## chips step aside and time stops while he sits at the desk, as at the stamp
## desk. The tree is not paused, so this screen keeps drawing and taking input;
## PROCESS_MODE_ALWAYS says so as well.
##
## STYLE: every colour and font comes from resources/ui/retro_theme.tres — the Pc
## colour set and the Pc* variations — so restyling the computer is editing the
## theme, not this file.

signal closed

const THEME := preload("res://resources/ui/retro_theme.tres")
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")
const TIME_BLOCK := preload("res://scripts/ui/time_block.gd")
## The letters and the run's numbers, shared with the phone, and the phrase
## table: the two screens read the same tables, so they cannot drift apart.
const RUN := preload("res://scripts/ui/run_copy.gd")
const BOSS_ARC := preload("res://scripts/world/boss_arc.gd")
const REPLY_ALL := preload("res://scripts/world/reply_all_job.gd")
const PHRASES := preload("res://scripts/social/phrases.gd")

## The clock stops for this reason while the screen is up. Its own, not the
## pause menu's, so the two cannot release each other's hold.
const BLOCK_REASON: StringName = &"pc"

# The glass and the case round it, in screen pixels at the game's 640x480 page:
# a 16 px bezel round 568x408 fills nearly the whole page, the way a desk
# monitor does when he leans in. The case is tall enough to cover the corner
# chips behind it, so the glass is the only thing on the page.
const SCREEN_SIZE := Vector2(568, 408)
const BEZEL: float = 16.0
const MONITOR_SIZE := Vector2(600, 440)

## The bar along the bottom of the glass, with the status line and the key hint.
const BAR_HEIGHT: float = 32.0
## One desktop cell: the picture, in a square the pointer or pad can land on,
## and its name under it.
const CELL_SIZE := Vector2(84, 74)
const ICON_SIZE := Vector2(40, 40)
const GRID_ORIGIN := Vector2(14, 58)
## The app window on the desktop, and the bar across its top with the title and
## the CLOSE button. It is tall enough for the longest letter.
const WINDOW_POS := Vector2(96, 34)
const WINDOW_SIZE := Vector2(440, 326)
const WINDOW_BAR_HEIGHT: float = 28.0

## What the status bar says before an icon is chosen.
const NOTE_IDLE: String = "SELECT AN ICON"
## What an icon says until its app is built.
const NOTE_EMPTY: String = "NOT INSTALLED YET"


## The desktop, in the order the grid fills. A new app is one line here and one
## builder in _on_icon(); until then the icon names itself in the status bar.
const APPS: Array[Dictionary] = [
	{"id": &"files", "label": "FILES", "icon": &"folder"},
	{"id": &"notes", "label": "NOTES", "icon": &"page"},
	{"id": &"mail", "label": "MAIL", "icon": &"envelope"},
	{"id": &"bills", "label": "BILLS", "icon": &"bill"},
	{"id": &"web", "label": "WEB", "icon": &"globe"},
	{"id": &"games", "label": "GAMES", "icon": &"pad"},
	{"id": &"settings", "label": "SETTINGS", "icon": &"gear"},
]

var _status: Label = null
var _clock: Label = null
## The icon the pad starts on. The rest are reached from it with the arrows.
var _first_icon: Button = null
## The app window and its body. Empty on the desktop.
var _app_window: Panel = null
var _window_title: Label = null
var _app_body: VBoxContainer = null
var _close_button: Button = null
## The icon that opened the window, so closing it puts the focus back there.
var _opened_icon: Button = null
## The line the bills window writes after a payment attempt.
var _bill_note: Label = null
## REPLY ALL's thread, kept while the screen lives so a re-open keeps progress,
## and the last answer's line (cleared, or wrong tone and the bill for it).
var _thread = null
var _thread_feedback: String = ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Anchors and offsets both, so the page-sized root follows the window without
	# a resize signal: the dim and the centre box below it size from this rect.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = THEME
	_build()
	visible = false

	var block: Node = TIME_BLOCK.new()
	block.name = "TimeBlock"
	block.reason = BLOCK_REASON
	block.mode = TIME_BLOCK.MODE_PARENT_VISIBLE
	add_child(block)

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

	# The case: a beige box with square corners, so the glass reads as a monitor
	# from the era the rest of the art comes from.
	var monitor := Panel.new()
	monitor.name = "Monitor"
	monitor.theme_type_variation = &"PcShell"
	monitor.custom_minimum_size = MONITOR_SIZE
	monitor.mouse_filter = Control.MOUSE_FILTER_STOP
	centre.add_child(monitor)

	var glass := Panel.new()
	glass.name = "Glass"
	glass.theme_type_variation = &"PcScreen"
	glass.position = Vector2(BEZEL, BEZEL)
	glass.size = SCREEN_SIZE
	glass.clip_contents = true
	glass.mouse_filter = Control.MOUSE_FILTER_STOP
	monitor.add_child(glass)

	_build_desktop(glass)
	_build_window(glass)
	_build_bar(glass)

	# The scanlines go on last, over the icons and the bar, so the whole glass
	# carries the same stripes. They take no input.
	var scan := PcScanlines.new()
	scan.name = "Scanlines"
	scan.size = SCREEN_SIZE
	scan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glass.add_child(scan)

func _build_desktop(glass: Panel) -> void:
	var wall := PcWallpaper.new()
	wall.name = "Wallpaper"
	wall.size = SCREEN_SIZE
	wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glass.add_child(wall)

	# The time, in the corner the taskbar clock sits in on a desktop of the
	# period. Anchored right so its own width does not matter.
	_clock = Label.new()
	_clock.name = "Clock"
	_clock.theme_type_variation = &"PhoneTitle"
	_clock.add_theme_font_size_override("font_size", 11)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock.anchor_left = 1.0
	_clock.anchor_right = 1.0
	_clock.offset_left = -170.0
	_clock.offset_right = -16.0
	_clock.offset_top = 12.0
	glass.add_child(_clock)

	var grid := GridContainer.new()
	grid.name = "Apps"
	grid.columns = 2
	grid.position = GRID_ORIGIN
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 8)
	glass.add_child(grid)

	for app in APPS:
		grid.add_child(_build_cell(app))

## One desktop cell: a square the pointer or the pad can land on, the picture
## inside it, and its name under it.
func _build_cell(app: Dictionary) -> Control:
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", 2)
	cell.custom_minimum_size = CELL_SIZE

	var button := Button.new()
	button.name = "%sIcon" % String(app["id"]).capitalize()
	button.theme_type_variation = &"PcIcon"
	button.custom_minimum_size = Vector2(64, 56)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(_on_icon.bind(app, button))
	# Focus follows the pointer, the way the pause menu's rows do.
	button.mouse_entered.connect(button.grab_focus)
	cell.add_child(button)
	# The pad starts on the first icon built.
	if _first_icon == null:
		_first_icon = button

	var shape := PcIconShape.new()
	shape.name = "Picture"
	shape.kind = app["icon"]
	shape.position = Vector2((button.custom_minimum_size.x - ICON_SIZE.x) * 0.5, 8)
	shape.size = ICON_SIZE
	shape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(shape)

	var label := Label.new()
	label.theme_type_variation = &"AccentLabel"
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_constant_override("outline_size", 0)
	label.text = String(app["label"])
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.add_child(label)
	return cell

## The app window: a title bar with the app's name and a CLOSE button, and a
## body that is filled when the app opens. It starts shut.
func _build_window(glass: Panel) -> void:
	_app_window = Panel.new()
	_app_window.name = "AppWindow"
	_app_window.theme_type_variation = &"PcWindow"
	_app_window.position = WINDOW_POS
	_app_window.size = WINDOW_SIZE
	_app_window.mouse_filter = Control.MOUSE_FILTER_STOP
	glass.add_child(_app_window)

	var bar := Panel.new()
	bar.name = "TitleBar"
	bar.theme_type_variation = &"PcBar"
	bar.size = Vector2(WINDOW_SIZE.x, WINDOW_BAR_HEIGHT)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_app_window.add_child(bar)

	_window_title = Label.new()
	_window_title.name = "Title"
	_window_title.theme_type_variation = &"PhoneTitle"
	_window_title.add_theme_font_size_override("font_size", 12)
	_window_title.position = Vector2(10, 5)
	bar.add_child(_window_title)

	_close_button = Button.new()
	_close_button.name = "Close"
	_close_button.theme_type_variation = &"KeyButton"
	_close_button.text = "CLOSE"
	_close_button.add_theme_font_size_override("font_size", 11)
	_close_button.position = Vector2(WINDOW_SIZE.x - 74, 3)
	_close_button.size = Vector2(68, 22)
	_close_button.pressed.connect(_close_app)
	bar.add_child(_close_button)

	_app_body = VBoxContainer.new()
	_app_body.name = "Body"
	_app_body.position = Vector2(14, WINDOW_BAR_HEIGHT + 12)
	_app_body.size = Vector2(WINDOW_SIZE.x - 28, WINDOW_SIZE.y - WINDOW_BAR_HEIGHT - 24)
	_app_body.add_theme_constant_override("separation", 7)
	_app_window.add_child(_app_body)

	_app_window.visible = false

func _build_bar(glass: Panel) -> void:
	var bar := Panel.new()
	bar.name = "StatusBar"
	bar.theme_type_variation = &"PcBar"
	bar.position = Vector2(0, SCREEN_SIZE.y - BAR_HEIGHT)
	bar.size = Vector2(SCREEN_SIZE.x, BAR_HEIGHT)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glass.add_child(bar)

	_status = Label.new()
	_status.name = "Status"
	_status.theme_type_variation = &"PhoneText"
	_status.add_theme_font_size_override("font_size", 10)
	_status.position = Vector2(10, SCREEN_SIZE.y - BAR_HEIGHT + 9)
	glass.add_child(_status)

	var hint := Label.new()
	hint.name = "Hint"
	hint.theme_type_variation = &"PhoneHint"
	# Esc is one step back from wherever he is: the app, then the monitor.
	hint.text = "ESC BACK"
	hint.position = Vector2(SCREEN_SIZE.x - 74, SCREEN_SIZE.y - BAR_HEIGHT + 13)
	glass.add_child(hint)

# --- Opening and closing -------------------------------------------------

func open() -> void:
	if visible:
		return
	_close_app()
	_status.text = NOTE_IDLE
	_clock.text = "%s  %s" % [String(GameClock.weekday_text()).to_upper(),
			String(GameClock.time_text(true))]
	visible = true
	# Only one menu at a time: the pause menu does not open over the computer.
	UI_MODAL.claim(self)
	if _first_icon != null:
		_first_icon.grab_focus.call_deferred()
	UiSound.play(UiSound.SELECT)

func close() -> void:
	if not visible:
		return
	_close_app()
	visible = false
	UI_MODAL.release(self)
	closed.emit()
	UiSound.play(UiSound.CANCEL)

## A chosen icon opens its app, or names itself and says there is nothing behind
## it yet. When an app is built, this is the one place that gives the id its
## window.
func _on_icon(app: Dictionary, icon: Button = null) -> void:
	match app["id"]:
		&"notes":
			_open_notes(icon)
		&"mail":
			_open_mail(icon)
		&"bills":
			_open_bills(icon)
		_:
			_status.text = "%s . %s" % [String(app["label"]), NOTE_EMPTY]
			UiSound.play(UiSound.SELECT)

# --- The apps -------------------------------------------------------------

func _open_notes(icon: Button = null) -> void:
	_show_window("NOTES", icon)
	# The body is rebuilt on each open, so a note is the run as it stands now:
	# the bill paid, the cash spent or the level gained since the last look.
	for note in _notes():
		_add_body_label(String(note["head"]), &"AccentLabel", 11)
		_add_body_label(String(note["text"]), &"PhoneText", 10)
	_close_button.grab_focus.call_deferred()

## The mail: the same letters the phone lists, read in a window. A letter opens
## in place of the list, and BACK returns to it.
func _open_mail(icon: Button = null) -> void:
	_show_window("MAIL", icon)
	_show_mail_list()

func _show_mail_list() -> void:
	_clear_body()
	_app_body.add_theme_constant_override("separation", 7)
	# While the boss's first task is open, the company theft thread sits at the
	# top of the list: opening it starts REPLY ALL.
	if BOSS_ARC.current_step() == BOSS_ARC.STEP_REPLY_ALL:
		var thread_row := _key_button("ThreadRow", "COMPANY THREAD  .  REPLY ALL", 32, 10)
		thread_row.pressed.connect(_open_reply_all.bind(thread_row))
		_app_body.add_child(thread_row)
	for letter in RUN.letters():
		var row := _key_button("Letter", "%s  .  %s" % [String(letter["from"]), String(letter["subject"])], 32, 10)
		row.pressed.connect(_show_letter.bind(letter))
		_app_body.add_child(row)
	(_app_body.get_child(0) as Button).grab_focus.call_deferred()

func _show_letter(letter: Dictionary) -> void:
	_clear_body()
	# Opening the boss's letter starts the company boss arc, same as the phone.
	if StringName(letter["kind"]) == &"boss":
		BOSS_ARC.open_email()
	var back := Button.new()
	back.name = "Back"
	back.theme_type_variation = &"KeyButton"
	back.text = "BACK"
	back.custom_minimum_size = Vector2(60, 22)
	back.add_theme_font_size_override("font_size", 10)
	back.pressed.connect(_show_mail_list)
	_app_body.add_child(back)

	_add_body_label("FROM: " + String(letter["from"]), &"AccentLabel", 10)
	_add_body_label(String(letter["subject"]), &"PhoneTitle", 13)
	_add_body_label(RUN.body(letter), &"PhoneText", 10)
	UiSound.play(UiSound.SELECT)

## REPLY ALL: the company theft thread. One mail at a time; each answer is one
## of three replies. A right reply clears the mail, a wrong one puts HR or
## SECURITY on CC and adds time to the clock. The rules live in
## scripts/world/reply_all_job.gd so the probe can play the thread with no
## window open; this window shows what they decide.
func _open_reply_all(icon: Button = null) -> void:
	_show_window("REPLY ALL", icon)
	_app_body.add_theme_constant_override("separation", 4)
	if _thread == null:
		_thread = REPLY_ALL.new()
	_render_thread()

func _render_thread() -> void:
	_clear_body()
	_add_body_label("COMPANY THEFT THREAD . %d/%d CLEARED" % [_thread.cleared_count(), _thread.total()],
		&"AccentLabel", 10)
	_add_body_label(_thread.cc_text(), &"PhoneText", 10)
	var first_option: Button = null
	if _thread.cleared_all():
		if BOSS_ARC.current_step() == BOSS_ARC.STEP_REPLY_ALL:
			BOSS_ARC.note_reply_all()
		_add_body_label("THREAD CLEARED", &"PhoneTitle", 14)
		_add_body_label("The thread is quiet. Report to the office and sort the pending forms.", &"PhoneText", 10)
	else:
		var mail: Dictionary = _thread.pending()[0]
		_add_body_label("FROM: %s" % String(mail["from"]), &"AccentLabel", 10)
		_add_body_label(String(mail["subject"]), &"PhoneTitle", 12)
		_add_body_label(String(mail["body"]), &"PhoneText", 10)
		if _thread_feedback != "":
			_add_body_label(_thread_feedback, &"AccentLabel", 9)
		var options: Array = mail["options"]
		for index in options.size():
			var option: Dictionary = options[index]
			var button := _key_button("Option%d" % index, String(option["text"]), 24, 9, true)
			button.pressed.connect(_thread_reply.bind(StringName(mail["id"]), index))
			_app_body.add_child(button)
			if first_option == null:
				first_option = button
	var back := _key_button("ThreadBack", "BACK", 24, 9)
	back.pressed.connect(_show_mail_list)
	_app_body.add_child(back)
	if first_option != null:
		first_option.grab_focus.call_deferred()
	else:
		back.grab_focus.call_deferred()

## One answer in the thread. The job decides; a wrong answer moves the clock
## by the minutes it costs and puts the desk on CC.
func _thread_reply(mail_id: StringName, option_index: int) -> void:
	if _thread == null:
		return
	var result: Dictionary = _thread.reply(mail_id, option_index)
	if not bool(result["ok"]):
		return
	if bool(result["cleared"]):
		_thread_feedback = "CLEARED . NEXT MAIL" if not _thread.cleared_all() else ""
		UiSound.play(UiSound.SELECT)
	else:
		var minutes: int = int(result["minutes"])
		if minutes > 0:
			GameClock.advance_minutes(minutes)
		_thread_feedback = "WRONG TONE . %s ADDED TO CC . +%d MIN" % [String(result["cc"]), minutes]
		UiSound.play(UiSound.CANCEL)
	_render_thread()

## The rent: what is owed and when it is due, over one button that pays it. The
## numbers are Bills' own, so this window and the bill chip on the street agree.
func _open_bills(icon: Button = null) -> void:
	_show_window("BILLS", icon)
	_add_body_label("OWED", &"AccentLabel", 11)
	_add_body_label(RUN.bill_line(), &"PhoneTitle", 15)
	_add_body_label(String(Bills.due_text()), &"PhoneText", 10)
	# The fees and the interest, when there are any, so the bigger number is
	# explained on the same page that takes the payment.
	var charges: String = String(Bills.charges_text())
	if charges != "":
		_add_body_label(charges, &"PhoneText", 10)
	_add_body_label("CASH  " + Wallet.money_text(), &"PhoneText", 10)

	var pay := Button.new()
	pay.name = "Pay"
	pay.theme_type_variation = &"KeyButton"
	pay.custom_minimum_size = Vector2(0, 30)
	pay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pay.add_theme_font_size_override("font_size", 11)
	pay.text = "PAY THE BILL"
	pay.pressed.connect(_pay_bills)
	pay.mouse_entered.connect(pay.grab_focus)
	_app_body.add_child(pay)

	_bill_note = _add_body_label("", &"PhoneText", 10)
	pay.grab_focus.call_deferred()

## Pay what is owed, then rebuild the app: every line shows the state after the
## payment and the note underneath says what happened.
func _pay_bills() -> void:
	var owed: int = int(Bills.owed_cents())
	var note: String
	if owed <= 0:
		note = "NOTHING IS OWED."
	elif bool(Bills.pay()):
		note = "PAID " + Wallet.format(owed)
	else:
		note = "NOT ENOUGH MONEY. NEED " + Wallet.format(owed)
	_open_bills(_opened_icon)
	_bill_note.text = note
	UiSound.play(UiSound.SELECT)

## Empty the window, name it and put it on the desktop. The apps build their
## own body after this, so the four steps are written once.
func _show_window(title: String, icon: Button) -> void:
	_opened_icon = icon
	_window_title.text = title
	_status.text = title
	_clear_body()
	_app_body.add_theme_constant_override("separation", 7)
	_app_window.visible = true
	UiSound.play(UiSound.SELECT)

func _clear_body() -> void:
	for child in _app_body.get_children():
		_app_body.remove_child(child)
		child.queue_free()

func _add_body_label(text: String, variation: StringName, font_size: int) -> Label:
	var label := Label.new()
	label.theme_type_variation = variation
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = text
	_app_body.add_child(label)
	return label

## One key button in an app's body: a mail row, a reply option or a BACK button.
func _key_button(button_name: String, text: String, height: float, font_size: int, align_left: bool = false) -> Button:
	var button := Button.new()
	button.name = button_name
	button.theme_type_variation = &"KeyButton"
	button.custom_minimum_size = Vector2(0, height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", font_size)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT if align_left else HORIZONTAL_ALIGNMENT_CENTER
	button.text = text
	button.mouse_entered.connect(button.grab_focus)
	return button

func _close_app() -> void:
	if _app_window == null or not _app_window.visible:
		return
	_app_window.visible = false
	_status.text = NOTE_IDLE
	# Back to the icon that opened it, so the pad is where the player left it.
	var back: Button = _opened_icon if _opened_icon != null else _first_icon
	if back != null:
		back.grab_focus.call_deferred()
	UiSound.play(UiSound.CANCEL)

## The five notes, each one read from the run at the moment the app opens. The
## rent and the desk's hours come from the same sources the phone's bank and
## work texts read, so the two places agree.
func _notes() -> Array[Dictionary]:
	var needed: int = int(Game.exp_to_next_level())
	var exp: int = clampi(int(Game.player_stats.get("exp", 0)), 0, needed)
	return [
		{"head": "BILLS", "text": RUN.bill_line()},
		{"head": "DESK 4", "text": "%s, MON TO FRI." % RUN.shift_hours()},
		{"head": "CASH", "text": Wallet.money_text()},
		{"head": "LEVEL", "text": "LV %d. XP %d/%d." % [
				int(Game.player_stats.get("level", 1)), exp, needed]},
		{"head": "PHRASES", "text": "%d LEARNED, %d TO FIND." % [
				PHRASES.all().size(), PHRASES.locked().size()]},
	]

func _input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	# Esc walks one step up, like the phone: the app, then the monitor.
	if _app_window.visible:
		_close_app()
	else:
		close()
	get_viewport().set_input_as_handled()

# --- Drawing -------------------------------------------------------------

## The desktop's wallpaper: a dark field ruled into a grid, the way a pixel
## desktop of the period was tiled.
class PcWallpaper extends Control:
	func _draw() -> void:
		var desk: Color = get_theme_color(&"desk", &"Pc")
		var line: Color = get_theme_color(&"grid", &"Pc")
		draw_rect(Rect2(Vector2.ZERO, size), desk)
		var x: float = 16.0
		while x < size.x:
			draw_rect(Rect2(x, 0.0, 1.0, size.y), line)
			x += 16.0
		var y: float = 16.0
		while y < size.y:
			draw_rect(Rect2(0.0, y, size.x, 1.0), line)
			y += 16.0

## The stripes of a CRT, and a dark edge on each side of the glass.
class PcScanlines extends Control:
	func _draw() -> void:
		var ink: Color = get_theme_color(&"ink", &"Pc")
		var stripe := Color(ink, 0.3)
		var y: float = 0.0
		while y < size.y:
			draw_rect(Rect2(0.0, y, size.x, 1.0), stripe)
			y += 3.0
		var edge := Color(ink, 0.55)
		draw_rect(Rect2(0.0, 0.0, size.x, 2.0), edge)
		draw_rect(Rect2(0.0, size.y - 2.0, size.x, 2.0), edge)
		draw_rect(Rect2(0.0, 0.0, 2.0, size.y), edge)
		draw_rect(Rect2(size.x - 2.0, 0.0, 2.0, size.y), edge)

## The app pictures, drawn from rectangles and circles rather than shipped as
## art, the way the phone's icons are: a prototype should not carry six bitmaps
## the real design would replace anyway.
class PcIconShape extends Control:
	var kind: StringName = &""

	func _draw() -> void:
		var gold: Color = get_theme_color(&"accent", &"Pc")
		var blue: Color = get_theme_color(&"second", &"Pc")
		var ink: Color = get_theme_color(&"ink", &"Pc")
		match kind:
			&"folder":
				draw_rect(Rect2(4, 9, 14, 6), gold)
				draw_rect(Rect2(2, 14, 36, 21), gold)
				draw_rect(Rect2(2, 14, 36, 2), Color(ink, 0.35))
				draw_rect(Rect2(6, 19, 28, 12), Color(ink, 0.18))
			&"page":
				draw_rect(Rect2(8, 4, 24, 32), blue)
				draw_rect(Rect2(26, 4, 6, 6), ink)
				for i in 3:
					draw_rect(Rect2(12, 13 + i * 6, 16 - i * 3, 2), ink)
			&"envelope":
				draw_rect(Rect2(4, 10, 32, 20), gold)
				draw_polyline(PackedVector2Array([
					Vector2(5, 12), Vector2(20, 23), Vector2(35, 12)]), ink, 2.0)
			&"bill":
				draw_rect(Rect2(9, 3, 22, 30), gold)
				for i in 3:
					draw_rect(Rect2(13, 9 + i * 6, 14 - i * 3, 2), ink)
				# The torn foot of a receipt, so the page reads as a bill.
				draw_rect(Rect2(9, 33, 22, 3), Color(gold, 0.55))
			&"globe":
				draw_circle(Vector2(20, 20), 15.0, blue)
				draw_rect(Rect2(8, 14, 24, 2), ink)
				draw_rect(Rect2(6, 19, 28, 2), ink)
				draw_rect(Rect2(8, 24, 24, 2), ink)
				draw_rect(Rect2(19, 6, 2, 28), ink)
			&"pad":
				draw_rect(Rect2(4, 12, 32, 16), blue)
				draw_rect(Rect2(4, 24, 8, 8), blue)
				draw_rect(Rect2(28, 24, 8, 8), blue)
				draw_rect(Rect2(10, 18, 7, 2), gold)
				draw_rect(Rect2(12, 16, 2, 7), gold)
				draw_circle(Vector2(28, 18), 2.0, gold)
				draw_circle(Vector2(24, 22), 2.0, gold)
			&"gear":
				draw_circle(Vector2(20, 20), 13.0, gold)
				draw_rect(Rect2(18, 2, 4, 8), gold)
				draw_rect(Rect2(18, 30, 4, 8), gold)
				draw_rect(Rect2(2, 18, 8, 4), gold)
				draw_rect(Rect2(30, 18, 8, 4), gold)
				draw_circle(Vector2(20, 20), 5.0, ink)
