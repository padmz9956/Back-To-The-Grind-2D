extends RefCounted

## THE SHREDDER — sort the pending forms in the office.
##
## WHY THE RULES ARE NOT IN THE SCREEN: this file owns the forms, the right
## action for each and the reveal, so a probe can sort every form with no window
## open. The office screen only shows what this decides and moves the clock
## through GameClock.
##
## HOW IT PLAYS: the Boss orders the pending forms sorted before the weekend.
## Routine forms go to the shredder. The forms that matter are pulled back
## (KEEP). The last form is the reveal the CEO asked for: STOCK REMOVAL,
## authorized by THE AUDITOR and approved by THE BOSS, naming office supplies
## and the petty-cash box, with "Responsible party: Desk 4 — Theodore." at the
## bottom. A wrong tray costs TIME_PENALTY_MINUTES and the form stays until it
## is sorted right.

const TIME_PENALTY_MINUTES: int = 10

const ACTION_SHRED: StringName = &"shred"
const ACTION_KEEP: StringName = &"keep"

## The forms, in the order the tray feeds them. `reveal` marks the last form.
const FORMS: Array[Dictionary] = [
	{
		"id": &"cover",
		"title": "COVER SHEET",
		"lines": ["TPS REPORT . WEEK 14", "Desk 2 . Routine filing."],
		"action": ACTION_SHRED,
	},
	{
		"id": &"mileage",
		"title": "MILEAGE REIMBURSEMENT",
		"lines": ["Desk 2 . 18 MILES . $9.40", "Receipt attached. Routine."],
		"action": ACTION_SHRED,
	},
	{
		"id": &"paperclips",
		"title": "SUPPLY REQUEST",
		"lines": ["Desk 3 . TWO BOXES OF PAPERCLIPS", "Approved. Routine."],
		"action": ACTION_SHRED,
	},
	{
		"id": &"stamp_log",
		"title": "DESK 4 STAMP LOG",
		"lines": ["Every shift stamped and paid.", "This one has your name on it."],
		"action": ACTION_KEEP,
	},
	{
		"id": &"supply_log",
		"title": "SUPPLY-ROOM LOG",
		"lines": ["A gap on the week the stock vanished.", "Initials scratched out."],
		"action": ACTION_KEEP,
	},
	{
		"id": &"stock_removal",
		"title": "STOCK REMOVAL",
		"lines": [
			"OFFICE SUPPLIES + PETTY-CASH BOX",
			"Authorized by: THE AUDITOR",
			"Approved by: THE BOSS",
			"Responsible party: Desk 4 — Theodore.",
		],
		"action": ACTION_KEEP,
		"reveal": true,
	},
]

## The form in the tray right now, or 0.
var index: int = 0
## Clock minutes eaten by wrong trays.
var penalty_minutes: int = 0
var wrong_sorts: int = 0
## True once the STOCK REMOVAL form has been pulled back and read.
var reveal_seen: bool = false

func total() -> int:
	return FORMS.size()

func is_done() -> bool:
	return index >= FORMS.size()

## The form waiting in the tray, or an empty Dictionary once the stack is done.
func current() -> Dictionary:
	if is_done():
		return {}
	return FORMS[index].duplicate(true)

## Sort the form in the tray. Returns {"ok": bool, "correct": bool,
## "reveal": bool, "done": bool, "minutes": int}. A wrong tray costs
## TIME_PENALTY_MINUTES and advances nothing; a right sort advances one form.
func choose(action: StringName) -> Dictionary:
	if is_done() or (action != ACTION_SHRED and action != ACTION_KEEP):
		return {"ok": false, "correct": false, "reveal": false, "done": is_done(), "minutes": 0}
	var form: Dictionary = FORMS[index]
	if action != StringName(form["action"]):
		wrong_sorts += 1
		penalty_minutes += TIME_PENALTY_MINUTES
		return {"ok": true, "correct": false, "reveal": false, "done": false,
			"minutes": TIME_PENALTY_MINUTES}
	var reveal: bool = bool(form.get("reveal", false))
	if reveal:
		reveal_seen = true
	index += 1
	return {"ok": true, "correct": true, "reveal": reveal, "done": is_done(), "minutes": 0}

## The full text of the STOCK REMOVAL form (the last form), for the reveal
## panel and the probe.
func reveal_text() -> String:
	var form: Dictionary = FORMS[FORMS.size() - 1]
	if not bool(form.get("reveal", false)):
		return ""
	var lines: PackedStringArray = [String(form["title"])]
	for line in form["lines"]:
		lines.append(String(line))
	return "\n".join(lines)
