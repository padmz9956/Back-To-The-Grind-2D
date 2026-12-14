extends RefCounted

## The dice roll behind a phrase, in the shape of a tabletop check: a d20 plus
## what Theodore brings — his level and his Charisma — against the phrase's
## difficulty. How far over the difficulty the total lands decides how well the
## phrase goes.
##
## WHY THIS IS NOT IN THE MENU: the roll is the whole rule, and a rule that lives
## in a screen cannot be tested without one. The enemy menu rolls the die and
## hands the number in; this file only judges it, so a probe can ask for every
## face of the die and get the same answers the game gets.
##
## A LOW-LEVEL HERO CAN STILL FAIL A PHRASE: at level 1 with starting Charisma
## the modifier is 0, so the hard phrase needs a 14 or better on the die. That is
## the "taken the wrong way" case the design asks for.

enum Result { GREAT, GOOD, BAD }

const DIE: int = 20
## What a level and a point of Charisma add to the roll. A level is worth more
## than a point: the town's enemies are levelled, so a hero who has fought
## through a few of them should talk his way out more often.
const PER_LEVEL: int = 2
const PER_CHARISMA: int = 3
## A margin of this much over the difficulty is a great result.
const GREAT_MARGIN: int = 5
## The neutral sheet: Stats.START, the value every attribute begins at.
const START_ATTRIBUTE: int = 3

## Everything the hero brings to the roll: level, Charisma, and the goodwill of
## the person he is talking to (Relations.roll_bonus).
static func modifier(level: int, charisma: int, bonus: int = 0) -> int:
	return maxi(level - 1, 0) * PER_LEVEL + (charisma - START_ATTRIBUTE) * PER_CHARISMA + bonus

## Judge one face of the die. `roll` is 1 to DIE; the caller rolls it, so a test
## can ask for any outcome. The answer is the band the total lands in.
static func judge(roll: int, dc: int, level: int, charisma: int, bonus: int = 0) -> int:
	var margin: int = roll + modifier(level, charisma, bonus) - dc
	if margin >= GREAT_MARGIN:
		return Result.GREAT
	if margin >= 0:
		return Result.GOOD
	return Result.BAD

## The chance of any success, counted over every face of the die rather than
## sampled, so a screen or a probe can show the real odds.
static func chance(dc: int, level: int, charisma: int, bonus: int = 0) -> float:
	var good: int = 0
	for face in range(1, DIE + 1):
		if judge(face, dc, level, charisma, bonus) != Result.BAD:
			good += 1
	return float(good) / float(DIE)
