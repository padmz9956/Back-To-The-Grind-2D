extends RefCounted

## The phrases Theodore knows from the start, and what each one does to the person
## he is talking to.
##
## A phrase is data, not a branch: the enemy menu lists every entry here, the
## roll in social_check.gd judges it, and this table says what a good or a bad
## result is worth. A phrase learned later is one more entry plus a line in the
## hero's known list, with no change to the menu.
##
## TWO PHRASES, TWO WAYS TO TALK: CALM HIM is the safe one — an easy roll, a
## small gain, a small loss. IMPRESS HIM is the gamble — a hard roll, twice the
## goodwill, twice the damage to the relationship when it lands wrong.
##
## `dc` is the difficulty of the roll, `goodwill` what a success adds to the
## relationship and `penalty` what a failure takes away. The reply lines are the
## NPC's own words, one per result.

const CALM: StringName = &"calm"
const IMPRESS: StringName = &"impress"

const PHRASES: Array[Dictionary] = [
	{
		"id": CALM,
		"label": "CALM HIM",
		"line": "\"Easy. Nobody has to get hurt over this.\"",
		"dc": 10,
		"goodwill": 1,
		"penalty": 1,
		"reply_great": "\"You know what? You're all right. Go on, get out of here.\"",
		"reply_good": "\"...Fine. Not today. But I'm watching you.\"",
		"reply_bad": "\"Easy? You think I'm a joke? Hands up!\"",
	},
	{
		"id": IMPRESS,
		"label": "IMPRESS HIM",
		"line": "\"You're good. But I've had a longer day than you.\"",
		"dc": 14,
		"goodwill": 2,
		"penalty": 2,
		"reply_great": "\"Ha! Now that I respect. Next one's on me.\"",
		"reply_good": "\"All right, that's fair. Go on.\"",
		"reply_bad": "\"Cute. Real cute. Hands up.\"",
	},
]

## The phrases Theodore has heard of but not learned. They are kept out of
## PHRASES, so the standoff menu never offers one he does not know; the phone's
## phrase app is the only place that lists them, with where each one is picked
## up. Learning one is a later job: it becomes an entry in PHRASES and a line
## here goes away.
const LOCKED: Array[Dictionary] = [
	{	"id": &"beg", "label": "BEG FOR IT", "how": "LEARNED AT THE SPAM ACADEMY"},
	{	"id": &"flirt", "label": "FLIRT", "how": "LEARNED FROM MOM'S ADVICE"},
	{	"id": &"drop", "label": "DROP THE SUBJECT", "how": "LEARNED AT THE JOB BOARD"},
]

## Every phrase the hero knows by default, in the order the menu lists them.
static func all() -> Array[Dictionary]:
	return PHRASES

## The phrases he has not learned yet, for the phone only.
static func locked() -> Array[Dictionary]:
	return LOCKED

## The phrase with this id, or an empty Dictionary for an id this build does not
## know (a save from a later build, say).
static func by_id(id: StringName) -> Dictionary:
	for phrase in PHRASES:
		if phrase["id"] == id:
			return phrase
	return {}
