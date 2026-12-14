extends RefCounted

## The choices an NPC offers once the greeting is over.
##
## WHY ONE TABLE: every clerk offers the same choices (talk, buy, sell, leave),
## so the list is written once here and an NPC only names its role. A role that
## is not listed falls back to TALK_ONLY, which is what a passer-by should offer.
##
## A CLERK ONLY TRADES. Standing behind a counter is not a job in this game, so
## no choice here hands out work: the player buys and sells, and nothing else.
##
## AN OPTION CAN BE LOCKED: `min_level` is the level the hero needs before the
## choice opens. A locked choice stays in the list and is marked, so the player
## can see it and the level it asks for: hiding it looked the same as a choice
## that does not exist. No option is locked now; it is the hook for the choices
## that open up as the game goes on.

const TALK_ONLY: Array[Dictionary] = [
	{"id": &"talk", "label": "SMALL TALK"},
	{"id": &"leave", "label": "LEAVE"},
]

## Everyone behind a counter: the shop clerk now, and every shop designed later.
## Trade only, so the list is short: no shift, no odd jobs, no work.
const CLERK: Array[Dictionary] = [
	{"id": &"talk", "label": "SMALL TALK"},
	{"id": &"buy", "label": "BUY"},
	{"id": &"sell", "label": "SELL"},
	{"id": &"leave", "label": "LEAVE"},
]

## An enemy who has stopped Theodore in the street: the four ways a standoff can
## go. FIGHT is dropped by the screen when the enemy is resting after a beating,
## so the list here is the full set and the screen decides what is offered.
const ENEMY: Array[Dictionary] = [
	{"id": &"fight", "label": "FIGHT"},
	{"id": &"social", "label": "SOCIAL SKILLS"},
	{"id": &"item", "label": "USE ITEM"},
	{"id": &"leave", "label": "LEAVE"},
]

## Role name -> option list. Untyped on purpose: the values are typed arrays,
## and a typed Dictionary would have to agree with their exact element type.
const BY_ROLE := {
	&"clerk": CLERK,
	&"person": TALK_ONLY,
	&"enemy": ENEMY,
}

## The options this role shows a hero at `level`, in the order they are offered.
## Each option is copied, so a screen that edits one cannot change the table,
## and each copy carries `locked` for the screen to grey the row.
static func available(role: StringName, level: int) -> Array[Dictionary]:
	var source: Array = BY_ROLE.get(role, TALK_ONLY)
	var out: Array[Dictionary] = []
	for option in source:
		var copy: Dictionary = (option as Dictionary).duplicate()
		copy["locked"] = is_locked(copy, level)
		out.append(copy)
	return out

## True while `option` asks for a higher level than the hero has.
static func is_locked(option: Dictionary, level: int) -> bool:
	return int(option.get("min_level", 1)) > level
