extends RefCounted

## The phrases Theodore knows, and what each one does to the person he is talking
## to.
##
## A phrase is data, not a branch: a menu lists every entry here, the roll in
## social_check.gd judges it, and this table says what a good or a bad result is
## worth. A phrase learned later is one more entry plus a line in the hero's
## known list, with no change to the menu.
##
## TWO PHRASES, TWO WAYS TO TALK, AT THE START: CALM HIM is the safe one — an
## easy roll, a small gain, a small loss. IMPRESS HIM is the gamble — a hard
## roll, twice the goodwill, twice the damage to the relationship when it lands
## wrong.
##
## `use` says where a phrase may be spoken:
##   standoff  the SOCIAL SKILLS list in the town standoff (CALM, IMPRESS)
##   request   a conversation option when the NPC has something the player wants
##             (BEG FOR IT: learned at the Spam Academy, first used on Takeda)
##
## `dc` is the difficulty of the roll, `goodwill` what a success adds to the
## relationship and `penalty` what a failure takes away. The reply lines are the
## NPC's own words, one per result.
##
## LEARNING: the three phrases in LOCKED are listed on the phone with where each
## one is picked up. A phrase that has a lesson (LEARNABLE) moves from LOCKED to
## the known list when learn() is called; the learned flag lives in Game.flags
## (`phrase_learned:<id>`), so the save already carries it.

const CALM: StringName = &"calm"
const IMPRESS: StringName = &"impress"
const BEG: StringName = &"beg"
const LAST_EMAIL: StringName = &"last_email"

const PHRASES: Array[Dictionary] = [
	{
		"id": CALM,
		"label": "CALM HIM",
		"use": &"standoff",
		"line": "\"Easy. Nobody has to get shit on over this.\"",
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
		"use": &"standoff",
		"line": "\"You're good. But I've had a longer fucking day than you.\"",
		"dc": 14,
		"goodwill": 2,
		"penalty": 2,
		"reply_great": "\"Ha! Now that I respect. Next one's on me.\"",
		"reply_good": "\"All right, that's fair. Go on.\"",
		"reply_bad": "\"Cute. Real cute. Hands up.\"",
	},
]

## The first request phrase: Theodore begs a person who holds something he wants.
## Its lessons live on the Spam Academy web page on the phone; the roll is the
## same social check the standoff uses.
const BEG_PHRASE: Dictionary = {
	"id": BEG,
	"label": "BEG FOR IT",
	"use": &"request",
	"line": "\"Please, man. I'm begging you. I've got a five-hundred-dollar bill and no dignity left.\"",
	"dc": 12,
	"goodwill": 2,
	"penalty": 1,
	"reply_great": "\"Get up, get up! Take the $80. Take my lunch too.\"",
	"reply_good": "\"Fine. $50. Only because you asked so sad.\"",
	"reply_bad": "\"That is pathetic. Take $20 and go.\"",
}

## Every phrase that has a lesson and can be learned in this build, in the
## order the phone lists them once known. FLIRT and DROP THE SUBJECT are still
## teasers with no lesson yet, so they stay in LOCKED for good.
const LEARNABLE: Array[Dictionary] = [BEG_PHRASE]

## The boss arc's reward phrase, learned through PHRASES.learn() when the arc
## closes (boss_arc.gd). It is not in LOCKED or LEARNABLE, so the phone's
## academy does not give it away before the arc does.
const ARC_PHRASE: Dictionary = {
	"id": LAST_EMAIL,
	"label": "PER MY LAST EMAIL",
	"use": &"standoff",
	"line": "\"Per my last email: I said what I said. I kept the receipts.\"",
	"dc": 16,
	"goodwill": 3,
	"penalty": 2,
	"reply_great": "\"Okay, okay! You win. I am backing off.\"",
	"reply_good": "\"Fine. Point made. Go on.\"",
	"reply_bad": "\"Do not quote that at me! Hands up!\"",
}

## The phrases Theodore has heard of but not learned. They are kept out of
## PHRASES, so the standoff menu never offers one he does not know; the phone's
## phrase app is the only place that lists them, with where each one is picked
## up. A learned phrase leaves this list and joins all().
const LOCKED: Array[Dictionary] = [
	{"id": &"beg", "label": "BEG FOR IT", "how": "LEARNED AT THE SPAM ACADEMY"},
	{"id": &"flirt", "label": "FLIRT", "how": "LEARNED FROM MOM'S ADVICE"},
	{"id": &"drop", "label": "DROP THE SUBJECT", "how": "LEARNED AT THE JOB BOARD"},
]

## The flag key for one phrase: "phrase_learned:beg". Kept in Game.flags, so a
## save already carries it with no block of its own.
static func _learned_flag(id: StringName) -> String:
	return "phrase_learned:" + String(id)

## True when Theodore can say this phrase now. The two starting phrases are
## always known; a lesson phrase is known once its flag is set.
static func is_learned(id: StringName) -> bool:
	if id == CALM or id == IMPRESS:
		return true
	if id != LAST_EMAIL and lesson(id).is_empty():
		return false
	return bool(Game.get_flag(_learned_flag(id)))

## The lesson for this id, or an empty Dictionary when the build has none.
static func lesson(id: StringName) -> Dictionary:
	for phrase in LEARNABLE:
		if phrase["id"] == id:
			return phrase
	return {}

## Teach a phrase. False for an id with no lesson, or one already learned, so
## the caller can tell "no such lesson" from "already known".
static func learn(id: StringName) -> bool:
	if is_learned(id) or (id != LAST_EMAIL and lesson(id).is_empty()):
		return false
	Game.set_flag(_learned_flag(id), true)
	return true

## Every phrase the hero knows right now, in menu order: the two starters, then
## each learned lesson in table order.
static func all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for phrase in PHRASES:
		out.append(phrase)
	for phrase in LEARNABLE:
		if is_learned(phrase["id"]):
			out.append(phrase)
	if is_learned(LAST_EMAIL):
		out.append(ARC_PHRASE)
	return out

## The phrases the town standoff's SOCIAL SKILLS list offers: the ones whose use
## is a standoff. A request phrase (BEG FOR IT) is not offered to an enemy with
## nothing the hero wants; it is offered by the conversation that has the ask.
static func standoff() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for phrase in all():
		if StringName(phrase.get("use", &"standoff")) == &"standoff":
			out.append(phrase)
	return out

## The phrases he has not learned yet, for the phone only. A learned lesson
## leaves this list.
static func locked() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in LOCKED:
		if not is_learned(StringName(entry["id"])):
			out.append(entry)
	return out

## The phrase with this id, or an empty Dictionary for an id this build does not
## know, or one the hero has not learned yet (a save from a later build, say).
static func by_id(id: StringName) -> Dictionary:
	for phrase in all():
		if phrase["id"] == id:
			return phrase
	return {}
