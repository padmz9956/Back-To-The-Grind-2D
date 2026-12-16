extends Node

## Checks the prototype cellphone: that C opens and closes it, that every app
## reads the live game (the bank pays the real bill, the phrase app lists what
## Phrases knows and does not know), that BACK walks one page at a time, and that
## the phone gives the screen back when it closes.
##
## HOW TO RUN, like tools/playtest.gd:
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_phone.gd tools_probe.gd
##     $GODOT --headless --path .
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

var _failed: int = 0

const PHRASES := preload("res://scripts/social/phrases.gd")
const STAMP := preload("res://scripts/economy/stamp_job.gd")
const RUN := preload("res://scripts/ui/run_copy.gd")
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")

var _phone: Node = null

func _ready() -> void:
	await get_tree().process_frame
	Game.reset_run()
	get_tree().change_scene_to_file("res://scenes/overworld.tscn")
	await get_tree().create_timer(1.5).timeout
	_phone = get_node_or_null("/root/Phone")
	_ok("the phone is an autoload", _phone != null)
	if _phone == null:
		_finish()
		return
	_ok("C is bound to the phone", InputMap.has_action(&"phone"))
	_ok("the phone starts closed", not _phone.visible)
	_check_home()
	_check_texts()
	_check_live_texts()
	_check_mail()
	_check_phrases()
	_check_web()
	_check_academy_lesson()
	_check_gps()
	await _check_bank()
	_check_live_after()
	_check_close()
	_finish()

func _finish() -> void:
	print("PROBE ===== RESULT: %d failed %s =====" % [_failed, "check" if _failed == 1 else "checks"])
	get_tree().quit()

func _want(label: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("PROBE phone: %-40s %s (want %s) %s" % [label, str(got), str(want), "ok" if ok else "FAILED"])

func _ok(label: String, ok: bool) -> void:
	if not ok:
		_failed += 1
	print("PROBE phone: %-40s %s" % [label, "ok" if ok else "FAILED"])

# --- Pages ----------------------------------------------------------------
func _check_home() -> void:
	_phone.open()
	_ok("C opens the phone", _phone.visible)
	_ok("the game is frozen", get_tree().paused)
	_ok("the phone holds the one-menu gate", UI_MODAL.is_held())
	_ok("the home screen is the first page", _phone._app == &"")
	# Eight tiles: the calendar and the notices, then the six apps, in a 3-wide
	# grid that wraps.
	var tiles: int = _count_buttons(_phone._list)
	_want("nine app tiles", tiles, 9)
	var texts: Array[String] = _texts(_phone._list)
	for app in _phone.APPS:
		_ok("the home screen names %s" % app["label"], texts.has(String(app["label"])))
	_want("the status bar has the clock", _phone._status_time.text,
			"%s  %s" % [String(GameClock.weekday_text()).to_upper(),
				String(GameClock.time_text(true))])

func _check_texts() -> void:
	_phone._on_row(&"app:texts")
	_want("TEXTS opens", _phone._app, &"texts")
	_want("three threads and BACK", _count_buttons(_phone._list), 4)
	_phone._on_row(&"thread:mom")
	_want("a thread opens", _phone._detail.get("kind", &""), &"thread")
	_want("three lines in the thread", _count_bubbles(_phone._list), 3)
	_phone._back()
	_want("BACK leaves the thread", _phone._detail.is_empty(), true)
	_phone._back()
	_want("BACK leaves the app", _phone._app, &"")

func _check_mail() -> void:
	_phone._on_row(&"app:mail")
	_want("three mails and BACK", _count_buttons(_phone._list), 4)
	_phone._on_row(&"mail:power")
	_ok("a mail opens as a page", _phone._detail.get("kind", &"") == &"page")
	var body: String = String(_phone._detail.get("body", ""))
	_ok("the mail keeps its subject", body.contains(String(RUN.LETTERS[1]["subject"])))
	_ok("the bill company's mail quotes the real bill", body.contains(
			"%s   %s" % [Bills.bill_text(), String(Bills.due_text())]))
	_phone._back()
	_phone._back()

## The texts are built from the run, not written into the phone: the bill that is
## owed, the desk's own hours and the casino's empty record on a new run.
func _check_live_texts() -> void:
	var owed: int = int(Bills.owed_cents())
	_ok("a bill is owed for the text", owed > 0)
	_ok("the bill company's text names the real bill",
			_phone._thread_last(_phone.THREADS[0]).contains(Wallet.format(owed)))
	var desk: String = "open until" if STAMP.is_open(
			int(GameClock.hour), int(GameClock.minute), int(GameClock.weekday)) else "shut until"
	_ok("the boss's text knows the desk's hours",
			_phone._thread_last(_phone.THREADS[1]).contains(desk))
	_ok("the casino's text knows he has not played",
			_phone._thread_last(_phone.THREADS[2]).contains("No lever"))
	# The letters read the same state, at the numbers the game uses.
	_ok("the letter quotes what a sheet pays", RUN.body(RUN.LETTERS[0]).contains(
			Wallet.format(STAMP.PAY_PER_SHEET_CENTS)))
	_ok("the bill letter quotes the bill", RUN.body(RUN.LETTERS[1]).contains(
			Bills.bill_text()))
	_ok("the feed letter counts today's statement", RUN.body(RUN.LETTERS[2]).contains(
			"%d entries" % int(RUN.day_totals()["count"])))

## After the bank has paid and a shift and a spin have landed in the statement,
## the same words say so. This is what makes them live text, not sample text.
func _check_live_after() -> void:
	Wallet.set_balance(int(Bills.owed_cents()) + 1000, &"probe")
	if int(Bills.owed_cents()) > 0:
		Bills.pay()
	_ok("the bill company's text knows the bill is paid",
			_phone._thread_last(_phone.THREADS[0]).contains("bill is paid"))
	Wallet.add(STAMP.PAY_PER_SHEET_CENTS, &"stamp_pay")
	Wallet.spend(200, &"slot_bet")
	Wallet.add(3500, &"slot_win")
	var boss: String = _joined(_phone._thread_lines(_phone.THREADS[1]))
	_ok("the boss's text quotes the last shift",
			boss.contains(Wallet.format(STAMP.PAY_PER_SHEET_CENTS)))
	var casino: String = _joined(_phone._thread_lines(_phone.THREADS[2]))
	_ok("the casino's text counts the spin", casino.contains("1 spin"))
	_ok("and names the last win", casino.contains(Wallet.format(3500)))

func _check_phrases() -> void:
	_phone._on_row(&"app:phrases")
	var texts: Array[String] = _texts(_phone._list)
	_ok("the learned list is headed", texts.has("LEARNED"))
	_ok("the locked list is headed", texts.has("NOT LEARNED YET"))
	for phrase in PHRASES.all():
		_ok("learned: %s" % phrase["label"], texts.has(String(phrase["label"])))
	for phrase in PHRASES.locked():
		_ok("not learned: %s" % phrase["label"], texts.has(String(phrase["label"])))
	# A locked phrase is listed but is not a phrase the standoff menu offers.
	_ok("a locked phrase is not in the roll list", PHRASES.by_id(PHRASES.LOCKED[0]["id"]).is_empty())
	_phone._on_row(&"locked:" + String(PHRASES.LOCKED[0]["id"]))
	_ok("a locked phrase opens", String(_phone._detail.get("body", "")).contains("NOT LEARNED"))
	_phone._back()
	_phone._on_row(&"phrase:" + String(PHRASES.all()[0]["id"]))
	_ok("a learned phrase opens", String(_phone._detail.get("body", "")).contains("DIFFICULTY"))
	_phone._back()
	_phone._back()

## The internet reads the run too: the bill and the desk's hours on city hall, the
## unlearned phrases on the academy, the day and the street on the feed.
func _check_web() -> void:
	_phone._on_row(&"app:web")
	_want("three sites and BACK", _count_buttons(_phone._list), 4)

	_phone._on_row(&"site:city")
	var city: String = String(_phone._detail.get("body", ""))
	_ok("city hall names the bill", city.contains(Bills.bill_text()))
	_ok("city hall quotes the office's hours", city.contains("%s to %s" % [
			RUN.hour_text(STAMP.OPEN_HOUR), RUN.hour_text(STAMP.CLOSE_HOUR)]))
	_ok("city hall says whether the desk is open",
			city.contains("IS OPEN" if STAMP.is_open(
					int(GameClock.hour), int(GameClock.minute), int(GameClock.weekday)) else "IS SHUT"))
	_phone._back()

	_phone._on_row(&"site:academy")
	var academy: String = String(_phone._detail.get("body", ""))
	for phrase in PHRASES.locked():
		_ok("the academy lists %s" % phrase["label"], academy.contains(String(phrase["label"])))
	_ok("the academy counts the learned phrases",
			academy.contains("You know %s" % RUN.count(PHRASES.all().size(), "phrase")))
	_ok("and says where each is learned", academy.contains(String(PHRASES.locked()[0]["how"])))
	_phone._back()

	_phone._on_row(&"site:feed")
	var feed: String = String(_phone._detail.get("body", ""))
	_ok("the feed names his level",
			feed.contains("Level %d." % int(Game.player_stats.get("level", 1))))
	_ok("the feed counts today's money",
			feed.contains(Wallet.format(int(RUN.day_totals()["in"]))))
	_ok("the feed says who is off the street", feed.contains("off the street"))
	_phone._back()
	_phone._back()

## The Spam Academy can teach BEG FOR IT: the lesson row appears, taking it
## moves the phrase from the locked list to the learned one, and the academy
## page counts it from then on.
func _check_academy_lesson() -> void:
	_phone._on_row(&"app:web")
	_phone._on_row(&"site:academy")
	_ok("the academy offers the beg lesson",
		_texts(_phone._list).has("LEARN: BEG FOR IT"))
	_ok("the lesson starts unknown", not PHRASES.is_learned(PHRASES.BEG))
	_ok("the academy counts the phrases known first",
		String(_phone._detail.get("body", "")).contains(
			"You know %s" % RUN.count(PHRASES.all().size(), "phrase")))
	_phone._on_row(&"learn:beg")
	_ok("selecting the lesson teaches beg", PHRASES.is_learned(PHRASES.BEG))
	var body: String = String(_phone._detail.get("body", ""))
	_want("which adds one known phrase", PHRASES.all().size(), 3)
	_ok("the academy counts the new phrase",
		body.contains("You know %s" % RUN.count(PHRASES.all().size(), "phrase")))
	_ok("and stops listing beg as still to learn", not body.contains("BEG FOR IT"))
	_ok("the lesson row leaves the page",
		not _texts(_phone._list).has("LEARN: BEG FOR IT"))
	_phone._back()
	_phone._on_row(&"app:phrases")
	var texts: Array[String] = _texts(_phone._list)
	_ok("the phrase app lists beg as learned", texts.has("BEG FOR IT"))
	_phone._on_row(&"phrase:beg")
	_ok("the learned phrase opens",
		String(_phone._detail.get("body", "")).contains("DIFFICULTY"))
	_phone._back()
	_phone._back()
	# Two BACKs leave the phrase list and land on the home screen with the phone
	# still open, the state the GPS check next expects.

## The GPS app: the two overworlds, the places inside the chosen one, and the
## look around (zoom and pan) held inside its window. Interiors are not in the
## app at all: a place is shown on the street, never as the room behind the door.
func _check_gps() -> void:
	var map: Control = _phone._map
	# The home tile is the way in for the player. It must take the same road as
	# the row, or the map never opens and the page is only a title.
	var tile := _phone._list.find_child("GpsTile", true, false) as Button
	_ok("the GPS tile is on the home screen", tile != null)
	if tile != null:
		tile.pressed.emit()
	_ok("the GPS tile opens the map", map.visible)
	_ok("the tile leaves the phone screen aside", not _phone._root.visible)
	map.close()
	# The id route reopens it, so a row that names the GPS reaches the map too.
	_phone._on_row(&"app:gps")
	_ok("the id route opens the map again", map.visible)
	_ok("the phone stays open behind it", _phone.visible and get_tree().paused)
	# Only the two streets: the interiors are not levels of this app.
	_want("only the two overworlds are in the app", map.LEVELS.size(), 2)
	_want("and they are the list", map._buttons.size(), 2)
	_want("the list in order", _button_texts(map._column),
			["THE TOWN   HERE", "THE CITY"])
	for id in ["mart", "office", "casino", "theodore_house"]:
		_ok("no interior level: %s" % id, map._level(id).is_empty())
	_want("the map opens on the level he is in", map._selected, "overworld")
	_ok("the marker is on the map", map._pin.visible)
	# The marker is a child of the window, so its position is in window pixels.
	var view: Rect2 = Rect2(Vector2.ZERO, map._view.size)
	_ok("the marker sits inside the window", view.has_point(map._pin.position + map._pin.size * 0.5))
	_want("the card says where he is", map._status.text, "YOU ARE HERE")
	# The second page: the places inside the town, each one marked on the street.
	map._open_places()
	_want("a level opens its place list", map._page, &"places")
	_want("BACK and three places", map._buttons.size(), 4)
	_want("the places are named", _button_texts(map._column).slice(1),
			["THE MART", "THEODORE'S HOUSE", "ROAD TO THE CITY"])
	_ok("every place is marked on the map",
			map._spots[0].visible and map._spots[1].visible and map._spots[2].visible)
	_ok("a place has no interior picture", map._canvas.texture.resource_path
			== String((map.LEVELS[0] as Dictionary)["texture"]))
	# Choosing one zooms to it and names it.
	map._select_place(0)
	_want("a place is chosen", map._place, 0)
	_want("the map zooms to it", map._zoom, map.PLACE_ZOOM)
	_ok("the card names it", String(map._status.text).contains("MART"))
	_ok("its marker is picked out", map._spots[0].selected)
	_ok("the others are not", not map._spots[1].selected)
	# Esc walks back to the level list, as _back_page does.
	map._back_page()
	_want("BACK returns to the levels", map._page, &"levels")
	_ok("the place markers go away", not map._spots[0].visible)
	# The city page: its own places, and no marker, because he is not there.
	map._select_level("city1")
	_ok("the city has its own painting", map._canvas.texture != null)
	_ok("no marker away from his level", not map._pin.visible)
	_want("the card says that too", map._status.text, "NOT YOUR AREA")
	map._open_places()
	_want("the city places", _button_texts(map._column).slice(1),
			["THE 777", "THE OFFICE", "ROAD TO THE TOWN"])
	# The office note asks the job for its hours, so the GPS cannot print hours
	# the desk no longer keeps.
	map._select_place(1)
	_ok("the office note prints the desk's hours",
			String(map._note.text).contains(STAMP.hours_text()))
	_ok("the note leaves no placeholder behind", not String(map._note.text).contains("{"))
	# Look around: zoom grows the painting, and a wild pan is held inside it.
	map._back_page()
	map._back_page()
	var fitted: Vector2 = map._canvas.size
	map._zoom_by(0.5)
	_ok("the wheel zooms in", map._zoom > 1.0 and map._canvas.size.x > fitted.x)
	map._offset = Vector2(10000, 10000)
	map._layout_map()
	var slack: Vector2 = (map._canvas.size - map._view.size) * 0.5
	_ok("the pan cannot leave the painting",
			absf(map._offset.x) <= maxf(slack.x, 0.0) + 0.5
			and absf(map._offset.y) <= maxf(slack.y, 0.0) + 0.5)
	map._zoom_by(99.0)
	_want("the zoom stops at the top", map._zoom, map.ZOOM_MAX)
	map.close()
	_ok("C closes the map", not map.visible)
	_ok("the phone screen comes back", _phone._root.visible)
	_ok("and the phone is still open", _phone.visible)

func _check_bank() -> void:
	_phone._on_row(&"app:bank")
	var texts: Array[String] = _texts(_phone._list)
	_ok("the bank shows the balance", texts.has(Wallet.money_text()))
	_ok("the bank leaves the paying to the bills app", not texts.has("PAY THE BILL"))
	_phone._back()

	# The bills app: what is owed, and the one row that pays it.
	_phone._on_row(&"app:bills")
	texts = _texts(_phone._list)
	_ok("the bills app shows what is owed", texts.has(RUN.bill_line()))
	_ok("the bills app offers to pay", texts.has("PAY THE BILL"))
	var owed: int = int(Bills.owed_cents())
	_ok("a bill is owed for the check", owed > 0)
	# Enough money, so the payment is the success path.
	Wallet.set_balance(owed + 1000, &"probe")
	_phone._on_row(&"bills:pay")
	_want("the bill is paid from the phone", int(Bills.owed_cents()), 0)
	_ok("the bills app says it paid", String(_phone._pay_note).begins_with("PAID"))
	_phone._on_row(&"bills:pay")
	_want("a second press says nothing is owed", _phone._pay_note, "NOTHING TO PAY")
	# And the failure path: an unpaid week with an empty wallet.
	Bills.reset_bills()
	Wallet.set_balance(0, &"probe")
	_phone._on_row(&"bills:pay")
	_ok("an empty wallet cannot pay", String(_phone._pay_note).begins_with("NOT ENOUGH"))
	_ok("and the bill is still owed", int(Bills.owed_cents()) > 0)
	_phone._back()

func _check_close() -> void:
	_want("closing from home", _phone._app, &"")
	_phone._back()
	_ok("the phone closes", not _phone.visible)
	_ok("the game runs again", not get_tree().paused)
	_ok("the gate is free again", not UI_MODAL.is_held())
	# The pause menu is the next phone-shaped hole: it must open again.
	_phone.open()
	_phone.close()
	_ok("it reopens after closing", not get_tree().paused)

# --- Helpers --------------------------------------------------------------
func _texts(node: Node) -> Array[String]:
	var out: Array[String] = []
	for child in node.get_children():
		if child is Label:
			out.append(String(child.text))
		out.append_array(_texts(child))
	return out

## The words of a thread, joined: what a reader sees, as one string.
func _joined(lines: Array) -> String:
	var out: PackedStringArray = []
	for line in lines:
		out.append(String((line as Dictionary)["text"]))
	return "\n".join(out)

## The button labels of a list, in order: a list is buttons, not labels.
func _button_texts(node: Node) -> Array[String]:
	var out: Array[String] = []
	for child in node.get_children():
		if child is Button:
			out.append(String((child as Button).text))
		out.append_array(_button_texts(child))
	return out

func _count_buttons(node: Node) -> int:
	var count: int = 0
	for child in node.get_children():
		if child is Button:
			count += 1
		count += _count_buttons(child)
	return count

func _count_bubbles(node: Node) -> int:
	var count: int = 0
	for child in node.get_children():
		if child is PanelContainer and child.theme_type_variation in [&"PhoneBubbleLeft", &"PhoneBubbleRight"]:
			count += 1
		count += _count_bubbles(child)
	return count
