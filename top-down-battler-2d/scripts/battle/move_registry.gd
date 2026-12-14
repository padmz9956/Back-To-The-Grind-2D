extends RefCounted

## The battle's move table and the damage formula that uses it.
##
## ONE PLACE FOR A MOVE: a move is a name in this table with its power. A name
## the table does not hold lands for DEFAULT_POWER, which is what the old chain
## of `if` in the controller did, so an opponent's unknown move still works.
##
## ONE PLACE FOR THE BASE HIT: base_damage() is the whole Pokemon-style formula —
## the attacker's level, the move's power and an attack/defense ratio, with the
## old 85-100% variance. It takes numbers only, never a fighter, so it has no
## idea who is the hero. The sheet's rules (Strength, Luck, Speed, Endurance)
## stay in battle_controller.calculate_damage, because they need to know which
## side is the player.
##
## Static on purpose: the controller preloads this script and calls it without
## making an instance, so there is nothing to keep alive between fights.
##
## TYPE AND ACCURACY are not here yet. Nothing would read them, and a field that
## changes no number is a promise the game does not keep. Add them with the
## system that applies them.

## Divides the whole formula. Larger = longer fights.
## At starting stats a hit lands for ~15-22 of 120 HP, so a fight runs
## about five turns instead of ending on the first one.
const DAMAGE_SCALE: float = 8.0

## The power of a move the table does not hold. Kept at the old default so a
## fighter with a typo in his moves list fights exactly as he did before.
const DEFAULT_POWER: int = 30

## Every move a fighter can use, by the name in his `moves` array. Keys are
## Strings because that is what the fighters carry.
const MOVES: Dictionary = {
	"Punch": {"power": 30},
	"Kick": {"power": 40},
	"Elbow Strike": {"power": 45},
	"Headbutt": {"power": 50},
}

## A move's properties. An unknown name gets the default power, never an error.
static func get_move_data(move_name) -> Dictionary:
	return MOVES.get(String(move_name), {"power": DEFAULT_POWER})

## Just the power, for the formula and for anything that wants to show it.
static func power_of(move_name) -> int:
	return int(get_move_data(move_name)["power"])

## One hit before the sheet bends it. The attacker's level and the two fight
## numbers are passed in, so the same base serves the hero and an opponent.
static func base_damage(level: int, power: int, attack: float, defense: float) -> float:
	var level_factor: float = (2.0 * float(level)) / 5.0 + 2.0
	var attack_defense_ratio: float = attack / max(1.0, defense)

	# Random variance (85-100%)
	var random_variance: float = randf_range(0.85, 1.0)

	return level_factor * power * attack_defense_ratio * random_variance / DAMAGE_SCALE
