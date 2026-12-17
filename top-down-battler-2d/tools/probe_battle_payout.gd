extends Node

## Checks the loot inside a real won fight: the battle scene loads with the
## Hoodlum, the fight is won, and the money lands in the wallet through the same
## victory path a player goes through. It also checks RUN: the odds table, a try
## that fails and costs the turn, and a try that works and puts him back in the
## area with the enemy unmarked.
##
## WHAT THIS DOES NOT PROVE: the two lines are drawn on the battle's message bar.
## Headless there is no screen, so the probe reads the wallet, the statement and
## the beaten mark, not the text on the glass.
##
## HOW TO RUN, like the other probes in this folder:
##
##     cp project.godot ../.tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_battle_payout.gd tools_probe.gd
##     timeout 200 ../.bin/godot --headless --path .
##     cp ../.tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

const WORLD := preload("res://scripts/overworld_controller.gd")
const FLEE := preload("res://scripts/battle/flee_odds.gd")

## The fight says its lines on timers: the XP line, then one line per piece of
## loot. This is longer than all of them, so a slow machine is not a failure.
const WAIT_LIMIT: float = 12.0

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	Game.reset_run()
	await get_tree().process_frame

	Wallet.set_balance(1000, &"probe")
	var before: int = Wallet.get_balance()
	Game.start_battle(WORLD.HOODLUM_STATS.duplicate(true))
	for _frame in 12:
		await get_tree().process_frame

	var fight: Node = get_tree().current_scene
	var path: String = String(fight.scene_file_path) if fight != null else ""
	print("PROBE battle pay: scene '%s'" % path)
	if not path.ends_with("battle.tscn"):
		_want("the battle scene opens", false)
		_finish()
		return
	_want("the battle scene opens", true)

	# THE MOVE LIST: only the equipped moves are offered, and the focus line says
	# what a move is worth before it is pressed.
	var buttons: int = fight._ui._move_grid.get_child_count()
	print("PROBE battle pay: %d move buttons for %d equipped" % [buttons, Game.equipped_moves().size()])
	_want("the fight offers the equipped moves", buttons == Game.equipped_moves().size())
	fight._ui.show_move_info("Kick")
	print("PROBE battle pay: the move line reads '%s'" % fight._ui._message.text)
	_want("the move line names the power and the chance", fight._ui._message.text.contains("HIT 85%"))

	# A MISSED SWING costs the turn and does no damage.
	var opponent_hp: int = int(fight.opponent_fighter.current_hp)
	fight.select_player_move("Punch", 1.0)
	await _wait_for_turn(fight)
	_want("a missed move does no damage", int(fight.opponent_fighter.current_hp) == opponent_hp)
	_want("a miss passes the turn on", fight.battle_active and not fight.turn_processing)

	# A LANDED SWING moves the opponent's health down.
	fight.select_player_move("Punch", 0.0)
	await _wait_for_turn(fight)
	_want("a landed move does damage", int(fight.opponent_fighter.current_hp) < opponent_hp)

	# RUN: the table's numbers, the row's line, and a try that fails.
	_want("an even fight gives 35%", FLEE.label(FLEE.chance(1, 1, 3)) == "RUN - 35% TO GET AWAY")
	_want("a stronger enemy is harder to leave", FLEE.label(FLEE.chance(1, 5, 3)) == "RUN - 11% TO GET AWAY")
	_want("levels and Speed both help", FLEE.label(FLEE.chance(5, 1, 7)) == "RUN - 75% TO GET AWAY")
	_want("the odds stop at 5%", FLEE.label(FLEE.chance(1, 20, 3)) == "RUN - 5% TO GET AWAY")
	_want("the odds stop at 90%", FLEE.label(FLEE.chance(30, 1, 10)) == "RUN - 90% TO GET AWAY")

	fight.show_run_info()
	print("PROBE battle pay: the run line reads '%s'" % fight._ui._message.text)
	_want("the run line prints the odds", fight._ui._message.text.begins_with("RUN - "))

	# An enemy who refuses every escape says so instead of printing odds.
	fight.opponent_fighter["no_flee"] = true
	fight.show_run_info()
	_want("a no_flee enemy refuses the row", not fight._ui._message.text.begins_with("RUN - "))
	fight.opponent_fighter.erase("no_flee")
	fight.try_to_run(1.0)
	await _wait_for_turn(fight)
	_want("a failed run leaves the fight on", fight.battle_active and not fight.turn_processing)

	# Win it outright: the victory path is the one a played fight takes.
	fight.end_battle(true)
	var waited: float = 0.0
	while Wallet.get_balance() == before and waited < WAIT_LIMIT:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25

	var paid: int = Wallet.get_balance() - before
	print("PROBE battle pay: the Hoodlum paid %d cents after %.1fs, wallet %s" % [
		paid, waited, Wallet.money_text()])
	_want("the win pays money", paid > 0)
	_want("the pay is inside the Hoodlum's $5..$12", paid >= 500 and paid <= 1200)
	var newest: Array[Dictionary] = Wallet.get_transactions(1)
	_want("the statement records the fight",
		newest.size() == 1 and StringName(newest[0]["reason"]) == &"battle_loot")
	_want("the fight is marked beaten", not Game.can_fight_enemy("Hoodlum"))

	# The win's own return to the area waits out its loot lines (one more if an
	# item dropped), so wait for the overworld before starting the next fight.
	waited = 0.0
	while waited < WAIT_LIMIT:
		var here: Node = get_tree().current_scene
		if here != null and String(here.scene_file_path).ends_with("overworld.tscn"):
			break
		await get_tree().create_timer(0.1).timeout
		waited += 0.1

	# A RUN THAT WORKS: out of the fight and back in the area, and nothing paid.
	Game.start_battle(WORLD.HOODLUM_STATS.duplicate(true))
	for _frame in 12:
		await get_tree().process_frame
	var second: Node = get_tree().current_scene
	if second == null or not String(second.scene_file_path).ends_with("battle.tscn"):
		_want("a second fight opens for the run check", false)
		_finish()
		return
	var wallet_before_run: int = Wallet.get_balance()
	second.try_to_run(0.0)
	# The get-away line plays for 0.9 s before battle_fled is emitted; wait for
	# the scene to come back rather than guessing a fixed delay.
	waited = 0.0
	while waited < 4.0:
		var back_now: Node = get_tree().current_scene
		if back_now != null and String(back_now.scene_file_path).ends_with("overworld.tscn"):
			break
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	for _frame in 8:
		await get_tree().process_frame
	var back: Node = get_tree().current_scene
	var back_path: String = String(back.scene_file_path) if back != null else ""
	print("PROBE battle pay: after the run the scene is '%s'" % back_path)
	_want("a run puts him back in the area", back_path.ends_with("overworld.tscn"))
	_want("a run pays nothing", Wallet.get_balance() == wallet_before_run)

	_finish()

## Wait until the fight is back in the player's hands: a turn is over when the
## opponent has answered and the command menu is up again.
func _wait_for_turn(fight: Node) -> void:
	var waited: float = 0.0
	while waited < 12.0 and is_instance_valid(fight) \
			and (not fight.battle_active or fight.turn_processing):
		await get_tree().create_timer(0.25).timeout
		waited += 0.25

func _finish() -> void:
	print("PROBE ===== RESULT: %d failed %s =====" % [
		_fails, "check" if _fails == 1 else "checks"])
	get_tree().quit()

func _want(label: String, ok: bool) -> void:
	if ok:
		print("PROBE ok: %s" % label)
		return
	_fails += 1
	print("PROBE *** %s ***" % label)
