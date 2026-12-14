extends Node

## Checks the loot a won fight leaves: the table for the two enemies in the
## world, the money range, the one-in-four item chance, the fallback for an
## enemy with no block, and the wallet, the bag and the lines that pay it.
##
## HOW TO RUN, like the other probes in this folder:
##
##     cp project.godot ../.tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_battle_loot.gd tools_probe.gd
##     timeout 200 ../.bin/godot --headless --path .
##     cp ../.tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

const LOOT := preload("res://scripts/battle/enemy_loot.gd")
const BATTLE := preload("res://scripts/battle_controller.gd")
const WORLD := preload("res://scripts/overworld_controller.gd")

## Enough rolls to tell a 1-in-4 chance from 1-in-20, fast enough for a probe.
const ROLLS: int = 4000

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	Game.reset_run()
	await get_tree().process_frame

	_check_table()
	_check_money()
	_check_items()
	_check_fallback()
	_check_payout()

	print("PROBE ===== RESULT: %d failed %s =====" % [
		_fails, "check" if _fails == 1 else "checks"])
	get_tree().quit()

## Both enemies in the world have a block, under the name their stats give. A
## rename in the world without a rename here would leave the fight paying only
## the fallback, and this check is what catches that.
func _check_table() -> void:
	var names: Array[String] = [
		String(WORLD.HOODLUM_STATS["name"]),
		String(WORLD.BRAWLER_STATS["name"]),
	]
	for name: String in names:
		var block: Dictionary = LOOT.table_for(name, 1)
		var items: Array = block.get("items", [])
		_want("%s has a loot block" % name, not items.is_empty())
		for id: Variant in items:
			_want("the item %s exists" % String(id), ItemDB.item(StringName(str(id))) != null)
	_want("the Hoodlum pays $5 to $12",
		int(LOOT.table_for("Hoodlum", 1)["min_cents"]) == 500
		and int(LOOT.table_for("Hoodlum", 1)["max_cents"]) == 1200)
	_want("the Street Fighter pays $8 to $18",
		int(LOOT.table_for("Street Fighter", 1)["min_cents"]) == 800
		and int(LOOT.table_for("Street Fighter", 1)["max_cents"]) == 1800)

## Every roll is inside the range, and every roll is whole dollars, so the line
## reads "$9" and never "$9.37".
func _check_money() -> void:
	for enemy: String in ["Hoodlum", "Street Fighter"]:
		var low: int = int(LOOT.table_for(enemy, 1)["min_cents"])
		var high: int = int(LOOT.table_for(enemy, 1)["max_cents"])
		var rng := RandomNumberGenerator.new()
		rng.seed = 20251214
		var seen: Dictionary = {}
		var outside: int = 0
		var cents_odd: int = 0
		for i in 400:
			var cents: int = int(LOOT.roll(enemy, 1, rng)["cents"])
			seen[cents] = true
			if cents < low or cents > high:
				outside += 1
			if cents % 100 != 0:
				cents_odd += 1
		print("PROBE loot: %s -> %d different amounts in $%d..$%d" % [
			enemy, seen.size(), low / 100, high / 100])
		_want("%s pays inside his range" % enemy, outside == 0)
		_want("%s pays whole dollars" % enemy, cents_odd == 0)
		_want("%s pays more than one amount" % enemy, seen.size() > 2)

## One in four fights drops one item, and always one of that enemy's own items.
func _check_items() -> void:
	for enemy: String in ["Hoodlum", "Street Fighter"]:
		var allowed: Array = LOOT.table_for(enemy, 1)["items"]
		var rng := RandomNumberGenerator.new()
		rng.seed = 777
		var drops: int = 0
		var wrong: int = 0
		for i in ROLLS:
			var item := StringName(str(LOOT.roll(enemy, 1, rng)["item"]))
			if item == &"":
				continue
			drops += 1
			if not allowed.has(item):
				wrong += 1
		var rate: float = float(drops) / float(ROLLS)
		print("PROBE loot: %s dropped an item %d times in %d (%.0f%%)" % [
			enemy, drops, ROLLS, rate * 100.0])
		# A quarter either way: loose enough to be random, tight enough to catch
		# a chance that was wired to always or never.
		_want("%s drops an item about one fight in four" % enemy, rate > 0.18 and rate < 0.32)
		_want("%s only drops his own items" % enemy, wrong == 0)

## An enemy with no block still pays something, and never drops an item he has
## no list for.
func _check_fallback() -> void:
	var block: Dictionary = LOOT.table_for("Some New Enemy", 3)
	print("PROBE loot: a new enemy at level 3 pays $%d..$%d" % [
		int(block["min_cents"]) / 100, int(block["max_cents"]) / 100])
	_want("a new enemy falls back to his level",
		int(block["min_cents"]) == 600 and int(block["max_cents"]) == 1200)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var items: int = 0
	for i in 200:
		if StringName(str(LOOT.roll("Some New Enemy", 3, rng)["item"])) != &"":
			items += 1
	_want("a new enemy drops no item", items == 0)

## The reward itself: the money reaches the wallet and the statement, the item
## reaches the bag, and the lines say both.
func _check_payout() -> void:
	Wallet.set_balance(10000, &"probe")
	var before: int = Wallet.get_balance()
	var bags_before: int = Inventory.count_item(&"stale_donut")
	var lines: Array[String] = BATTLE.apply_loot({"cents": 900, "item": &"stale_donut"})
	print("PROBE loot: paid out -> wallet %s, lines %s" % [
		Wallet.money_text(), str(lines)])
	_want("the money is in the wallet", Wallet.get_balance() == before + 900)
	_want("the money line is one line", lines.size() >= 1 and lines[0] == "Found $9.")
	_want("the item is in the bag", Inventory.count_item(&"stale_donut") == bags_before + 1)
	_want("the item line names it", lines.size() >= 2 and lines[1].contains("Stale Donut"))
	var newest: Array[Dictionary] = Wallet.get_transactions(1)
	_want("the statement records the fight",
		newest.size() == 1 and StringName(newest[0]["reason"]) == &"battle_loot")

	# Nothing to pay and nothing to carry: no line, no change.
	var quiet: Array[String] = BATTLE.apply_loot({"cents": 0, "item": &""})
	_want("an empty roll says nothing", quiet.is_empty())

func _want(label: String, ok: bool) -> void:
	if ok:
		print("PROBE ok: %s" % label)
		return
	_fails += 1
	print("PROBE *** %s ***" % label)
