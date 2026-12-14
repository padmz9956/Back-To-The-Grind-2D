extends Node

signal location_changed(new_location)
signal party_updated
signal battle_started(opponent_data)
signal battle_ended(victory, xp_gained)
## A level (or several) was gained: the battle shows it and the skill screen has
## the points waiting. `levels` is how many came at once.
signal level_gained(level, levels)
## The hero's XP moved, or a level took some of it. The readout outside battle
## redraws from this; `needed` is the target the next level asks for.
signal xp_changed(exp, needed)
signal game_over
## A new run was started: stats, flags and position are back to defaults.
## Systems that keep their own state (GameClock and anything else that saves
## through SaveSystem) listen to this and reset themselves.
signal run_reset

## Attack, defense and max HP are not here: Stats owns them, because they grow
## with the sheet as well as with the level. One copy of each number means the
## battle, the status page and the skill screen cannot disagree.
##
## TWO MOVE LISTS: `known` is every move the hero has learned and never shrinks;
## `moves` is the four the fight offers. A move is put away, never forgotten.
const DEFAULT_PLAYER_STATS = {
	"name": "Hero",
	"level": 1,
	"exp": 0,
	"max_hp": 120,
	"current_hp": 120,
	"known": ["Punch", "Kick"],
	"moves": ["Punch", "Kick"]
}

const MOVE_REGISTRY := preload("res://scripts/battle/move_registry.gd")

## How many moves a fight offers. The learned pool is not capped.
const MAX_MOVES: int = 4

var current_location = "overworld"
var player_position = Vector2(160, 160)
var flags = {}

# Player character stats
var player_stats = DEFAULT_PLAYER_STATS.duplicate(true)

# Opponent handed to battle.tscn across the scene change
var pending_battle: Dictionary = {}

# Where the next map should put the player, in world pixels. Vector2.INF means
# "use the scene's own default spawn".
var entry_point: Vector2 = Vector2.INF

# True for one map load: the area is coming back after a won fight, so it does
# not announce its name again. The map that loads clears it.
var skip_area_banner: bool = false

func take_entry_point() -> Vector2:
	var point := entry_point
	entry_point = Vector2.INF
	return point

# Party members (people who can fight)
var party = []

func _ready():
	bind_hero_to_party()

## The player is always party[0], and it is the same Dictionary, not a copy, so
## a wound taken in battle, a level and a skill point all land on the one
## fighter that the battle, the status page and the sheet read. A load calls it
## too: JSON gives every key its own copy, so the saved party is a copy of the
## saved hero until this puts them back together.
func bind_hero_to_party() -> void:
	if party.is_empty():
		party.append(player_stats)
	else:
		party[0] = player_stats
	# A load, a reset and the first frame all pass through here, so this is the
	# one place the hero's moves are brought in line with his level.
	sync_moves()
	party_updated.emit()

# --- Moves ---------------------------------------------------------------
## Every move the hero has learned, in the order he learned them. A name this
## build no longer has is skipped, so a save cannot offer a move that does not
## exist.
func known_moves() -> Array[String]:
	var out: Array[String] = []
	var raw: Variant = player_stats.get("known", [])
	if raw is Array:
		for name: Variant in raw:
			var move_name: String = str(name)
			if MOVE_REGISTRY.is_move(move_name) and not out.has(move_name):
				out.append(move_name)
	return out

## True when the move has been learned, whether or not it is equipped.
func knows_move(move_name: String) -> bool:
	return known_moves().has(move_name)

## The moves a fight offers: what is equipped, in slot order, never more than
## MAX_MOVES, and only what he has learned.
func equipped_moves() -> Array[String]:
	var known: Array[String] = known_moves()
	var out: Array[String] = []
	var raw: Variant = player_stats.get("moves", [])
	if raw is Array:
		for name: Variant in raw:
			var move_name: String = str(name)
			if known.has(move_name) and not out.has(move_name) and out.size() < MAX_MOVES:
				out.append(move_name)
	return out

## Put a learned move in the first free slot. False when it is not learned or
## every slot is taken, so the caller can say which of the two it was.
func equip_move(move_name: String) -> bool:
	var equipped: Array[String] = equipped_moves()
	if equipped.has(move_name) or equipped.size() >= MAX_MOVES:
		return false
	# The first free slot is the end of the list, so a first equip and a swap go
	# through the same writer and the slots have one place that changes them.
	return equip_move_in_slot(move_name, equipped.size())

## Put a learned move in one slot, replacing what was there. The move it
## replaces stays learned, so a swap costs nothing but the slot.
func equip_move_in_slot(move_name: String, slot: int) -> bool:
	if not knows_move(move_name) or slot < 0 or slot >= MAX_MOVES:
		return false
	var equipped: Array[String] = equipped_moves()
	# One slot each: a move already equipped is moved, not copied.
	equipped.erase(move_name)
	if slot < equipped.size():
		equipped[slot] = move_name
	else:
		equipped.append(move_name)
	player_stats["moves"] = equipped
	return true

## Take a move out of the slots. The last one stays: a fighter with no move
## cannot attack, and the fight would have nothing to offer.
func unequip_move(move_name: String) -> bool:
	var equipped: Array[String] = equipped_moves()
	if not equipped.has(move_name) or equipped.size() <= 1:
		return false
	equipped.erase(move_name)
	player_stats["moves"] = equipped
	return true

## Bring the hero's moves in line with his level and the table: learn what the
## level allows, keep a name the build still has, hold the slots at MAX_MOVES and
## make sure one move is ready. Safe to call at any time; it changes nothing when
## everything already agrees.
func sync_moves() -> void:
	var level: int = int(player_stats.get("level", 1))
	var known: Array[String] = known_moves()
	for move_name in MOVE_REGISTRY.learned_for_level(level):
		if not known.has(move_name):
			known.append(move_name)
	var equipped: Array[String] = equipped_moves()
	# A hero with no move at all still has to be able to fight.
	if known.is_empty():
		known = MOVE_REGISTRY.learned_for_level(1)
	if equipped.is_empty() and not known.is_empty():
		equipped.append(known[0])
	player_stats["known"] = known
	player_stats["moves"] = equipped

## A level may teach a move: it joins the pool, and a free slot takes it, so a
## new move is ready to use without opening a menu. A move that arrives with all
## four slots taken waits in the pool for the MOVES screen.
func _learn_new_moves() -> void:
	var before: Array[String] = known_moves()
	sync_moves()
	for move_name in known_moves():
		if not before.has(move_name):
			equip_move(move_name)

func set_location(loc_name):
	current_location = loc_name
	emit_signal("location_changed", loc_name)

func set_flag(flag_name, value=true):
	flags[flag_name] = value

func get_flag(flag_name):
	return flags.get(flag_name, false)

# --- Beaten enemies ------------------------------------------------------
## A beaten enemy stays beaten for a day of game time: 24 hours, in the clock's
## own minutes. He still talks; only the fight waits for the clock.
const ENEMY_REST_MINUTES: int = 24 * 60

## The clock and the sheet are reached through the tree, not by name: Game is
## registered before both, so their singleton names are not safe to use here.
func _clock() -> Node:
	return get_node_or_null("/root/GameClock")

func _stats() -> Node:
	return get_node_or_null("/root/Stats")

## "beaten:<name>" holds the clock minute the enemy is free again. It lives in
## `flags`, so the existing save file carries it and a new run clears it with the
## other flags, with no new save block.
func _beaten_key(enemy_name: String) -> String:
	return "beaten:" + enemy_name

## Record a won fight. The battle scene calls this before battle_ended, so the
## mark is already in place when the area comes back and the player walks up to
## the enemy again.
func mark_enemy_beaten(enemy_name: String) -> void:
	var clock: Node = _clock()
	if clock == null or enemy_name.is_empty():
		return
	flags[_beaten_key(enemy_name)] = int(clock.total_minutes()) + ENEMY_REST_MINUTES

## True when he can be fought now: never beaten, or the rest is over.
func can_fight_enemy(enemy_name: String) -> bool:
	var clock: Node = _clock()
	if clock == null:
		return true
	# JSON gives a saved number back as a float, so the stored minute is cast.
	return int(clock.total_minutes()) >= int(flags.get(_beaten_key(enemy_name), 0))

func add_to_party(character_data):
	party.append(character_data.duplicate(true))
	emit_signal("party_updated")

func remove_from_party(index):
	if index >= 0 and index < party.size():
		party.remove_at(index)
		emit_signal("party_updated")

func get_active_fighter():
	# Return the first living party member (a live reference, not a copy)
	for member in party:
		if int(member.current_hp) > 0:
			return member
	return null

func start_battle(opponent_data):
	pending_battle = opponent_data.duplicate(true)
	battle_started.emit(pending_battle)

func reset_run():
	player_stats = DEFAULT_PLAYER_STATS.duplicate(true)
	party.clear()
	current_location = "overworld"
	player_position = Vector2(160, 160)
	flags.clear()
	pending_battle = {}
	entry_point = Vector2.INF
	skip_area_banner = false
	bind_hero_to_party()
	run_reset.emit()

## XP from a won fight or a finished task, after the Intelligence bonus. Returns
## the points actually earned, so the caller can say the true number instead of
## the base reward.
func gain_exp(amount: int) -> int:
	var stats: Node = _stats()
	var gained: int = int(amount)
	if stats != null:
		gained = int(stats.experience_award(int(amount)))
	player_stats.exp += gained
	check_level_up()
	xp_changed.emit(int(player_stats.exp), exp_to_next_level())
	return gained

## The XP the next level asks for. The level-up loop and the on-screen readout
## both ask here, so the target a player sees is the target the game pays.
func exp_to_next_level() -> int:
	return int(player_stats.level) * 50

## Returns how many levels were gained, and gives the sheet its points. Max HP
## comes from the sheet's own formula (level plus Endurance), and a level raises
## attack and defense inside Stats by the same amounts it always did, so a point
## spent in the pause menu and a level gained here cannot disagree.
func check_level_up() -> int:
	var stats: Node = _stats()
	var levels: int = 0
	var exp_needed: int = exp_to_next_level()
	while player_stats.exp >= exp_needed:
		player_stats.exp -= exp_needed
		player_stats.level += 1
		player_stats.max_hp = int(stats.max_hp_for(int(player_stats.level))) \
				if stats != null else int(player_stats.max_hp) + 20
		player_stats.current_hp = player_stats.max_hp
		levels += 1
		exp_needed = exp_to_next_level()
	if levels > 0:
		if stats != null:
			stats.grant_level_points(levels)
		_learn_new_moves()
		level_gained.emit(int(player_stats.level), levels)
	return levels

func heal_party():
	for member in party:
		member.current_hp = member.max_hp
