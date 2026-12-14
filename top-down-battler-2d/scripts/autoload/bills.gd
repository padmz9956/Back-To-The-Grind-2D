extends Node

## Theodore's weekly bills: $500, due every Sunday at noon, sent by THE BILL
## COMPANY.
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
## MISSING COSTS MONEY, THEN THE HOUSE. A Sunday that arrives unpaid adds the
## new week's $500, a $50 late fee, and 5% interest on everything owed (rounded
## up to the whole dollar). One miss is $578, and the bill grows faster than the
## desk pays. Four missed Sundays seal the house: the town door says "SEALED BY
## THE BILL COMPANY", so the bed and the computer are out of reach. The phone
## still works, so the BILLS app is the way back in: paying in full clears the
## seal on the same frame.
##
## LATE MEANS A STREAK: late_weeks() is the count of Sundays missed in a row.
## That count decides the words ("2 WEEKS LATE", "FINAL NOTICE"), the seal, and
## the red amount. A payment clears it with the money that settled it, so the
## bill is not late any more, even though it was last Sunday.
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

## $50 on every Sunday that passes unpaid.
const LATE_FEE_CENTS: int = 5000
## 5% of everything owed, added with the late fee, rounded up to the dollar.
const INTEREST_RATE: float = 0.05
## The Sunday that puts FINAL NOTICE on the chip.
const FINAL_NOTICE_MISSES: int = 3
## The Sunday that seals the house.
const FORECLOSE_AFTER_MISSES: int = 4

## Where the account stands. The HUD, the pause menu, the phone and the computer
## all read these stages, so the words cannot drift apart.
enum Stage { ON_TIME, LATE, FINAL, SEALED }

## The minute the open bill is due, as a total minute on GameClock. 0 means the
## clock has not given a time yet, so the next check starts one.
var _due_minute: int = 0
## Weeks that were missed: money that stays owed on top of the open week.
var _carried_cents: int = 0
## True when the player has paid for the Sunday that is coming.
var _paid_for_due: bool = false
## Sundays missed in a row. This is the counted history, and a payment clears it.
var _missed_streak: int = 0
## Late fees and interest inside the money owed, kept apart so the bills screens
## can say where the extra came from. A payment clears both.
var _late_fees_cents: int = 0
var _interest_cents: int = 0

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

## Sundays missed in a row. This is what the HUD prints as "late": a paid bill
## leaves nothing here, so the new week starts without a red line.
func late_weeks() -> int:
	return _missed_streak

## Late fees added so far, in cents.
func late_fees_cents() -> int:
	return _late_fees_cents

## Interest added so far, in cents.
func interest_cents() -> int:
	return _interest_cents

## Where the account stands: on time, late, at its last warning, or sealed.
func stage() -> int:
	if is_foreclosed():
		return Stage.SEALED
	if _missed_streak >= FINAL_NOTICE_MISSES:
		return Stage.FINAL
	if _missed_streak > 0:
		return Stage.LATE
	return Stage.ON_TIME

## True when the house is shut until the bill is paid. Every place that asks the
## door, the bed or the computer reads this one function.
func is_foreclosed() -> bool:
	return _missed_streak >= FORECLOSE_AFTER_MISSES

## The fees and the interest added so far, in words, or "" when nothing has
## been missed. The bills screens print it under the amount, so the extra money
## is explained instead of just appearing.
func charges_text() -> String:
	if _missed_streak <= 0:
		return ""
	return "%s LATE FEES + %s INTEREST" % [_money(_late_fees_cents), _money(_interest_cents)]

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
	# The stage is asked first: missed money is owed money, so the countdown
	# cannot win, and the last warning and the seal get words of their own.
	var weeks: int = late_weeks()
	match stage():
		Stage.SEALED:
			return "HOME SEALED"
		Stage.FINAL:
			return "FINAL NOTICE - %d WEEKS LATE" % weeks
		Stage.LATE:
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
	# The slate is clean: the streak, the fees and the interest go with the money
	# that settled them, so the sealed house opens again on the same frame.
	_missed_streak = 0
	_late_fees_cents = 0
	_interest_cents = 0
	changed.emit()
	return true

# --- The clock -----------------------------------------------------------

## A new run: nothing owed but the week ahead, due at the next Sunday noon.
func reset_bills() -> void:
	_carried_cents = 0
	_paid_for_due = false
	_missed_streak = 0
	_late_fees_cents = 0
	_interest_cents = 0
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
			# The new week, then the two charges that make missing hurt: a flat
			# late fee and interest on everything owed, so a bill left alone grows
			# faster than the next one.
			_carried_cents += WEEKLY_CENTS
			_missed_streak += 1
			_late_fees_cents += LATE_FEE_CENTS
			_carried_cents += LATE_FEE_CENTS
			var interest: int = _interest_for(_carried_cents)
			_interest_cents += interest
			_carried_cents += interest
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

## 5% of what is owed, rounded up to the whole dollar. Whole dollars because a
## bill that grew a few cents each week would print three numbers nobody reads,
## and the point of the charge is a number the player can see at a glance.
func _interest_for(cents: int) -> int:
	if cents <= 0:
		return 0
	var raw: int = int(ceil(float(cents) * INTEREST_RATE))
	return int(ceil(float(raw) / 100.0)) * 100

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
		"missed_streak": _missed_streak,
		"late_fees_cents": _late_fees_cents,
		"interest_cents": _interest_cents,
	}

func load_data(data: Dictionary) -> void:
	# JSON gives numbers back as floats, so every one is cast.
	_carried_cents = maxi(int(data.get("carried_cents", 0)), 0)
	_paid_for_due = bool(data.get("paid_for_due", false))
	_late_fees_cents = maxi(int(data.get("late_fees_cents", 0)), 0)
	_interest_cents = maxi(int(data.get("interest_cents", 0)), 0)
	# A save from before the fees existed has no streak. It is read back from the
	# carried money, which in that save was one week per miss, and capped so an
	# odd block cannot seal a house it never charged for.
	_missed_streak = clampi(int(data.get("missed_streak", _carried_cents / WEEKLY_CENTS)),
			0, FORECLOSE_AFTER_MISSES)
	_due_minute = int(data.get("due_minute", 0))
	# A save written before this system existed has no block, so the minute is
	# still 0 and the next Sunday noon is worked out from the loaded clock.
	if _due_minute <= 0:
		_start_from_clock()
	changed.emit()
