extends CanvasLayer

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const UiSound := preload("res://scripts/ui/ui_sound.gd")

## Theodore's cellphone: a modern phone held up over the street screen, opened
## and closed with `phone` (C by default, rebindable in the options screen).
##
## A PROTOTYPE, BUT NOT A PICTURE: every app reads live game state — the bank
## shows Wallet's balance, the bills app pays what is owed, the phrase app lists
## what Phrases knows and what it does not, the calendar reads GameClock's date
## and CalendarEvents' dates, and the status bar clock is GameClock. Only the texts,
## the mail and the websites are written here, as sample content for the design.
##
## NOTICES: one list of what the phone wants to tell him — today's calendar dates,
## the messages he has not opened and the bill that is owed — built from the
## systems that own each fact. Each notice opens the app behind it. Which
## messages were opened lives here and is saved, so a load keeps the count.
##
## THE DATE IS THE CLOCK'S: the calendar app reads GameClock.season, season_day
## and year at draw time. The phone keeps no date of its own, so the two can
## never disagree.
##
## ONE PAGE AT A TIME: the phone keeps a small state machine instead of a tree of
## screens. `_app` is the open app (empty on the home screen) and `_detail` is the
## row opened inside it. BACK walks one step up and closes the phone from the
## home screen; _render() draws the whole page from that state, so there is one
## place that knows how the current page looks.
##
## PAUSES LIKE THE MENU: the tree is frozen and the clock is blocked with the
## menu's own reason, so the chips step aside and time stops while he reads his
## mail. The one-menu gate (UI_MODAL) is claimed, so the pause menu cannot open
## on top of the phone.
##
## PROCESS_MODE_ALWAYS is load-bearing, as on the pause menu: a paused tree stops
## processing for everything else, and this phone could neither take input nor
## draw without it.

const THEME := preload("res://resources/ui/retro_theme.tres")
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")
const PHRASES := preload("res://scripts/social/phrases.gd")
## The GPS app: a full-screen map, built as a sibling of the phone's own screen
## so it can take the whole page instead of a phone-sized hole in it.
const MAP_SCREEN := preload("res://scripts/ui/phone_map.gd")
## The letters and the numbers the run's words are built from, shared with the
## computer's mail so the two screens cannot drift apart.
const RUN := preload("res://scripts/ui/run_copy.gd")
const BOSS_ARC := preload("res://scripts/world/boss_arc.gd")
const STYLE := preload("res://scripts/ui/phone_style.gd")

const MAIN_MENU_SCENE: String = "res://scenes/main_menu.tscn"
## The time-block reason the menu uses; the clock HUD and money HUD read it.
const MENU_REASON: StringName = &"menu"
## Over the pause menu's 120, so a phone opened from anywhere is on top.
const LAYER: int = 130

# The phone is a picture of one: a shell, a screen inside it, a status bar at
# the top and a home pill at the bottom. Every number below is in screen pixels
# at the game's 640x480 page.
const SHELL_SIZE := Vector2(236, 452)
const SCREEN_INSET: float = 10.0
const STATUS_HEIGHT: float = 22.0
const CONTENT_TOP: float = 30.0
const CONTENT_HEIGHT: float = 374.0
const CONTENT_PAD: float = 10.0
const TILE_SIZE: float = 56.0
const ICON_SIZE: float = 26.0

## The home screen, in the order the grid fills. `icon` picks the shape PhoneIcon
## draws, so a new app is one line here plus a builder in _render().
const APPS: Array[Dictionary] = [
	{"id": &"calendar", "label": "CALENDAR", "icon": &"calendar", "color": Color(0.96, 0.36, 0.45)},
	{"id": &"notices", "label": "NOTICES", "icon": &"bell", "color": Color(0.98, 0.55, 0.18)},
	{"id": &"texts", "label": "TEXTS", "icon": &"bubble", "color": Color(0.13, 0.78, 0.57)},
	{"id": &"mail", "label": "MAIL", "icon": &"envelope", "color": Color(0.16, 0.55, 0.98)},
	{"id": &"bank", "label": "BANK", "icon": &"card", "color": Color(0.56, 0.37, 0.96)},
	{"id": &"bills", "label": "BILLS", "icon": &"bill", "color": Color(0.91, 0.27, 0.60)},
	{"id": &"gps", "label": "GPS", "icon": &"pin", "color": Color(0.08, 0.71, 0.79)},
	{"id": &"web", "label": "WEB", "icon": &"globe", "color": Color(0.32, 0.43, 0.98)},
	{"id": &"phrases", "label": "PHRASES", "icon": &"lines", "color": Color(0.26, 0.68, 0.36)},
]

## The three texts. None of their words are written here: an entry names the part
## of the run the thread is about, and _thread_lines and _thread_last build the
## words from the game — the rent still owed, the desk's hours and pay, the
## casino's record. Open the same text twice in one run and it can say something
## new, because the bill was paid or a spin paid out in between.
const THREADS: Array[Dictionary] = [
	{"id": &"thread:mom", "who": "THE BILL COMPANY", "kind": &"bill"},
	{"id": &"thread:hollis", "who": "HOLLIS (WORK)", "kind": &"shift"},
	{"id": &"thread:casino", "who": "THE 777", "kind": &"casino"},
]

## The internet, such as it is: three sites, a page each. The pages are built from
## the run like the texts are — `kind` says which part of it the site is about —
## so city hall knows the bill and the desk's hours, the academy knows which
## phrases are still to learn, and the feed knows his day. Each site has its own
## colour and tag for its bookmark and page.
const SITES: Array[Dictionary] = [
	{"id": &"site:feed", "name": "grindfeed.net", "title": "GRINDFEED", "kind": &"feed",
		"color": Color(0.95, 0.52, 0.16), "tag": "LOCAL FEED"},
	{"id": &"site:city", "name": "cityhall.gov", "title": "CITY HALL", "kind": &"city",
		"color": Color(0.18, 0.62, 0.92), "tag": "OFFICIAL SITE"},
	{"id": &"site:academy", "name": "spam-academy.biz", "title": "SPAM ACADEMY", "kind": &"academy",
		"color": Color(0.86, 0.28, 0.64), "tag": "ONLINE LESSONS"},
]

var _open: bool = false
var _app: StringName = &""
## The row opened inside the app: a page (title and body) or a thread (its
## lines). Empty on a list.
var _detail: Dictionary = {}
## The one line the bills page adds after a payment attempt.
var _pay_note: String = ""
## The messages and letters he has opened, by id. Unopened ones are the phone's
## notices, and this is the only part of the phone a save needs.
var _read: Dictionary = {}
## The season the calendar page is showing: -1 until the app is opened. It is a
## view, not a date: the game's date stays GameClock's, and nothing else reads
## these two.
var _cal_season: int = -1
var _cal_year: int = 1

var _root: Control = null
var _status_time: Label = null
var _list: VBoxContainer = null
var _map: Control = null

func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_map = MAP_SCREEN.new()
	_map.name = "Map"
	_map.closed.connect(_on_map_closed)
	add_child(_map)
	visible = false

	# A new run starts with nothing opened.
	var game: Node = get_node_or_null("/root/Game")
	if game != null:
		game.run_reset.connect(_on_run_reset)

# --- Building the shell ---------------------------------------------------
func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = THEME
	add_child(_root)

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

	var shell := Panel.new()
	shell.name = "Shell"
	shell.theme_type_variation = &"PhoneShell"
	shell.custom_minimum_size = SHELL_SIZE
	shell.mouse_filter = Control.MOUSE_FILTER_STOP
	centre.add_child(shell)

	var screen := Panel.new()
	screen.name = "Screen"
	screen.theme_type_variation = &"PhoneScreen"
	screen.position = Vector2(SCREEN_INSET, SCREEN_INSET)
	screen.size = SHELL_SIZE - Vector2(SCREEN_INSET, SCREEN_INSET) * 2.0
	screen.mouse_filter = Control.MOUSE_FILTER_STOP
	screen.clip_contents = true
	shell.add_child(screen)

	var backdrop := PhoneBackdrop.new()
	backdrop.name = "Backdrop"
	backdrop.size = screen.size
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(backdrop)

	_build_status_bar(screen)
	_build_content(screen)

	# The home pill: the one detail that makes a rounded rectangle read as a
	# phone rather than a window.
	var pill := Panel.new()
	pill.name = "HomePill"
	pill.theme_type_variation = &"PhonePill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.position = Vector2((screen.size.x - 64.0) * 0.5, screen.size.y - 9.0)
	pill.size = Vector2(64.0, 3.0)
	screen.add_child(pill)

func _build_status_bar(screen: Panel) -> void:
	var bar := Panel.new()
	bar.name = "StatusBar"
	bar.theme_type_variation = &"PhoneBar"
	bar.size = Vector2(screen.size.x, STATUS_HEIGHT)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(bar)

	_status_time = Label.new()
	_status_time.name = "Time"
	_status_time.theme_type_variation = &"PhoneSmall"
	_status_time.position = Vector2(12.0, 5.0)
	screen.add_child(_status_time)

	var icons := StatusIcons.new()
	icons.name = "Icons"
	icons.position = Vector2(screen.size.x - 52.0, 6.0)
	icons.size = Vector2(38.0, 12.0)
	icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(icons)

func _build_content(screen: Panel) -> void:
	var content := ScrollContainer.new()
	content.name = "Content"
	content.position = Vector2(CONTENT_PAD, CONTENT_TOP)
	content.size = Vector2(screen.size.x - CONTENT_PAD * 2.0, CONTENT_HEIGHT)
	content.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# The focused row is scrolled into sight, so the phone works from the pad.
	content.follow_focus = true
	screen.add_child(content)

	_list = VBoxContainer.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 5)
	content.add_child(_list)

# --- Opening and closing --------------------------------------------------
## Closed on the title screen, where there is no run and no phone, while another
## full-screen menu holds the gate, and while the tree is already paused (the
## pause menu does not take the gate, so the pause state is the second guard).
func _can_open() -> bool:
	if _open or get_tree().paused or UI_MODAL.is_held():
		return false
	var scene: Node = get_tree().current_scene
	return scene != null and scene.scene_file_path != MAIN_MENU_SCENE

func open() -> void:
	if not _can_open():
		return
	_open = true
	visible = true
	get_tree().paused = true
	EventBus.time_block_requested.emit(MENU_REASON)
	UI_MODAL.claim(self)
	_go_home()
	UiSound.play(UiSound.SELECT)

func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	get_tree().paused = false
	EventBus.time_unblock_requested.emit(MENU_REASON)
	UI_MODAL.release(self)
	UiSound.play(UiSound.CANCEL)

# --- Moving between pages -------------------------------------------------
func _go_home() -> void:
	_app = &""
	_detail = {}
	_pay_note = ""
	_render()

## One step up: the detail goes back to its list, the list goes back to the home
## screen, and the home screen closes the phone.
func _back() -> void:
	if not _detail.is_empty():
		_detail = {}
	elif _app != &"":
		_app = &""
	else:
		close()
		return
	_pay_note = ""
	UiSound.play(UiSound.CANCEL)
	_render()

## The map takes the whole page, so the phone's own screen steps aside while it
## is up, the way the pause menu steps aside for the bag.
func _open_map() -> void:
	if not _open or _map == null:
		return
	_root.visible = false
	_map.open()

func _on_map_closed() -> void:
	if not _open:
		return
	_root.visible = true
	_render()

## The GPS is not drawn inside the phone's screen: the map takes the whole page,
## so it opens over it and the screen steps aside. The home tile and a row both
## come here, so neither way in can leave a page with a title and nothing under it.
func _open_app(app: StringName) -> void:
	if app == &"gps":
		_open_map()
		return
	_app = app
	_detail = {}
	_pay_note = ""
	# The calendar opens on the season he is in; from there he may look ahead.
	if app == &"calendar":
		_cal_season = int(GameClock.season)
		_cal_year = int(GameClock.year)
	UiSound.play(UiSound.SELECT)
	_render()

func _show_page(title: String, body: String, actions: Array[Dictionary] = [],
		site: Dictionary = {}) -> void:
	_detail = {"kind": &"page", "title": title, "body": body, "actions": actions}
	if not site.is_empty():
		_detail["site"] = site
	UiSound.play(UiSound.SELECT)
	_render()

func _show_site(site: Dictionary, body: String, actions: Array[Dictionary] = []) -> void:
	_show_page(String(site["title"]), body, actions, site)

## One press from any list. The id names what it opens, so the builders and this
## handler cannot drift apart: "app:texts", "thread:mom", "mail:hr", "site:feed",
## "phrase:calm", "locked:beg", "bills:pay".
func _on_row(id: StringName) -> void:
	var key := String(id)
	if key.begins_with("app:"):
		_open_app(StringName(key.trim_prefix("app:")))
	elif key.begins_with("thread:"):
		var thread := _find(THREADS, id)
		if not thread.is_empty():
			_mark_read(id)
			_detail = {"kind": &"thread", "thread": thread}
			UiSound.play(UiSound.SELECT)
			_render()
	elif key.begins_with("mail:"):
		var mail := _find(RUN.letters(), id)
		if not mail.is_empty():
			# Opening the boss's letter starts the company boss arc.
			if StringName(mail["kind"]) == &"boss":
				BOSS_ARC.open_email()
			_mark_read(id)
			_show_page(String(mail["from"]),
					String(mail["subject"]) + "\n\n" + RUN.body(mail))
	elif key.begins_with("site:"):
		var site := _find(SITES, id)
		if not site.is_empty():
			if StringName(site["kind"]) == &"academy":
				# The academy page can teach: a row for every lesson still open.
				_show_site(site, _academy_page(), _academy_actions())
			else:
				_show_site(site, _site_body(site))
	elif key.begins_with("learn:"):
		# One lesson taken: the phrase joins the known list and the academy
		# page is rebuilt with one fewer lesson on it.
		if PHRASES.learn(StringName(key.trim_prefix("learn:"))):
			_show_site(_find(SITES, &"site:academy"), _academy_page(), _academy_actions())
	elif key.begins_with("phrase:"):
		var phrase := PHRASES.by_id(StringName(key.trim_prefix("phrase:")))
		if not phrase.is_empty():
			_show_page(String(phrase["label"]), _phrase_body(phrase))
	elif key.begins_with("locked:"):
		for entry in PHRASES.locked():
			if String(entry["id"]) == key.trim_prefix("locked:"):
				_show_page(String(entry["label"]), "NOT LEARNED YET.\n\n" + String(entry["how"]))
				return
	elif id == &"bills:pay":
		_pay_bills()

# --- Rendering ------------------------------------------------------------
func _render() -> void:
	# Rows leave the tree before the new ones go in: a row freed from inside its
	# own pressed signal would still be drawing, so it is unparented now and
	# freed at the end of the frame.
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_status_time.text = _clock_text()
	if _app == &"":
		_build_home()
	elif _app == &"web":
		_build_web_page()
	else:
		_build_header(_app_title())
		if _detail.get("kind", &"") == &"page":
			_add_card(String(_detail["title"]), String(_detail["body"]))
			# A page can bring its own action rows.
			_add_actions(_detail.get("actions", []))
		else:
			match _app:
				&"texts":
					_build_texts()
				&"mail":
					_build_mail()
				&"bank":
					_build_bank()
				&"bills":
					_build_bills()
				&"phrases":
					_build_phrases()
				&"calendar":
					_build_calendar()
				&"notices":
					_build_notices()
	_focus_first.call_deferred()

## Focus is asked for at the end of the frame: a second page built in the same
## frame replaces the rows, and a quit frees the whole phone. The first row is
## found then, so no freed button is passed to a deferred call.
func _focus_first() -> void:
	if not visible:
		return
	var button: Button = _first_button(_list)
	if button != null and button.is_visible_in_tree():
		button.grab_focus()

## A bright rounded app tile: its own colour, a soft glow, and a white edge when
## it has the focus.
func _tile_style(colour: Color, active: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = colour.lightened(0.12) if active else colour
	style.border_color = Color(1.0, 1.0, 1.0, 0.95) if active else Color(1.0, 1.0, 1.0, 0.16)
	style.set_border_width_all(2 if active else 1)
	style.set_corner_radius_all(16)
	style.shadow_color = Color(colour, 0.45 if active else 0.22)
	style.shadow_size = 7 if active else 4
	style.shadow_offset = Vector2(0.0, 2.0)
	return style

func _build_home() -> void:
	var greet := Label.new()
	greet.theme_type_variation = &"PhoneTitle"
	greet.text = _greeting()
	greet.add_theme_font_size_override("font_size", 15)
	greet.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_list.add_child(greet)

	var grid := GridContainer.new()
	grid.name = "Apps"
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_list.add_child(grid)

	for app in APPS:
		var colour: Color = app["color"]
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 4)
		grid.add_child(cell)

		var tile := Button.new()
		tile.name = "%sTile" % String(app["id"]).capitalize()
		tile.custom_minimum_size = Vector2(TILE_SIZE, TILE_SIZE)
		tile.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tile.pressed.connect(_open_app.bind(app["id"]))
		# Focus follows the pointer, the way the pause menu's rows do.
		tile.mouse_entered.connect(tile.grab_focus)
		var normal := _tile_style(colour, false)
		var active := _tile_style(colour, true)
		tile.add_theme_stylebox_override("normal", normal)
		for state in [&"hover", &"pressed", &"focus"]:
			tile.add_theme_stylebox_override(state, active)
		cell.add_child(tile)

		var icon := PhoneIcon.new()
		icon.kind = app["icon"]
		icon.ink = colour.darkened(0.1)
		icon.position = Vector2((TILE_SIZE - ICON_SIZE) * 0.5, (TILE_SIZE - ICON_SIZE) * 0.5)
		icon.size = Vector2(ICON_SIZE, ICON_SIZE)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(icon)

		var label := Label.new()
		label.theme_type_variation = &"PhoneSmall"
		label.text = String(app["label"])
		label.add_theme_color_override("font_color", Color(0.9, 0.88, 0.99))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(label)

	# What the phone wants to tell him, under the grid the way a phone's notices
	# sit under its buttons: today's dates, new messages and the bill.
	_add_notices_card()

	var hint := Label.new()
	hint.theme_type_variation = &"PhoneHint"
	hint.text = "ARROWS MOVE   ENTER OK   C CLOSE"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_list.add_child(hint)

## The BACK button every app page starts with.
func _back_button() -> Button:
	var back := Button.new()
	back.name = "Back"
	back.custom_minimum_size = Vector2(38.0, 22.0)
	back.text = "BACK"
	back.add_theme_font_size_override("font_size", 9)
	back.pressed.connect(_back)
	STYLE.apply_row(back, _app_colour())
	return back

func _build_header(title: String) -> void:
	var accent := _app_colour()
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	_list.add_child(header)
	header.add_child(_back_button())

	var label := Label.new()
	label.theme_type_variation = &"PhoneTitle"
	label.text = title
	label.add_theme_color_override("font_color", accent.lightened(0.35))
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(label)

func _build_texts() -> void:
	if _detail.get("kind", &"") == &"thread":
		for line in _thread_lines(_detail["thread"]):
			_add_bubble(String(line["text"]), bool(line["mine"]))
		return
	for thread in THREADS:
		_add_row(String(thread["who"]), _thread_last(thread), thread["id"])

func _build_mail() -> void:
	for mail in RUN.letters():
		_add_row(String(mail["from"]), String(mail["subject"]), mail["id"])

## The bank: the balance and the last three entries, nothing to press. The bill
## has its own app, so the money and the debt are not two buttons on one page.
func _build_bank() -> void:
	_add_card("BALANCE", Wallet.money_text())
	# There is no salary any more: the desk pays for stamps, so the page says what
	# the work is worth and what the last shift actually paid, instead of a payday
	# to wait for.
	_add_card("PAY", "PER SHIFT. NO STAMP, NO PAY.")
	var last: Dictionary = RUN.last_entry(&"stamp_pay")
	_add_card("LAST SHIFT", "NONE YET" if last.is_empty() else Wallet.format(int(last["amount"])))
	var recent: Array[Dictionary] = Wallet.get_transactions(3)
	if recent.is_empty():
		return
	_add_hint("RECENT")
	# Newest first: a statement is read from the top.
	for index in range(recent.size() - 1, -1, -1):
		var entry: Dictionary = recent[index]
		var amount: int = int(entry["amount"])
		var tint: Color = THEME.get_color(&"good" if amount >= 0 else &"bad", &"Phone")
		_add_card(String(entry["reason"]).capitalize(), Wallet.format(amount), tint)

## The bill, in the app that pays it: what is owed, when it is due, and one row
## that settles every late week at once. Every number is read from Bills, so this
## page and the bill chip on the street cannot disagree.
func _build_bills() -> void:
	_add_card("THE BILL", RUN.bill_line())
	_add_hint(String(Bills.due_text()).to_upper())
	# Where the extra money came from, when there is any.
	var charges: String = String(Bills.charges_text())
	if charges != "":
		_add_hint(charges)
	_add_card("BALANCE", Wallet.money_text())
	_add_row("PAY THE BILL", "PAY EVERYTHING THAT IS OWED", &"bills:pay")
	if not _pay_note.is_empty():
		_add_hint(_pay_note)

## The web browser: a browser bar, a start page with bookmarks, and a page for
## each site in its own colour.
func _build_web_page() -> void:
	var site: Dictionary = _detail.get("site", {})
	if not site.is_empty():
		var accent: Color = site["color"]
		_build_browser_bar(String(site["name"]), accent, true)
		_add_site_banner(site)
		_add_site_body(site, String(_detail["body"]))
		_add_actions(_detail.get("actions", []), accent)
		return
	_build_browser_bar("about:start", _app_colour(), false)
	_build_web_start()

func _build_browser_bar(address: String, accent: Color, secure: bool) -> void:
	var header := HBoxContainer.new()
	header.name = "BrowserBar"
	header.add_theme_constant_override("separation", 5)
	_list.add_child(header)
	header.add_child(_back_button())

	var field := PanelContainer.new()
	field.name = "Address"
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.add_theme_stylebox_override("panel", STYLE.field_style(accent))
	header.add_child(field)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.add_child(row)

	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(6.0, 6.0)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot_style := StyleBoxFlat.new()
	dot_style.bg_color = THEME.get_color(&"good", &"Phone") if secure else accent.lightened(0.2)
	dot_style.set_corner_radius_all(3)
	dot.add_theme_stylebox_override("panel", dot_style)
	row.add_child(dot)

	var label := Label.new()
	label.name = "Url"
	label.theme_type_variation = &"PhoneHint"
	label.text = address
	label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.99))
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)

func _build_web_start() -> void:
	var panel := PanelContainer.new()
	panel.name = "StartPage"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var accent := _app_colour()
	panel.add_theme_stylebox_override("panel", STYLE.card_style(accent))
	_list.add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)

	var icon := PhoneIcon.new()
	icon.kind = &"globe"
	icon.custom_minimum_size = Vector2(22.0, 22.0)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)

	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	row.add_child(text)

	var title := Label.new()
	title.theme_type_variation = &"PhoneTitle"
	title.text = "WEB"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", accent.lightened(0.45))
	text.add_child(title)

	var sub := Label.new()
	sub.theme_type_variation = &"PhoneHint"
	sub.text = "THE IN-GAME INTERNET"
	sub.add_theme_color_override("font_color", accent.lightened(0.25))
	text.add_child(sub)

	_add_hint("BOOKMARKS")
	for site in SITES:
		_add_site_row(site)

func _add_site_row(site: Dictionary) -> void:
	var accent: Color = site["color"]
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, 42)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(_on_row.bind(site["id"]))
	button.mouse_entered.connect(button.grab_focus)
	STYLE.apply_row(button, accent)
	_list.add_child(button)

	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8.0
	row.offset_top = 4.0
	row.offset_right = -8.0
	row.offset_bottom = -4.0
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(row)
	row.add_child(_favicon(site, 24.0))

	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text)

	var domain := Label.new()
	domain.theme_type_variation = &"PhoneRowTitle"
	domain.text = String(site["name"])
	text.add_child(domain)

	var title := Label.new()
	title.theme_type_variation = &"PhoneRowSub"
	title.text = String(site["title"])
	text.add_child(title)

	var arrow := Label.new()
	arrow.theme_type_variation = &"PhoneRowTitle"
	arrow.text = ">"
	arrow.add_theme_font_size_override("font_size", 12)
	arrow.add_theme_color_override("font_color", accent.lightened(0.35))
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(arrow)

func _add_site_banner(site: Dictionary) -> void:
	var accent: Color = site["color"]
	var panel := PanelContainer.new()
	panel.name = "SiteBanner"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", STYLE.banner_style(accent))
	_list.add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	row.add_child(_favicon(site, 28.0))

	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text)

	var title := Label.new()
	title.theme_type_variation = &"PhoneTitle"
	title.text = String(site["title"])
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", accent.lightened(0.55))
	text.add_child(title)

	var tag := Label.new()
	tag.theme_type_variation = &"PhoneHint"
	tag.text = String(site["tag"])
	tag.add_theme_color_override("font_color", accent.lightened(0.35))
	text.add_child(tag)

func _add_site_body(site: Dictionary, body: String) -> void:
	var accent: Color = site["color"]
	var panel := PanelContainer.new()
	panel.name = "SiteContent"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", STYLE.card_style(accent))
	_list.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	panel.add_child(box)
	for paragraph in body.split("\n\n", false):
		var line := Label.new()
		line.theme_type_variation = &"PhoneText"
		line.text = String(paragraph)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(line)

## A small square with the site's first letter, like a browser favicon.
func _favicon(site: Dictionary, box_size: float) -> PanelContainer:
	var colour: Color = site["color"]
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(box_size, box_size)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = colour
	style.set_corner_radius_all(int(box_size * 0.29))
	box.add_theme_stylebox_override("panel", style)

	var letter := Label.new()
	letter.theme_type_variation = &"PhoneTitle"
	letter.text = String(site["title"]).left(1)
	letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	letter.add_theme_font_size_override("font_size", int(box_size * 0.56))
	letter.add_theme_color_override("font_color", THEME.get_color(&"ink", &"Phone"))
	box.add_child(letter)
	return box

func _build_phrases() -> void:
	_add_hint("LEARNED")
	for phrase in PHRASES.all():
		_add_row(String(phrase["label"]),
				"DC %d   GOODWILL +%d   PENALTY -%d" % [
					int(phrase["dc"]), int(phrase["goodwill"]), int(phrase["penalty"])],
				StringName("phrase:" + String(phrase["id"])))
	_add_hint("NOT LEARNED YET")
	for phrase in PHRASES.locked():
		_add_row(String(phrase["label"]), String(phrase["how"]).to_upper(),
				StringName("locked:" + String(phrase["id"])))

# --- The calendar ---------------------------------------------------------
## The date, this season as a grid of thirty days with the weekdays over it, and
## a line for every date in the season. Every number is asked of GameClock and
## CalendarEvents at draw time, so this page cannot show a date of its own.
func _build_calendar() -> void:
	if _cal_season < 0:
		_cal_season = int(GameClock.season)
		_cal_year = int(GameClock.year)
	var season: int = _cal_season
	var year: int = _cal_year
	_add_card("TODAY", "%s   YEAR %d" % [String(GameClock.date_text()).to_upper(),
			int(GameClock.year)])
	_add_calendar_nav(season, year)
	var today_here: bool = season == int(GameClock.season) and year == int(GameClock.year)
	if today_here:
		_add_hint("%s   %s LEFT" % [String(GameClock.season_text()).to_upper(),
				RUN.count(int(GameClock.days_left_in_season()), "DAY").to_upper()])

	# The dates of the season on show, asked once: the grid's stars and the list
	# under it are made from the same answer.
	var dates: Array[Dictionary] = []
	var events: Node = get_node_or_null("/root/CalendarEvents")
	if events != null:
		dates.append_array(events.in_season(season, year))
	var marked: Dictionary = {}
	for entry in dates:
		marked[int(entry["season_day"])] = true

	var grid := GridContainer.new()
	grid.name = "Calendar"
	grid.columns = 7
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 1)
	grid.add_theme_constant_override("v_separation", 1)
	_list.add_child(grid)

	for index in 7:
		var head := Label.new()
		head.theme_type_variation = &"PhoneSmall"
		head.text = String(GameClock.weekday_name(index)).to_upper().left(2)
		head.custom_minimum_size = Vector2(25.0, 0.0)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(head)
	# Day 1 of a season does not always fall on a Monday, so the grid starts with
	# as many empty cells as the clock puts weekdays before it.
	var first_weekday: int = int(GameClock.date_of(
			int(GameClock.day_for(season, 1, year)))["weekday"])
	for _blank in first_weekday:
		var empty := Control.new()
		empty.custom_minimum_size = Vector2(25.0, 14.0)
		grid.add_child(empty)
	for day_index in GameClock.DAYS_PER_SEASON:
		var number: int = day_index + 1
		grid.add_child(_calendar_cell(number,
				today_here and number == int(GameClock.season_day), marked.has(number)))

	_build_calendar_list(dates, season)

## The three buttons over the grid: back a season, the season on show (which goes
## back to today), and on a season.
func _add_calendar_nav(season: int, year: int) -> void:
	var nav := HBoxContainer.new()
	nav.name = "SeasonNav"
	nav.add_theme_constant_override("separation", 6)
	_list.add_child(nav)
	_add_nav_button(nav, "<", _shift_season.bind(-1))

	var centre := Button.new()
	centre.name = "Season"
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.text = "%s  YEAR %d" % [String(GameClock.SEASON_NAMES[season]).to_upper(), year]
	centre.add_theme_font_size_override("font_size", 9)
	centre.pressed.connect(_go_to_today)
	STYLE.apply_row(centre, _app_colour())
	nav.add_child(centre)

	_add_nav_button(nav, ">", _shift_season.bind(1))

func _add_nav_button(parent: Control, text: String, callback: Callable) -> void:
	var button := Button.new()
	button.custom_minimum_size = Vector2(26.0, 22.0)
	button.text = text
	button.add_theme_font_size_override("font_size", 11)
	button.pressed.connect(callback)
	STYLE.apply_row(button, _app_colour())
	parent.add_child(button)

## A season on, or a season back, over the year ends both ways. The clock is not
## touched: this only moves the page.
func _shift_season(delta: int) -> void:
	var season: int = _cal_season
	var year: int = _cal_year
	season += delta
	while season < 0:
		season += GameClock.SEASONS_PER_YEAR
		year -= 1
	while season >= GameClock.SEASONS_PER_YEAR:
		season -= GameClock.SEASONS_PER_YEAR
		year += 1
	_cal_season = season
	_cal_year = maxi(year, 1)
	UiSound.play(UiSound.SELECT)
	_render()

## The middle button: back to the season the run is in.
func _go_to_today() -> void:
	_cal_season = int(GameClock.season)
	_cal_year = int(GameClock.year)
	UiSound.play(UiSound.SELECT)
	_render()

## One day of the season: its number, in brackets when it is today, with a star
## when a date falls on it.
func _calendar_cell(day_in_season: int, is_today: bool, marked: bool) -> Label:
	var cell := Label.new()
	cell.theme_type_variation = &"PhoneSmall"
	cell.add_theme_font_size_override("font_size", 8)
	cell.custom_minimum_size = Vector2(25.0, 14.0)
	cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var number: String = "%d%s" % [day_in_season, "*" if marked else ""]
	cell.text = "[%s]" % number if is_today else number
	if is_today:
		cell.add_theme_color_override("font_color", THEME.get_color(&"accent", &"Phone"))
	elif marked:
		cell.add_theme_color_override("font_color", THEME.get_color(&"good", &"Phone"))
	return cell

## The dates of the season on show under the grid, in date order.
func _build_calendar_list(dates: Array[Dictionary], season: int) -> void:
	if dates.is_empty():
		_add_hint("NO DATES IN THIS SEASON")
		return
	_add_hint("THIS SEASON")
	for entry in dates:
		_add_card(String(entry["name"]).to_upper(), "%s %d, %s" % [
				String(GameClock.SEASON_NAMES[season]).to_upper(), int(entry["season_day"]),
				String(GameClock.weekday_name(int(entry["weekday"]))).to_upper()])

# --- Notices --------------------------------------------------------------
## The notices, newest reason first: today's dates, the messages he has not
## opened, the bill that is owed. Each is built from the system that owns the
## fact, so a notice cannot say something its app does not.
func _notices() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var events: Node = get_node_or_null("/root/CalendarEvents")
	if events != null:
		for entry: Dictionary in events.today():
			out.append({"title": String(entry["name"]).to_upper(), "sub": "TODAY",
					"target": &"app:calendar"})
	var unread: int = _unread_count()
	if unread > 0:
		out.append({"title": "MESSAGES", "sub": "%d NEW" % unread, "target": &"app:texts"})
	if int(Bills.owed_cents()) > 0:
		out.append({"title": "BILL", "sub": RUN.bill_line(), "target": &"app:bills"})
	return out

func _build_notices() -> void:
	var notices: Array[Dictionary] = _notices()
	if notices.is_empty():
		_add_hint("NOTHING TO REPORT")
	else:
		for notice in notices:
			_add_row(String(notice["title"]), String(notice["sub"]), notice["target"])
	# What is coming, so a quiet day still says what to plan for.
	var events: Node = get_node_or_null("/root/CalendarEvents")
	if events == null:
		return
	var next: Dictionary = events.next_event()
	if next.is_empty() or int(next["day"]) <= int(GameClock.day):
		return
	_add_hint("COMING UP")
	_add_card(String(next["name"]).to_upper(), String(events.date_line(next)).to_upper())

## The same list, as a card under the app grid.
func _add_notices_card() -> void:
	var box: VBoxContainer = _add_card("NOTICES", "")
	var notices: Array[Dictionary] = _notices()
	if notices.is_empty():
		_add_card_line(box, "Nothing new.")
		return
	# Three lines at most: the card is a glance, the NOTICES app is the list.
	for notice in notices.slice(0, 3):
		_add_card_line(box, "%s  %s" % [String(notice["title"]), String(notice["sub"])])

func _mark_read(id: StringName) -> void:
	_read[String(id)] = true

func _on_run_reset() -> void:
	_read.clear()

func _unread_count() -> int:
	var count: int = 0
	for thread in THREADS:
		if not _read.has(String(thread["id"])):
			count += 1
	for mail in RUN.letters():
		if not _read.has(String(mail["id"])):
			count += 1
	return count

# --- The pieces a page is made of -----------------------------------------
## One tappable line: a title and a smaller line under it, with the whole row as
## the button so the pad and the pointer both work.
func _add_actions(actions: Array, tint: Color = Color.TRANSPARENT) -> void:
	for action in actions:
		_add_row(String(action["label"]), String(action["sub"]),
				StringName(action["id"]), tint)

func _add_row(title: String, sub: String, id: StringName,
		tint: Color = Color.TRANSPARENT) -> void:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, 38)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(_on_row.bind(id))
	button.mouse_entered.connect(button.grab_focus)
	STYLE.apply_row(button, tint if tint.a > 0.0 else _row_colour(id))
	_list.add_child(button)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 9.0
	box.offset_top = 4.0
	box.offset_right = -9.0
	box.offset_bottom = -4.0
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(box)

	var head := Label.new()
	head.theme_type_variation = &"PhoneRowTitle"
	head.text = title
	box.add_child(head)

	var line := Label.new()
	line.theme_type_variation = &"PhoneRowSub"
	line.text = sub
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(line)

func _add_card(heading: String, value: String,
		tint: Color = Color.TRANSPARENT) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var accent: Color = tint if tint.a > 0.0 else _app_colour()
	panel.add_theme_stylebox_override("panel", STYLE.card_style(accent))
	_list.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	panel.add_child(box)

	var head := Label.new()
	head.theme_type_variation = &"PhoneHint"
	head.text = heading
	head.add_theme_color_override("font_color", accent.lightened(0.35))
	box.add_child(head)

	if not value.is_empty():
		_add_card_line(box, value, tint)
	return box

## One more line on a card, for the cards that hold a list.
func _add_card_line(box: VBoxContainer, text: String,
		tint: Color = Color.TRANSPARENT) -> void:
	var line := Label.new()
	line.theme_type_variation = &"PhoneText"
	line.text = text
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if tint.a > 0.0:
		line.add_theme_color_override("font_color", tint)
	box.add_child(line)

## A chat bubble: his own lines on the right in the accent bubble, the other
## person's on the left in the grey one.
func _add_bubble(text: String, mine: bool) -> void:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"PhoneBubbleRight" if mine else &"PhoneBubbleLeft"
	panel.add_theme_stylebox_override("panel", STYLE.bubble_style(_app_colour(), mine))
	panel.size_flags_horizontal = Control.SIZE_SHRINK_END if mine else Control.SIZE_SHRINK_BEGIN
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_child(panel)

	var line := Label.new()
	line.theme_type_variation = &"PhoneText"
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# A bubble never runs wider than the screen, and the floor stops a short line
	# from reading as a chip.
	line.custom_minimum_size = Vector2(140.0, 0.0)
	line.text = text
	panel.add_child(line)

func _add_hint(text: String) -> void:
	var label := Label.new()
	label.theme_type_variation = &"PhoneHint"
	label.text = text
	label.add_theme_color_override("font_color", _app_colour().lightened(0.35))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(label)

# --- Reading the game -----------------------------------------------------
func _clock_text() -> String:
	var clock: Node = get_node_or_null("/root/GameClock")
	if clock == null:
		return ""
	return "%s  %s" % [String(clock.weekday_text()).to_upper(), String(clock.time_text(true))]

func _greeting() -> String:
	var clock: Node = get_node_or_null("/root/GameClock")
	if clock == null:
		return "PHONE"
	return "GOOD " + String(clock.period_text()).to_upper()

func _app_title() -> String:
	for app in APPS:
		if app["id"] == _app:
			return String(app["label"])
	return ""

## The colour of an app, or of the open app when none is named. On the home screen
## there is no app, so the notices card takes the notices colour.
func _app_colour(app: StringName = &"") -> Color:
	if app == &"":
		app = _app if _app != &"" else &"notices"
	for entry in APPS:
		if entry["id"] == app:
			return entry["color"]
	return STYLE.DEFAULT_ACCENT

## A row that opens another app takes that app's colour, so the notices page shows
## the colour of each app it points at.
func _row_colour(id: StringName) -> Color:
	var key := String(id)
	if key.begins_with("app:"):
		return _app_colour(StringName(key.trim_prefix("app:")))
	return _app_colour()

# --- The words, from the run ----------------------------------------------
## One thread said now, as bubbles. `mine` puts a line in his own bubble.
func _thread_lines(thread: Dictionary) -> Array[Dictionary]:
	match StringName(thread["kind"]):
		&"bill":
			return _bill_lines()
		&"shift":
			return _shift_lines()
	return _casino_lines()

## The line a thread shows in the list before it is opened.
func _thread_last(thread: Dictionary) -> String:
	match StringName(thread["kind"]):
		&"bill":
			return _bill_preview()
		&"shift":
			return _shift_preview()
	return _casino_preview()

## The bill: what is owed now, and how many Sundays in a row were missed.
func _bill_preview() -> String:
	var owed: int = int(Bills.owed_cents())
	if owed <= 0:
		return "The bill is paid. Thank you."
	var weeks: int = int(Bills.late_weeks())
	if bool(Bills.is_foreclosed()):
		return "The bill is %s. Your home is sealed." % Wallet.format(owed)
	if weeks > 0:
		return "The bill is %s and %s late." % [Wallet.format(owed), RUN.count(weeks, "week")]
	# Not "it was due": on the first afternoon the next Sunday is still six days
	# away, and a preview that says it is late would read as a bug.
	return "The bill is %s. Due Sunday noon." % Wallet.format(owed)

func _bill_lines() -> Array[Dictionary]:
	var owed: int = int(Bills.owed_cents())
	if owed <= 0:
		return [
			{"mine": false, "text": "The bill is paid. The account is clear."},
			{"mine": false, "text": "The next one is due Sunday noon."},
		]
	var days: int = int(Bills.minutes_left()) / (24 * 60)
	var lines: Array[Dictionary] = [
		{"mine": false, "text": "THEODORE. THE BILL IS %s." % Wallet.format(owed)},
		{"mine": false, "text": "SUNDAY NOON, %s FROM NOW." % String(RUN.count(days, "day")).to_upper()},
	]
	var weeks: int = int(Bills.late_weeks())
	if weeks > 0:
		lines.append({"mine": false, "text": "%s UNPAID. %s LATE FEES AND %s INTEREST ON THE ACCOUNT." % [
				String(RUN.count(weeks, "week")).to_upper(),
				Wallet.format(Bills.late_fees_cents()), Wallet.format(Bills.interest_cents())]})
	if bool(Bills.is_foreclosed()):
		lines.append({"mine": false, "text": "YOUR HOME IS SEALED. PAY IN FULL TO OPEN THE DOOR."})
	lines.append({"mine": true, "text": "I get paid when I work. So I'll work."})
	return lines

func _shift_preview() -> String:
	return "Desk 4 is %s." % RUN.desk_phrase()

func _shift_lines() -> Array[Dictionary]:
	var lines: Array[Dictionary] = [
		{"mine": false, "text": "Desk 4 is yours today. The desk is %s." % RUN.desk_phrase()},
		{"mine": false, "text": "Three sheets a shift. " + RUN.shift_pay()},
	]
	var last: Dictionary = RUN.last_entry(&"stamp_pay")
	if not last.is_empty():
		lines.append({"mine": false, "text": "Your last shift paid %s. Not nothing." % [
			Wallet.format(int(last["amount"]))]})
	lines.append({"mine": true, "text": "%s. I know." % RUN.shift_hours()})
	return lines

## The casino's record, read from the wallet's statement: a spin is a slot bet
## and a payout is a slot win, so nothing here counts anything of its own.
func _casino_stats() -> Dictionary:
	var spins: int = 0
	var won: int = 0
	var last_reason: StringName = &""
	var last_amount: int = 0
	for entry in Wallet.get_transactions():
		var reason := StringName(entry["reason"])
		var amount: int = int(entry["amount"])
		if reason == &"slot_bet":
			spins += 1
		elif reason == &"slot_win":
			won += amount
		else:
			continue
		last_reason = reason
		last_amount = amount
	return {"spins": spins, "won": won,
			"last_win": last_amount if last_reason == &"slot_win" else 0}

func _casino_preview() -> String:
	var stats := _casino_stats()
	var spins: int = int(stats["spins"])
	if spins == 0:
		return "No lever pulled yet."
	return "%s. The reels have paid %s." % [RUN.count(spins, "spin"), Wallet.format(int(stats["won"]))]

func _casino_lines() -> Array[Dictionary]:
	var stats := _casino_stats()
	var spins: int = int(stats["spins"])
	var lines: Array[Dictionary] = [
		{"mine": false, "text": "THE 777. The JACKPOT banks are lit all night."},
	]
	if spins == 0:
		lines.append({"mine": false, "text": "No lever pulled yet. The first spin is free to dream about."})
		return lines
	lines.append({"mine": false, "text": "%s so far. The reels have paid %s." % [
		RUN.count(spins, "spin"), Wallet.format(int(stats["won"]))]})
	if int(stats["last_win"]) > 0:
		lines.append({"mine": false, "text": "The last win was %s. Come back for the rest." % [
			Wallet.format(int(stats["last_win"]))]})
	else:
		lines.append({"mine": false, "text": "The last spin paid nothing. The lever is still warm."})
	lines.append({"mine": true, "text": "One more."})
	return lines

## A page of the internet, built from the run.
func _site_body(site: Dictionary) -> String:
	match StringName(site["kind"]):
		&"city":
			return _city_hall_page()
		&"academy":
			return _academy_page()
	return _feed_page()

## City hall: the office's own hours and the bill that is owed.
func _city_hall_page() -> String:
	# The page title already says CITY HALL, so the body starts with the news.
	var lines: PackedStringArray = [
		"THE OFFICE IS %s." % RUN.desk_phrase().to_upper(),
		"The stamp desk takes shifts %s, Monday to Friday." % RUN.shift_hours(),
		"",
		"BILLS",
	]
	lines.append_array(RUN.bill_status())
	return "\n".join(lines)

## The academy: the phrases he has not learned, named from the phrase table so the
## page, the phrase app and the standoff menu can never disagree.
func _academy_page() -> String:
	var lines: PackedStringArray = [
		"LEARN TO TALK YOUR WAY OUT",
		"",
		"You know %s." % RUN.count(PHRASES.all().size(), "phrase"),
		"",
	]
	var locked: Array[Dictionary] = PHRASES.locked()
	if locked.is_empty():
		lines.append("Nothing left to teach. For now.")
		return "\n".join(lines)
	lines.append("STILL TO LEARN")
	for index in locked.size():
		lines.append("%d  %s" % [index + 1, String(locked[index]["label"])])
		lines.append("   %s" % String(locked[index]["how"]))
	return "\n".join(lines)

## The academy's lessons: one row per phrase that has a lesson and is not
## learned yet. FLIRT and DROP THE SUBJECT have no lesson in this build, so they
## stay teasers in the page body.
func _academy_actions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for phrase in PHRASES.LEARNABLE:
		if PHRASES.is_learned(phrase["id"]):
			continue
		out.append({
			"label": "LEARN: %s" % String(phrase["label"]),
			"sub": "FREE LESSON. SELECT TO ENROLL.",
			"id": StringName("learn:" + String(phrase["id"])),
		})
	return out

## The feed: his day in the town, from the clock, the statement, the flags of the
## people he has talked down and the phrase table.
func _feed_page() -> String:
	var totals: Dictionary = RUN.day_totals()
	var learned: int = PHRASES.all().size()
	return "\n".join([
		"YOUR CITY, TODAY",
		"%s, %s." % [String(GameClock.weekday_text()).capitalize(),
				String(GameClock.period_text()).to_lower()],
		"",
		"Level %d." % int(Game.player_stats.get("level", 1)),
		"%s in. %s out." % [Wallet.format(int(totals["in"])), Wallet.format(int(totals["out"]))],
		_resting_line(),
		"%s learned. %s still to find." % [
			RUN.count(learned, "phrase"), RUN.count(PHRASES.locked().size(), "phrase")],
	])

## Who is off the street right now: the beaten marks the world sets, asked the
## same way the standoff menu asks them.
func _resting_line() -> String:
	var away: PackedStringArray = []
	for key in Game.flags:
		var name: String = String(key)
		if not name.begins_with("beaten:"):
			continue
		name = name.trim_prefix("beaten:")
		if not Game.can_fight_enemy(name):
			away.append(name.to_upper())
	if away.is_empty():
		return "Nobody is off the street today."
	return "Off the street: %s." % ", ".join(away)

## What a learned phrase does, said in the words the phrase table uses, plus the
## line he says when he uses it.
func _phrase_body(phrase: Dictionary) -> String:
	return "DIFFICULTY %d\nA GOOD ROLL ADDS %d\nA BAD ROLL TAKES %d\n\n%s" % [
		int(phrase["dc"]), int(phrase["goodwill"]), int(phrase["penalty"]),
		String(phrase["line"])]

func _pay_bills() -> void:
	var owed: int = int(Bills.owed_cents())
	if owed <= 0:
		_pay_note = "NOTHING TO PAY"
	elif bool(Bills.pay()):
		_pay_note = "PAID " + Wallet.format(owed)
	else:
		_pay_note = "NOT ENOUGH MONEY   NEED " + Wallet.format(owed)
	UiSound.play(UiSound.SELECT)
	_render()

# --- Saving ---------------------------------------------------------------
## SaveSystem finds these three on any root node; the phone only has to keep
## which messages were opened, because everything else on it is read from the
## systems that own it.
func save_key() -> StringName:
	return &"phone"

func save_data() -> Dictionary:
	return {"read": _read.keys()}

func load_data(data: Dictionary) -> void:
	_read.clear()
	var saved: Variant = data.get("read", [])
	if saved is Array:
		for id: Variant in saved:
			_read[String(id)] = true

# --- Input ----------------------------------------------------------------
## C opens and closes the phone from anywhere the phone may open. It is taken
## here, before the GUI, so the key is the phone's and nothing else's.
func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("phone") or event.is_echo():
		return
	# The map is up: this press is its own, and it takes it in its own handler.
	if _map != null and _map.visible:
		return
	if _open:
		close()
	elif _can_open():
		open()
	else:
		return
	get_viewport().set_input_as_handled()

## Esc walks one page back, as it does everywhere else in the game.
func _unhandled_input(event: InputEvent) -> void:
	if not _open or not event.is_action_pressed("ui_cancel"):
		return
	_back()
	get_viewport().set_input_as_handled()

# --- Helpers --------------------------------------------------------------
func _find(table: Array[Dictionary], id: StringName) -> Dictionary:
	for entry in table:
		if entry["id"] == id:
			return entry
	return {}

## The first button in a page, so the pad starts on something. The first button
## on the home screen is inside a cell of the grid, hence the walk.
func _first_button(node: Node) -> Button:
	for child in node.get_children():
		if child is Button:
			return child
		var found: Button = _first_button(child)
		if found != null:
			return found
	return null

# --- Icons ----------------------------------------------------------------
## Soft colour glows behind the phone screen. They stay clear of the screen's
## rounded corners, which the screen clips.
class PhoneBackdrop extends Control:
	var _glow: GradientTexture2D = null

	func _ready() -> void:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		gradient.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 1.0),
			Color(1.0, 1.0, 1.0, 0.35),
			Color(1.0, 1.0, 1.0, 0.0),
		])
		_glow = GradientTexture2D.new()
		_glow.gradient = gradient
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 128
		_glow.height = 128

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		_blob(Vector2(w * 0.5, 42.0), 96.0, Color(0.38, 0.29, 0.95, 0.5))
		_blob(Vector2(w - 8.0, h * 0.42), 80.0, Color(0.98, 0.26, 0.56, 0.42))
		_blob(Vector2(12.0, h * 0.79), 78.0, Color(0.08, 0.72, 0.78, 0.42))

	func _blob(centre: Vector2, radius: float, tint: Color) -> void:
		var extent := Vector2(radius, radius)
		draw_texture_rect(_glow, Rect2(centre - extent, extent * 2.0), false, tint)

## The app icons, drawn rather than shipped as art, so a prototype does not
## carry five bitmaps that the real design would replace anyway. The main colour
## is white on the coloured tile, and the cut-out details use the tile colour.
## The shapes are only as detailed as a 26 px tile can show.
class PhoneIcon extends Control:
	var kind: StringName = &""
	var ink: Color = Color(0.07, 0.085, 0.11, 1)

	func _draw() -> void:
		var accent := Color(1.0, 1.0, 1.0, 0.98)
		var box := Vector2(size.x, size.y)
		match kind:
			&"bubble":
				_round(Rect2(0.0, 1.0, box.x, box.y - 8.0), 7, accent)
				draw_colored_polygon(PackedVector2Array([
					Vector2(7.0, box.y - 8.0),
					Vector2(7.0, box.y - 1.0),
					Vector2(14.0, box.y - 8.0)]), accent)
				for i in 3:
					draw_circle(Vector2(7.0 + float(i) * 6.0, box.y * 0.5 - 3.0), 1.6, ink)
			&"envelope":
				_round(Rect2(0.0, 4.0, box.x, box.y - 8.0), 3, accent)
				draw_polyline(PackedVector2Array([
					Vector2(1.0, 5.5),
					Vector2(box.x * 0.5, box.y * 0.55),
					Vector2(box.x - 1.0, 5.5)]), ink, 1.8)
			&"card":
				_round(Rect2(0.0, 5.0, box.x, box.y - 10.0), 3, accent)
				draw_rect(Rect2(0.0, 9.0, box.x, 3.0), ink)
				draw_rect(Rect2(3.0, 14.0, 6.0, 4.0), ink)
			&"bill":
				_round(Rect2(5.0, 1.0, box.x - 10.0, box.y - 3.0), 2, accent)
				for i in 3:
					draw_rect(Rect2(9.0, 7.0 + float(i) * 5.0,
							box.x - 18.0 - float(i) * 4.0, 2.0), ink)
			&"globe":
				draw_circle(box * 0.5, box.x * 0.48, accent)
				draw_arc(box * 0.5, box.x * 0.33, 0.0, TAU, 24, ink, 1.4)
				draw_line(Vector2(1.0, box.y * 0.5), Vector2(box.x - 1.0, box.y * 0.5), ink, 1.4)
			&"pin":
				draw_colored_polygon(PackedVector2Array([
					Vector2(box.x * 0.5, box.y),
					Vector2(3.0, box.y * 0.55),
					Vector2(box.x - 3.0, box.y * 0.55)]), accent)
				draw_circle(Vector2(box.x * 0.5, box.y * 0.42), 8.0, accent)
				draw_circle(Vector2(box.x * 0.5, box.y * 0.42), 3.0, ink)
			&"lines":
				for row in 3:
					var width: float = box.x if row != 1 else box.x * 0.65
					_round(Rect2(0.0, 4.0 + float(row) * 7.0, width, 3.0), 1, accent)
			&"calendar":
				_round(Rect2(0.0, 2.0, box.x, box.y - 4.0), 4, accent)
				draw_rect(Rect2(0.0, 7.0, box.x, 3.0), ink)
				for row in 2:
					for column in 3:
						draw_rect(Rect2(4.0 + float(column) * 7.0,
								13.0 + float(row) * 6.0, 4.0, 3.0), ink)
			&"bell":
				draw_colored_polygon(PackedVector2Array([
					Vector2(6.0, box.y - 9.0),
					Vector2(8.0, 9.0),
					Vector2(box.x - 8.0, 9.0),
					Vector2(box.x - 6.0, box.y - 9.0)]), accent)
				draw_rect(Rect2(4.0, box.y - 10.0, box.x - 8.0, 3.0), accent)
				draw_circle(Vector2(box.x * 0.5, box.y - 4.0), 2.4, accent)

	func _round(rect: Rect2, radius: int, colour: Color) -> void:
		var style := StyleBoxFlat.new()
		style.bg_color = colour
		style.set_corner_radius_all(radius)
		draw_style_box(style, rect)

## Signal bars and a battery, the two things every status bar has. Drawn for the
## same reason as the app icons.
class StatusIcons extends Control:
	func _draw() -> void:
		var tint: Color = get_theme_color(&"status", &"Phone")
		for bar in 3:
			var height: float = 3.0 + float(bar) * 3.0
			draw_rect(Rect2(Vector2(float(bar) * 4.0, 12.0 - height), Vector2(3.0, height)), tint)
		draw_rect(Rect2(Vector2(18.0, 2.0), Vector2(16.0, 9.0)), tint, false, 1.2)
		draw_rect(Rect2(Vector2(35.0, 4.5), Vector2(2.0, 4.0)), tint)
		draw_rect(Rect2(Vector2(20.0, 4.0), Vector2(10.0, 5.0)), tint)
