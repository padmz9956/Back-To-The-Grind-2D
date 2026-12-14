extends Node

## Theodore's weekly bills: $500, due every Sunday at noon.
##
## THE DEADLINE is the mechanic. One bill is open at a time, and it is due at the
## next Sunday 12:00 on GameClock. A new run starts on Sunday 3:00 PM, so the
## first bill is due six days and 21 hours later, and every bill after it is
## 7 days apart. The clock is asked for the time; nothing here counts minutes of
## its own, so a night's sleep or a shift cannot skip a deadline.
##
## PAYING clears everything that is owed: the open week and any week he missed.
## It is paid from a screen with a keypad — the phone's BILLS app or the computer
## on his desk — so the player does not have to walk to a counter, and the pause
## menu only says what is owed. After a payment the coming Sunday is already
## covered; when that Sunday passes, the next week's bill opens.
##
## MISSING IS NOT A GAME OVER. A deadline that arrives unpaid is carried: that
## week's $500 stays owed and is added to the new week's $500. So a player who
## never pays owes $500 more every Sunday. A stronger penalty (debt interest,
## eviction) is a later decision; this one only asks for the money.
##
## LATE MEANS OWED, NOT COUNTED: the "N WEEK(S) LATE" line and the red amount
## come from late_weeks(), which is the missed money still owed. History is not
## kept on its own: once the payment clears the carried weeks, the bill is not
## late any more, even though it was last Sunday.
##
## ONE AMOUNT, ONE PLACE: WEEKLY_CENTS is the only number to change when the bill
## starts to move week to week. Everything else reads it.
##
## SAVING: its own block through SaveSystem (save_key "bills"), because the due
## minute is an absolute clock minute. A save from before this system has no
## block and gets the next Sunday noon when the clock is already loaded.
##
## Autoloaded as `Bills`, after `GameClock` and `Wallet` (it reads time and pays
## with money), and before `SaveSystem` (which collects it).

## Owed money moved: a deadline passed, a payment went through, a new run began.
## The HUD and the pause menu redraw from this alone.
signal changed

const HUD_SCRIPT := preload("res://scripts/ui/bills_hud.gd")

## $500 in cents. The wallet counts cents, so a bill is an int too.
const WEEKLY_CENTS: int = 50000
const DUE_HOUR: int = 12
const DUE_WEEKDAY: int = GameClock.Weekday.SUNDAY
const MINUTES_PER_WEEK: int = 7 * 24 * 60

## The minute the open bill is due, as a total minute on GameClock. 0 means the
## clock has not given a time yet, so the next check starts one.
var _due_minute: int = 0
## Weeks that were missed: money that stays owed on top of the open week.
var _carried_cents: int = 0
## True when the player has paid for the Sunday that is coming.
var _paid_for_due: bool = false

## The HUD, built here like the money chip, so no scene adds a node.
var hud: Node = null

func _ready() -> void:
	var clock: Node = get_node_or_null("/root/GameClock")
	if clock != null:
		clock.minute_changed.connect(_on_minute_changed)
	var game: Node = get_node_or_null("/root/Game")
	if game != null:
		game.run_reset.connect(reset_bills)
	_start_from_clock()

	hud = HUD_SCRIPT.new()
	hud.name = "BillsHud"
	add_child(hud)

# --- Reading -------------------------------------------------------------

## Everything owed now: the open week unless it is paid, plus every missed week.
func owed_cents() -> int:
	var owed: int = _carried_cents
	if not _paid_for_due:
		owed += WEEKLY_CENTS
	return owed

## Weeks of missed money still owed. This is what the HUD prints as "late": a
## paid bill leaves nothing here, so the new week starts without a red line.
func late_weeks() -> int:
	return _carried_cents / WEEKLY_CENTS

## True while missed money is owed: the one test for the red amount on the chip
## and on the pause menu's bill line.
func is_late() -> bool:
	return _carried_cents > 0

## Minutes until the open bill is due. Clamped at 0: a deadline is settled on
## the minute it passes, so 0 only comes from a clock that went back.
func minutes_left() -> int:
	return maxi(_due_minute - _clock_minutes(), 0)

## The bill in the words the HUD and the pause menu both print, so the two can
## never disagree about what is owed.
func bill_text() -> String:
	var owed: int = owed_cents()
	if owed <= 0:
		return "BILLS PAID"
	return "BILLS  " + _money(owed)

func due_text() -> String:
	# Late is asked first: missed money is owed money, so the countdown cannot win.
	var weeks: int = late_weeks()
	if weeks > 0:
		return "%d WEEK%s LATE" % [weeks, "" if weeks == 1 else "S"]
	if owed_cents() <= 0:
		return "NEXT ONE SUN NOON"
	return "DUE SUN NOON - " + _countdown(minutes_left())

# --- Paying --------------------------------------------------------------

## Pay everything owed in one go. False when nothing is owed or the wallet
## cannot cover it, so the caller can say which of the two it was.
func pay() -> bool:
	var amount: int = owed_cents()
	if amount <= 0:
		return false
	var wallet: Node = get_node_or_null("/root/Wallet")
	if wallet == null or not bool(wallet.spend(amount, &"bills")):
		return false
	_carried_cents = 0
	_paid_for_due = true
	changed.emit()
	return true

# --- The clock -----------------------------------------------------------

## A new run: nothing owed but the week ahead, due at the next Sunday noon.
func reset_bills() -> void:
	_carried_cents = 0
	_paid_for_due = false
	_start_from_clock()
	changed.emit()

## The minute just moved. Every deadline the clock has passed is settled here,
## one week at a time, so a long jump (a save load, a long sleep) cannot
## swallow a bill. _due_minute is always set by _start_from_clock() first.
func _on_minute_changed(_minute: int, _hour: int, _day: int) -> void:
	var now: int = _clock_minutes()
	var moved: bool = false
	while now >= _due_minute:
		if not _paid_for_due:
			_carried_cents += WEEKLY_CENTS
		# Paid or not, the Sunday that just passed is closed and the next week's
		# bill is the one open now.
		_paid_for_due = false
		_due_minute += MINUTES_PER_WEEK
		moved = true
	if moved:
		changed.emit()

func _start_from_clock() -> void:
	_due_minute = _next_sunday_noon(_clock_minutes())

## The first Sunday noon still ahead of `now`. On Sunday at 15:00 that is the
## noon seven days away, because today's has already gone.
func _next_sunday_noon(now: int) -> int:
	var clock: Node = get_node_or_null("/root/GameClock")
	if clock == null:
		return now + MINUTES_PER_WEEK
	var days_ahead: int = posmod(DUE_WEEKDAY - int(clock.weekday), 7)
	var target: int = now - int(clock.minute_of_day()) + days_ahead * 24 * 60 + DUE_HOUR * 60
	# Today's noon is the only one that can already be behind `now`, and then it
	# is under a day behind, so one week forward is the most this ever needs.
	if target <= now:
		target += MINUTES_PER_WEEK
	return target

func _clock_minutes() -> int:
	var clock: Node = get_node_or_null("/root/GameClock")
	return int(clock.total_minutes()) if clock != null else 0

# --- Words ---------------------------------------------------------------

func _money(cents: int) -> String:
	var wallet: Node = get_node_or_null("/root/Wallet")
	if wallet != null:
		return String(wallet.format(cents))
	return "$%d" % int(cents / 100)

func _countdown(minutes: int) -> String:
	if minutes >= 24 * 60:
		return "%d DAYS" % (minutes / (24 * 60))
	if minutes >= 60:
		return "%d H" % (minutes / 60)
	return "%d MIN" % minutes

# --- Saving --------------------------------------------------------------

func save_key() -> StringName:
	return &"bills"

func save_data() -> Dictionary:
	return {
		"due_minute": _due_minute,
		"carried_cents": _carried_cents,
		"paid_for_due": _paid_for_due,
	}

func load_data(data: Dictionary) -> void:
	# JSON gives numbers back as floats, so every one is cast.
	_carried_cents = maxi(int(data.get("carried_cents", 0)), 0)
	_paid_for_due = bool(data.get("paid_for_due", false))
	_due_minute = int(data.get("due_minute", 0))
	# A save written before this system existed has no block, so the minute is
	# still 0 and the next Sunday noon is worked out from the loaded clock.
	if _due_minute <= 0:
		_start_from_clock()
	changed.emit()
