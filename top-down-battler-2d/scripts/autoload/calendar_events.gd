extends Node

## CalendarEvents — the dates the town keeps.
##
## TWO KINDS OF DATE:
##
##   YEARLY  comes round every year on the same day of the same season: the fair
##           on Autumn 12, the market on Spring 1. add_yearly().
##   ONCE    happens on one clock day and never again: a visitor on day 9, a
##           deadline on day 30. add_once().
##
## NO DATES ARE WRITTEN HERE. The list is empty until a script fills it, so the
## calendar app shows an empty season until then. One line each:
##
##     CalendarEvents.add_yearly(&"fair", "Harvest Fair", 2, 12)   # Autumn 12
##     CalendarEvents.add_once(&"visitor", "The Inspector", GameClock.day + 6)
##
## THE DATE IS THE CLOCK'S. A yearly date is a season and a day in it, turned
## into a clock day by GameClock.day_for(); a once date is the clock day itself.
## Nothing here counts days or keeps a date, so a load that moves the clock moves
## the calendar with it.
##
## SAVING: only the once dates go in the file. Yearly dates are code — whatever
## registers them runs again after a load, and the clock brings the progress.

var _yearly: Array[Dictionary] = []
var _once: Array[Dictionary] = []

func _ready() -> void:
	var game: Node = get_node_or_null("/root/Game")
	if game != null:
		game.run_reset.connect(reset_events)

# --- Registering ----------------------------------------------------------

## An event that comes round every year on one day of one season. `payload` is
## handed back with the entry; keep it to simple values.
func add_yearly(id: StringName, name_text: String, season: int, season_day: int,
		payload: Dictionary = {}) -> void:
	if String(id).is_empty():
		return
	_forget(id)
	_yearly.append({
		"id": id,
		"name": name_text,
		"season": posmod(season, GameClock.SEASONS_PER_YEAR),
		"season_day": clampi(season_day, 1, GameClock.DAYS_PER_SEASON),
		"payload": payload.duplicate(true),
	})

## An event on one day of this run, counted as GameClock.day counts it.
func add_once(id: StringName, name_text: String, day_number: int,
		payload: Dictionary = {}) -> void:
	if String(id).is_empty():
		return
	_forget(id)
	_once.append({
		"id": id,
		"name": name_text,
		"day": maxi(day_number, 1),
		"payload": payload.duplicate(true),
	})

## Registering the same id twice replaces the first date.
func _forget(id: StringName) -> void:
	for list: Array in [_yearly, _once]:
		for index in range(list.size() - 1, -1, -1):
			if list[index]["id"] == id:
				list.remove_at(index)

## A new run: no dates but the ones code registers again.
func reset_events() -> void:
	_yearly.clear()
	_once.clear()

# --- Asking about days ----------------------------------------------------

## Every date on a clock day, in the order it was added, each with its own date.
func on_day(day_number: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var date: Dictionary = _date_of(day_number)
	for entry in _yearly:
		if int(entry["season"]) == int(date["season"]) \
				and int(entry["season_day"]) == int(date["season_day"]):
			out.append(_describe(entry, day_number))
	for entry in _once:
		if int(entry["day"]) == day_number:
			out.append(_describe(entry, day_number))
	return out

func today() -> Array[Dictionary]:
	return on_day(int(GameClock.day))

## The first date on or after today, or an empty Dictionary. The notices say
## what is coming. A year has no dates at all only if nothing is registered.
func next_event() -> Dictionary:
	var start: int = int(GameClock.day)
	for offset in GameClock.DAYS_PER_YEAR:
		var found: Array[Dictionary] = on_day(start + offset)
		if not found.is_empty():
			return found[0]
	return {}

## Every date that falls in one season of one year, in date order, each with
## "day" and "season_day". This is what the calendar page shows.
func in_season(season_value: int, year_value: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var wrapped: int = posmod(season_value, GameClock.SEASONS_PER_YEAR)
	for entry in _yearly:
		if int(entry["season"]) != wrapped:
			continue
		var day: int = int(GameClock.day_for(wrapped, int(entry["season_day"]), year_value))
		out.append(_describe(entry, day))
	for entry in _once:
		var date: Dictionary = _date_of(int(entry["day"]))
		if int(date["season"]) == wrapped and int(date["year"]) == year_value:
			out.append(_describe(entry, int(entry["day"])))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["season_day"]) < int(b["season_day"]))
	return out

## The one-time dates on the list, for a probe or a save.
func once() -> Array[Dictionary]:
	return _once.duplicate()

## "Autumn 12, Thu" — a date as the notices print it.
func date_line(entry: Dictionary) -> String:
	var date: Dictionary = _date_of(int(entry["day"]))
	return "%s %d, %s" % [GameClock.SEASON_NAMES[int(date["season"])],
			int(date["season_day"]), GameClock.weekday_name(int(date["weekday"]))]

# --- Helpers --------------------------------------------------------------

## The entry with the date it falls on, so callers never look a date up twice.
func _describe(entry: Dictionary, day_number: int) -> Dictionary:
	var out: Dictionary = entry.duplicate(true)
	var date: Dictionary = _date_of(day_number)
	out["day"] = day_number
	out["season"] = int(date["season"])
	out["season_day"] = int(date["season_day"])
	out["year"] = int(date["year"])
	out["weekday"] = int(date["weekday"])
	return out

func _date_of(day_number: int) -> Dictionary:
	var clock: Node = get_node_or_null("/root/GameClock")
	if clock == null:
		return {"day": day_number, "season": 0, "season_day": 1, "year": 1, "weekday": 0}
	return clock.date_of(day_number)

# --- Saving ---------------------------------------------------------------

func save_key() -> StringName:
	return &"calendar_events"

func save_data() -> Dictionary:
	return {"once": _once}

func load_data(data: Dictionary) -> void:
	_once.clear()
	var saved: Variant = data.get("once", [])
	if saved is Array:
		for value: Variant in saved:
			if not (value is Dictionary):
				continue
			var entry: Dictionary = (value as Dictionary).duplicate(true)
			if String(entry.get("id", "")).is_empty():
				continue
			# JSON gives numbers back as floats, so every one is cast.
			entry["day"] = maxi(int(entry.get("day", 1)), 1)
			_once.append(entry)
