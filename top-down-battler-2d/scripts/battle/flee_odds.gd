extends RefCounted

## Can he get away? One number, asked in two places: the battle rolls against it
## when RUN is pressed, and the RUN row prints it when it takes the focus, so the
## line can never promise odds the roll does not use.
##
## LEVEL AND SPEED ARE ITS ONLY INPUTS. Every level he has over the enemy adds
## PER_LEVEL, every level under takes it away, and Speed above the starting sheet
## adds PER_SPEED a point: a fast hero slips out of fights a slow one must stand
## in. A level 1 hero against a level 1 enemy has BASE_CHANCE, and the same hero
## against a level 5 enemy has 11% — the fight he should not have walked into.
##
## THE FLOOR AND THE CEILING KEEP THE BUTTON HONEST. 5% means no fight is ever a
## locked door, and 90% means a strong hero can still be caught. An opponent can
## also refuse all escapes with `no_flee` in his own data; the battle holds that
## rule and never asks this file.
##
## NOTHING HERE ROLLS OR TABLES: chance() is pure arithmetic on three numbers, so
## a test asks it directly and gets the same answer twice.

## What an even fight gives: a try is worth a turn, not a certainty.
const BASE_CHANCE: float = 0.35
## One level of difference, either way. Escaping a stronger fighter is harder
## than walking away from a weaker one, by the same amount.
const PER_LEVEL: float = 0.06
## A point of Speed over the starting sheet. Seven points at most is 28%.
const PER_SPEED: float = 0.04
## Where the sheet starts, so a point spent is the first that counts.
const START_SPEED: int = 3
const MIN_CHANCE: float = 0.05
const MAX_CHANCE: float = 0.90

## The chance this fight allows, as a fraction: 0.0 to 1.0.
static func chance(hero_level: int, enemy_level: int, speed: int) -> float:
	var levels: float = float(hero_level - enemy_level) * PER_LEVEL
	var speed_bonus: float = float(maxi(speed - START_SPEED, 0)) * PER_SPEED
	return clampf(BASE_CHANCE + levels + speed_bonus, MIN_CHANCE, MAX_CHANCE)

## The line for a chance the battle has already worked out: "RUN - 35% TO GET
## AWAY". The number on screen is the number the roll compares against.
static func label(chance_value: float) -> String:
	return "RUN - %d%% TO GET AWAY" % int(round(chance_value * 100.0))
