extends Node

## Checks THE BILL COMPANY: the fee and the interest on a missed Sunday, the
## countdown of missed weeks, the final notice, the sealed house, the town door
## that reads the seal, and the payment that opens it again.
##
## The numbers are the real ones from scripts/autoload/bills.gd, so this probe
## fails if a rule changes without the screens being told. THE NEW WEEK KEEPS
## COMING: each Sunday that passes adds the week that was missed plus the new
## one, so the wallet total is one week more than the charges alone:
##
##     miss 1   $500 carried + $50 fee + $28 interest, and a new $500 week = $1,078
##     miss 2   the lot below + $50 + $57, and a new $500 week           = $1,685
##     miss 3   the lot below + $50 + $87, FINAL NOTICE                   = $2,322
##     miss 4   the lot below + $50 + $119, HOUSE SEALED                  = $2,991
##
## HOW TO RUN, like the other probes in this folder:
##
##     cp project.godot ../.tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_bill_company.gd tools_probe.gd
##     timeout 200 ../.bin/godot --headless --path .
##     cp ../.tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

const RUN_COPY := preload("res://scripts/ui/run_copy.gd")

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	Game.reset_run()
	await get_tree().process_frame

	_check_first_miss()
	_check_escalation()
	_check_letter()
	await _check_sealed_door()
	await _check_house_inside()
	await _check_payment()
	_check_save_block()

	print("PROBE ===== RESULT: %d failed %s =====" % [
		_fails, "check" if _fails == 1 else "checks"])
	get_tree().quit()

## A new run owes one clean week. One Sunday missed adds the next week, the fee
## and the interest, and the words change to LATE.
func _check_first_miss() -> void:
	Bills.reset_bills()
	_want("a new run starts on time", Bills.stage() == Bills.Stage.ON_TIME)
	_want("a clean bill is $500", int(Bills.owed_cents()) == Bills.WEEKLY_CENTS)
	_want("a clean bill has no charges", String(Bills.charges_text()).is_empty())

	GameClock.advance_minutes(Bills.minutes_left())
	print("PROBE bill co: one miss -> %s, %s, fees %s, interest %s" % [
		Wallet.format(int(Bills.owed_cents())), Bills.due_text(),
		Wallet.format(int(Bills.late_fees_cents())), Wallet.format(int(Bills.interest_cents()))])
	_want("one miss is $1,078", int(Bills.owed_cents()) == 107800)
	_want("one miss is the $50 fee", int(Bills.late_fees_cents()) == Bills.LATE_FEE_CENTS)
	_want("one miss is $28 of interest", int(Bills.interest_cents()) == 2800)
	_want("one miss counts one week", Bills.late_weeks() == 1)
	_want("the chip says 1 WEEK LATE", Bills.due_text() == "1 WEEK LATE")
	_want("the charges are named", String(Bills.charges_text()) == "$50 LATE FEES + $28 INTEREST")
	_want("a late bill is not sealed", not Bills.is_foreclosed())

## Two more misses put the account on FINAL NOTICE, and the fourth seals it.
func _check_escalation() -> void:
	GameClock.advance_minutes(Bills.MINUTES_PER_WEEK)
	print("PROBE bill co: two misses -> %s, %s" % [
		Wallet.format(int(Bills.owed_cents())), Bills.due_text()])
	_want("two misses are $1,685", int(Bills.owed_cents()) == 168500)
	_want("two misses are two weeks", Bills.late_weeks() == 2)

	GameClock.advance_minutes(Bills.MINUTES_PER_WEEK)
	print("PROBE bill co: three misses -> %s, %s" % [
		Wallet.format(int(Bills.owed_cents())), Bills.due_text()])
	_want("three misses are $2,322", int(Bills.owed_cents()) == 232200)
	_want("three misses are FINAL NOTICE", Bills.stage() == Bills.Stage.FINAL)
	_want("the chip says FINAL NOTICE", String(Bills.due_text()).begins_with("FINAL NOTICE"))
	_want("the last warning is not a seal", not Bills.is_foreclosed())

	GameClock.advance_minutes(Bills.MINUTES_PER_WEEK)
	print("PROBE bill co: four misses -> %s, %s, sealed %s" % [
		Wallet.format(int(Bills.owed_cents())), Bills.due_text(), Bills.is_foreclosed()])
	_want("four misses are $2,991", int(Bills.owed_cents()) == 299100)
	_want("four misses seal the house", Bills.is_foreclosed())
	_want("four misses are SEALED", Bills.stage() == Bills.Stage.SEALED)
	_want("the chip says HOME SEALED", Bills.due_text() == "HOME SEALED")

## The letter in the mail is the company's, and it says the stage it is in.
func _check_letter() -> void:
	var body: String = RUN_COPY.body({"kind": &"bill"})
	print("PROBE bill co: the letter says '%s'" % body.replace("\n", " | "))
	_want("the letter is from THE BILL COMPANY", body.contains("THE BILL COMPANY"))
	_want("the letter says the house is sealed", body.contains("sealed"))
	_want("the letter names the fees", body.contains("LATE FEES") or body.contains("late fee"))
	_want("the letter does not call it rent", not body.to_lower().contains("rent"))

## The town door asks the account: a sealed door stays shut, and the scene does
## not change under him.
func _check_sealed_door() -> void:
	get_tree().change_scene_to_file("res://scenes/overworld.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	var map: Node = get_tree().current_scene
	if map == null:
		_want("the town loaded", false)
		return
	map._enter_theodore_house()
	await get_tree().process_frame
	var path: String = ""
	if get_tree().current_scene != null:
		path = String(get_tree().current_scene.scene_file_path)
	print("PROBE bill co: sealed door -> scene '%s'" % path)
	_want("a sealed door does not open the house", not path.ends_with("theodore_house.tscn"))

## A SAVE TAKEN INSIDE THE HOUSE: opening the house while it is sealed must put
## him back on the town doorstep, not let him sleep in it.
func _check_house_inside() -> void:
	_want("the house is still sealed for this check", Bills.is_foreclosed())
	get_tree().change_scene_to_file("res://scenes/theodore_house.tscn")
	for _frame in 5:
		await get_tree().process_frame
	var path: String = ""
	if get_tree().current_scene != null:
		path = String(get_tree().current_scene.scene_file_path)
	print("PROBE bill co: sealed house load -> scene '%s'" % path)
	_want("a sealed house sends him outside", path.ends_with("overworld.tscn"))

## Paying everything owed clears the streak, the fee and the interest, and the
## door opens on the next step.
func _check_payment() -> void:
	Wallet.set_balance(300000, &"probe")
	var before: int = Wallet.get_balance()
	var owed: int = int(Bills.owed_cents())
	_want("a sealed house can still be paid for", Bills.pay())
	_want("the wallet paid the whole bill", Wallet.get_balance() == before - owed)
	_want("nothing is owed", int(Bills.owed_cents()) == 0)
	_want("the seal is off", not Bills.is_foreclosed())
	_want("the streak is off", Bills.late_weeks() == 0)
	_want("the charges are cleared", String(Bills.charges_text()).is_empty())
	_want("the next week is due", Bills.due_text() == "NEXT ONE SUN NOON")

	var map: Node = get_tree().current_scene
	if map == null or not map.has_method("_enter_theodore_house"):
		_want("the town is still up", false)
		return
	map._enter_theodore_house()
	await get_tree().process_frame
	await get_tree().process_frame
	var path: String = ""
	if get_tree().current_scene != null:
		path = String(get_tree().current_scene.scene_file_path)
	print("PROBE bill co: paid door -> scene '%s'" % path)
	_want("a paid bill opens the door", path.ends_with("theodore_house.tscn"))

## The streak, the fees and the interest are in the save block, because a load
## must not be a way to walk back into a sealed house.
func _check_save_block() -> void:
	Bills.reset_bills()
	GameClock.advance_minutes(Bills.minutes_left())
	var block: Dictionary = Bills.save_data()
	var streak: int = Bills.late_weeks()
	var owed: int = int(Bills.owed_cents())
	var fees: int = int(Bills.late_fees_cents())
	Bills.reset_bills()
	_want("a reset clears the streak", Bills.late_weeks() == 0 and int(Bills.owed_cents()) == Bills.WEEKLY_CENTS)
	Bills.load_data(block)
	print("PROBE bill co: save block -> owed %s, late %d, fees %s" % [
		Wallet.format(int(Bills.owed_cents())), Bills.late_weeks(),
		Wallet.format(int(Bills.late_fees_cents()))])
	_want("the save block brings the bill back", Bills.late_weeks() == streak)
	_want("the save block brings the money back", int(Bills.owed_cents()) == owed)
	_want("the save block brings the fees back", int(Bills.late_fees_cents()) == fees)

func _want(label: String, ok: bool) -> void:
	if ok:
		print("PROBE ok: %s" % label)
		return
	_fails += 1
	print("PROBE *** %s ***" % label)
