extends RefCounted

## The battle's move table and the damage formula that uses it.
##
## ONE PLACE FOR A MOVE: a move is a name in this table with its power, its
## accuracy and the hero's level that teaches it. A name the table does not hold
## lands for DEFAULT_POWER and DEFAULT_ACCURACY, which is what the old chain of
## `if` in the controller did, so an opponent's unknown move still works.
##
## ONE PLACE FOR THE BASE HIT: base_damage() is the whole Pokemon-style formula —
## the attacker's level, the move's power and an attack/defense ratio, with the
## old 85-100% variance. It takes numbers only, never a fighter, so it has no
## idea who is the hero. The sheet's rules (Strength, Luck, Speed, Endurance)
## stay in battle_controller.calculate_damage, because they need to know which
## side is the player.
##
## POWER AGAINST CHANCE is the choice: a harder move hits harder and misses more
## often, so the biggest number is not always the right press. The hit chance is
## the move's own and does not grow with the level; a level grows the damage.
##
## Static on purpose: the controller preloads this script and calls it without
## making an instance, so there is nothing to keep alive between fights.

## Divides the whole formula. Larger = longer fights.
## At starting stats a hit lands for ~15-22 of 120 HP, so a fight runs
## about five turns instead of ending on the first one.
const DAMAGE_SCALE: float = 8.0

## The power of a move the table does not hold. Kept at the old default so a
## fighter with a typo in his moves list fights exactly as he did before.
const DEFAULT_POWER: int = 30
## The hit chance of a move the table does not hold: the old game never missed.
const DEFAULT_ACCURACY: float = 0.95

## Every move in the game, by the name in a fighter's `moves` array. Keys are
## Strings because that is what the fighters carry.
##
## `learn_level` is the hero's level at which the move joins his learned pool;
## the two enemies carry their own two moves and ignore it. The order here is the
## order the MOVES screen lists them in.
const MOVES: Dictionary = {
	"Punch": {"power": 30, "accuracy": 0.95, "learn_level": 1},
	"Kick": {"power": 40, "accuracy": 0.85, "learn_level": 1},
	"Elbow Strike": {"power": 46, "accuracy": 0.80, "learn_level": 3},
	"Headbutt": {"power": 55, "accuracy": 0.72, "learn_level": 5},
	"Haymaker": {"power": 65, "accuracy": 0.55, "learn_level": 8},
}

## A move's properties. An unknown name gets the defaults, never an error.
static func get_move_data(move_name) -> Dictionary:
	var data: Variant = MOVES.get(String(move_name))
	if data is Dictionary:
		return data
	return {"power": DEFAULT_POWER, "accuracy": DEFAULT_ACCURACY, "learn_level": 99}

## Just the power, for the formula and for anything that wants to show it.
static func power_of(move_name) -> int:
	return int(get_move_data(move_name)["power"])

## The chance a swing lands, 0.0 to 1.0.
static func accuracy_of(move_name) -> float:
	return clampf(float(get_move_data(move_name)["accuracy"]), 0.0, 1.0)

## The same chance as the whole number a screen prints: 85 for 0.85.
static func hit_percent(move_name) -> int:
	return roundi(accuracy_of(move_name) * 100.0)

## True for a name this build has. A save or an old fighter carrying a move that
## no longer exists is dropped by the caller, not crashed on here.
static func is_move(move_name) -> bool:
	return MOVES.has(String(move_name))

## Every move the hero's level allows, in table order. This is the learned pool:
## a move that arrives here never leaves it.
static func learned_for_level(level: int) -> Array[String]:
	var out: Array[String] = []
	for key: Variant in MOVES.keys():
		if int(MOVES[key]["learn_level"]) <= maxi(level, 1):
			out.append(String(key))
	return out

## "POWER 40 - HIT 85%", the line the MOVES screen and the battle both print, so
## the two cannot describe the same move differently.
static func summary(move_name) -> String:
	return "POWER %d - HIT %d%%" % [power_of(move_name), hit_percent(move_name)]

## One hit before the sheet bends it. The attacker's level and the two fight
## numbers are passed in, so the same base serves the hero and an opponent.
static func base_damage(level: int, power: int, attack: float, defense: float) -> float:
	var level_factor: float = (2.0 * float(level)) / 5.0 + 2.0
	var attack_defense_ratio: float = attack / max(1.0, defense)

	# Random variance (85-100%)
	var random_variance: float = randf_range(0.85, 1.0)

	return level_factor * power * attack_defense_ratio * random_variance / DAMAGE_SCALE
