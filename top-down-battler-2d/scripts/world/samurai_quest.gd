extends RefCounted

## TAKEDA'S SIDE MISSION: find his family blade by the city fountain and bring it
## back to him in the town.
##
## FOUR STATES, read from the world instead of stored twice:
##   NEW     he has not asked yet and the blade is not in the bag
##   ASKED   he has asked, and the blade is still out in the city
##   BLADE   the hero is carrying the blade, whether or not he has asked yet
##   DONE    the mission is over: an ending was picked, or the duel was won
##
## The state lives in Game.flags, which the save already carries, so the mission
## needs no save block of its own. The blade is a key item (item_data.gd), so it
## cannot be sold or dropped and stays in the bag until the ending takes it.
##
## FOUR ENDINGS, picked in the BLADE conversation once Takeda has seen the
## butter knife. The box asks with the mission's own choice list (choices()):
##   PLAY ALONG   the hero keeps the bit going. $40, +5 goodwill. He hangs the
##                blade above the toaster, as before.
##   THE TRUTH    the hero says it straight. Takeda already knows. $20,
##                +2 goodwill, and he chooses to be a samurai anyway.
##   BEG FOR IT   only offered once the hero has learned the phrase at the Spam
##                Academy. One social roll: great $80 and +5, good $50 and +4,
##                bad $20 and -2. His first request phrase in use.
##   DUEL         Takeda challenges him to prove it with his fists. A real boss
##                fight (the stats are in overworld_controller.gd); the blade
##                stays in the bag until the duel is won. On a win the battle
##                writes DUEL_WON_FLAG, and settle() finishes the mission: +3
##                goodwill and the outcome "duel". The duel is one-time: a
##                beaten Takeda never offers it again.
##
## The lines and the rules keep out of the UI: the town's controller asks for
## lines_for(), passes choices() with the talk, and calls choose_ending() when a
## choice comes back.
##
## THE JOKE: the "family blade" is a butter knife with TAKEDA written on the
## handle in marker. Takeda sees it, says what it is, and then believes it is a
## sacred family keepsake anyway. The .tres description says what the bag sees.

const PHRASES := preload("res://scripts/social/phrases.gd")
const SOCIAL := preload("res://scripts/social/social_check.gd")

const ITEM_ID: StringName = &"family_blade"
const NPC_NAME: String = "Takeda"
const ASKED_FLAG: String = "samurai_asked"
const DONE_FLAG: String = "samurai_done"
## Which ending the mission took: "play_along", "truth", "beg" or "duel".
const OUTCOME_FLAG: String = "samurai_outcome"
## Written by the battle on a won duel: the opponent data names this flag in its
## `win_flag`, so the battle does not need to know what a mission is.
const DUEL_WON_FLAG: String = "samurai_duel_won"

## The four endings, as the ids the choice buttons carry and the outcome flag
## stores.
const PLAY_ALONG: String = "play_along"
const TRUTH: String = "truth"
const BEG: String = "beg"
const DUEL: String = "duel"

## Money and goodwill, in cents, like every amount in the game.
const REWARD_CENTS: int = 4000
const GOODWILL: int = 5
const TRUTH_CENTS: int = 2000
const TRUTH_GOODWILL: int = 2
const DUEL_GOODWILL: int = 3
## Where the payment lands on the wallet statement.
const REWARD_REASON: StringName = &"samurai_quest"

enum State { NEW, ASKED, BLADE, DONE }

const NEW_LINES: Array = [
	{"side": "right", "text": "\"Hold, stranger. I am Takeda, last of a noble line.\""},
	{"side": "left", "text": "\"Nice vest.\""},
	{"side": "right", "text": "\"Thank you. It is older than this town. Like my family blade.\""},
	{"side": "right", "text": "\"Three days ago I lost it in the city, by the fountain. My ancestors weep.\""},
	{"side": "left", "text": "\"What does it look like?\""},
	{"side": "right", "text": "\"Long. Silver. Sharp with honor. You will know it at once.\""},
	{"side": "right", "text": "\"Bring it back, and I will reward you well.\""},
	{"side": "left", "text": "\"Fine. I'll look for it.\""},
]

const ASKED_LINES: Array = [
	{"side": "right", "text": "\"Have you found my family blade?\""},
	{"side": "left", "text": "\"Not yet.\""},
	{"side": "right", "text": "\"It sings when the wind blows. Or when the dishwasher runs.\""},
	{"side": "left", "text": "\"The dishwasher?\""},
	{"side": "right", "text": "\"A great steel beast of the ancients. Do not ask.\""},
]

## The hand-in, up to the question. The reward lines follow the choice.
const BLADE_LINES: Array = [
	{"side": "right", "text": "\"My blade! You found it! Three hundred years old, folded steel, a gift from my ancestors!\""},
	{"side": "left", "text": "\"It was in the butter dish by the fountain.\""},
	{"side": "right", "text": "\"Wait.\""},
	{"side": "right", "text": "\"This is a butter knife.\""},
	{"side": "left", "text": "\"It says TAKEDA on the handle. In marker.\""},
	{"side": "right", "text": "\"Yes. The ancient makers wrote with great care.\""},
	{"side": "left", "text": "\"That's a fucking Sharpie, man.\""},
	{"side": "right", "text": "\"A sacred Sharpie, passed down through generations of my family.\""},
	{"side": "left", "text": "\"It spreads margarine.\""},
	{"side": "right", "text": "\"It has spread the fortunes of my house for four hundred years!\""},
	{"side": "left", "text": "\"It costs $1.49 at the corner shop.\""},
	{"side": "right", "text": "\"You have returned my family's honor, Theodore. Now tell me how I should repay you.\""},
]

const PLAY_ALONG_LINES: Array = [
	{"side": "right", "text": "\"You have returned my family's honor. Take this $40. I insist.\""},
	{"side": "right", "text": "\"I will hang it above the toaster, where no thief will look.\""},
	{"side": "left", "text": "\"Please wash it.\""},
	{"side": "right", "text": "\"A true samurai never washes away history.\""},
	{"side": "system", "text": "SIDE MISSION COMPLETE  +$40.00"},
]

const TRUTH_LINES: Array = [
	{"side": "left", "text": "\"Takeda, it's a butter knife. You're not a samurai.\""},
	{"side": "right", "text": "\"...\""},
	{"side": "right", "text": "\"I know.\""},
	{"side": "left", "text": "\"Wait, what?\""},
	{"side": "right", "text": "\"I choose to be a samurai. It beats being a regional manager.\""},
	{"side": "right", "text": "\"Take $20 for your honesty. Do not tell the toaster.\""},
	{"side": "system", "text": "SIDE MISSION COMPLETE  +$20.00"},
]

const DUEL_INTRO_LINES: Array = [
	{"side": "left", "text": "\"Fuck it. Let's go.\""},
	{"side": "right", "text": "\"Then guard yourself, Theodore. I will not hold back.\""},
	{"side": "system", "text": "TAKEDA ACCEPTS THE DUEL"},
]

const DONE_LINES: Array = [
	{"side": "right", "text": "\"My family blade watches over the toaster now. My ancestors are pleased.\""},
	{"side": "left", "text": "\"Did you ever wash it?\""},
	{"side": "right", "text": "\"The butter adds character. A blade with history should taste of something.\""},
	{"side": "left", "text": "\"That is not a yes or no answer.\""},
	{"side": "right", "text": "\"Go in honor, Theodore.\""},
]

const TRUTH_DONE_LINES: Array = [
	{"side": "right", "text": "\"A samurai rises before the sun. Regional managers rise at ten and cry in the parking lot.\""},
	{"side": "left", "text": "\"You're still wearing the vest.\""},
	{"side": "right", "text": "\"The vest is who I am, Theodore.\""},
	{"side": "left", "text": "\"And the butter knife?\""},
	{"side": "right", "text": "\"A samurai never explains his cutlery.\""},
]

const DUEL_DONE_LINES: Array = [
	{"side": "right", "text": "\"You hit like a man with a $500 bill due. I respect that.\""},
	{"side": "left", "text": "\"You hit pretty hard for a guy with a butter knife.\""},
	{"side": "right", "text": "\"The blade stays above the toaster. If I cannot fight for it, I will spread butter angrily.\""},
	{"side": "left", "text": "\"Fair enough.\""},
	{"side": "right", "text": "\"Go in honor, Theodore.\""},
]

## Where Takeda's side mission points, for the world mission badges: the NPC
## when he has the mission to give or the blade to take back, the blade pickup
## while it is still out in the city, and nowhere once the mission is done.
const TARGET_NONE: StringName = &""
const TARGET_NPC: StringName = &"takeda"
const TARGET_BLADE: StringName = &"blade"

static func objective_target() -> StringName:
	match state():
		State.NEW, State.BLADE:
			return TARGET_NPC
		State.ASKED:
			return TARGET_BLADE
	return TARGET_NONE

## Where the mission stands right now: done first, then the blade in the bag,
## then whether he has asked. A copy is never stored, so a save, a dropped item
## or a fresh run all read the truth. A won duel counts as done even before
## settle() has handed the blade over.
static func state() -> int:
	if Game.get_flag(DONE_FLAG) or Game.get_flag(DUEL_WON_FLAG):
		return State.DONE
	if Inventory.count_item(ITEM_ID) > 0:
		return State.BLADE
	if Game.get_flag(ASKED_FLAG):
		return State.ASKED
	return State.NEW

## Which ending the mission took, or "" while it is not over. A won duel that
## settle() has not finished yet reads as "duel".
static func outcome() -> String:
	if Game.get_flag(DONE_FLAG):
		var saved: Variant = Game.get_flag(OUTCOME_FLAG)
		return String(saved) if saved is String else PLAY_ALONG
	if Game.get_flag(DUEL_WON_FLAG):
		return DUEL
	return ""

## The lines Takeda says in this state, as a fresh copy the dialogue box can
## hold without touching the table above. A DONE talk follows the ending.
static func lines_for(quest_state: int) -> Array:
	match quest_state:
		State.ASKED:
			return ASKED_LINES.duplicate(true)
		State.BLADE:
			return BLADE_LINES.duplicate(true)
		State.DONE:
			return done_lines()
		_:
			return NEW_LINES.duplicate(true)

## What Takeda says after the mission is over, by ending.
static func done_lines() -> Array:
	match outcome():
		TRUTH:
			return TRUTH_DONE_LINES.duplicate(true)
		DUEL:
			return DUEL_DONE_LINES.duplicate(true)
	return DONE_LINES.duplicate(true)

## The answers at the end of the BLADE talk. BEG FOR IT is only offered once
## Theodore has learned it at the Spam Academy: an option he cannot use is
## worse than no option.
static func choices() -> Array[Dictionary]:
	var out: Array[Dictionary] = [
		{"id": &"play_along", "label": "PLAY ALONG"},
		{"id": &"truth", "label": "TELL THE TRUTH"},
	]
	if PHRASES.is_learned(PHRASES.BEG):
		out.append({"id": &"beg", "label": "BEG FOR IT"})
	out.append({"id": &"duel", "label": "DUEL"})
	return out

## Run when the last line of a NEW or ASKED talk has been read. Returns what
## changed: "asked" or "" for nothing. BLADE and DONE end through the choices or
## settle(), never here, so a closed box cannot pay the reward by accident.
static func finish(quest_state: int) -> String:
	match quest_state:
		State.NEW:
			Game.set_flag(ASKED_FLAG, true)
			return "asked"
		_:
			return ""

## Take the ending picked in the BLADE talk. Returns what to show:
## {"outcome", "lines", "battle"} (plus "result" for BEG FOR IT), or {} when
## the mission is not in BLADE, the blade is missing, or the choice is not
## allowed (BEG FOR IT without the lesson). `forced_roll` is for the probe: 0
## rolls the die the way the game does. A duel returns battle = true and changes
## nothing yet: the caller queues the fight, and settle() finishes it on a win.
static func choose_ending(choice: String, forced_roll: int = 0) -> Dictionary:
	if state() != State.BLADE:
		return {}
	if choice == DUEL:
		# The blade stays in the bag: a lost duel leaves the mission open.
		return {"outcome": DUEL, "lines": DUEL_INTRO_LINES.duplicate(true), "battle": true}
	if not [PLAY_ALONG, TRUTH, BEG].has(choice):
		return {}
	if choice == BEG and not PHRASES.is_learned(PHRASES.BEG):
		return {}
	if not _complete(choice):
		return {}
	var cents: int = TRUTH_CENTS
	var goodwill: int = TRUTH_GOODWILL
	var lines: Array = TRUTH_LINES.duplicate(true)
	if choice == PLAY_ALONG:
		cents = REWARD_CENTS
		goodwill = GOODWILL
		lines = PLAY_ALONG_LINES.duplicate(true)
	var result: int = -1
	if choice == BEG:
		result = beg_result(forced_roll)
		var reward: Dictionary = beg_reward(result)
		cents = int(reward["cents"])
		goodwill = int(reward["goodwill"])
		lines = beg_lines(result)
	Wallet.add(cents, REWARD_REASON)
	Relations.adjust(NPC_NAME, goodwill)
	var ending := {"outcome": choice, "lines": lines, "battle": false}
	if result >= 0:
		ending["result"] = result
	return ending

## The social roll behind BEG FOR IT: the same d20, level, Charisma and goodwill
## the standoff phrases use, against the phrase's own DC. `forced_roll` > 0
## replaces the die for the probe.
static func beg_result(forced_roll: int = 0) -> int:
	var phrase: Dictionary = PHRASES.by_id(PHRASES.BEG)
	var roll: int = forced_roll if forced_roll > 0 else randi_range(1, SOCIAL.DIE)
	var level: int = int(Game.player_stats.get("level", 1))
	var charisma: int = int(Stats.attribute(&"charisma"))
	return SOCIAL.judge(roll, int(phrase["dc"]), level, charisma, Relations.roll_bonus(NPC_NAME))

## What each BEG FOR IT band pays, in cents, and what it does to goodwill.
static func beg_reward(result: int) -> Dictionary:
	match result:
		SOCIAL.Result.GREAT:
			return {"cents": 8000, "goodwill": 5}
		SOCIAL.Result.GOOD:
			return {"cents": 5000, "goodwill": 4}
	return {"cents": 2000, "goodwill": -2}

## The lines of a BEG FOR IT ending: his plea, Takeda's reply, one more line in
## character, then the payment. `result` is SOCIAL.Result.
static func beg_lines(result: int) -> Array:
	var phrase: Dictionary = PHRASES.by_id(PHRASES.BEG)
	var reply: String = String(phrase["reply_bad"])
	var extra: String = "\"A samurai does not haggle with a beggar.\""
	match result:
		SOCIAL.Result.GREAT:
			reply = String(phrase["reply_great"])
			extra = "\"A samurai rewards a broken man. It is in the handbook.\""
		SOCIAL.Result.GOOD:
			reply = String(phrase["reply_good"])
			extra = "\"Stand up. People are watching.\""
	return [
		{"side": "left", "text": String(phrase["line"])},
		{"side": "right", "text": reply},
		{"side": "right", "text": extra},
		{"side": "system", "text": "SIDE MISSION COMPLETE  +%s" % Wallet.format(int(beg_reward(result)["cents"]), true)},
	]

## Hand the blade over and close the mission with this ending. False when the
## blade is not in the bag, so a reward can never be paid twice.
static func _complete(ending: String) -> bool:
	if Inventory.remove_item(ITEM_ID, 1) <= 0:
		return false
	_close_mission(ending)
	return true

## Write the mission closed. The hand-in counts as the ask as well: a hero who
## found the blade before the first talk has still heard the story by now.
static func _close_mission(ending: String) -> void:
	Game.set_flag(ASKED_FLAG, true)
	Game.set_flag(OUTCOME_FLAG, ending)
	Game.set_flag(DONE_FLAG, true)

## Finish a duel the hero won. The battle wrote DUEL_WON_FLAG through the
## opponent's `win_flag`; this takes the blade, closes the mission with the
## "duel" ending and gives Takeda's respect once. Called when the town loads
## after the fight. A closed mission is final: a beaten Takeda never offers the
## duel again. A second call changes nothing.
static func settle() -> bool:
	if not Game.get_flag(DUEL_WON_FLAG) or Game.get_flag(DONE_FLAG):
		return false
	Inventory.remove_item(ITEM_ID, 1)
	_close_mission(DUEL)
	Relations.adjust(NPC_NAME, DUEL_GOODWILL)
	return true
