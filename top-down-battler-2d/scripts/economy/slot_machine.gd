extends RefCounted

## The 777's slot machine: three reels of 24 stops, one payline, and what it pays.
##
## WHY THE ODDS ARE THE STRIPS: a symbol painted on a strip twice comes up twice
## in 24 stops, so the strips are the odds. A roll per symbol would hide the
## return inside magic numbers; here it can be counted, and tools/slot_odds.py
## and tools/probe_slots.gd both count it: 91.87 cents back per dollar bet, and
## the jackpot once in 24 x 24 x 24 = 13,824 spins.
##
## 24 stops a reel is what the real three-reel machines ran. The stops are laid
## out round robin, so neighbours on a strip are never the same symbol and a
## turning reel reads as a band of symbols rather than a block of one.

const SEVEN: int = 0
const DIAMOND: int = 1
const BELL: int = 2
const BAR: int = 3
const CHERRY: int = 4
const COIN: int = 5

## One strip per reel. The two reels behind the first hold one bell or bar
## fewer, the way the real strips were cut to keep the top symbols rare.
const REELS := [
	[SEVEN, DIAMOND, BELL, BAR, CHERRY, COIN, DIAMOND, BELL, BAR, CHERRY, COIN,
		BELL, BAR, CHERRY, COIN, BAR, CHERRY, COIN, BAR, CHERRY, COIN, CHERRY,
		COIN, COIN],
	[SEVEN, DIAMOND, BELL, BAR, CHERRY, COIN, DIAMOND, BELL, BAR, CHERRY, COIN,
		BAR, CHERRY, COIN, BAR, CHERRY, COIN, BAR, CHERRY, COIN, CHERRY, COIN,
		COIN, COIN],
	[SEVEN, DIAMOND, BELL, BAR, CHERRY, COIN, DIAMOND, BELL, BAR, CHERRY, COIN,
		BELL, BAR, CHERRY, COIN, BAR, CHERRY, COIN, CHERRY, COIN, CHERRY, COIN,
		CHERRY, COIN],
]

## Multiples of the bet for three of a kind, by symbol id. The rare symbols pay
## more and land less often, which is what keeps the whole paytable near 92 %.
const THREE_OF_A_KIND := [400, 150, 60, 24, 8, 3]
## Two cherries on the first two reels, and a cherry on the first reel alone.
## Both are the old machine's way of paying often enough to keep a player going.
const TWO_CHERRIES: int = 3
const ONE_CHERRY: int = 1

## The strips, for a screen that draws them and for a test that counts them.
func reels() -> Array:
	return REELS

## Three stops, one per reel. Every stop on a strip is equally likely, so this is
## the whole machine: no weighting is applied after it.
func spin(rng: RandomNumberGenerator) -> Array[int]:
	var stops: Array[int] = []
	for reel in REELS:
		stops.append(rng.randi_range(0, reel.size() - 1))
	return stops

## The symbol standing on `stop` of `reel`. Wrapped, so a caller may pass a stop
## one past the end without checking the strip's length.
func symbol_at(reel: int, stop: int) -> int:
	var strip: Array = REELS[reel]
	return int(strip[posmod(stop, strip.size())])

## The symbols standing on three stops. Plain Arrays, not typed ones: a screen
## calls this through a script it holds as a value, and GDScript refuses a typed
## parameter on a call made that way.
func symbols(stops: Array) -> Array:
	var out: Array = []
	for index in stops.size():
		out.append(symbol_at(index, int(stops[index])))
	return out

## What the line pays, as a multiple of the bet: 0 when it pays nothing.
func payout(symbols_on_line: Array) -> int:
	var a: int = symbols_on_line[0]
	var b: int = symbols_on_line[1]
	var c: int = symbols_on_line[2]
	if a == b and b == c:
		return int(THREE_OF_A_KIND[a])
	if a == CHERRY and b == CHERRY:
		return TWO_CHERRIES
	if a == CHERRY:
		return ONE_CHERRY
	return 0
