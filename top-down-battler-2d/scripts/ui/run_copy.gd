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
const BOSS_ARC := preload("res://scripts/world/boss_arc.gd")

## The mail, in the order the list shows it. `kind` says which part of the run
## the body is about, and body() is the one place that builds it.
const LETTERS: Array[Dictionary] = [
	{"id": &"mail:hr", "from": "PER MY LAST EMAIL, INC.", "subject": "Desk 4, nine to five", "kind": &"shift"},
	{"id": &"mail:power", "from": "THE BILL COMPANY", "subject": "Your account", "kind": &"bill"},
	{"id": &"mail:feed", "from": "GRINDFEED", "subject": "Your day, in numbers", "kind": &"money"},
]

## The boss's letter. It is not in the base list: letters() adds it once the
## first Friday payday has passed, so a new run's mail starts as three letters.
const BOSS_LETTER: Dictionary = {
	"id": &"mail:boss", "from": "THE BOSS", "subject": "A word about your future", "kind": &"boss",
}

## The letters in the mail list right now. The boss's letter joins the three
## base letters once it is out and stays there: opening it starts the arc.
static func letters() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for letter in LETTERS:
		out.append(letter)
	if BOSS_ARC.email_ready():
		out.append(BOSS_LETTER)
	return out

# --- The mail -------------------------------------------------------------

## One letter's words, from the run as it stands now.
static func body(mail: Dictionary) -> String:
	match StringName(mail["kind"]):
		&"shift":
			return _shift_mail()
		&"bill":
			return _bill_mail()
		&"boss":
			return _boss_mail()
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

## The bill, from the company that sends it. The words follow the stage, so the
## letter in the mail is always the one the account has earned: a reminder, a
## warning, a final notice, or the letter that says the door is shut. Every
## number is read from Bills, so the letter cannot promise a total the phone
## does not charge.
static func _bill_mail() -> String:
	var lines := PackedStringArray(["Theodore,", ""])
	match int(Bills.stage()):
		Bills.Stage.SEALED:
			lines.append("Your home is sealed. Pay the account in full from the BILLS app and the door opens again.")
		Bills.Stage.FINAL:
			lines.append("FINAL NOTICE. Pay in full by Sunday noon or your home will be sealed.")
		Bills.Stage.LATE:
			lines.append("You did not pay. A late fee and interest are on your account, and they add up every Sunday.")
		_:
			var days: int = int(Bills.minutes_left()) / (24 * 60)
			if days <= 3:
				lines.append("Payment is due Sunday noon. Do not be late.")
			else:
				lines.append("This is a reminder. The bill is the same every week.")
	lines.append("")
	lines.append_array(bill_status())
	lines.append_array(["", "THE BILL COMPANY"])
	return "\n".join(lines)

## The boss's letter follows the arc: the theft accusation before it is opened,
## after that it names the open task (the thread, the forms, then the plaza),
## and once the fight is over it only says to get back to work on Monday.
static func _boss_mail() -> String:
	var lines := PackedStringArray(["Theodore,", ""])
	var accusation := PackedStringArray([
		"It has come to management's attention that office supplies and the petty-cash box are gone from the supply room. Your desk is on the list.",
		"Before Monday you will do two things to show the company you are not a thief. Clear the company thread on your desk computer. Then report to the office and sort the pending forms.",
	])
	match BOSS_ARC.state():
		BOSS_ARC.State.MISSION:
			match BOSS_ARC.current_step():
				BOSS_ARC.STEP_SHREDDER:
					lines.append("The thread is quiet. Now report to the office and sort the pending forms.")
				BOSS_ARC.STEP_AUDITOR:
					lines.append("The forms are sorted. Bring what you found to the plaza in town. Someone there wants a word.")
				_:
					lines.append_array(accusation)
			lines.append("Do not keep me waiting.")
		BOSS_ARC.State.READY:
			lines.append("You have the form and the Auditor is off the plaza. I am waiting at the plaza in town.")
			lines.append("Do not keep me waiting.")
		BOSS_ARC.State.DONE:
			lines.append("The record has been corrected. Get back to your desk on Monday.")
		_:
			lines.append_array(accusation)
			lines.append("We need to talk about your future at Per My Last Email, Inc.")
	lines.append_array(["", "THE BOSS"])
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

## What is owed and when, in the words the bill letter and city hall both print.
## The fees and the interest are named when there are any, so a bigger total is
## never a mystery, and the rule is spelled out while the account is clean.
static func bill_status() -> PackedStringArray:
	if int(Bills.owed_cents()) <= 0:
		return PackedStringArray(["Nothing is owed. The next one is due Sunday noon."])
	var out := PackedStringArray([
		"%s   %s" % [Bills.bill_text(), Bills.due_text()],
	])
	var charges: String = String(Bills.charges_text())
	if charges != "":
		out.append(charges)
	if bool(Bills.is_foreclosed()):
		out.append("The house is sealed until this is paid in full.")
	else:
		out.append("A missed Sunday adds %s and %d%% interest. %d missed Sundays seal the house." % [
			Wallet.format(Bills.LATE_FEE_CENTS), int(round(Bills.INTEREST_RATE * 100.0)),
			Bills.FORECLOSE_AFTER_MISSES])
	return out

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
