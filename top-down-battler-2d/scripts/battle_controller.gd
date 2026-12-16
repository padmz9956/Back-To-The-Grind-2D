extends Node2D

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const InventoryEntry := preload("res://scripts/items/inventory_entry.gd")

## The battle's flow: who acts, when, and what it costs.
##
## This file is the turn state machine and nothing else. It owns the fighters,
## the waits that pace a turn, the sprite lunges and flinches, and the outcome —
## damage, victory, defeat, XP, the beaten mark and the Game signals. It asks
## two neighbours for the rest:
##
##   MOVE_REGISTRY  the move table and the base damage formula
##   _ui            every panel, row, focus and health bar (scripts/battle/battle_ui.gd)
##
## Public names other scripts and the play test use stay as they were:
## start_battle(), calculate_damage(), player_fighter, opponent_fighter and
## battle_active. The Game signals (battle_started, battle_ended, level_gained,
## game_over) are emitted exactly as before.

const BATTLE_UI := preload("res://scripts/battle/battle_ui.gd")
const MOVE_REGISTRY := preload("res://scripts/battle/move_registry.gd")
const ENEMY_LOOT := preload("res://scripts/battle/enemy_loot.gd")
const FLEE := preload("res://scripts/battle/flee_odds.gd")

# There are no attack frames yet, so a hit is sold by sliding the whole sprite:
# a lunge toward the other fighter, and a flinch away from whoever hit you.
const HERO_LUNGE := Vector2(26, -14)
const HERO_RECOIL := Vector2(-14, 8)
const OPPONENT_LUNGE := Vector2(-26, 14)
const OPPONENT_RECOIL := Vector2(14, -8)
const LUNGE_IN := 0.12
const LUNGE_OUT := 0.22
const FLINCH_STEP := 0.06
const HIT_TINT := Color(1, 0.55, 0.55)

const HIT_ART_HOLD := 0.6

@onready var opponent_sprite: Sprite2D = $Fighters/Opponent
@onready var player_sprite: Sprite2D = $Fighters/Player

var player_fighter = null
var opponent_fighter = null
var battle_active: bool = false
var turn_processing: bool = false

## Untyped on purpose: the concrete class is told apart by its script, so a
## fresh copy of the project does not need the class cache to find it.
var _ui = null
var _player_home: Vector2
var _opponent_home: Vector2
var _player_art: Texture2D
## The hurt art shown through a flinch, then swapped back to the back view: the
## suit's own when it has one, this when it has not.
var _player_hit_art: Texture2D = preload("res://assets/battle/hero_back_damage.png")
var _reaction_tweens: Dictionary = {}
## What the level-up line says, set when Game reports it and shown after the XP
## line, so the win does not end before the player can read it.
var _level_text: String = ""

func _ready():
	# The screen is built and wired before the first line is said, so a message
	# has somewhere to go from the first frame.
	_ui = BATTLE_UI.new()
	_ui.name = "BattleUI"
	add_child(_ui)
	_ui.bind($UI)
	_ui.fight_requested.connect(_on_fight_requested)
	_ui.bag_requested.connect(_on_bag_requested)
	_ui.move_chosen.connect(select_player_move)
	_ui.item_chosen.connect(use_bag_entry)
	_ui.title_requested.connect(_on_title_requested)
	_ui.run_requested.connect(try_to_run)
	_ui.run_focused.connect(show_run_info)

	Game.level_gained.connect(_on_level_gained)

	# THE SUIT COMES INTO THE FIGHT: the back view and the hurt view are the worn
	# suit's own drawings when it has them, and the scene's art otherwise.
	_player_art = Inventory.outfit_art("battle_back")
	if _player_art == null:
		_player_art = player_sprite.texture
	var hurt: Texture2D = Inventory.outfit_art("battle_back_damage")
	if hurt != null:
		_player_hit_art = hurt
	player_sprite.texture = _player_art
	_anchor_to_feet(player_sprite)
	_player_home = player_sprite.position
	# The opponent has no texture until start_battle() hands it one.
	_opponent_home = opponent_sprite.position

	# SceneManager loads this scene after battle_started has already fired,
	# so the opponent comes from Game instead of from the signal.
	if Game.pending_battle.is_empty():
		push_warning("Battle scene loaded without a pending opponent.")
		return
	var opponent_data = Game.pending_battle
	Game.pending_battle = {}
	start_battle(opponent_data)

# The sprite images are drawn with the feet on the bottom edge, so place them by
# their feet and let the art's own height decide where the head ends up.
func _anchor_to_feet(sprite: Sprite2D):
	if sprite == null or sprite.texture == null:
		return
	sprite.centered = false
	sprite.offset = Vector2(-sprite.texture.get_width() * 0.5, -sprite.texture.get_height())

func start_battle(opponent_data):
	player_fighter = Game.get_active_fighter()
	if player_fighter == null:
		push_error("The hero has no health left to fight with.")
		return

	opponent_fighter = opponent_data.duplicate(true)

	# Each opponent brings its own art, so a fight shows the character you
	# actually walked up to instead of one fixed rival.
	opponent_sprite.texture = opponent_fighter.get("texture")
	_anchor_to_feet(opponent_sprite)

	_ui.refresh_player(player_fighter)
	_ui.refresh_opponent(opponent_fighter)

	battle_active = true
	turn_processing = false

	# THE FOUR HE HAS EQUIPPED: the fight never offers a fifth button. Game syncs
	# the list on every bind, so it is never empty here.
	_ui.create_move_buttons(Game.equipped_moves())
	show_commands()

func _say(text: String):
	_ui.say(text)

func _can_act() -> bool:
	return battle_active and not turn_processing

# --- Sprite reactions ----------------------------------------------------

# One live tween per fighter. A new reaction replaces whatever that sprite was
# doing, so two tweens can never fight over the same position, and an
# interrupted flinch can never leave the hit tint stuck on.
func _reaction(sprite: Sprite2D) -> Tween:
	var previous: Tween = _reaction_tweens.get(sprite)
	if previous != null and previous.is_valid():
		previous.kill()
	sprite.modulate = Color.WHITE
	var tween := create_tween()
	_reaction_tweens[sprite] = tween
	return tween

func _lunge(sprite: Sprite2D, home: Vector2, toward: Vector2):
	var tween := _reaction(sprite)
	tween.tween_property(sprite, "position", home + toward, LUNGE_IN).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(sprite, "position", home, LUNGE_OUT).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _flinch(sprite: Sprite2D, home: Vector2, away: Vector2):
	var tween := _reaction(sprite)
	sprite.modulate = HIT_TINT
	tween.tween_property(sprite, "position", home + away, FLINCH_STEP)
	tween.tween_property(sprite, "position", home - away * 0.4, FLINCH_STEP)
	# settle back home and fade the tint out at the same time
	tween.chain().set_parallel(true)
	tween.tween_property(sprite, "position", home, FLINCH_STEP * 1.4)
	tween.tween_property(sprite, "modulate", Color.WHITE, FLINCH_STEP * 2.4)

# Swap in the hurt art for the hit, then let a tween put it back: a tween is
# killed with the scene, so nothing tries to restore a sprite that is already gone.
func _flash_hit_art() -> void:
	player_sprite.texture = _player_hit_art
	_anchor_to_feet(player_sprite)
	var revert := create_tween()
	revert.tween_interval(HIT_ART_HOLD)
	revert.tween_callback(_restore_player_art)

func _restore_player_art() -> void:
	player_sprite.texture = _player_art
	_anchor_to_feet(player_sprite)

# --- Commands ------------------------------------------------------------

## Return to the command menu. The question line comes from the UI, so this is
## the one way back from the move list, the bag and an item that did nothing.
func show_commands():
	_ui.show_commands(player_fighter)

func _on_fight_requested():
	if _can_act():
		_ui.show_moves()

# The move list and the bag are menus you can back out of: B / Escape returns to
# the command menu instead of trapping the player there.
func _unhandled_input(event):
	if not event.is_action_pressed("ui_cancel"):
		return
	if _ui.is_menu_open() and battle_active and not turn_processing:
		show_commands()
		get_viewport().set_input_as_handled()

# --- Bag -------------------------------------------------------------------
# The bag is a third way to spend a turn, next to FIGHT's moves. It reads the
# live Inventory rather than a copy: the bag screen, a shop or a pickup can all
# change what is in it between fights.
func _on_bag_requested() -> void:
	if not _can_act():
		return
	var entries: Array[InventoryEntry] = Inventory.usable_entries()
	if entries.is_empty():
		# Says so and leaves the focus on BAG: the player can try another command
		# without having to move there again.
		_say("You have nothing useful in the bag.")
		return
	_ui.show_bag(entries)

## Spend the turn on an item, the way select_player_move spends it on a move.
## The effect is applied before the first await, so the HP numbers on screen are
## already right when the line describing them is read. An item that cannot be
## used (use_entry returns false) costs nothing and returns to the command menu.
func use_bag_entry(entry: InventoryEntry) -> void:
	if not _can_act() or entry == null:
		return
	_ui.hide_bag()
	if not Inventory.use_entry(entry, player_fighter):
		show_commands()
		# show_commands() restores "What will X do?", so the reason is stated
		# after it rather than being overwritten by it.
		_say(Inventory.last_message)
		return

	turn_processing = true
	_ui.set_menus_enabled(false)
	_ui.refresh_player(player_fighter)
	_say(Inventory.last_message)
	# Long enough to read the result before the opponent answers.
	await get_tree().create_timer(0.6).timeout
	if not is_inside_tree() or not battle_active:
		return
	await get_tree().create_timer(0.2).timeout
	opponent_turn()

# --- Running ---------------------------------------------------------------
# RUN is a third way to spend a turn. The chance is level and Speed, and a try
# that fails leaves the enemy his answer, so running is never free.

## This fight's odds. An enemy with `no_flee` in his data refuses every try, so
## his chance is zero and no roll can beat it.
func _run_chance() -> float:
	if opponent_fighter == null or bool(opponent_fighter.get("no_flee", false)):
		return 0.0
	var stats: Node = get_node_or_null("/root/Stats")
	var speed: int = FLEE.START_SPEED if stats == null else int(stats.attribute(&"speed"))
	return FLEE.chance(int(player_fighter.level), int(opponent_fighter.level), speed)

## RUN's one line for a chance already worked out: the odds, or the refusal.
## The focus and the press both say it, so the row can never promise one thing
## and the roll use another.
func _run_line(chance: float) -> String:
	return "There is no way out of this fight!" if chance <= 0.0 else FLEE.label(chance)

## The RUN row took the focus: say what it is worth before it is pressed.
func show_run_info() -> void:
	if _can_act():
		_say(_run_line(_run_chance()))

## `forced_roll` is for a probe, as on select_player_move: 0.0 or more replaces
## the die. A success leaves the fight through Game.battle_fled; a failure costs
## the turn and the enemy still swings.
func try_to_run(forced_roll: float = -1.0) -> void:
	if not _can_act():
		return
	var chance: float = _run_chance()
	if chance <= 0.0:
		_say(_run_line(chance))
		return

	turn_processing = true
	_ui.set_menus_enabled(false)
	var roll: float = randf() if forced_roll < 0.0 else forced_roll
	if roll <= chance:
		battle_active = false
		_say("Got away!")
		await get_tree().create_timer(0.9).timeout
		if is_inside_tree():
			Game.battle_fled.emit()
		return

	_say("You could not get away!")
	await get_tree().create_timer(1.1).timeout
	if is_inside_tree() and battle_active:
		opponent_turn()

# --- Turns -------------------------------------------------------------------

## `forced_roll` is for a probe: a value of 0.0 or more replaces the die, so a
## test can ask for a hit or a miss instead of waiting for one. The game passes
## nothing and rolls.
func select_player_move(move_name, forced_roll: float = -1.0):
	if not _can_act():
		return

	turn_processing = true
	_ui.set_menus_enabled(false)
	_ui.hide_moves()

	_say(str(player_fighter.name) + " used " + move_name + "!")
	await get_tree().create_timer(0.35).timeout

	# POWER AGAINST CHANCE: a harder move misses more often. A miss costs the
	# turn and says so, and the opponent still takes his answer.
	var accuracy: float = MOVE_REGISTRY.accuracy_of(move_name)
	var roll: float = randf() if forced_roll < 0.0 else forced_roll
	if roll > accuracy:
		_say(move_name + " missed!")
		await get_tree().create_timer(1.1).timeout
		if is_inside_tree() and battle_active:
			opponent_turn()
		return

	_lunge(player_sprite, _player_home, HERO_LUNGE)
	await get_tree().create_timer(LUNGE_IN).timeout

	var hit: Dictionary = calculate_damage(player_fighter, opponent_fighter, move_name)
	apply_damage(opponent_fighter, int(hit["damage"]))
	if bool(hit["critical"]):
		# The damage line was already said; Luck's payoff is the word after it.
		_say("Critical hit! %d damage!" % int(hit["damage"]))
	_flinch(opponent_sprite, _opponent_home, OPPONENT_RECOIL)
	await get_tree().create_timer(0.55).timeout

	if is_defeated(opponent_fighter):
		end_battle(true)
	else:
		await get_tree().create_timer(0.35).timeout
		opponent_turn()

func opponent_turn():
	if not battle_active:
		return

	var moves = opponent_fighter.moves
	if moves == null or moves.is_empty():
		moves = ["Punch"]
	var selected_move = moves[randi() % moves.size()]

	_say(str(opponent_fighter.name) + " used " + selected_move + "!")
	await get_tree().create_timer(0.35).timeout

	# The enemy swings under the same rule, so accuracy is a choice for both
	# sides and not a handicap the hero carries alone.
	if randf() > MOVE_REGISTRY.accuracy_of(selected_move):
		_say(str(opponent_fighter.name) + " missed!")
		await get_tree().create_timer(0.8).timeout
		if battle_active:
			turn_processing = false
			show_commands()
		return

	_lunge(opponent_sprite, _opponent_home, OPPONENT_LUNGE)
	await get_tree().create_timer(LUNGE_IN).timeout

	var hit: Dictionary = calculate_damage(opponent_fighter, player_fighter, selected_move)
	_flinch(player_sprite, _player_home, HERO_RECOIL)
	if bool(hit["dodged"]):
		# Speed is a real defence: no damage, and none of the hurt art.
		_say(str(player_fighter.name) + " dodged it!")
	else:
		apply_damage(player_fighter, int(hit["damage"]))
		_flash_hit_art()
	await get_tree().create_timer(0.55).timeout

	if is_defeated(player_fighter):
		end_battle(false)
	elif battle_active:
		turn_processing = false
		show_commands()

# --- Damage ------------------------------------------------------------------

## The two numbers the formula divides. The hero's are asked of the sheet, which
## counts his level, Strength and the one held weapon; an opponent brings his own
## in his data, so the hero has one copy of each number and the status page shows
## that same copy.
func _attack_of(fighter) -> float:
	var stats: Node = get_node_or_null("/root/Stats")
	if stats != null and is_same(fighter, player_fighter):
		return float(stats.attack())
	return float(fighter.get("attack", 10))

func _defense_of(fighter) -> float:
	var stats: Node = get_node_or_null("/root/Stats")
	if stats != null and is_same(fighter, player_fighter):
		return float(stats.defense())
	return float(fighter.get("defense", 10))

## One hit as data: `damage`, `critical`, `dodged`. MOVE_REGISTRY brings the move's
## power and the base formula; the sheet bends it — Strength inside the hero's
## attack, Luck his critical hits, Speed his dodges, Endurance the damage he
## takes. The opponent reads the same formula with none of the sheet, so only the
## hero grows with his points.
func calculate_damage(attacker, defender, move_name) -> Dictionary:
	var damage: float = MOVE_REGISTRY.base_damage(int(attacker.level),
		MOVE_REGISTRY.power_of(move_name), _attack_of(attacker), _defense_of(defender))

	var stats: Node = get_node_or_null("/root/Stats")
	var critical: bool = false
	var dodged: bool = stats != null and is_same(defender, player_fighter) \
			and randf() < float(stats.dodge_chance())
	if stats != null and not dodged:
		# No melee multiplier here: the hero's attack already carries Strength,
		# and multiplying twice would pay the same point out two times.
		if is_same(attacker, player_fighter):
			critical = randf() < float(stats.crit_chance())
			if critical:
				damage *= float(stats.CRIT_MULTIPLIER)
		if is_same(defender, player_fighter):
			damage *= 1.0 - float(stats.damage_resistance())

	return {
		"damage": 0 if dodged else maxi(int(damage), 1),
		"critical": critical,
		"dodged": dodged,
	}

func apply_damage(fighter, amount):
	fighter.current_hp = int(fighter.current_hp) - amount
	_say("Dealt " + str(amount) + " damage!")

	# is_same() compares identity: == on Dictionaries compares contents
	if is_same(fighter, player_fighter):
		_ui.show_hero_hp(fighter)
	else:
		_ui.show_opponent_hp(fighter)

func is_defeated(fighter):
	return int(fighter.current_hp) <= 0

# --- Outcome -----------------------------------------------------------------

func end_battle(victory):
	if not battle_active:
		return
	battle_active = false
	_ui.set_menus_enabled(false)

	if victory:
		_say("Victory! " + str(player_fighter.name) + " won!")

		# The sheet's Intelligence bonus is inside gain_exp, and what it returns is
		# the true award, so the line below cannot over-promise.
		var xp_gained: int = int(Game.gain_exp(int(opponent_fighter.level) * 15))
		# He stays beaten for a day. The mark goes in before battle_ended, which
		# is what hands the area back, so the enemy standing there is already
		# marked when the player walks up to him again.
		Game.mark_enemy_beaten(String(opponent_fighter.name))
		# An opponent can name a flag to write on a win. Takeda's duel uses it
		# so his mission can tell a won duel from a lost one without the battle
		# knowing what a mission is.
		var win_flag: String = str(opponent_fighter.get("win_flag", ""))
		if not win_flag.is_empty():
			Game.set_flag(win_flag, true)
		_ui.refresh_player(player_fighter)

		await get_tree().create_timer(0.8).timeout
		if not is_inside_tree():
			return
		_say("Gained " + str(xp_gained) + " experience points!")

		await get_tree().create_timer(1.6).timeout
		if not is_inside_tree():
			return

		# THE LOOT: a won fight pays a little money and now and then an item, and
		# each line is said on its own so a bag that was full is not a mystery.
		var loot: Dictionary = ENEMY_LOOT.roll(String(opponent_fighter.name), int(opponent_fighter.level))
		var loot_lines: Array[String] = apply_loot(loot)
		for line: String in loot_lines:
			_say(line)
			await get_tree().create_timer(1.1).timeout
			if not is_inside_tree():
				return
		if not _level_text.is_empty():
			_say(_level_text)
			await get_tree().create_timer(1.8).timeout
			if not is_inside_tree():
				return
		Game.battle_ended.emit(true, xp_gained)
	else:
		_say("Defeat... " + str(player_fighter.name) + " lost.")
		await get_tree().create_timer(1.0).timeout
		if is_inside_tree():
			show_game_over()

## Pay a won fight's loot and say what it was. The money goes into the Wallet,
## so it lands on the statement like every other dollar, and the item goes into
## the bag. A full bag keeps nothing: the line says the item was left behind, so
## the player is never told a thing arrived that did not.
##
## STATIC ON PURPOSE: the reward is a plain function off the tree's own systems,
## so a test can pay one roll and read the wallet without playing a whole fight.
## The autoloads are found through the tree root, because a static function has
## no scene of its own to look from.
static func apply_loot(loot: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	var money: int = int(loot.get("cents", 0))
	var wallet: Node = _root_node("Wallet")
	if money > 0 and wallet != null:
		wallet.add(money, &"battle_loot")
		lines.append("Found " + String(wallet.format(money)) + ".")

	var item_id := StringName(str(loot.get("item", "")))
	if item_id == &"":
		return lines
	var db: Node = _root_node("ItemDB")
	var bag: Node = _root_node("Inventory")
	if db == null or bag == null:
		return lines
	var item = db.item(item_id)
	if item == null:
		return lines
	if int(bag.add_item(item, 1)) > 0:
		lines.append("No room for the %s. You left it." % item.display_name)
	else:
		lines.append("Picked up a %s." % item.display_name)
	return lines

static func _root_node(node_name: String) -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if not (loop is SceneTree):
		return null
	return (loop as SceneTree).root.get_node_or_null(node_name)

## Game grants the points; this line only says where they went, which is the one
## place a player learns the SKILLS screen exists.
func _on_level_gained(level: int, _levels: int) -> void:
	var stats: Node = get_node_or_null("/root/Stats")
	var points: int = int(stats.free_points) if stats != null else 0
	_level_text = "LEVEL %d!  %d SKILL POINTS TO SPEND (MENU > SKILLS)." % [level, points]

func show_game_over():
	_ui.show_game_over()
	Game.game_over.emit()

func _on_title_requested():
	Game.reset_run()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
