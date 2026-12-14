extends Node

## Needs — food, drink and rest, the three meters the work week runs on.
##
## THREE METERS, 0 TO 100, where 100 is fine and 0 is a problem. They fall with
## GameClock, one point per period below: food 14 minutes (23 hours to empty),
## drink 11 (18 hours), rest 15 (25 hours). A 60-minute stamp shift costs 4
## food, 5 drink and 4 rest, which is why the player shops and sleeps between
## shifts.
##
## WHAT LOW MEANS. Under LOW_AT the chip shows the meter in red; that is the
## warning. With any meter at 0 the hero walks at 80% speed and loses HP every
## hour, down to 1 HP and never to 0: the run ends in a fight, not because the
## player forgot lunch.
##
## REFILLING. Food and drink come from items; item_effect.gd hands its own
## food/drink/rest points here. Rest comes from a night in the bed in Theodore's
## House: the house script owns the bed and its reach, and calls sleep_in_bed()
## at it. There is no other way to rest.
##
## ONE WRITER PER METER: _store() clamps and reports, and every other way in
## (feed, set_all, a load, a night's sleep) goes through it, so no caller can
## leave a meter outside 0..100.
##
## SAVING: its own block through SaveSystem, like the wallet and the bills, so an
## older save simply keeps a full set of meters.
##
## Autoloaded as `Needs`, after `GameClock` and `Game` (it reads both) and
## before `SaveSystem` (which collects it).

## Any meter moved: a point fell, an item refilled one, a night's sleep, a load.
signal changed

const HUD_SCRIPT := preload("res://scripts/ui/needs_hud.gd")

const MAX: int = 100
## Under this a meter is printed in red: the "go eat something" line.
const LOW_AT: int = 25
## Minutes one point of each meter lasts.
const FOOD_MINUTES: int = 14
const DRINK_MINUTES: int = 11
const REST_MINUTES: int = 15
## Minutes between HP losses while any meter stands at 0.
const STARVE_MINUTES: int = 60
const STARVE_HP: int = 2
## Walk speed multiplier while any meter stands at 0.
const SLOW_SCALE: float = 0.8
## One night is a fixed eight hours, whatever the hour he gets in, so a nap can
## never skip a day. The night still costs the body.
const SLEEP_MINUTES: int = 8 * 60
const SLEEP_FOOD_COST: int = 6
const SLEEP_DRINK_COST: int = 10

const KINDS: Array[StringName] = [&"food", &"drink", &"rest"]
const MINUTES_PER_POINT := {&"food": FOOD_MINUTES, &"drink": DRINK_MINUTES, &"rest": REST_MINUTES}

## kind -> value, and kind -> minutes since the last point fell.
var _meters: Dictionary[StringName, int] = {}
var _since_point: Dictionary[StringName, int] = {}
var _since_damage: int = 0
## True inside sleep_until_morning: the night does not wound a starving hero, he
## is asleep, not collapsing in the street.
var _asleep: bool = false

## The HUD, built here like the money and bill chips, so no scene adds a node.
var hud: Node = null

func _ready() -> void:
	var clock: Node = get_node_or_null("/root/GameClock")
	if clock != null:
		clock.minute_changed.connect(_on_minute_changed)
	var game: Node = get_node_or_null("/root/Game")
	if game != null:
		game.run_reset.connect(reset_needs)
	reset_needs()

	hud = HUD_SCRIPT.new()
	hud.name = "NeedsHud"
	add_child(hud)

# --- Reading -------------------------------------------------------------

## One meter, 0..100. An unknown kind reads as full, so a typo shows nothing
## rather than an empty hero.
func value(kind: StringName) -> int:
	return int(_meters.get(kind, MAX))

func is_low(kind: StringName) -> bool:
	return value(kind) < LOW_AT

## True while any meter is under the warning line: the pause menu prints its
## line in red from this, the same way it prints a late bill.
func any_low() -> bool:
	for kind in KINDS:
		if is_low(kind):
			return true
	return false

## True while a meter stands at 0: the one test the walk speed and the hunger
## damage both use, so the two cannot drift apart.
func any_empty() -> bool:
	for kind in KINDS:
		if value(kind) <= 0:
			return true
	return false

## What the hero's walk is scaled by this frame.
func speed_scale() -> float:
	return SLOW_SCALE if any_empty() else 1.0

## The meters in the words the pause menu prints.
func summary() -> String:
	return "FOOD %d   DRINK %d   REST %d" % [value(&"food"), value(&"drink"), value(&"rest")]

# --- Changing ------------------------------------------------------------

## The only writer: clamps to 0..MAX and reports a real move once, so every
## caller below gets the clamp and the single signal for free.
func _store(kind: StringName, points: int) -> void:
	if not _meters.has(kind):
		return
	var clamped: int = clampi(points, 0, MAX)
	if clamped == _meters[kind]:
		return
	_meters[kind] = clamped
	changed.emit()

## Add to each meter. An item passes three small numbers and a night's sleep
## passes negatives; 0 leaves that meter alone.
func feed(food_points: int, drink_points: int, rest_points: int) -> void:
	_store(&"food", value(&"food") + food_points)
	_store(&"drink", value(&"drink") + drink_points)
	_store(&"rest", value(&"rest") + rest_points)

## Set all three at once, for a load and for a test.
func set_all(food_points: int, drink_points: int, rest_points: int) -> void:
	_store(&"food", food_points)
	_store(&"drink", drink_points)
	_store(&"rest", rest_points)

## A new run: rested, fed and watered, as if the hero walked in from lunch.
func reset_needs() -> void:
	for kind in KINDS:
		_meters[kind] = MAX
		_since_point[kind] = 0
	_since_damage = 0
	changed.emit()

# --- The clock -----------------------------------------------------------

func _on_minute_changed(_minute: int, _hour: int, _day: int) -> void:
	for kind in KINDS:
		_since_point[kind] = int(_since_point[kind]) + 1
		if _since_point[kind] >= int(MINUTES_PER_POINT[kind]):
			_since_point[kind] = 0
			_store(kind, value(kind) - 1)
	_hunger_damage()

## Losing HP with nothing left. One check a minute, paid once an hour, and it
## stops at 1 HP so a starving hero still gets to a shop.
func _hunger_damage() -> void:
	if _asleep or not any_empty():
		_since_damage = 0
		return
	_since_damage += 1
	if _since_damage < STARVE_MINUTES:
		return
	_since_damage = 0
	var game: Node = get_node_or_null("/root/Game")
	if game == null:
		return
	var hero: Dictionary = game.player_stats
	hero["current_hp"] = maxi(1, int(hero.get("current_hp", 1)) - STARVE_HP)

## A night in the bed: SLEEP_MINUTES pass, rest fills at the end, and the night
## still costs food and drink, so the morning asks for breakfast. Returns the
## line the house banner shows.
func sleep_in_bed() -> String:
	var clock: Node = get_node_or_null("/root/GameClock")
	if clock == null:
		return "THE CLOCK IS NOT SET UP"
	_asleep = true
	clock.advance_minutes(SLEEP_MINUTES)
	_asleep = false
	_store(&"rest", MAX)
	feed(-SLEEP_FOOD_COST, -SLEEP_DRINK_COST, 0)
	return "SLEPT %d HOURS" % (SLEEP_MINUTES / 60)

# --- Saving --------------------------------------------------------------

func save_key() -> StringName:
	return &"needs"

func save_data() -> Dictionary:
	return {
		"food": value(&"food"),
		"drink": value(&"drink"),
		"rest": value(&"rest"),
	}

func load_data(data: Dictionary) -> void:
	# JSON hands every number back as a float, so each one is cast and clamped.
	set_all(int(data.get("food", MAX)), int(data.get("drink", MAX)), int(data.get("rest", MAX)))
