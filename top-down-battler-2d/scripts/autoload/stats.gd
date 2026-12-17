extends Node

## Theodore's seven attributes, in the shape of a Bethesda sheet: fights and
## tasks give XP, a level gives free points, and a point goes into whichever
## attribute the player picks. Nothing here is a cosmetic number — each one has
## a live caller, named beside the helper it feeds:
##
##   STRENGTH      melee damage            battle_controller.calculate_damage
##   INTELLIGENCE  XP bonus                Game.gain_exp
##   SPEED         dodge chance            battle_controller.opponent_turn
##   ENDURANCE     max HP, damage taken    Game.check_level_up, calculate_damage
##                 and stress gain         here, add_stress
##   CHARISMA      shop prices             shop_screen._buy_price/_sell_price
##   WILLPOWER     stress gain             here, add_stress
##   LUCK          critical hits           battle_controller.select_player_move
##
## THE REST OF THE DESIGN waits for systems that do not exist yet: phrases,
## composure, minigames, NPC affinity, fleeing, carry weight. Nothing here fakes
## them; when one lands it reads its attribute from here and the numbers below
## are already in one place.
##
## THE FIGHT NUMBERS LIVE HERE TOO. attack() and defense() are built from the
## hero's level — the same 15 + 3 a level and 10 + 2 a level he used to carry in
## his own Dictionary, so the balance is unchanged — and attack() folds in
## Strength and the attack bonus of the one weapon in his hands
## (Inventory.held_weapon). battle_controller.calculate_damage asks for both, and
## the pause menu's status page reads the same two functions, so the page and the damage
## can never show different copies of the hero. The old attack, defense and
## speed fields are gone from Game.DEFAULT_PLAYER_STATS; the old speed had no
## caller at all, and the Speed attribute (dodge) replaced it on the page.
##
## MAX HP LIVES HERE, NOT IN THE FIGHTER: level and Endurance are its only
## sources, so max_hp_for() is the one formula. Game.check_level_up and a point
## spent in the pause menu both call it, and the hero's max_hp is never written
## from anywhere else. That is what keeps the sheet and the battle bar in step.
##
## SAVING: its own block through SaveSystem (save_key "stats"). A save made
## before this system existed has no block and keeps the starting sheet.
##
## THE HUD: the XP and free-point readout on the street is built here, the way
## Wallet builds the money chip, so no scene adds a node. It reads Game and this
## node and is hidden while a menu or a battle holds the clock.
##
## Autoloaded as `Stats`, after `Game` (it connects to run_reset) and before
## `SaveSystem` (which collects it).

## Built here and shown on the street, so no scene has to add a readout.
const HUD_SCRIPT := preload("res://scripts/ui/stats_hud.gd")

## Anything on the sheet moved: a point spent, a point granted, a load or a
## reset. The skill screen redraws from this alone.
signal changed

const ATTRIBUTES: Array[StringName] = [
	&"strength",
	&"intelligence",
	&"speed",
	&"endurance",
	&"charisma",
	&"willpower",
	&"luck",
]

const LABELS: Dictionary = {
	&"strength": "STRENGTH",
	&"intelligence": "INTELLIGENCE",
	&"speed": "SPEED",
	&"endurance": "ENDURANCE",
	&"charisma": "CHARISMA",
	&"willpower": "WILLPOWER",
	&"luck": "LUCK",
}

## Three letters each, for the status page's narrow column.
const SHORT_LABELS: Dictionary = {
	&"strength": "STR",
	&"intelligence": "INT",
	&"speed": "SPD",
	&"endurance": "END",
	&"charisma": "CHA",
	&"willpower": "WIL",
	&"luck": "LCK",
}

## Where every attribute starts. Effects are measured from here, so 3 is the
## neutral hero and the first point spent is a gain.
const START: int = 3
const MIN: int = 1
const MAX: int = 10
## Two points a level: enough to feel the choice, few enough that one level does
## not open every attribute at once.
const POINTS_PER_LEVEL: int = 2

## The hero's health at level 1 with starting Endurance, and what a level and a
## point of Endurance add. BASE_MAX_HP must stay equal to Game's starting max_hp.
const BASE_MAX_HP: int = 120
const HP_PER_LEVEL: int = 20
const HP_PER_ENDURANCE: int = 10

## The hero's two fight numbers, with the growth a level gave them before the
## sheet existed. They are the only copy: the fighter holds neither.
const BASE_ATTACK: int = 15
const ATTACK_PER_LEVEL: int = 3
const BASE_DEFENSE: int = 10
const DEFENSE_PER_LEVEL: int = 2

const MELEE_PER_STRENGTH: float = 0.05
const XP_PER_INTELLIGENCE: float = 0.05
const DODGE_PER_SPEED: float = 0.03
const RESISTANCE_PER_ENDURANCE: float = 0.03
const STRESS_RESISTANCE_PER_POINT: float = 0.05
const PRICE_PER_CHARISMA: float = 0.02
const CRIT_PER_LUCK: float = 0.04
## A critical hit and the most any attribute may bend a number, so a pumped
## sheet stays a bonus and never a cheat.
const CRIT_MULTIPLIER: float = 1.5
const MAX_DODGE: float = 0.5
const MAX_RESISTANCE: float = 0.6
const MAX_STRESS_RESISTANCE: float = 0.9
const MAX_PRICE_BONUS: float = 0.4
const MAX_CRIT: float = 0.75

## Stress is still kept in Game.flags (ItemEffect used to own both the flag and
## the number); this node owns the rule now, so only one place scales it.
const STRESS_FLAG: StringName = &"stress"
const STRESS_MAX: int = 100

## id -> value. Filled with START for every id, so attribute() never has a
## missing key to guess about.
var attributes: Dictionary = {}
var free_points: int = 0

## The XP readout outside battle, shown by Stats, like the money chip.
var hud: Node = null

func _ready() -> void:
	_fill_start()
	var game := get_node_or_null("/root/Game")
	if game != null:
		game.run_reset.connect(reset_sheet)
	hud = HUD_SCRIPT.new()
	hud.name = "StatsHud"
	add_child(hud)

# --- Reading -------------------------------------------------------------

func attribute(id: StringName) -> int:
	return int(attributes.get(id, START))

## A new run: the starting sheet and nothing waiting. Also used by the probes.
func reset_sheet() -> void:
	_fill_start()
	free_points = 0
	sync_max_hp()
	changed.emit()

func _fill_start() -> void:
	attributes.clear()
	for id in ATTRIBUTES:
		attributes[id] = START

# --- Spending ------------------------------------------------------------

## Spend one free point. False when there is nothing to spend, the attribute is
## already at MAX or the id is not on the sheet, so the screen can leave the row
## alone instead of showing a point that did not move.
func spend(id: StringName) -> bool:
	if free_points <= 0 or not attributes.has(id) or attribute(id) >= MAX:
		return false
	attributes[id] = attribute(id) + 1
	free_points -= 1
	sync_max_hp()
	changed.emit()
	return true

## Called by Game.check_level_up with every level gained at once. Returns the
## points now waiting, which is what a "level up" line tells the player.
func grant_level_points(levels: int = 1) -> int:
	if levels > 0:
		free_points += levels * POINTS_PER_LEVEL
		changed.emit()
	return free_points

# --- The fight's numbers -------------------------------------------------

## Attack for the hero's level, raised by Strength, the held weapon and any
## carried item with an ongoing attack bonus. One number, so the battle, the
## skills screen and the status page read the same value.
func attack() -> int:
	var level_share: float = float(BASE_ATTACK + ATTACK_PER_LEVEL * (_hero_level() - 1))
	var bag: Node = get_node_or_null("/root/Inventory")
	var bonus: int = 0
	if bag != null:
		bonus = int(bag.weapon_attack_bonus()) + int(bag.carried_attack_bonus())
	return int(round(level_share * melee_multiplier())) + bonus

## Defense is level only. Endurance bends a hit through damage_resistance(), a
## separate multiplier in the formula, so adding it here would count it twice.
func defense() -> int:
	return BASE_DEFENSE + DEFENSE_PER_LEVEL * (_hero_level() - 1)

# --- The fighter ---------------------------------------------------------

## Max HP for a level at the current Endurance. Positive only: a save from
## before the sheet cannot leave the hero with nothing to stand on.
func max_hp_for(level: int) -> int:
	var endurance: int = attribute(&"endurance") - START
	return maxi(BASE_MAX_HP + HP_PER_LEVEL * maxi(level - 1, 0) + HP_PER_ENDURANCE * endurance, 1)

## Keep the hero's max HP equal to the sheet after a point or a load. A hero who
## was at full health stays at full health; otherwise only the cap moves, so a
## point in Endurance never heals a wound for free.
func sync_max_hp() -> void:
	var game := get_node_or_null("/root/Game")
	if game == null:
		return
	var fighter: Dictionary = game.player_stats
	var old_max: int = int(fighter.get("max_hp", BASE_MAX_HP))
	fighter["max_hp"] = max_hp_for(int(fighter.get("level", 1)))
	if int(fighter.get("current_hp", 0)) >= old_max:
		fighter["current_hp"] = fighter["max_hp"]
	else:
		fighter["current_hp"] = mini(int(fighter.get("current_hp", 0)), int(fighter["max_hp"]))

# --- The numbers the game reads ------------------------------------------

## XP multiplier from Intelligence. Game.gain_exp is the only caller, so every
## paid task and every won fight uses the same bonus.
func xp_multiplier() -> float:
	return 1.0 + float(attribute(&"intelligence") - START) * XP_PER_INTELLIGENCE

## The XP a win or a task is worth after Intelligence, rounded up: a bonus that
## rounded away would make the attribute look broken on small rewards.
func experience_award(base: int) -> int:
	return int(ceil(float(base) * xp_multiplier()))

func melee_multiplier() -> float:
	return 1.0 + float(attribute(&"strength") - START) * MELEE_PER_STRENGTH

func dodge_chance() -> float:
	return clampf(float(attribute(&"speed") - START) * DODGE_PER_SPEED, 0.0, MAX_DODGE)

func damage_resistance() -> float:
	return clampf(float(attribute(&"endurance") - START) * RESISTANCE_PER_ENDURANCE,
			0.0, MAX_RESISTANCE)

## Endurance slows the build-up and Willpower resists it, so both show in one
## number: a point in either is worth the same, and no caller adds a second rule.
func stress_resistance() -> float:
	var points: int = (attribute(&"endurance") - START) + (attribute(&"willpower") - START)
	return clampf(float(points) * STRESS_RESISTANCE_PER_POINT, 0.0, MAX_STRESS_RESISTANCE)

func crit_chance() -> float:
	return clampf(float(attribute(&"luck") - START) * CRIT_PER_LUCK, 0.0, MAX_CRIT)

## Charisma lowers what the counter charges and raises what it pays. Both keep at
## least one cent, so no discount can make an item free.
func buy_price(base_cents: int) -> int:
	var factor: float = 1.0 - minf(float(attribute(&"charisma") - START) * PRICE_PER_CHARISMA,
			MAX_PRICE_BONUS)
	return maxi(int(floor(float(base_cents) * factor)), 1)

func sell_price(base_cents: int) -> int:
	var factor: float = 1.0 + minf(float(attribute(&"charisma") - START) * PRICE_PER_CHARISMA,
			MAX_PRICE_BONUS)
	return maxi(int(ceil(float(base_cents) * factor)), 1)

# --- Stress --------------------------------------------------------------

func stress() -> int:
	var game := get_node_or_null("/root/Game")
	if game == null:
		return 0
	# JSON gives a saved number back as a float.
	return int(game.flags.get(STRESS_FLAG, 0))

## Move stress by `delta`, scaled by the sheet when it goes up. Returns the new
## value, which is what an item's line is built from.
func add_stress(delta: int) -> int:
	var game := get_node_or_null("/root/Game")
	if game == null:
		return 0
	var scaled: int = delta
	if delta > 0:
		scaled = int(ceil(float(delta) * (1.0 - stress_resistance())))
	var after: int = clampi(stress() + scaled, 0, STRESS_MAX)
	game.flags[STRESS_FLAG] = after
	changed.emit()
	return after

# --- What the sheet says -------------------------------------------------

## One line per attribute with the number the live systems use, so the skill
## screen explains exactly the rule the battle and the shop follow.
func effect_text(id: StringName) -> String:
	match id:
		&"strength":
			return "ATTACK %d" % attack()
		&"intelligence":
			return "XP BONUS %d%%" % _percent(xp_multiplier() - 1.0)
		&"speed":
			return "DODGE %d%%" % _percent(dodge_chance())
		&"endurance":
			return "MAX HP %d, HIT -%d%%" % [max_hp_for(_hero_level()),
					_percent(damage_resistance())]
		&"charisma":
			return "SHOP PRICES -%d%%" % _percent(
					minf(float(attribute(&"charisma") - START) * PRICE_PER_CHARISMA, MAX_PRICE_BONUS))
		&"willpower":
			return "STRESS -%d%%" % _percent(stress_resistance())
		&"luck":
			return "CRIT %d%%" % _percent(crit_chance())
	return ""

## The level the sheet is being spent for. The pause menu shows it beside the
## points, and Endurance's line needs it for the max HP it would give now.
func _hero_level() -> int:
	var game := get_node_or_null("/root/Game")
	if game == null:
		return 1
	return int(game.player_stats.get("level", 1))

func _percent(fraction: float) -> int:
	return int(round(fraction * 100.0))

# --- Saving --------------------------------------------------------------

func save_key() -> StringName:
	return &"stats"

func save_data() -> Dictionary:
	var sheet: Dictionary = {}
	for id in ATTRIBUTES:
		sheet[String(id)] = attribute(id)
	return {"attributes": sheet, "free_points": free_points}

func load_data(data: Dictionary) -> void:
	_fill_start()
	var saved: Variant = data.get("attributes", {})
	if saved is Dictionary:
		var sheet: Dictionary = saved
		for id in ATTRIBUTES:
			# JSON has no StringName keys: the saved sheet is keyed by string.
			if sheet.has(String(id)):
				attributes[id] = clampi(int(sheet[String(id)]), MIN, MAX)
	free_points = maxi(int(data.get("free_points", 0)), 0)
	sync_max_hp()
	changed.emit()
