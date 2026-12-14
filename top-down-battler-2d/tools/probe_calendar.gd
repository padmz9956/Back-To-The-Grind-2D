extends Node

## Checks the four-season calendar, the date the phone shows, the event registry
## and that both survive a save and a load.
##
## Run like the other probes: copy this file over tools_probe.gd, add that as the
## SysProbe autoload, and run Godot headless.

var _failed: int = 0

func _ready() -> void:
	await get_tree().process_frame
	Game.reset_run()
	await get_tree().create_timer(0.3).timeout

	var clock: Node = get_node("/root/GameClock")
	var events: Node = get_node("/root/CalendarEvents")

	# --- The calendar is four seasons of thirty days ------------------------
	_check(int(clock.day) == 1, "a new run starts on day 1")
	_check(int(clock.season) == 2 and int(clock.season_day) == 1 and int(clock.year) == 1,
			"day 1 is Autumn 1 of year 1")
	_check(String(clock.date_text()) == "Autumn 1", "the date reads Autumn 1")
	_check(String(clock.weekday_name(int(clock.weekday))) == "Sun",
			"the run starts on a Sunday, as GameClock's start weekday says")
	_check(int(clock.days_left_in_season()) == 30, "Autumn 1 has the whole season ahead of it")

	_advance_days(clock, 29)
	_check(int(clock.season) == 2 and int(clock.season_day) == 30,
			"thirty days of autumn, the last one is Autumn 30")
	_check(int(clock.days_left_in_season()) == 1, "Autumn 30 has one day left")
	_advance_days(clock, 1)
	_check(int(clock.season) == 3 and int(clock.season_day) == 1,
			"the day after Autumn 30 is Winter 1")
	_check(int(clock.weekday) == int(clock.weekday_of_season_start()),
			"the grid's first column is the weekday of Winter 1")
	_advance_days(clock, 30)
	_check(int(clock.season) == 0 and int(clock.season_day) == 1 and int(clock.year) == 2,
			"Winter 30 is followed by Spring 1, the first season of year 2")
	_advance_days(clock, 60)
	_check(int(clock.season) == 2 and int(clock.season_day) == 1 and int(clock.year) == 2,
			"120 days later it is Autumn 1 again, in year 2")
	_check(int(clock.day) == 121, "that is clock day 121")

	# --- The dates ----------------------------------------------------------
	events.add_yearly(&"fair", "Harvest Fair", 2, 12)
	_check(events.in_season(2, 1).size() == 1, "one date in the autumn of year 1")
	_check(int(clock.day_for(2, 12, 1)) == 12, "Autumn 12 of year 1 is clock day 12")
	_check(int(clock.day_for(2, 12, 2)) == 132, "the same date a year later is day 132")
	_check(events.on_day(132).size() == 1, "the harvest fair falls on day 132 of year 2")
	_check(String(events.on_day(132)[0]["name"]) == "Harvest Fair",
			"the yearly date keeps its name")
	_check(String(events.date_line(events.on_day(132)[0])) == "Autumn 12, Fri",
			"the date line names the season, the day and the weekday")

	events.add_once(&"visitor", "The Inspector", int(clock.day) + 3)
	_check(events.once().size() == 1, "the one-time date is on the list")
	_check(events.on_day(124).size() == 1, "the one-time date falls on day 124")
	var next: Dictionary = events.next_event()
	_check(not next.is_empty() and int(next["day"]) == 124,
			"the next date is the one-time visit")

	# --- Saving and loading -------------------------------------------------
	SaveSystem.save_game()
	Game.reset_run()
	await get_tree().create_timer(0.2).timeout
	_check(events.once().is_empty(), "a new run clears the dates")
	_check(int(clock.day) == 1, "a new run puts the clock back to day 1")
	_check(bool(SaveSystem.load_game()), "the save that was written can be read")

	await get_tree().create_timer(0.3).timeout
	_check(int(clock.day) == 121, "the loaded clock keeps its day")
	_check(int(clock.season) == 2 and int(clock.season_day) == 1 and int(clock.year) == 2,
			"the date after a load comes from the saved time, not from a second counter")
	_check(events.once().size() == 1 and int(events.once()[0]["day"]) == 124,
			"the one-time date survives a load")
	_check(events.on_day(124).size() == 1, "the loaded one-time date is back on its day")

	# --- The phone's calendar page -----------------------------------------
	get_tree().change_scene_to_file("res://scenes/overworld.tscn")
	await get_tree().create_timer(0.8).timeout
	var phone: Node = get_node("/root/Phone")
	phone.open()
	await get_tree().process_frame
	var home_text: String = _text_of(phone._list)
	_check(home_text.contains("CALENDAR"), "the home screen has the calendar app")
	_check(phone._unread_count() == 6, "the home screen counts the unopened messages")
	_check(home_text.contains("NOTICES"), "the home screen has the notices card")
	_check(phone._notices().size() >= 2, "the notices hold the messages and the bill")
	# A date today becomes the first notice, so the two screens agree.
	events.add_yearly(&"fair_now", "Harvest Fair", int(clock.season), int(clock.season_day))
	var notices: Array[Dictionary] = phone._notices()
	_check(not notices.is_empty() and String(notices[0]["title"]) == "HARVEST FAIR" \
			and String(notices[0]["sub"]) == "TODAY", "a date today is the first notice")

	phone._open_app(&"calendar")
	await get_tree().process_frame
	var calendar_text: String = _text_of(phone._list)
	_check(calendar_text.contains("AUTUMN 1"), "the calendar app shows the clock's date")
	_check(calendar_text.contains("YEAR 2"), "the calendar app shows the clock's year")
	_check(calendar_text.contains("MO"), "the calendar app names the weekdays")
	_check(calendar_text.contains("[1*") or calendar_text.contains("[1]"),
			"today is in brackets on the grid")
	_check(calendar_text.contains("30"), "the grid runs to the thirtieth day")

	# A season ahead can be looked at, and its dates with it. The clock stays put.
	events.add_yearly(&"frost", "First Frost", 3, 2)
	var day_before: int = int(clock.day)
	phone._shift_season(1)
	await get_tree().process_frame
	var ahead_text: String = _text_of(phone._list)
	_check(ahead_text.contains("WINTER") and ahead_text.contains("YEAR 2"),
			"the next season shows on the calendar page")
	_check(ahead_text.contains("FIRST FROST") and ahead_text.contains("WINTER 2"),
			"a date in the next season is listed with its day")
	_check(not ahead_text.contains("[1]"), "today is not marked in another season")

	phone._shift_season(-2)
	await get_tree().process_frame
	_check(_text_of(phone._list).contains("SUMMER"), "a season back shows too")
	phone._go_to_today()
	await get_tree().process_frame
	_check(_text_of(phone._list).contains("AUTUMN"),
			"the season button comes back to today")
	_check(int(clock.day) == day_before, "looking at another season moves no clock")

	# A notice clears when its message is opened, and stays cleared after a load.
	phone._open_app(&"texts")
	await get_tree().process_frame
	phone._on_row(&"thread:mom")
	await get_tree().process_frame
	_check(phone._unread_count() == 5, "opening a message clears one notice")
	SaveSystem.save_game()
	Game.reset_run()
	await get_tree().create_timer(0.2).timeout
	_check(phone._unread_count() == 6, "a new run starts with every message unopened")
	SaveSystem.load_game()
	await get_tree().create_timer(0.3).timeout
	_check(phone._unread_count() == 5, "the opened message is still opened after a load")
	phone.close()

	# --- The date always comes from the clock -------------------------------
	clock.advance_to(9, 0)
	_check(int(clock.season_day) == 2 and int(clock.year) == 2,
			"the clock moving a day moves the date with it")
	_finish()

## GameClock caps one jump at fourteen days, so a long skip goes in chunks.
func _advance_days(clock: Node, days: int) -> void:
	var left: int = days * 1440
	while left > 0:
		var chunk: int = mini(left, 14 * 1440)
		clock.advance_minutes(chunk)
		left -= chunk

func _text_of(node: Node) -> String:
	var parts: PackedStringArray = []
	_gather(node, parts)
	return "\n".join(parts)

func _gather(node: Node, parts: PackedStringArray) -> void:
	if node is Label:
		parts.append(String((node as Label).text))
	elif node is Button:
		# The calendar's season button carries its text here, not in a Label.
		parts.append(String((node as Button).text))
	for child in node.get_children():
		_gather(child, parts)

func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
	print("PROBE calendar: %s %s" % ["ok  " if ok else "FAIL", what])

func _finish() -> void:
	print("PROBE calendar: %d failed" % _failed)
	get_tree().quit()
