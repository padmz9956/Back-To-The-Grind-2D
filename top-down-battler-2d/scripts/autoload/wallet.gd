extends Node

## Wallet — the player's money, in one place.
##
## EVERY AMOUNT THIS API TAKES OR RETURNS IS CENTS, AS AN INT: $12.34 is 1234.
## Integer cents because a float cannot hold 0.10 exactly, so a game that keeps
## dollars in a float drifts by a cent after enough interest charges and sales.
## `format()` is the only place the number turns into "$12.34" text.
##
## Autoloaded as `Wallet`, after `GameClock` (it schedules interest, minimum
## payments and paychecks on it) and after `Game`.
##
## QUICK USE
##     Wallet.add(2500, &"paycheck")                # 25.00 in
##     if Wallet.spend(350, &"coffee"): ...         # 3.50 out, or refused
##     Wallet.money_text()                          # "$1,234.56" / "$1,234"
##     Wallet.schedule_salary(120000)               # 1,200.00 every Friday 5 PM
##
## A failed spend emits `purchase_failed` and changes nothing. With
## `debt_allowed` on, a spend that runs past the balance moves the shortfall
## into `debt`: the balance itself still never goes negative, and the statement
## records the full price with the borrowed part flagged.
##
## Run state (balance, debt, log) saves through SaveSystem and resets on
## Game.run_reset. The display preferences (cents, HUD) travel with the save the
## same way GameClock's HUD settings do.

# --- Signals ------------------------------------------------------------
## The balance moved. `delta_cents` is new - old, so a HUD can roll by it.
## `reason` is whatever the caller passed; the built-in ones are &"new_run",
## &"load", &"minimum_payment" and &"shop_refund".
signal balance_changed(old_cents: int, new_cents: int, delta_cents: int, reason: StringName)
## Money was wanted and not there. Emitted by spend(), never by a check.
signal purchase_failed(amount_cents: int, reason: StringName)
## The debt moved: interest, a payment, a purchase on credit.
signal debt_changed(old_cents: int, new_cents: int, reason: StringName)

# --- Constants ----------------------------------------------------------
const CENTS_PER_DOLLAR: int = 100
## The statement keeps the newest entries and drops the oldest: a save file
## should not grow forever, and a bank statement screen only shows a page.
const MAX_TRANSACTIONS: int = 500
## $100 on a new run: enough for a few days of food and a stamp shift's pay
## behind it, not enough to pay the $500 rent bill without working.
const STARTING_BALANCE_CENTS: int = 10000

const DAILY: StringName = &"daily"
const WEEKLY: StringName = &"weekly"

## Built here and shown by Wallet, like GameClock owns its clock HUD, so no
## scene has to add a money label.
const HUD_SCRIPT := preload("res://scripts/ui/wallet_hud.gd")

# --- State --------------------------------------------------------------
var _balance_cents: int = STARTING_BALANCE_CENTS
var _debt_cents: int = 0
var _transactions: Array[Dictionary] = []
var _interest_schedule: StringName = &""
var _payment_schedule: StringName = &""

## Settings. Changing them through the setters below keeps the HUD and the debt
## schedules in step; writing the fields directly is what the setters do, so a
## screen should always call the setter.
var show_cents: bool = false
var hud_visible: bool = true
var debt_allowed: bool = false
var interest_rate: float = 0.02
var interest_period: StringName = WEEKLY
var minimum_payment_cents: int = 0
var payment_period: StringName = WEEKLY

var hud: Node = null

func _ready() -> void:
	# Rolls and flashes keep running in a shop menu, which pauses the tree.
	process_mode = Node.PROCESS_MODE_ALWAYS

	hud = HUD_SCRIPT.new()
	hud.name = "WalletHud"
	add_child(hud)

	var game: Node = get_node_or_null("/root/Game")
	if game != null:
		game.run_reset.connect(reset_wallet)

	_schedule_debt()
	schedule_payday()

# --- Reading ------------------------------------------------------------
## Balance in cents; 1234 is $12.34.
func get_balance() -> int:
	return _balance_cents

## Owed money in cents; always >= 0.
func get_debt() -> int:
	return _debt_cents

## What the player would have left if the debt were paid off today.
func get_net_worth() -> int:
	return _balance_cents - _debt_cents

## Pure "is the money in the account", with no debt magic. spend() is the one
## that decides whether a purchase may borrow.
func can_afford(cents: int) -> bool:
	return cents <= _balance_cents

# --- Moving money -------------------------------------------------------
## Put money in. Returns the new balance. Negative amounts are refused rather
## than silently turning into a spend, so a typo cannot empty the account.
func add(cents: int, reason: StringName = &"income") -> int:
	if cents < 0:
		push_warning("Wallet.add() takes a positive amount; use spend() to take money out.")
		return _balance_cents
	if cents == 0:
		return _balance_cents
	_shift_balance(cents, reason)
	return _balance_cents

## Take money out. Returns false and emits purchase_failed when there is not
## enough, unless debt_allowed: then the shortfall is borrowed and this succeeds.
func spend(cents: int, reason: StringName = &"purchase") -> bool:
	if cents <= 0:
		return true
	if cents <= _balance_cents:
		_shift_balance(-cents, reason)
		return true

	if not debt_allowed:
		purchase_failed.emit(cents, reason)
		return false

	var borrowed: int = cents - _balance_cents
	_set_debt(_debt_cents + borrowed, reason)
	# The whole account pays and the rest is borrowed. The statement shows the
	# one price with the borrowed part flagged, not two half transactions.
	var old_balance: int = _balance_cents
	_balance_cents = 0
	_log(-cents, reason, borrowed)
	balance_changed.emit(old_balance, 0, -old_balance, reason)
	return true

## Set the balance outright (a cutscene, a cheat, a test). Never negative; use
## set_debt() for money owed.
func set_balance(cents: int, reason: StringName = &"set_balance") -> void:
	if cents < 0:
		push_warning("Wallet.set_balance() cannot go negative; use set_debt() for debt.")
		cents = 0
	if cents == _balance_cents:
		return
	_shift_balance(cents - _balance_cents, reason)

## The one place the balance moves for an ordinary gain or loss: set it, log it,
## announce it. A zero move is not a transaction and says nothing.
func _shift_balance(delta_cents: int, reason: StringName, borrowed_cents: int = 0) -> void:
	if delta_cents == 0 and borrowed_cents == 0:
		return
	var old_balance: int = _balance_cents
	_balance_cents = maxi(old_balance + delta_cents, 0)
	_log(delta_cents, reason, borrowed_cents)
	balance_changed.emit(old_balance, _balance_cents, _balance_cents - old_balance, reason)

# --- Debt ---------------------------------------------------------------
## Take a loan: the money lands in the account and the same amount in the debt.
func borrow(cents: int, reason: StringName = &"loan") -> int:
	if cents <= 0:
		return _debt_cents
	_set_debt(_debt_cents + cents, reason)
	_shift_balance(cents, reason)
	return _debt_cents

## Pay some of the debt off from the balance, as far as both allow. Returns the
## cents actually paid, which is 0 when there is no debt or no money.
func pay_debt(cents: int, reason: StringName = &"debt_payment") -> int:
	var amount: int = mini(maxi(cents, 0), mini(_debt_cents, _balance_cents))
	if amount <= 0:
		return 0
	_shift_balance(-amount, reason)
	_set_debt(_debt_cents - amount, reason)
	return amount

## Set the debt outright. Never negative.
func set_debt(cents: int, reason: StringName = &"set_debt") -> void:
	_set_debt(maxi(cents, 0), reason)

func _set_debt(new_cents: int, reason: StringName) -> void:
	var old_debt: int = _debt_cents
	if new_cents == old_debt:
		return
	_debt_cents = new_cents
	debt_changed.emit(old_debt, new_cents, reason)

## One interest period's worth of interest, added to the debt. Public so a test
## (or a "your statement arrived" cutscene) can settle it without waiting for
## midnight. Returns the cents charged.
func apply_interest() -> int:
	if _debt_cents <= 0 or interest_rate <= 0.0:
		return 0
	var charge: int = roundi(float(_debt_cents) * interest_rate)
	if charge <= 0:
		return 0
	_set_debt(_debt_cents + charge, &"debt_interest")
	return charge

## Pay this period's minimum payment from the balance, as far as the money goes.
## Returns the cents paid; 0 means there was nothing due or nothing to pay it
## with, and the debt simply carries on.
func apply_minimum_payment() -> int:
	var due: int = mini(maxi(minimum_payment_cents, 0), _debt_cents)
	if due <= 0:
		return 0
	return pay_debt(due, &"minimum_payment")

# --- Debt settings ------------------------------------------------------
func set_debt_allowed(on: bool) -> void:
	# Turning this off does not wipe existing debt: it only stops new spending
	# from borrowing more. The debt still has to be paid down.
	debt_allowed = on

func set_interest(rate: float, period: StringName = &"") -> void:
	interest_rate = maxf(rate, 0.0)
	if period != &"":
		interest_period = _normalise_period(period)
	_schedule_debt()

func set_minimum_payment(cents: int, period: StringName = &"") -> void:
	minimum_payment_cents = maxi(cents, 0)
	if period != &"":
		payment_period = _normalise_period(period)
	_schedule_debt()

func _normalise_period(period: StringName) -> StringName:
	if period == DAILY or period == WEEKLY:
		return period
	push_warning("Wallet: unknown debt period \"%s\"; using daily." % period)
	return DAILY

## (Re)register the two debt schedules on GameClock. Both fire at midnight, so
## a charge lands on the day boundary the player sees on the HUD.
func _schedule_debt() -> void:
	var clock = _clock()
	if clock == null:
		push_warning("Wallet: GameClock is missing; interest and minimum payments will not run.")
		return

	if _interest_schedule != &"":
		clock.cancel_schedule(_interest_schedule)
	if _payment_schedule != &"":
		clock.cancel_schedule(_payment_schedule)

	_interest_schedule = _schedule_period(clock, interest_period, &"wallet_interest",
			_on_interest_tick)
	_payment_schedule = _schedule_period(clock, payment_period, &"wallet_minimum_payment",
			_on_payment_tick)

func _schedule_period(clock, period: StringName, id: StringName, callback: Callable) -> StringName:
	var options: Dictionary = {"id": id}
	if period == WEEKLY:
		# Monday, matching GameClock.Weekday.MONDAY: the week's books close when
		# the week starts.
		options["weekdays"] = [GameClock.Weekday.MONDAY]
	return StringName(clock.schedule(0, 0, callback, options))

func _on_interest_tick(_payload: Dictionary) -> void:
	apply_interest()

func _on_payment_tick(_payload: Dictionary) -> void:
	apply_minimum_payment()

func _clock() -> Node:
	return get_node_or_null("/root/GameClock")

# --- Payday -------------------------------------------------------------
## THE WEEK'S PAY GOES OUT WHEN THE OFFICE SHUTS: every Friday at 5 PM, which is
## the stamp desk's closing hour (StampJob.CLOSE_HOUR). One place for the day, the
## hour and the amount, so the payday and the shut sign cannot drift apart; the
## play test ties PAYDAY_HOUR to the desk's own closing hour.
const PAYDAY_WEEKDAY: int = GameClock.Weekday.FRIDAY
const PAYDAY_HOUR: int = 17
## Five shifts of three clean sheets, the week at the desk.
const WEEKLY_PAY_CENTS: int = 37500

## Put the week's pay on the clock. Called at start-up, and safe to call again:
## the same id replaces the earlier schedule, so a Friday is never paid twice.
## The clock replays every minute of a shift or a sleep, so no Friday slips by.
func schedule_payday() -> void:
	schedule_salary(WEEKLY_PAY_CENTS)

## A recurring paycheck, paid by the clock. Defaults to every Friday at 5 PM.
## `weekday` is GameClock.Weekday (0 = Monday .. 6 = Sunday).
##
## Scheduling again with the same `reason` replaces the earlier paycheck rather
## than paying twice, so a job change can just call this again.
func schedule_salary(amount_cents: int, weekday: int = PAYDAY_WEEKDAY,
		hour_value: int = PAYDAY_HOUR, minute_value: int = 0,
		reason: StringName = &"paycheck") -> StringName:
	var clock = _clock()
	if clock == null:
		push_warning("Wallet.schedule_salary: GameClock is missing; no paycheck will be paid.")
		return &""
	if amount_cents <= 0:
		push_warning("Wallet.schedule_salary: the amount must be positive.")
		return &""

	var id: StringName = StringName("salary_%s" % reason)
	clock.schedule(hour_value, minute_value, _on_paycheck, {
		"id": id,
		"weekdays": [wrapi(weekday, 0, 7)],
		"payload": {"amount": amount_cents, "reason": reason},
	})
	return id

func cancel_salary(id: StringName) -> bool:
	var clock = _clock()
	if clock == null:
		return false
	return bool(clock.cancel_schedule(id))

func _on_paycheck(payload: Dictionary) -> void:
	add(int(payload.get("amount", 0)), StringName(payload.get("reason", "paycheck")))

## Minutes until the next Friday 5 PM pay, from the clock's own count, so the bank
## page can say how long the wait is. The hour already past means next week's.
func minutes_to_payday() -> int:
	var clock: Node = _clock()
	if clock == null:
		return 0
	var now: int = int(clock.total_minutes())
	var days_ahead: int = posmod(PAYDAY_WEEKDAY - int(clock.weekday), 7)
	var target: int = now - int(clock.minute_of_day()) + days_ahead * 24 * 60 + PAYDAY_HOUR * 60
	if target <= now:
		target += 7 * 24 * 60
	return target - now

# --- Display ------------------------------------------------------------
func set_show_cents(on: bool) -> void:
	show_cents = on
	_refresh_hud()

func set_hud_visible(visible_now: bool) -> void:
	hud_visible = visible_now
	_refresh_hud()

func toggle_hud() -> void:
	set_hud_visible(not hud_visible)

## "$1,234" or, with cents on, "$1,234.56".
##
## With cents off the cents are truncated, not rounded: a HUD that says $12 when
## the player has $12.34 is the setting doing what it was asked to; the exact
## value is still what every purchase is checked against.
func format(cents: int, with_cents: bool = false) -> String:
	var absolute: int = absi(cents)
	var text: String = "$" + _group(str(absolute / CENTS_PER_DOLLAR))
	if with_cents or show_cents:
		text += ".%02d" % (absolute % CENTS_PER_DOLLAR)
	return ("-" + text) if cents < 0 else text

## The balance as the HUD and any shop screen show it.
func money_text() -> String:
	return format(_balance_cents)

func debt_text() -> String:
	return format(_debt_cents)

## Thousands separators, from the right: "1234567" -> "1,234,567".
func _group(digits: String) -> String:
	var out: String = ""
	var count: int = 0
	for index in range(digits.length() - 1, -1, -1):
		out = digits[index] + out
		count += 1
		if count % 3 == 0 and index > 0:
			out = "," + out
	return out

func _refresh_hud() -> void:
	if hud != null:
		hud.refresh()

# --- Transaction log ----------------------------------------------------
## The newest `count` transactions, oldest first; all of them when count <= 0.
## Each entry: amount (signed cents), reason, day, weekday, hour, minute,
## balance_after, debt_after, borrowed.
func get_transactions(count: int = 0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var start: int = 0 if count <= 0 else maxi(_transactions.size() - count, 0)
	for index in range(start, _transactions.size()):
		out.append(_transactions[index].duplicate(true))
	return out

func transaction_count() -> int:
	return _transactions.size()

func clear_transactions() -> void:
	_transactions.clear()

func _log(amount_cents: int, reason: StringName, borrowed_cents: int = 0) -> void:
	var entry: Dictionary = {
		"amount": amount_cents,
		"reason": reason,
		"day": 1,
		"weekday": 0,
		"hour": 0,
		"minute": 0,
		"balance_after": _balance_cents,
		"debt_after": _debt_cents,
		"borrowed": borrowed_cents,
	}
	# A statement needs the day and time it happened, and the clock is the only
	# thing that knows them. Without it (a test, the title screen) the entry
	# still records the money, stamped at the start of day 1.
	var clock = _clock()
	if clock != null:
		entry["day"] = int(clock.day)
		entry["weekday"] = int(clock.weekday)
		entry["hour"] = int(clock.hour)
		entry["minute"] = int(clock.minute)

	_transactions.append(entry)
	while _transactions.size() > MAX_TRANSACTIONS:
		_transactions.pop_front()

# --- New run and saving -------------------------------------------------
## A new run starts with the starting balance, no debt, and no statement left
## over.
func reset_wallet() -> void:
	var old_balance: int = _balance_cents
	var old_debt: int = _debt_cents
	_balance_cents = STARTING_BALANCE_CENTS
	_debt_cents = 0
	_transactions.clear()
	if old_balance != _balance_cents:
		balance_changed.emit(old_balance, _balance_cents, _balance_cents - old_balance, &"new_run")
	if old_debt != 0:
		debt_changed.emit(old_debt, 0, &"new_run")
	_refresh_hud()

## SaveSystem finds these three on any root child and handles the rest.
func save_key() -> StringName:
	return &"wallet"

func save_data() -> Dictionary:
	return {
		"balance_cents": _balance_cents,
		"debt_cents": _debt_cents,
		"show_cents": show_cents,
		"hud_visible": hud_visible,
		"transactions": get_transactions(),
	}

func load_data(data: Dictionary) -> void:
	show_cents = bool(data.get("show_cents", show_cents))
	hud_visible = bool(data.get("hud_visible", hud_visible))

	var old_balance: int = _balance_cents
	var old_debt: int = _debt_cents
	_balance_cents = maxi(int(data.get("balance_cents", 0)), 0)
	_debt_cents = maxi(int(data.get("debt_cents", 0)), 0)

	_transactions.clear()
	var rows: Variant = data.get("transactions", [])
	if rows is Array:
		for row: Variant in rows:
			if row is Dictionary:
				_transactions.append(_entry_from_save(row))

	# A load replaces the statement rather than adding to it, and the HUD is told
	# the new number with a reason it snaps on instead of rolling through.
	balance_changed.emit(old_balance, _balance_cents, _balance_cents - old_balance, &"load")
	if old_debt != _debt_cents:
		debt_changed.emit(old_debt, _debt_cents, &"load")
	_refresh_hud()

## JSON turns StringNames into strings and whole numbers into floats, so every
## field is put back to the type the rest of the game expects.
func _entry_from_save(row: Dictionary) -> Dictionary:
	return {
		"amount": int(row.get("amount", 0)),
		"reason": StringName(str(row.get("reason", ""))),
		"day": int(row.get("day", 1)),
		"weekday": int(row.get("weekday", 0)),
		"hour": int(row.get("hour", 0)),
		"minute": int(row.get("minute", 0)),
		"balance_after": int(row.get("balance_after", 0)),
		"debt_after": int(row.get("debt_after", 0)),
		"borrowed": int(row.get("borrowed", 0)),
	}
