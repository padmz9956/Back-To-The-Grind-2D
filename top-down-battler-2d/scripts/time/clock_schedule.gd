class_name ClockSchedule
extends RefCounted

## One entry in GameClock's schedule list: "at this time, tell me".
##
## A schedule fires when the clock reaches `minute_of_day` and the day matches:
##   - `weekdays` empty  -> every day
##   - `weekdays` listed -> only those weekdays (0 = Monday .. 6 = Sunday)
##   - `day > 0`         -> that one day only (1-based, matches GameClock.day)
##
## `callback` is optional. The clock always emits `scheduled_event_fired` with
## `id` and `payload`, so a listener can react without a callback at all, which
## is the decoupled way to do it:
##
##     GameClock.scheduled_event_fired.connect(func(id, payload):
##         if id == &"shop_opens": shop.set_open(true))
##
## A callback can also be a signal's emit method, e.g.
## `my_node.shop_opened.emit` — it is called with `payload` as its one argument.

var id: StringName = &""
var minute_of_day: int = 0
var weekdays: Array[int] = []
var day: int = 0
var repeat: bool = true
var callback: Callable = Callable()
var payload: Dictionary = {}
var fired: bool = false

func matches(current_day: int, current_weekday: int, current_minute_of_day: int) -> bool:
	if current_minute_of_day != minute_of_day:
		return false
	if day > 0:
		return not fired and current_day == day
	if weekdays.is_empty():
		return true
	return weekdays.has(current_weekday)

