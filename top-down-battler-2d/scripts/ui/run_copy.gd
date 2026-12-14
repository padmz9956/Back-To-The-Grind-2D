extends RefCounted

## The words the phone and the computer both print, read from the run.
##
## WHY ONE FILE: the letters are the same three letters on both screens, and the
## numbers in them — the rent, the desk's hours, the pay, the day's money — are
## the run's. A second copy in the computer would drift from the phone's at the
## first change to a bill, so both screens read this file instead.
##
## NOTHING IS STORED: every function asks Wallet, Bills, Game, GameClock and the
## job's table at the moment it is called, so a letter opened after a payment
## says what is true then.

const STAMP_JOB := preload("res://scripts/economy/stamp_job.gd")

## The mail, in the order the list shows it. `kind` says which part of the run
## the body is about, and body() is the one place that builds it.
const LETTERS: Array[Dictionary] = [
	{"id": &"mail:hr", "from": "PER MY LAST EMAIL, INC.", "subject": "Desk 4, nine to five", "kind": &"shift"},
	{"id": &"mail:power", "from": "CITY POWER", "subject": "Your bill", "kind": &"bill"},
	{"id": &"mail:feed", "from": "GRINDFEED", "subject": "Your day, in numbers", "kind": &"money"},
]

# --- The mail -------------------------------------------------------------

## One letter's words, from the run as it stands now.
static func body(mail: Dictionary) -> String:
	match StringName(mail["kind"]):
		&"shift":
			return _shift_mail()
		&"bill":
			return _bill_mail()
	return _money_mail()

static func _shift_mail() -> String:
	var lines: PackedStringArray = [
		"Theodore,",
		"",
		"Desk 4 is yours, %s, Monday to Friday. The desk is %s." % [shift_hours(), desk_phrase()],
		"",
		"Three sheets a shift. " + shift_pay(),
	]
	var last: Dictionary = last_entry(&"stamp_pay")
	if last.is_empty():
		lines.append("You have not taken a shift yet.")
	else:
		lines.append("Your last shift paid %s." % Wallet.format(int(last["amount"])))
	lines.append_array(["", "Human Resources"])
	return "\n".join(lines)

static func _bill_mail() -> String:
	var lines: PackedStringArray = ["This is a reminder.", ""]
	lines.append_array(bill_status())
	lines.append_array(["", "CITY POWER"])
	return "\n".join(lines)

static func _money_mail() -> String:
	var totals: Dictionary = day_totals()
	return "\n".join([
		"YOUR DAY, IN NUMBERS",
		"",
		"%d entries in your statement today." % int(totals["count"]),
		"%s in." % Wallet.format(int(totals["in"])),
		"%s out." % Wallet.format(int(totals["out"])),
		"",
		"Level %d. Keep grinding." % int(Game.player_stats.get("level", 1)),
	])

# --- The numbers the words are built from ---------------------------------

## The bill as the bank page and the home widget both print it.
static func bill_line() -> String:
	var owed: int = int(Bills.owed_cents())
	if owed <= 0:
		return "BILLS PAID"
	return Wallet.format(owed) + "   " + Bills.due_text()

## THE FRIDAY PAY, as the bank app prints it: what lands, when, and how long the
## wait is. Every number is asked of Wallet and the clock, so the page cannot
## promise money the game does not pay.
static func payday_line() -> String:
	return "%s   %s %s   IN %s" % [
		Wallet.format(Wallet.WEEKLY_PAY_CENTS),
		String(GameClock.weekday_name(Wallet.PAYDAY_WEEKDAY)).to_upper(),
		hour_text(Wallet.PAYDAY_HOUR),
		_wait_text(int(Wallet.minutes_to_payday()))]

## "5 DAYS", "3 H", "40 MIN": the wait in the longest unit that shows it.
static func _wait_text(minutes: int) -> String:
	if minutes >= 24 * 60:
		return "%d DAYS" % (minutes / (24 * 60))
	if minutes >= 60:
		return "%d H" % (minutes / 60)
	return "%d MIN" % maxi(minutes, 1)

## What is owed and when, in the words the bill letter and city hall both print.
static func bill_status() -> PackedStringArray:
	if int(Bills.owed_cents()) <= 0:
		return PackedStringArray(["Nothing is owed. The next one is due Sunday noon."])
	return PackedStringArray([
		"%s   %s" % [Bills.bill_text(), Bills.due_text()],
		"Unpaid weeks add up. Pay from the BANK app and the lights stay on.",
	])

## Money in and out today, straight from the statement.
static func day_totals() -> Dictionary:
	var today: int = int(GameClock.day)
	var money_in: int = 0
	var money_out: int = 0
	var count: int = 0
	for entry in Wallet.get_transactions():
		if int(entry["day"]) != today:
			continue
		count += 1
		var amount: int = int(entry["amount"])
		if amount >= 0:
			money_in += amount
		else:
			money_out += -amount
	return {"in": money_in, "out": money_out, "count": count}

## The newest statement entry with one reason, or an empty Dictionary.
static func last_entry(reason: StringName) -> Dictionary:
	var entries: Array[Dictionary] = Wallet.get_transactions()
	for index in range(entries.size() - 1, -1, -1):
		if StringName(entries[index]["reason"]) == reason:
			return entries[index]
	return {}

## "1 spin", "3 spins": the plural is one letter, and six lines of these words
## need it.
static func count(number: int, word: String) -> String:
	return "%d %s%s" % [number, word, "" if number == 1 else "s"]

# --- The desk -------------------------------------------------------------

## "9 AM", "5 PM": the job's own formatter.
static func hour_text(hour: int) -> String:
	return STAMP_JOB.hour_text(hour)

## "open until 5 PM" or "shut until 9 AM", from the job's own hours. The desk is
## open only while a shift can start now and finish before closing.
static func desk_phrase() -> String:
	var open_now: bool = STAMP_JOB.is_open(
			int(GameClock.hour), int(GameClock.minute), int(GameClock.weekday))
	if open_now:
		return "open until %s" % hour_text(STAMP_JOB.CLOSE_HOUR)
	return "shut until %s" % _desk_opens_text()

## When the desk next opens: a time on a workday, Monday after the last shift of
## the week and at the weekend.
static func _desk_opens_text() -> String:
	var day: int = int(GameClock.weekday)
	var closed_for_the_week: bool = not (day in STAMP_JOB.OPEN_DAYS) \
			or (day == STAMP_JOB.OPEN_DAYS.back() and int(GameClock.hour) >= STAMP_JOB.CLOSE_HOUR)
	if closed_for_the_week:
		return "Monday"
	return hour_text(STAMP_JOB.OPEN_HOUR)

## "9 AM to 5 PM".
static func shift_hours() -> String:
	return STAMP_JOB.hours_text()

## What a sheet pays, in the words the boss's text and the letter both use.
static func shift_pay() -> String:
	return "%s a sheet, %s more for a bullseye." % [
		Wallet.format(STAMP_JOB.PAY_PER_SHEET_CENTS),
		Wallet.format(STAMP_JOB.PERFECT_PAY_CENTS)]
