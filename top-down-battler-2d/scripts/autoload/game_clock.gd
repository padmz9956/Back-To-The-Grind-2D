extends Node

## GameClock — the game's single source of truth for time.
##
## ONE IN-GAME MINUTE takes `real_seconds_per_game_minute / time_scale` real
## seconds. At the default 5.0 a full 24-hour day is 7200 real seconds (2 hours),
## and a 9:00-17:00 workday is 40 real minutes. If that drags, 2.0-3.0 puts a
## workday in 16-24 real minutes without losing the sense of a day passing.
##
## The clock owns *time only*. Everything else reacts to its signals
## (minute_changed, hour_changed, day_changed, period_changed, ...) instead of
## polling it, and anything that needs to stop time asks EventBus to block it
## (see scripts/ui/time_block.gd) rather than holding a reference to this node.
##
## Autoloaded as `GameClock`. Registered after `EventBus`.
##
## Time is stored as one integer, `_minutes`, counted from day 1, 00:00. Every
## other value (day, hour, minute, weekday, date, season) is derived from it, so
## crossing midnight needs no special case anywhere: a tick and a jump both go
## through `_emit_time_signals()`, which compares against the values from before
## the change and reports only what actually moved.

# --- Signals ------------------------------------------------------------
## Every in-game minute. The one signal a clock widget needs.
signal minute_changed(minute: int, hour: int, day: int)
## Only when the hour rolls over, after minute_changed.
signal hour_changed(hour: int, day: int)
## Only when midnight passes, after hour_changed.
signal day_changed(day: int, weekday: int)
## Morning / afternoon / evening / night changed. Fires after day_changed.
signal period_changed(period: int, day: int)
## True when the first block was requested, false when the last one was lifted.
signal time_paused(paused: bool)
## The speed multiplier changed (debug panel, settings menu, script).
signal time_scale_changed(scale: float)
## A jump finished: advance_minutes/hours/to, sleeping, a work shift.
signal time_advanced(minutes: int)
## A scheduled event fired. Always emitted, callback or not, so a listener can
## react without the clock knowing anything about it.
signal scheduled_event_fired(event_id: StringName, payload: Dictionary)
## The global day/night switch flipped; DayNight nodes listen to this.
signal day_night_toggled(enabled: bool)

# --- Types --------------------------------------------------------------
enum Period { MORNING, AFTERNOON, EVENING, NIGHT }
enum Weekday { MONDAY, TUESDAY, WEDNESDAY, THURSDAY, FRIDAY, SATURDAY, SUNDAY }

const MINUTES_PER_HOUR: int = 60
const HOURS_PER_DAY: int = 24
const MINUTES_PER_DAY: int = MINUTES_PER_HOUR * HOURS_PER_DAY

const WEEKDAY_SHORT: PackedStringArray = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
const SEASON_NAMES: PackedStringArray = ["Spring", "Summer", "Autumn", "Winter"]

# THE CALENDAR IS FOUR SEASONS OF THIRTY DAYS, the farm-life way, instead of
# twelve months. A year is 120 days: long enough to build a routine, short
# enough that the next season comes round inside a run. There are no months at
# all, so a date is a season and a day in it, and one number says when.
const DAYS_PER_SEASON: int = 30
const SEASONS_PER_YEAR: int = 4
const DAYS_PER_YEAR: int = DAYS_PER_SEASON * SEASONS_PER_YEAR
const PERIOD_NAMES: PackedStringArray = ["Morning", "Afternoon", "Evening", "Night"]

# Period boundaries in hours: morning from 05:00, afternoon 12:00, evening
# 17:00, night 21:00 until 05:00. The HUD and the tint both read `period()`
# rather than repeating these.
const PERIOD_START_HOURS: PackedInt32Array = [5, 12, 17, 21]

# A single jump (sleeping, a skipped week) is replayed minute by minute so no
# signal is missed; these keep a typo from freezing the game.
const MAX_ADVANCE_MINUTES: int = MINUTES_PER_DAY * 14
const MAX_MINUTES_PER_FRAME: int = 600

# Loaded by path, never by class name: an autoload is parsed before the .godot
# class cache is built, so writing `ClockSchedule` / `ClockHud` here made a fresh
# install fail with "Could not resolve class". Paths always resolve.
const HUD_SCRIPT := preload("res://scripts/ui/clock_hud.gd")
const DEBUG_PANEL_SCRIPT := preload("res://scripts/ui/clock_debug_panel.gd")
const SCHEDULE_SCRIPT := preload("res://scripts/time/clock_schedule.gd")
const DAY_NIGHT_SCRIPT := preload("res://scripts/world/day_night.gd")

## Scenes that get the day/night tint built for them at runtime. Doing it here
## instead of in the .tscn means an update never has to replace a scene file to
## add or move the tint: add a path below and every copy of that scene gets it,
## and an older copy that still carries its own DayNight node keeps using that.
const TINT_SCENES: Array[String] = [
	"res://scenes/overworld.tscn",
	"res://scenes/city1.tscn",
]

# --- Configuration ------------------------------------------------------
## Real seconds one in-game minute takes at time_scale 1.0.
@export_range(0.05, 120.0, 0.05) var real_seconds_per_game_minute: float = 5.0
## Multiplier on the above: 2.0 runs the day twice as fast.
@export_range(0.01, 240.0, 0.01) var time_scale: float = 1.0
## Where a new run starts: Sunday afternoon, so the player has time to learn
## the game before the in-game work week begins.
@export var start_day: int = 1
@export var start_hour: int = 15
@export var start_minute: int = 0
## 0 = Monday .. 6 = Sunday, matching the Weekday enum.
@export var start_weekday: int = Weekday.SUNDAY
## The calendar the run starts on: the first day of autumn, year 1.
@export_enum("Spring", "Summer", "Autumn", "Winter") var start_season: int = 2
@export var start_year: int = 1
## Display and widget settings.
@export var use_12_hour_clock: bool = true
@export var hud_visible: bool = true
@export var day_night_enabled: bool = true
## False parks the clock entirely (title screen, tests); blocks are the normal
## way to pause, this is the master switch.
@export var clock_running: bool = true

# --- State --------------------------------------------------------------
## Derived state, refreshed whenever `_minutes` changes.
var day: int = 1
var hour: int = 0
var minute: int = 0
var weekday: int = 0
## The date, derived from `day` like everything else: which season, the day in
## it (1..30) and the year. There is no month, and no second counter.
var season: int = 2
var season_day: int = 1
var year: int = 1

var _minutes: int = 0
var _accumulator: float = 0.0
var _period: int = Period.MORNING
var _block_counts: Dictionary[StringName, int] = {}
var _paused_emitted: bool = false
var _schedules: Array[RefCounted] = []
var _next_schedule_id: int = 0

# Untyped on purpose (see the preload comment): the concrete classes are told
# apart by their script, not by a global name.
var hud: Node = null
var debug_panel: Node = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_minutes = _start_minutes()
	_refresh_derived()
	_period = period_at(hour)

	var bus: Node = get_node_or_null("/root/EventBus")
	if bus == null:
		push_warning("GameClock: EventBus is missing, time blocks from scenes will not work.")
	else:
		bus.time_block_requested.connect(block_time)
		bus.time_unblock_requested.connect(unblock_time)

	# Signal connection only, reached the same way SaveSystem and SceneManager
	# reach Game, so a new run cannot inherit the clock of the last one.
	var game: Node = get_node_or_null("/root/Game")
	if game != null:
		game.run_reset.connect(reset_clock)

	# Both widgets are built in code and live on this autoload, so every scene
	# gets a clock without adding a node to it.
	hud = HUD_SCRIPT.new()
	hud.name = "ClockHud"
	add_child(hud)
	hud.refresh()

	debug_panel = DEBUG_PANEL_SCRIPT.new()
	debug_panel.name = "ClockDebugPanel"
	add_child(debug_panel)

	# Same idea for the tint: built here, so scenes stay untouched.
	get_tree().node_added.connect(_on_node_added)
	if get_tree().current_scene != null:
		_attach_tint(get_tree().current_scene)

# --- Day/night tint -----------------------------------------------------
## A new scene root is added to the tree as a child of /root.
func _on_node_added(node: Node) -> void:
	if node.get_parent() == get_tree().root:
		_attach_tint(node)

## Give a scene the tint node if it is on the list and has none of its own.
func _attach_tint(scene: Node) -> void:
	if not TINT_SCENES.has(String(scene.scene_file_path)):
		return
	if scene.has_node("DayNight"):
		# The scene ships its own node; a second CanvasModulate would stack.
		return
	var tint: Node = DAY_NIGHT_SCRIPT.new()
	tint.name = &"DayNight"
	scene.add_child(tint)

# --- Ticking ------------------------------------------------------------
func _process(delta: float) -> void:
	if not clock_running or is_time_blocked():
		return
	if real_seconds_per_game_minute <= 0.0:
		return

	var seconds_per_minute: float = real_seconds_per_game_minute / maxf(time_scale, 0.01)
	_accumulator += delta

	var steps: int = 0
	while _accumulator >= seconds_per_minute and steps < MAX_MINUTES_PER_FRAME:
		_accumulator -= seconds_per_minute
		_step_minute()
		steps += 1

	# A long frame (or a huge scale) must not queue up an unbounded replay.
	if steps >= MAX_MINUTES_PER_FRAME:
		_accumulator = 0.0

func _step_minute() -> void:
	var previous_hour: int = hour
	var previous_day: int = day
	_minutes += 1
	_refresh_derived()
	_emit_time_signals(previous_hour, previous_day, true)

## The one place the change signals are emitted, in the order listeners expect:
## minute, then hour, then day, then period, then any schedule that was due.
## `previous_hour` / `previous_day` are what the clock read before the change;
## pass -1 for a load or reset, which reports everything so every listener
## refreshes whatever it is showing.
func _emit_time_signals(previous_hour: int, previous_day: int, run_schedules: bool) -> void:
	var report_all: bool = previous_hour < 0
	minute_changed.emit(minute, hour, day)
	if report_all or hour != previous_hour:
		hour_changed.emit(hour, day)
	if report_all or day != previous_day:
		day_changed.emit(day, weekday)
	var current_period: int = period_at(hour)
	if report_all or current_period != _period:
		_period = current_period
		period_changed.emit(_period, day)
	if run_schedules:
		_run_schedules()

# --- Jumping ------------------------------------------------------------
## Advance by whole minutes, replaying every minute so nothing is skipped:
## a jump across midnight still fires hour_changed at each hour and day_changed
## at each midnight. Returns the number of minutes actually advanced.
func advance_minutes(amount: int) -> int:
	if amount <= 0:
		return 0
	if amount > MAX_ADVANCE_MINUTES:
		push_warning(
			"GameClock: advance_minutes(%d) capped to %d minutes." % [amount, MAX_ADVANCE_MINUTES]
		)
		amount = MAX_ADVANCE_MINUTES
	for _step in amount:
		_step_minute()
	time_advanced.emit(amount)
	return amount

func advance_hours(amount: int) -> int:
	return advance_minutes(amount * MINUTES_PER_HOUR)

## Forward to the next time the clock reads `target_hour:target_minute`.
## Always moves forward, so 08:00 to 07:00 lands tomorrow morning. This is what
## sleeping ("wake me at 07:00") and work shifts use.
func advance_to(target_hour: int, target_minute: int = 0) -> int:
	var target: int = wrapi(target_hour, 0, HOURS_PER_DAY) * MINUTES_PER_HOUR \
		+ wrapi(target_minute, 0, MINUTES_PER_HOUR)
	var current: int = hour * MINUTES_PER_HOUR + minute
	var delta: int = target - current
	if delta <= 0:
		delta += MINUTES_PER_DAY
	return advance_minutes(delta)

## Jump to a time on the day already shown, backwards or forwards. This is a
## jump, not a replay: minute_changed always fires, hour_changed and
## day_changed only if they actually changed, and schedules are checked once.
func set_time(new_hour: int, new_minute: int = 0) -> void:
	var previous_hour: int = hour
	var previous_day: int = day
	var minute_of_day_value: int = wrapi(new_hour, 0, HOURS_PER_DAY) * MINUTES_PER_HOUR \
		+ wrapi(new_minute, 0, MINUTES_PER_HOUR)
	_minutes = (day - 1) * MINUTES_PER_DAY + minute_of_day_value
	_refresh_derived()
	_emit_time_signals(previous_hour, previous_day, true)

## Back to the configured start (a new run). Schedules are kept: they are
## registered in code, and whatever registered them is still alive.
func reset_clock() -> void:
	_minutes = _start_minutes()
	_accumulator = 0.0
	_refresh_derived()
	_emit_time_signals(-1, -1, false)
	hud.refresh()

# --- Pausing ------------------------------------------------------------
## Ask the clock to stop. Every caller uses its own reason, so a battle and a
## dialogue box can hold time at the same time without releasing each other's.
func block_time(reason: StringName) -> void:
	_block_counts[reason] = int(_block_counts.get(reason, 0)) + 1
	_emit_paused_state()

func unblock_time(reason: StringName) -> void:
	if not _block_counts.has(reason):
		return
	var count: int = int(_block_counts[reason]) - 1
	if count <= 0:
		_block_counts.erase(reason)
	else:
		_block_counts[reason] = count
	_emit_paused_state()

func is_time_blocked() -> bool:
	return not _block_counts.is_empty()

## What is holding the clock, for the debug panel: ["battle", "dialogue"].
func blocked_reasons() -> Array[StringName]:
	var reasons: Array[StringName] = []
	for reason in _block_counts.keys():
		reasons.append(reason)
	reasons.sort()
	return reasons

## Debug / settings sugar: the same thing under a fixed reason.
func set_clock_paused(paused: bool) -> void:
	if paused:
		block_time(&"paused")
	else:
		unblock_time(&"paused")

func _emit_paused_state() -> void:
	var paused: bool = is_time_blocked()
	if paused == _paused_emitted:
		return
	_paused_emitted = paused
	time_paused.emit(paused)

# --- Speed --------------------------------------------------------------
func set_time_scale(new_scale: float) -> void:
	var clamped: float = clampf(new_scale, 0.01, 240.0)
	if is_equal_approx(clamped, time_scale):
		return
	time_scale = clamped
	time_scale_changed.emit(time_scale)

# --- Scheduled events ---------------------------------------------------
## Register something to happen at a time.
##
##   GameClock.schedule(9, 0, shop.open, {"id": &"shop_opens"})
##   GameClock.schedule(9, 0, Callable(), {"weekdays": [0, 1, 2, 3, 4],
##                                         "payload": {"shift": "morning"}})
##
## `options` (all optional):
##   "id": StringName       name used by scheduled_event_fired and cancel. A
##                          repeat of an existing id replaces that schedule.
##   "weekdays": Array[int] only these days (0 = Monday). Empty = every day.
##   "day": int             one-shot: that day only (1-based).
##   "repeat": bool         default false for a "day" schedule, true otherwise.
##   "payload": Dictionary  handed to the callback and to the signal.
##
## Returns the schedule's id, for cancel_schedule().
func schedule(hour_value: int, minute_value: int, callback: Callable = Callable(),
		options: Dictionary = {}) -> StringName:
	var entry: RefCounted = SCHEDULE_SCRIPT.new()
	entry.minute_of_day = wrapi(hour_value, 0, HOURS_PER_DAY) * MINUTES_PER_HOUR \
		+ wrapi(minute_value, 0, MINUTES_PER_HOUR)

	var days_value: Variant = options.get("weekdays", [])
	if days_value is Array:
		for value: Variant in days_value:
			entry.weekdays.append(wrapi(int(value), 0, 7))

	entry.day = maxi(0, int(options.get("day", 0)))
	entry.repeat = bool(options.get("repeat", entry.day <= 0))
	entry.callback = callback
	var payload_value: Variant = options.get("payload", {})
	if payload_value is Dictionary:
		entry.payload = (payload_value as Dictionary).duplicate(true)

	_next_schedule_id += 1
	entry.id = StringName(String(options.get("id", "schedule_%d" % _next_schedule_id)))
	if has_schedule(entry.id):
		cancel_schedule(entry.id)

	_schedules.append(entry)
	return entry.id

func schedule_daily(hour_value: int, minute_value: int,
		callback: Callable = Callable()) -> StringName:
	return schedule(hour_value, minute_value, callback)

func schedule_weekly(days: Array, hour_value: int, minute_value: int,
		callback: Callable = Callable()) -> StringName:
	return schedule(hour_value, minute_value, callback, {"weekdays": days})

func schedule_once(day_value: int, hour_value: int, minute_value: int,
		callback: Callable = Callable()) -> StringName:
	return schedule(hour_value, minute_value, callback, {"day": maxi(day_value, 1)})

func cancel_schedule(id_value: StringName) -> bool:
	for index in _schedules.size():
		if _schedules[index].id == id_value:
			_schedules.remove_at(index)
			return true
	return false

func has_schedule(id_value: StringName) -> bool:
	for entry in _schedules:
		if entry.id == id_value:
			return true
	return false

func _run_schedules() -> void:
	if _schedules.is_empty():
		return
	var minute_of_day_value: int = hour * MINUTES_PER_HOUR + minute
	var due: Array[RefCounted] = []
	for entry in _schedules:
		if entry.matches(day, weekday, minute_of_day_value):
			due.append(entry)
	for entry in due:
		entry.fired = true
		scheduled_event_fired.emit(entry.id, entry.payload)
		if entry.callback.is_valid():
			entry.callback.call(entry.payload)
		if not entry.repeat:
			_schedules.erase(entry)

# --- Settings -----------------------------------------------------------
func set_twelve_hour(enabled: bool) -> void:
	use_12_hour_clock = enabled
	hud.refresh()

func toggle_twelve_hour() -> void:
	set_twelve_hour(not use_12_hour_clock)

func set_hud_visible(visible_now: bool) -> void:
	hud_visible = visible_now
	hud.refresh()

func toggle_hud() -> void:
	set_hud_visible(not hud_visible)

func set_day_night_enabled(enabled: bool) -> void:
	if day_night_enabled == enabled:
		return
	day_night_enabled = enabled
	day_night_toggled.emit(enabled)

func toggle_day_night() -> void:
	set_day_night_enabled(not day_night_enabled)

func set_debug_panel_visible(visible_now: bool) -> void:
	debug_panel.set_panel_visible(visible_now)

# --- Reading the clock --------------------------------------------------
## Minutes since midnight, 0..1439.
func minute_of_day() -> int:
	return hour * MINUTES_PER_HOUR + minute

## Minutes since day 1, 00:00 — the clock's own count. Anything that has to
## remember "until when" (a beaten enemy, the end of a shift) stores this.
func total_minutes() -> int:
	return _minutes

## 0 = midnight .. 1 = midnight, for gradients and tints.
func day_fraction() -> float:
	return float(minute_of_day()) / float(MINUTES_PER_DAY)

static func period_at(hour_value: int) -> int:
	var wrapped: int = wrapi(hour_value, 0, HOURS_PER_DAY)
	if wrapped < PERIOD_START_HOURS[Period.MORNING]:
		return Period.NIGHT
	if wrapped < PERIOD_START_HOURS[Period.AFTERNOON]:
		return Period.MORNING
	if wrapped < PERIOD_START_HOURS[Period.EVENING]:
		return Period.AFTERNOON
	if wrapped < PERIOD_START_HOURS[Period.NIGHT]:
		return Period.EVENING
	return Period.NIGHT

## The period right now, as a Period value. Widgets map this instead of
## repeating the hour boundaries above.
func period() -> int:
	return period_at(hour)

func period_text() -> String:
	return PERIOD_NAMES[period()]

func weekday_text() -> String:
	return WEEKDAY_SHORT[weekday]

func season_text() -> String:
	return SEASON_NAMES[season]

## "Autumn 12" — the date, with no time on it.
func date_text() -> String:
	return "%s %d" % [SEASON_NAMES[season], season_day]

## "Autumn 12, year 1".
func date_year_text() -> String:
	return "%s, year %d" % [date_text(), year]

## Days left in this season, today included.
func days_left_in_season() -> int:
	return DAYS_PER_SEASON - season_day + 1

## The weekday of day 1 of the season on show: 0 = Monday. The calendar grid
## needs it to put the first day in its column.
func weekday_of_season_start() -> int:
	return posmod(weekday - (season_day - 1), 7)

## A weekday name for any index, 0 = Monday.
static func weekday_name(index: int) -> String:
	return WEEKDAY_SHORT[posmod(index, 7)]

## The whole date of any clock day, not only today: `day` counts from the run's
## first day, as total_minutes() counts minutes. Today's date, the calendar's
## grid and every event come from here, so no second date counter can disagree.
func date_of(day_number: int) -> Dictionary:
	var elapsed: int = maxi(day_number - start_day, 0)
	var seasons_elapsed: int = floori(elapsed / float(DAYS_PER_SEASON))
	return {
		"day": day_number,
		"season": posmod(start_season + seasons_elapsed, SEASONS_PER_YEAR),
		"season_day": posmod(elapsed, DAYS_PER_SEASON) + 1,
		"year": maxi(start_year, 1) + floori(
				(start_season + seasons_elapsed) / float(SEASONS_PER_YEAR)),
		"weekday": posmod(start_weekday + elapsed, 7),
	}

## The day count of a season day in a year: how an event date becomes a clock
## day. The year defaults to the one on show.
func day_for(season_value: int, season_day_value: int, year_value: int = -1) -> int:
	var target_year: int = year if year_value < 0 else year_value
	var in_year: int = posmod(
			wrapi(season_value, 0, SEASONS_PER_YEAR) - start_season, SEASONS_PER_YEAR)
	var index: int = (target_year - maxi(start_year, 1)) * SEASONS_PER_YEAR + in_year
	return start_day + index * DAYS_PER_SEASON + wrapi(season_day_value, 1, DAYS_PER_SEASON + 1) - 1

## "8:45 AM" (12-hour) or "08:45" (24-hour).
func time_text(twelve_hour: bool = true) -> String:
	if not twelve_hour:
		return "%02d:%02d" % [hour, minute]
	var suffix: String = "AM" if hour < 12 else "PM"
	var display_hour: int = hour % 12
	if display_hour == 0:
		display_hour = 12
	return "%d:%02d %s" % [display_hour, minute, suffix]

## "Mon 8:45 AM" — the HUD line, honouring the 12/24-hour setting.
func clock_text() -> String:
	return "%s %s" % [weekday_text(), time_text(use_12_hour_clock)]

## "Mon 8:45 AM . Autumn 3 . Year 1" — debug panel only.
func full_text() -> String:
	return "%s . %s . Year %d" % [clock_text(), date_text(), year]

# --- Derived state ------------------------------------------------------
func _start_minutes() -> int:
	return (maxi(start_day, 1) - 1) * MINUTES_PER_DAY \
		+ wrapi(start_hour, 0, HOURS_PER_DAY) * MINUTES_PER_HOUR \
		+ wrapi(start_minute, 0, MINUTES_PER_HOUR)

func _refresh_derived() -> void:
	day = floori(_minutes / float(MINUTES_PER_DAY)) + 1
	var minute_of_day_value: int = _minutes % MINUTES_PER_DAY
	hour = floori(minute_of_day_value / float(MINUTES_PER_HOUR))
	minute = minute_of_day_value % MINUTES_PER_HOUR
	# One derivation for today and for any day the calendar asks about: the
	# values below and date_of() cannot drift apart because they are the same
	# arithmetic.
	var date: Dictionary = date_of(day)
	weekday = int(date["weekday"])
	season = int(date["season"])
	season_day = int(date["season_day"])
	year = int(date["year"])

# --- Saving -------------------------------------------------------------
## SaveSystem finds these three methods on any autoload or node and handles the
## rest. Nothing has to be registered anywhere.
func save_key() -> StringName:
	return &"game_clock"

func save_data() -> Dictionary:
	return {
		"minutes": _minutes,
		"seconds_per_game_minute": real_seconds_per_game_minute,
		"time_scale": time_scale,
		"twelve_hour": use_12_hour_clock,
		"hud_visible": hud_visible,
		"day_night_enabled": day_night_enabled,
		"clock_running": clock_running,
	}

func load_data(data: Dictionary) -> void:
	real_seconds_per_game_minute = clampf(
		float(data.get("seconds_per_game_minute", real_seconds_per_game_minute)), 0.05, 120.0)
	set_time_scale(float(data.get("time_scale", time_scale)))
	use_12_hour_clock = bool(data.get("twelve_hour", use_12_hour_clock))
	day_night_enabled = bool(data.get("day_night_enabled", day_night_enabled))
	clock_running = bool(data.get("clock_running", clock_running))
	hud_visible = bool(data.get("hud_visible", hud_visible))

	_minutes = maxi(0, int(data.get("minutes", _start_minutes())))
	_accumulator = 0.0
	_refresh_derived()
	# A load is a jump: tell everything the whole state once, then let the tint
	# catch up with whatever the saved setting was.
	_emit_time_signals(-1, -1, false)
	day_night_toggled.emit(day_night_enabled)
	hud.refresh()
