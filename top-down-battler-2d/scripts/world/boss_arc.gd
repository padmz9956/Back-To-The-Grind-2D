extends RefCounted

## THE COMPANY BOSS ARC — the office thefts and the frame-up.
##
## TRIGGER: after the player's first Friday payday, which falls at FRIDAY 17:00
## on the run's first work week (the clock starts on Sunday afternoon), a letter
## from the boss appears in the phone's MAIL and the computer's MAIL. The letter
## is before the weekend and stays until it is opened.
##
## OPENING THE LETTER starts the arc. The Boss says office supplies and the
## petty-cash box are gone from the supply room and puts Desk 4 on the list.
## Theodore must prove he is not a thief by finishing three lead-up steps in
## order:
##
##   1. REPLY ALL  (boss_step_replyall)  the company theft thread on the desk
##      computer. Right replies clear the thread; wrong replies add HR or
##      Security to CC and eat time.
##   2. THE SHREDDER (boss_step_shredder) sort the pending forms in the office.
##      The last form is the reveal: a STOCK REMOVAL form signed by The Auditor
##      and The Boss, with Desk 4 named as the responsible party.
##   3. THE AUDITOR (boss_step_auditor) the mini boss in the city street, on
##      the pavement outside the office. His talk admits the two of them took
##      the stock and used Theodore as the pawn. His stats live in
##      city1_controller.gd; his win writes the step flag through `win_flag`.
##
## With the Auditor beaten, the Boss waits at the plaza for the boss fight.
## Winning writes FIGHT_WON_FLAG through the opponent's `win_flag`, and
## settle() closes the arc when the town loads again. settle() also pays the
## arc's reward once: XP, the PER MY LAST EMAIL phrase, and the SIGNED STOCK
## FORM item (an ongoing attack bonus while it stays in the bag). Talking to the
## Boss after that shows the short follow-up scene and never queues a fight.
##
## The stamp desk stays normal work: a paid shift is not a lead-up step.
##
## FIVE STATES, read from Game.flags (which the save already carries):
##   NEW      before the first Friday payday: no letter yet
##   MAIL     the letter is in both mail apps, not opened yet
##   MISSION  the arc is on: lead-up steps are still open
##   READY    all lead-up steps are done: the boss waits at the plaza
##   DONE     the boss fight is won: the follow-up scene only
##
## The lines keep to the CEO's ruling: the boss uses at most two Tier 3 words
## per scene, counted by the probe. Takeda stays a side mission of his own.

const PHRASES := preload("res://scripts/social/phrases.gd")

const NPC_NAME: String = "The Boss"
const AUDITOR_NAME: String = "The Auditor"
const EMAIL_FLAG: String = "boss_email_opened"
## One flag per lead-up step, in order.
const STEP_FLAGS: Array[String] = ["boss_step_replyall", "boss_step_shredder", "boss_step_auditor"]
## Index of each step in STEP_FLAGS, named so no caller has to count.
const STEP_REPLY_ALL: int = 0
const STEP_SHREDDER: int = 1
const STEP_AUDITOR: int = 2

## Where the open objective waits, for the world mission badges. NONE means
## there is nowhere to point yet: before the letter is opened or once the arc
## is done.
const TARGET_NONE: StringName = &""
const TARGET_COMPUTER: StringName = &"computer"
const TARGET_SHREDDER: StringName = &"shredder"
const TARGET_AUDITOR: StringName = &"auditor"
const TARGET_BOSS: StringName = &"boss"
const DONE_FLAG: String = "boss_arc_done"
## Written by the battle on a won fight through the opponent's `win_flag`, so
## the battle does not need to know what an arc is.
const FIGHT_WON_FLAG: String = "boss_fight_won"
## The arc has one ending: Theodore wins.
const WIN_OUTCOME: String = "won"
## The hour the first Friday payday lands.
const PAYDAY_HOUR: int = 17

## The arc's one-time reward, paid when settle() closes a won fight: XP through
## Game (the Intelligence bonus applies there), one new social phrase, and one
## item that keeps its effect for as long as it stays in the bag.
const REWARD_XP: int = 150
const REWARD_PHRASE: StringName = &"last_email"
const REWARD_ITEM: StringName = &"stock_removal_form"

enum State { NEW, MAIL, MISSION, READY, DONE }

## The boss's talk when he waits at the plaza, before the fight. Two Tier 3
## words: "fucking" and "bullshit". No hate slurs, no explicit content.
const INTRO_LINES: Array = [
	{"side": "right", "text": "\"Theodore. You were supposed to sort the forms, not read them.\""},
	{"side": "left", "text": "\"Funny. I found the one you and the Auditor signed.\""},
	{"side": "right", "text": "\"That form is internal property. Give it here.\""},
	{"side": "left", "text": "\"You took from your own office and put my name on it. I'm not your fucking pawn.\""},
	{"side": "right", "text": "\"Careful. That is the bullshit I warned you about.\""},
	{"side": "right", "text": "\"Per My Last Email, Inc. is letting you go. On a Friday. Like family.\""},
	{"side": "left", "text": "\"You want to do this here? Fine. Let's go.\""},
	{"side": "system", "text": "THE BOSS ACCEPTS THE PERFORMANCE REVIEW"},
]

## The Auditor's talk in the city, before the mini boss fight. He admits the
## theft was a two-man job and that Desk 4 was chosen to take the loss.
const AUDITOR_LINES: Array = [
	{"side": "right", "text": "\"The form is company property, Theodore. The Boss would like it back.\""},
	{"side": "left", "text": "\"You signed it. Both of you did.\""},
	{"side": "right", "text": "\"Desk 4 was always going to take the loss. You were the cheapest name on the list.\""},
	{"side": "right", "text": "\"Hand it over, or the audit gets loud.\""},
	{"side": "system", "text": "THE AUDITOR WANTS THE FORM BACK"},
]

## The short follow-up scene after the boss is beaten, per the CEO's ending
## ruling: the Boss and the Auditor are fired, new faces are yet to be seen, and
## Theodore clears his name. No Tier 3 words.
const FOLLOWUP_LINES: Array = [
	{"side": "right", "text": "\"You broke my tie and my quarterly forecast. In that order.\""},
	{"side": "left", "text": "\"You and the Auditor took from the office. The form says so.\""},
	{"side": "right", "text": "\"The missing stock is a clerical error now. HR agrees.\""},
	{"side": "left", "text": "\"So my name is clear?\""},
	{"side": "right", "text": "\"Clean. The Auditor and I are done. Security has our keys. New faces are yet to be seen.\""},
	{"side": "left", "text": "\"What about the bill?\""},
	{"side": "right", "text": "\"That is Sunday's problem. It is always Sunday's problem.\""},
]

## The clock minute of the first Friday payday, from the clock's own start:
## the first Friday on or after the day the run starts, at PAYDAY_HOUR.
static func first_payday_minute() -> int:
	var days_ahead: int = posmod(
			int(GameClock.Weekday.FRIDAY) - int(GameClock.start_weekday), 7)
	var friday_day: int = int(GameClock.start_day) + days_ahead
	return (friday_day - 1) * GameClock.MINUTES_PER_DAY + PAYDAY_HOUR * GameClock.MINUTES_PER_HOUR

## True once the first Friday payday has passed: the boss's letter is out.
static func email_ready() -> bool:
	return int(GameClock.total_minutes()) >= first_payday_minute()

## Where the arc stands right now. A won fight reads as DONE even before
## settle() has closed the arc.
static func state() -> int:
	if Game.get_flag(DONE_FLAG) or Game.get_flag(FIGHT_WON_FLAG):
		return State.DONE
	if not Game.get_flag(EMAIL_FLAG):
		return State.MAIL if email_ready() else State.NEW
	if steps_done() >= STEP_FLAGS.size():
		return State.READY
	return State.MISSION

## The arc's outcome, or "" while it is not over. A won fight that settle()
## has not finished yet reads as "won".
static func outcome() -> String:
	if Game.get_flag(DONE_FLAG) or Game.get_flag(FIGHT_WON_FLAG):
		return WIN_OUTCOME
	return ""

## How many lead-up steps are done.
static func steps_done() -> int:
	var count: int = 0
	for flag in STEP_FLAGS:
		if Game.get_flag(flag):
			count += 1
	return count

## The index of the first open lead-up step, in order, or -1 when the arc is not
## in MISSION or every step is done.
static func current_step() -> int:
	if state() != State.MISSION:
		return -1
	for index in STEP_FLAGS.size():
		if not Game.get_flag(STEP_FLAGS[index]):
			return index
	return -1

## Open the boss letter and start the arc. False before the payday, or when the
## letter was already opened.
static func open_email() -> bool:
	if Game.get_flag(EMAIL_FLAG) or not email_ready():
		return false
	Game.set_flag(EMAIL_FLAG, true)
	return true

## Complete one lead-up step by index. Only the step that is open right now can
## be completed, so a report from the wrong place never skips the order.
static func _complete_step(index: int) -> bool:
	if current_step() != index:
		return false
	Game.set_flag(STEP_FLAGS[index], true)
	return true

## REPLY ALL is cleared on the desk computer.
static func note_reply_all() -> bool:
	return _complete_step(STEP_REPLY_ALL)

## THE SHREDDER is done in the office: the forms are sorted and the stock
## removal form is in Theodore's hands.
static func note_shredder() -> bool:
	return _complete_step(STEP_SHREDDER)

## True while the Auditor is the open step: he waits in the city.
static func auditor_open() -> bool:
	return current_step() == STEP_AUDITOR

## The one place or person the open mission points at. The world badges read
## this, so they cannot drift from the step order.
static func objective_target() -> StringName:
	match state():
		State.MISSION:
			match current_step():
				STEP_REPLY_ALL:
					return TARGET_COMPUTER
				STEP_SHREDDER:
					return TARGET_SHREDDER
				STEP_AUDITOR:
					return TARGET_AUDITOR
		State.READY:
			return TARGET_BOSS
	return TARGET_NONE

## The boss's lines at the plaza before the fight, as a fresh copy.
static func intro_lines() -> Array:
	return INTRO_LINES.duplicate(true)

## The Auditor's lines in the city before the mini boss fight.
static func auditor_lines() -> Array:
	return AUDITOR_LINES.duplicate(true)

## The follow-up scene after the boss is beaten. The last two system lines name
## the reward with the real XP number, so the words cannot drift from what
## settle() pays. Each line fits the two rows the dialogue box can show.
static func followup_lines() -> Array:
	var lines: Array = FOLLOWUP_LINES.duplicate(true)
	lines.append({
		"side": "system",
		"text": "PERFORMANCE REVIEW COMPLETE . BACK TO DESK 4 ON MONDAY . +%d XP" % REWARD_XP,
	})
	lines.append({
		"side": "system",
		"text": "NEW PHRASE: PER MY LAST EMAIL . ITEM: SIGNED STOCK FORM",
	})
	return lines

## Finish a won boss fight. The battle wrote FIGHT_WON_FLAG through the
## opponent's `win_flag`; this closes the arc once and pays the reward once.
## Called when the town loads after the fight. A closed arc is final: the boss
## never fights again.
static func settle() -> bool:
	if not Game.get_flag(FIGHT_WON_FLAG) or Game.get_flag(DONE_FLAG):
		return false
	Game.set_flag(DONE_FLAG, true)
	_grant_rewards()
	return true

## Pay the arc's reward, once, as part of settle(). XP goes through Game so the
## Intelligence bonus and level-up rules apply; the phrase joins the known list
## through PHRASES.learn; the signed form goes into the bag, where its ongoing
## attack bonus is read while it stays there. A full bag gets one tidy-up try.
static func _grant_rewards() -> void:
	Game.gain_exp(REWARD_XP)
	PHRASES.learn(REWARD_PHRASE)
	var item = ItemDB.item(REWARD_ITEM)
	if item == null:
		return
	if Inventory.add_item(item, 1) > 0 and Inventory.tidy():
		Inventory.add_item(item, 1)
