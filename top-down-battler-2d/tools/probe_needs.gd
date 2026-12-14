extends Node

## Checks the three body meters: how they fall with the clock, what an empty one
## costs, what food and drink give back, what a night's sleep does, and that the
## numbers survive a save and a load.
##
## HOW TO RUN, like tools/playtest.gd:
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_needs.gd tools_probe.gd
##     $GODOT --headless --path .
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

var _failed: int = 0

func _ready() -> void:
	await get_tree().process_frame
	Game.reset_run()
	await get_tree().process_frame
	await get_tree().process_frame
	_check_start()
	_check_decay()
	_check_empty()
	_check_items()
	_check_sleep()
	await _check_bed()
	_check_save()
	var hud: Node = get_node_or_null("/root/Needs").hud
	print("PROBE needs: HUD '%s', chip %s at %s" % [
		hud.reading_text() if hud != null else "missing",
		hud.get_node("Panel").size if hud != null else Vector2.ZERO,
		hud.get_node("Panel").position if hud != null else Vector2.ZERO])
	print("PROBE ===== RESULT: %d failed %s =====" % [_failed, "check" if _failed == 1 else "checks"])
	get_tree().quit()

func _want(label: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("PROBE needs: %-34s %s (want %s) %s" % [label, str(got), str(want), "ok" if ok else "FAILED"])

## What a meter reads after `minutes` from `points`, at one point per `period`.
func _after(points: int, minutes: int, period: int) -> int:
	return clampi(points - floori(float(minutes) / float(period)), 0, Needs.MAX)

func _check_start() -> void:
	_want("a new run is fed", Needs.value(&"food"), 100)
	_want("a new run has drunk", Needs.value(&"drink"), 100)
	_want("a new run is rested", Needs.value(&"rest"), 100)
	_want("full meters walk at full speed", Needs.speed_scale(), 1.0)

func _check_decay() -> void:
	# Points fall at 14, 11 and 15 minutes, counted from the reset.
	GameClock.advance_minutes(14)
	_want("after 14 min: food", Needs.value(&"food"), _after(100, 14, Needs.FOOD_MINUTES))
	_want("after 14 min: drink", Needs.value(&"drink"), _after(100, 14, Needs.DRINK_MINUTES))
	_want("after 14 min: rest", Needs.value(&"rest"), _after(100, 14, Needs.REST_MINUTES))
	GameClock.advance_minutes(2)
	_want("after 16 min: rest", Needs.value(&"rest"), _after(100, 16, Needs.REST_MINUTES))
	# A long jump replays every minute, so nothing inside a sleep is skipped.
	GameClock.advance_minutes(24 * 60)
	_want("after a day: food", Needs.value(&"food"), _after(100, 1456, Needs.FOOD_MINUTES))
	_want("after a day: drink", Needs.value(&"drink"), _after(100, 1456, Needs.DRINK_MINUTES))
	_want("after a day: rest", Needs.value(&"rest"), _after(100, 1456, Needs.REST_MINUTES))
	print("PROBE needs: a full meter lasts %d h food, %d h drink, %d h rest" % [
		Needs.FOOD_MINUTES * Needs.MAX / 60, Needs.DRINK_MINUTES * Needs.MAX / 60,
		Needs.REST_MINUTES * Needs.MAX / 60])

func _check_empty() -> void:
	Needs.reset_needs()
	Needs.set_all(10, 10, 10)
	_want("under 25 is low", Needs.is_low(&"food"), true)
	_want("low is not empty", Needs.any_empty(), false)
	_want("low but not empty walks at speed", Needs.speed_scale(), 1.0)
	Needs.set_all(0, 0, 0)
	_want("an empty meter slows the walk", Needs.speed_scale(), 0.8)
	Game.player_stats["current_hp"] = 120
	GameClock.advance_minutes(Needs.STARVE_MINUTES)
	_want("an hour at zero costs HP", int(Game.player_stats["current_hp"]), 118)
	# Never to 0: the run ends in a fight, not by missing lunch.
	Game.player_stats["current_hp"] = 2
	GameClock.advance_minutes(2 * Needs.STARVE_MINUTES)
	_want("hunger stops at 1 HP", int(Game.player_stats["current_hp"]), 1)

func _check_items() -> void:
	Needs.set_all(10, 10, 10)
	var coffee: ItemData = ItemDB.item(&"lukewarm_coffee")
	print("PROBE needs: coffee said '%s'" % String(coffee.effect.apply({})))
	_want("coffee: drink", Needs.value(&"drink"), 45)
	_want("coffee: food untouched", Needs.value(&"food"), 10)
	var donut: ItemData = ItemDB.item(&"stale_donut")
	donut.effect.apply({})
	_want("donut: food", Needs.value(&"food"), 35)
	var can: ItemData = ItemDB.item(&"energy_drink")
	can.effect.apply({})
	_want("energy drink: rest", Needs.value(&"rest"), 25)

func _check_sleep() -> void:
	Needs.reset_needs()
	Needs.set_all(90, 90, 40)
	Game.player_stats["current_hp"] = 120
	GameClock.set_time(22, 0)
	_want("a night says", Needs.sleep_in_bed(), "SLEPT 8 HOURS")
	_want("a night is eight hours", int(GameClock.hour), 6)
	_want("a night fills rest", Needs.value(&"rest"), 100)
	_want("the night costs food", Needs.value(&"food"),
		_after(90, Needs.SLEEP_MINUTES, Needs.FOOD_MINUTES) - Needs.SLEEP_FOOD_COST)
	_want("the night costs drink", Needs.value(&"drink"),
		_after(90, Needs.SLEEP_MINUTES, Needs.DRINK_MINUTES) - Needs.SLEEP_DRINK_COST)
	# The same eight hours at any hour, so no nap jumps over a whole day.
	Needs.reset_needs()
	Needs.set_all(0, 50, 50)
	Game.player_stats["current_hp"] = 120
	GameClock.set_time(15, 0)
	Needs.sleep_in_bed()
	_want("a 3 PM nap ends at 11 PM", int(GameClock.hour), 23)
	_want("a hungry night costs no HP", int(Game.player_stats["current_hp"]), 120)

## The bed is in the house, not in a menu: the hero has to stand at it, and a
## press by the front door does nothing.
func _check_bed() -> void:
	get_tree().change_scene_to_file("res://scenes/theodore_house.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	var scene: Node = get_tree().current_scene
	Needs.set_all(60, 60, 40)
	GameClock.set_time(22, 0)
	scene.player.global_position = scene._map_to_world(scene.BED_MAP)
	await _press_interact()
	_want("the bed sleeps the hero", int(GameClock.hour), 6)
	_want("the bed fills rest", Needs.value(&"rest"), 100)

	Needs.set_all(60, 60, 40)
	GameClock.set_time(22, 0)
	scene.player.global_position = scene._map_to_world(scene.ENTRY_MAP)
	await _press_interact()
	_want("a press by the door does not sleep", int(GameClock.hour), 22)

func _press_interact() -> void:
	var down := InputEventKey.new()
	down.keycode = KEY_SPACE
	down.physical_keycode = KEY_SPACE
	down.pressed = true
	Input.parse_input_event(down)
	await get_tree().process_frame
	var up := InputEventKey.new()
	up.keycode = KEY_SPACE
	up.physical_keycode = KEY_SPACE
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().process_frame
	await get_tree().process_frame

func _check_save() -> void:
	Needs.set_all(41, 42, 43)
	SaveSystem.save_game()
	Needs.set_all(5, 5, 5)
	SaveSystem.load_game()
	_want("save keeps food", Needs.value(&"food"), 41)
	_want("save keeps drink", Needs.value(&"drink"), 42)
	_want("save keeps rest", Needs.value(&"rest"), 43)
