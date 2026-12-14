extends RefCounted

## The office's stamping job: one shift is three sheets, and where the stamp
## lands on the bar decides what each sheet is worth.
##
## WHY A SCRIPT WITH NO SCREEN: the band, the judge and the pay are counted here,
## the way scripts/economy/slot_machine.gd owns the reels and the paytable, so a
## probe can play a shift and check the money with no window open.
##
## One shift: three sheets of twenty game minutes, so an hour of the clock
## passes. Every sheet spends its minutes whether the stamp lands or not, so a
## bad shift still costs the time; the money and the XP are paid only for the
## sheets that were stamped.
const SHEETS: int = 3
const MINUTES_PER_SHIFT: int = 60

## Money and XP a sheet pays when the stamp lands in the band at all, and the
## extra for the smaller band in its middle. Three clean stamps pay $75, which
## puts a week's $500 bill about seven shifts away.
const PAY_PER_SHEET_CENTS: int = 1800
const XP_PER_SHEET: int = 10
const PERFECT_PAY_CENTS: int = 700
const PERFECT_XP: int = 6

## OFFICE HOURS: the desk takes a shift from 9 AM, Monday to Friday, and shuts
## at 5 PM. A shift is an hour, so the last one that finishes by closing starts
## at 4 PM: the desk stops taking shifts in time instead of running one past
## the shut sign.
const OPEN_HOUR: int = 9
const CLOSE_HOUR: int = 17

## The last minute a shift can start, closing time less the shift. With an hour
## a shift, that is 4 PM.
const LAST_START_HOUR: int = CLOSE_HOUR - MINUTES_PER_SHIFT / 60

## Monday to Friday, in GameClock.Weekday numbers (Monday is 0, Sunday is 6). A
## list rather than a range, so a desk that opens on a Saturday is one entry.
const OPEN_DAYS: Array[int] = [0, 1, 2, 3, 4]

## The band the stamp must land in, and the bullseye inside it, as a fraction of
## the bar's length.
const BAND: float = 0.22
const BULLSEYE: float = 0.07

## How far from the edge of the bar the band may be put, in fractions, so the
## whole band is always visible and a sheet can always be stamped.
const EDGE_MARGIN: float = 0.04

## One sheet's result.
enum Result { MISS, GOOD, PERFECT }

var _band_centre: float = 0.5
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	_rng.randomize()

## Put the band somewhere new for the next sheet, and return where it went: the
## screen shows it and judges against it, so both read the same number.
func roll_band() -> float:
	var half: float = BAND * 0.5 + EDGE_MARGIN
	_band_centre = _rng.randf_range(half, 1.0 - half)
	return _band_centre

func band_centre() -> float:
	return _band_centre

## True when a shift can start now: an office day, at or after opening, and
## early enough that the shift finishes before the desk shuts. The clock is the
## one thing that decides, so the desk, the phone and a test ask one question.
static func is_open(hour: int, minute: int, weekday: int) -> bool:
	var now: int = hour * 60 + minute
	return weekday in OPEN_DAYS and now >= OPEN_HOUR * 60 and now <= LAST_START_HOUR * 60

## "9 AM", "5 PM": hours are kept as 24-hour numbers and printed as a clock.
static func hour_text(hour: int) -> String:
	var shown: int = hour % 12
	return "%d %s" % [12 if shown == 0 else shown, "AM" if hour < 12 else "PM"]

## "9 AM to 5 PM", for the sign on the desk and every page that prints it.
static func hours_text() -> String:
	return "%s to %s" % [hour_text(OPEN_HOUR), hour_text(CLOSE_HOUR)]

## "4 PM": the last time a shift can start and still finish by closing.
static func last_start_text() -> String:
	return hour_text(LAST_START_HOUR)

## What a stamp pressed at `fraction` along the bar is worth. The marker's own
## position and this compare in the same fraction, so the picture and the pay
## cannot disagree.
func judge(fraction: float) -> int:
	var from_centre: float = absf(fraction - _band_centre)
	if from_centre <= BULLSEYE * 0.5:
		return Result.PERFECT
	if from_centre <= BAND * 0.5:
		return Result.GOOD
	return Result.MISS

## The cents a shift's sheets pay: the wage for each landed stamp, plus the
## bullseye bonus. A miss pays nothing.
static func pay_for(results: Array[int]) -> int:
	var cents: int = 0
	for result in results:
		if result == Result.GOOD:
			cents += PAY_PER_SHEET_CENTS
		elif result == Result.PERFECT:
			cents += PAY_PER_SHEET_CENTS + PERFECT_PAY_CENTS
	return cents

## The XP a shift's sheets are worth, before the sheet's Intelligence bonus:
## Game.gain_exp applies that, so this stays the base number.
static func xp_for(results: Array[int]) -> int:
	var xp: int = 0
	for result in results:
		if result == Result.GOOD:
			xp += XP_PER_SHEET
		elif result == Result.PERFECT:
			xp += XP_PER_SHEET + PERFECT_XP
	return xp
