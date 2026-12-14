extends Node

## Checks the slot machine without a player: the strips, the exact return, and a
## real bet and payout through the Wallet and the screen.
##
## Run like the other tools (see /tmp/walk.sh): copied to tools_probe.gd, loaded
## as the SysProbe autoload, and read with `grep PROBE /tmp/slots.log`.

const MACHINE := preload("res://scripts/economy/slot_machine.gd")
const SLOT_SCREEN := preload("res://scripts/ui/slot_screen.gd")

var _fails: int = 0

func _ready() -> void:
	var machine = MACHINE.new()
	_check_strips(machine)
	_check_odds(machine)
	await _check_screen()
	print("PROBE ===== RESULT: %d problems =====" % _fails)
	get_tree().quit()

func _check_strips(machine) -> void:
	var reels: Array = machine.reels()
	var lengths: Array = []
	for reel in reels:
		lengths.append(reel.size())
	print("PROBE strips: %s" % [lengths])
	if lengths != [24, 24, 24]:
		_fail("strips are not three reels of 24")

	# One seven a reel is the jackpot's odds; a strip without one could never
	# pay it, and two would change the return.
	for index in reels.size():
		var reel: Array = reels[index]
		if reel.count(MACHINE.SEVEN) != 1:
			_fail("reel %d does not hold exactly one seven" % index)

## Every combination of the three strips, so the return is counted, not sampled.
func _check_odds(machine) -> void:
	var reels: Array = machine.reels()
	var spins: int = 0
	var paid: int = 0
	var wins: int = 0
	var jackpots: int = 0
	var best: int = 0
	for a in reels[0].size():
		for b in reels[1].size():
			for c in reels[2].size():
				var line: Array[int] = [machine.symbol_at(0, a), machine.symbol_at(1, b),
					machine.symbol_at(2, c)]
				var multiple: int = machine.payout(line)
				spins += 1
				paid += multiple
				best = maxi(best, multiple)
				if multiple > 0:
					wins += 1
				if multiple >= 400:
					jackpots += 1
	var rtp: float = float(paid) / float(spins)
	print("PROBE odds: %d combinations, %d paying, %d jackpot, best x%d" % [
		spins, wins, jackpots, best])
	print("PROBE odds: return to player %.4f, one win in %.1f spins, jackpot one in %d"
		% [rtp, float(spins) / float(wins), spins])
	if absf(rtp - 0.9187) > 0.001:
		_fail("return is %.4f, expected 0.9187" % rtp)
	if jackpots != 1:
		_fail("expected exactly one jackpot combination")

	if machine.payout([4, 4, 4]) != 8:
		_fail("three cherries does not pay 8")
	if machine.payout([4, 4, 5]) != 3:
		_fail("two cherries does not pay 3")
	if machine.payout([4, 1, 1]) != 1:
		_fail("one cherry does not pay 1")
	if machine.payout([5, 5, 1]) != 0:
		_fail("two coins pay something")

## Open the real screen, bet once and read the money back out of the Wallet.
func _check_screen() -> void:
	Wallet.set_balance(10000, &"probe")
	var screen = SLOT_SCREEN.new()
	screen.name = "SlotScreen"
	add_child(screen)
	screen.open()
	await get_tree().process_frame
	if not screen.visible:
		_fail("the screen did not open")
		return

	var strip: Texture2D = screen._reels[0]._strip.texture
	var strip_image: Image = strip.get_image()
	print("PROBE strip texture %s, format %d, pixel mid %s, corner %s" % [
		strip.get_size(), strip_image.get_format(), strip_image.get_pixel(48, 48),
		strip_image.get_pixel(2, 2)])
	# The second turn of the image is the first one again, or a landing that runs
	# a whole turn would show a different reel.
	for cell in 24:
		var first: Color = strip_image.get_pixel(48, cell * 96 + 40)
		var second: Color = strip_image.get_pixel(48, (cell + 24) * 96 + 40)
		if first != second:
			_fail("the strip's second turn differs at cell %d" % cell)
			break

	screen._on_bet()
	print("PROBE bet after one press: %s" % screen._bet_button.text)
	if screen._bet_now() != 200:
		_fail("BET did not step to $2")

	for step in 5:
		screen._on_bet()
	if screen._bet_now() != 200:
		_fail("BET did not wrap back to $2")

	var bet: int = screen._bet_now()
	var before: int = Wallet.get_balance()
	screen._on_spin()
	if not screen._spinning:
		_fail("the spin did not start")
	if Wallet.get_balance() != before - bet:
		_fail("the bet did not leave the wallet")

	# The spin runs on real timers: wait it out, then add up the money.
	await get_tree().create_timer(3.2).timeout
	var after: int = Wallet.get_balance()
	var line: Array[int] = []
	for index in 3:
		line.append(_symbol_on_the_line(screen, index))
	var expected: int = bet * screen._machine.payout(line)
	print("PROBE line: %s, paid %s, win shown %s" % [line, Wallet.format(screen.last_win_cents, true),
		screen._win_value.text])
	if screen._spinning:
		_fail("the reels are still turning")
	if expected != screen.last_win_cents:
		_fail("paid %d, the line is worth %d" % [screen.last_win_cents, expected])
	if after != before - bet + screen.last_win_cents:
		_fail("wallet %d does not match %d - %d + %d" % [
			after, before, bet, screen.last_win_cents])
	print("PROBE wallet %s -> %s" % [Wallet.format(before, true), Wallet.format(after, true)])

	screen.close()
	if screen.visible:
		_fail("the screen did not close")
	screen.queue_free()

## The symbol standing on the payline, read off the strip's own scroll, so the
## check looks at the picture the player sees and not at what the machine meant.
func _symbol_on_the_line(screen, reel_index: int) -> int:
	var reel = screen._reels[reel_index]
	# The payline is the middle of the window, and the window is two and a half
	# symbols tall, so the stop standing on the line sits 72 px down from the
	# strip's top edge. Read the picture, not what the machine meant to land.
	var stop: int = posmod(int(round((reel.scroll() + 72.0) / 96.0)), 24)
	return screen._machine.symbol_at(reel_index, stop)

func _fail(text: String) -> void:
	_fails += 1
	print("PROBE *** %s ***" % text)
