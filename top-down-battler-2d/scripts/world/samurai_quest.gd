extends RefCounted

## TAKEDA'S SIDE MISSION: find his family blade by the city fountain and bring it
## back to him in the town.
##
## FOUR STATES, read from the world instead of stored twice:
##   NEW     he has not asked yet and the blade is not in the bag
##   ASKED   he has asked, and the blade is still out in the city
##   BLADE   the hero is carrying the blade, whether or not he has asked yet
##   DONE    the blade is handed over and the $40 is paid
##
## The state lives in Game.flags, which the save already carries, so the mission
## needs no save block of its own. The blade is a key item (item_data.gd), so it
## cannot be sold or dropped and stays in the bag until Takeda takes it.
##
## The lines and the rules keep out of the UI: the town's controller asks for
## lines_for() and calls finish() when the last line has been read, so the ask
## or the hand-in happens once the player has seen the scene that earns it.
##
## THE JOKE: the "family blade" is a butter knife with TAKEDA written on the
## handle in marker. Takeda sees it, says what it is, and then believes it is a
## sacred family keepsake anyway. The .tres description says what the bag sees.

const ITEM_ID: StringName = &"family_blade"
const NPC_NAME: String = "Takeda"
const ASKED_FLAG: String = "samurai_asked"
const DONE_FLAG: String = "samurai_done"
## $40.00, in cents, like every amount in the game.
const REWARD_CENTS: int = 4000
const GOODWILL: int = 5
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
	{"side": "left", "text": "\"I will look for it.\""},
]

const ASKED_LINES: Array = [
	{"side": "right", "text": "\"Have you found my family blade?\""},
	{"side": "left", "text": "\"Not yet.\""},
	{"side": "right", "text": "\"It sings when the wind blows. Or when the dishwasher runs.\""},
	{"side": "left", "text": "\"The dishwasher?\""},
	{"side": "right", "text": "\"A great steel beast of the ancients. Do not ask.\""},
]

const BLADE_LINES: Array = [
	{"side": "right", "text": "\"My blade! You found it! Three hundred years old, folded steel, a gift from my ancestors!\""},
	{"side": "left", "text": "\"It was in the butter dish by the fountain.\""},
	{"side": "right", "text": "\"Wait.\""},
	{"side": "right", "text": "\"This is a butter knife.\""},
	{"side": "left", "text": "\"It says TAKEDA on the handle. In marker.\""},
	{"side": "right", "text": "\"Yes. The ancient makers wrote with great care.\""},
	{"side": "left", "text": "\"That is a Sharpie.\""},
	{"side": "right", "text": "\"A sacred Sharpie, passed down through generations of my family.\""},
	{"side": "left", "text": "\"It spreads margarine.\""},
	{"side": "right", "text": "\"It has spread the fortunes of my house for four hundred years!\""},
	{"side": "left", "text": "\"It costs $1.49 at the corner shop.\""},
	{"side": "right", "text": "\"You have returned my family's honor, Theodore. Take this $40. I insist.\""},
	{"side": "right", "text": "\"I will hang it above the toaster, where no thief will look.\""},
	{"side": "left", "text": "\"Please wash it.\""},
	{"side": "right", "text": "\"A true samurai never washes away history.\""},
	{"side": "system", "text": "SIDE MISSION COMPLETE  +$40.00"},
]

const DONE_LINES: Array = [
	{"side": "right", "text": "\"My family blade watches over the toaster now. My ancestors are pleased.\""},
	{"side": "left", "text": "\"Did you ever wash it?\""},
	{"side": "right", "text": "\"The butter adds character. A blade with history should taste of something.\""},
	{"side": "left", "text": "\"That is not a yes or no answer.\""},
	{"side": "right", "text": "\"Go in honor, Theodore.\""},
]

## Where the mission stands right now: done first, then the blade in the bag,
## then whether he has asked. A copy is never stored, so a save, a dropped item
## or a fresh run all read the truth.
static func state() -> int:
	if Game.get_flag(DONE_FLAG):
		return State.DONE
	if Inventory.count_item(ITEM_ID) > 0:
		return State.BLADE
	if Game.get_flag(ASKED_FLAG):
		return State.ASKED
	return State.NEW

## The lines Takeda says in this state, as a fresh copy the dialogue box can
## hold without touching the table above.
static func lines_for(quest_state: int) -> Array:
	match quest_state:
		State.ASKED:
			return ASKED_LINES.duplicate(true)
		State.BLADE:
			return BLADE_LINES.duplicate(true)
		State.DONE:
			return DONE_LINES.duplicate(true)
		_:
			return NEW_LINES.duplicate(true)

## Run when the last line of Takeda's talk has been read. Returns what changed:
## "asked", "done", or "" for nothing. A reminder and a thank-you change nothing,
## and the blade is taken before the reward is paid, so the $40 is paid once and
## only for the blade.
static func finish(quest_state: int) -> String:
	match quest_state:
		State.NEW:
			Game.set_flag(ASKED_FLAG, true)
			return "asked"
		State.BLADE:
			if Inventory.remove_item(ITEM_ID, 1) <= 0:
				return ""
			# The hand-in counts as the ask as well: a hero who found the blade
			# before the first talk has still heard the story by now.
			Game.set_flag(ASKED_FLAG, true)
			Game.set_flag(DONE_FLAG, true)
			Wallet.add(REWARD_CENTS, REWARD_REASON)
			Relations.adjust(NPC_NAME, GOODWILL)
			return "done"
		_:
			return ""
