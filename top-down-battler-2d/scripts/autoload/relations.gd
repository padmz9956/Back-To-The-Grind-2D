extends Node

## How each person in the town feels about Theodore.
##
## One number from -100 to 100 per name, saved with the run. The social phrases
## move it, and the enemy menu reads it back as a bonus to the next roll, so a
## hoodlum who has already been talked down once is easier to talk down again.
## Nothing else reads it yet: a shop's prices or a quest's branch would ask here
## when they exist.
##
## WHY A NAME AND NOT A NODE: the people of the town are rebuilt every time an
## area loads, so a relationship cannot live on the NPC. The name the battle
## marks as beaten (npc_character.opponent_name()) is the key, which keeps one
## person's standing in one place even when the world name differs from the
## opponent's.
##
## SAVING: its own block through SaveSystem (save_key "relations"), so an old
## save without it simply starts everyone at neutral.

const MIN: int = -100
const MAX: int = 100

## What each band is called, worst first: the highest band the number reaches
## names it. The top band starts at 60.
const TIERS: Array[Dictionary] = [
	{"at": -60, "name": "HOSTILE"},
	{"at": -20, "name": "COLD"},
	{"at": 0, "name": "NEUTRAL"},
	{"at": 20, "name": "WARM"},
	{"at": 60, "name": "FRIENDLY"},
]

## What one point of goodwill is worth on a phrase roll, and the most it can
## ever add: a friend makes a hard phrase easier, never automatic.
const BONUS_PER_POINT: float = 0.1
const MAX_BONUS: int = 3

var _affinity: Dictionary = {}

func _ready() -> void:
	var game := get_node_or_null("/root/Game")
	if game != null:
		game.run_reset.connect(reset_all)

## Where this person stands with Theodore, 0 for someone he has never met.
func affinity(npc_name: String) -> int:
	return int(_affinity.get(npc_name, 0))

## The band this person's number falls in, for a screen that wants a word.
func tier(npc_name: String) -> String:
	var value: int = affinity(npc_name)
	# The floor is the worst band: a number under every threshold is HOSTILE, not
	# the middle of the table.
	var name: String = String(TIERS[0]["name"])
	for band in TIERS:
		if value >= int(band["at"]):
			name = String(band["name"])
	return name

## The points this person's goodwill adds to a phrase roll, negative for someone
## who dislikes him.
func roll_bonus(npc_name: String) -> int:
	return clampi(int(floor(float(affinity(npc_name)) * BONUS_PER_POINT)), -MAX_BONUS, MAX_BONUS)

## Move the number and return where it landed. A phrase that lands well adds,
## one that lands badly takes away.
func adjust(npc_name: String, delta: int) -> int:
	if npc_name.is_empty() or delta == 0:
		return affinity(npc_name)
	var after: int = clampi(affinity(npc_name) + delta, MIN, MAX)
	_affinity[npc_name] = after
	return after

## A new run: everyone back to neutral.
func reset_all() -> void:
	_affinity.clear()

# --- Saving --------------------------------------------------------------
func save_key() -> StringName:
	return &"relations"

func save_data() -> Dictionary:
	return {"affinity": _affinity.duplicate()}

func load_data(data: Dictionary) -> void:
	_affinity.clear()
	var saved: Variant = data.get("affinity", {})
	if saved is Dictionary:
		# JSON has no StringName keys, so the saved names come back as strings.
		for key in (saved as Dictionary):
			_affinity[String(key)] = clampi(int(saved[key]), MIN, MAX)
