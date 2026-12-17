extends RefCounted

## REPLY ALL — the company theft thread on the desk computer.
##
## WHY THE RULES ARE NOT IN THE SCREEN: this file owns the thread, the replies
## and the cost of a wrong one, so a probe can clear the thread with no window
## open. The computer screen only shows what this decides and moves the clock
## through GameClock.
##
## HOW IT PLAYS: the Boss puts Theodore on a company-wide thread about the thefts
## from the supply room. Each mail needs the company's own polite reply. A right
## reply clears the mail from the thread. A wrong reply adds HR or SECURITY to
## CC and eats TIME_PENALTY_MINUTES from the clock; the mail stays until it is
## answered right. One mail lets slip that the supply-room log has a gap. Clear
## the thread to finish the step.

const TIME_PENALTY_MINUTES: int = 10

## The thread, in the order the computer shows it. Each option says whether it
## is the right reply and, when it is wrong, which desk it puts on CC.
const MAILS: Array[Dictionary] = [
	{
		"id": &"facilities",
		"from": "FACILITIES",
		"subject": "Missing stock . all staff",
		"body": "Office supplies and the petty-cash box are gone from the supply room. Reply all.",
		"options": [
			{"text": "I have not been in the supply room. My desk log proves it.", "correct": true, "cc": ""},
			{"text": "Not me. Ask whoever has the key.", "correct": false, "cc": "SECURITY"},
			{"text": "Sounds like a management problem.", "correct": false, "cc": "HR"},
		],
	},
	{
		"id": &"supply_log",
		"from": "SUPPLY ROOM",
		"subject": "Re: Missing stock . the log",
		"body": "The supply-room log has a gap on the week the stock vanished. Sign when you take.",
		"options": [
			{"text": "Understood. I will sign for everything I take.", "correct": true, "cc": ""},
			{"text": "A gap? Fix your log.", "correct": false, "cc": "SECURITY"},
			{"text": "Wasn't me. Check the cameras.", "correct": false, "cc": "HR"},
		],
	},
	{
		"id": &"cameras",
		"from": "SECURITY",
		"subject": "Re: Missing stock . cameras",
		"body": "Camera footage from the supply room is under review. Reply all with your whereabouts.",
		"options": [
			{"text": "At my desk, Monday to Friday. My stamp log shows it.", "correct": true, "cc": ""},
			{"text": "I want a lawyer.", "correct": false, "cc": "HR"},
			{"text": "Check Desk 3.", "correct": false, "cc": "SECURITY"},
		],
	},
	{
		"id": &"hr",
		"from": "HUMAN RESOURCES",
		"subject": "Re: Missing stock . next steps",
		"body": "Every desk on the list must answer this thread before Monday.",
		"options": [
			{"text": "Answered. I will help the company however it needs.", "correct": true, "cc": ""},
			{"text": "I am not a thief.", "correct": false, "cc": "SECURITY"},
			{"text": "This is a waste of company time.", "correct": false, "cc": "HR"},
		],
	},
]

## Mail ids already cleared, in the order they were cleared.
var cleared: Array[StringName] = []
## How many times each desk was put on CC by a wrong reply.
var hr_cc: int = 0
var security_cc: int = 0
## Clock minutes eaten by wrong replies.
var penalty_minutes: int = 0
var wrong_replies: int = 0

## Every mail in the thread, as a fresh copy.
func mails() -> Array[Dictionary]:
	return MAILS.duplicate(true)

## The mails still waiting for a right reply, in order.
func pending() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for mail in MAILS:
		if not is_cleared(mail["id"]):
			out.append(mail.duplicate(true))
	return out

func is_cleared(mail_id: StringName) -> bool:
	return cleared.has(mail_id)

func cleared_count() -> int:
	return cleared.size()

func total() -> int:
	return MAILS.size()

func cleared_all() -> bool:
	return cleared.size() >= MAILS.size()

## The "CC: ..." line the screen prints: NONE while no wrong reply has landed.
func cc_text() -> String:
	var parts: PackedStringArray = []
	if hr_cc > 0:
		parts.append("HR x%d" % hr_cc)
	if security_cc > 0:
		parts.append("SECURITY x%d" % security_cc)
	return "CC: NONE" if parts.is_empty() else "CC: " + " . ".join(parts)

## Answer one mail. Returns {"ok": bool, "cleared": bool, "cc": String,
## "minutes": int}. A wrong answer costs TIME_PENALTY_MINUTES and leaves the mail
## in the thread; a right answer clears it. A cleared mail or a bad index is
## ignored with ok false.
func reply(mail_id: StringName, option_index: int) -> Dictionary:
	var mail: Dictionary = {}
	for entry in MAILS:
		if entry["id"] == mail_id:
			mail = entry
			break
	if mail.is_empty() or is_cleared(mail_id):
		return {"ok": false, "cleared": false, "cc": "", "minutes": 0}
	var options: Array = mail["options"]
	if option_index < 0 or option_index >= options.size():
		return {"ok": false, "cleared": false, "cc": "", "minutes": 0}
	var option: Dictionary = options[option_index]
	if bool(option.get("correct", false)):
		cleared.append(mail_id)
		return {"ok": true, "cleared": true, "cc": "", "minutes": 0}
	var desk: String = String(option.get("cc", "HR"))
	if desk == "SECURITY":
		security_cc += 1
	else:
		hr_cc += 1
	wrong_replies += 1
	penalty_minutes += TIME_PENALTY_MINUTES
	return {"ok": true, "cleared": false, "cc": desk, "minutes": TIME_PENALTY_MINUTES}
