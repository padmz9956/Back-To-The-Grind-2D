extends RefCounted

## What a beaten enemy leaves behind: a little money, and now and then an item.
##
## ONE BLOCK PER ENEMY, KEYED BY THE NAME THE BATTLE PRINTS. The key is the name
## in the enemy's own stats ("Hoodlum", "Street Fighter"), which is the same name
## the victory line says and the same name the beaten mark stores, so a new enemy
## is one block here and nothing else. An enemy with no block still pays, from the
## fallback below, so a fight is never a fight that pays nothing by mistake.
##
## MONEY IS WHOLE DOLLARS: a range in cents, paid in dollars, so the line reads
## "Found $9." and not "Found $9.37.". Two enemies rest a day, so the most a
## player can farm in a day is a bit over $36 against a $75 shift: a reason to
## fight, not a job to take.
##
## THE ITEM IS A CHANCE, NOT A PROMISE: one in four fights drops one item, picked
## evenly from that enemy's own list. The bag can be full, so the battle says what
## was left behind instead of quietly losing it.
##
## NOTHING HERE TOUCHES THE SAVE OR THE SCENE: roll() only decides, and the battle
## pays it through Wallet and Inventory. A test can roll with its own seeded
## number source and get the same answer twice.

## The table, by the enemy's name exactly as his stats spell it.
const TABLE: Dictionary = {
	&"Hoodlum": {
		"min_cents": 500,
		"max_cents": 1200,
		"item_chance": 0.25,
		"items": [&"expired_coupon", &"stale_donut"],
	},
	&"Street Fighter": {
		"min_cents": 800,
		"max_cents": 1800,
		"item_chance": 0.25,
		"items": [&"stale_donut", &"energy_drink"],
	},
	# Takeda's duel pays like a boss fight and never drops an item: the reward
	# is his respect and enough cash to matter against the weekly bill.
	&"Takeda": {
		"min_cents": 3000,
		"max_cents": 5000,
		"item_chance": 0.0,
		"items": [],
	},
	# The company boss pays more than Takeda's duel and drops no item: the
	# reward is the arc's ending and a stack of cash against the bill.
	&"The Boss": {
		"min_cents": 6000,
		"max_cents": 9000,
		"item_chance": 0.0,
		"items": [],
	},
	# The Auditor's mini boss fight: $25 to $40 and no item. He guards the form
	# and the way to the Boss, not a payout.
	&"The Auditor": {
		"min_cents": 2500,
		"max_cents": 4000,
		"item_chance": 0.0,
		"items": [],
	},
}

## What an enemy with no block pays: $2 to $4 for every level he has. Small on
## purpose — the fallback is a safety net for a new enemy, not a reward.
const FALLBACK_MIN_CENTS: int = 200
const FALLBACK_MAX_CENTS: int = 400

## One roll: {"cents": int, "item": StringName}. An empty item id means no drop.
## `rng` is optional: a test passes a seeded one, the battle passes nothing.
static func roll(enemy_name: String, level: int, rng: RandomNumberGenerator = null) -> Dictionary:
	var random: RandomNumberGenerator = rng
	if random == null:
		random = RandomNumberGenerator.new()
		random.randomize()
	var entry: Dictionary = table_for(enemy_name, level)

	# Whole dollars: the range is divided down, drawn, and multiplied back up.
	var low: int = maxi(int(entry.get("min_cents", 0)), 0) / 100
	var high: int = maxi(int(entry.get("max_cents", 0)), 0) / 100
	var cents: int = random.randi_range(low, maxi(high, low)) * 100

	var item: StringName = &""
	var items: Array = entry.get("items", [])
	var chance: float = float(entry.get("item_chance", 0.0))
	if not items.is_empty() and chance > 0.0 and random.randf() < chance:
		item = StringName(str(items[random.randi_range(0, items.size() - 1)]))

	return {"cents": cents, "item": item}

## The block for this enemy, or the fallback built from his level. Public so a
## test can read exactly what an enemy is meant to pay.
static func table_for(enemy_name: String, level: int) -> Dictionary:
	for key: Variant in TABLE.keys():
		if str(key) == enemy_name:
			return TABLE[key]
	var scale: int = maxi(level, 1)
	return {
		"min_cents": FALLBACK_MIN_CENTS * scale,
		"max_cents": FALLBACK_MAX_CENTS * scale,
		"item_chance": 0.0,
		"items": [],
	}
