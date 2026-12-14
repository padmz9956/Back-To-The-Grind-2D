extends Node

## Checks the office's stamp desk: the job's rules on their own, the desk solid,
## the floor in front of it reachable from the door, the interact key opening the
## desk there and nowhere else, office hours keeping it shut at three in the
## morning, and a played shift paying the wallet, the XP and the clock exactly
## what the rules say.
##
## The pay rule is read from scripts/economy/stamp_job.gd, the same script the
## screen judges with, so the numbers cannot drift apart.
##
## HOW TO RUN (there is no display on the build machine, so start Xvfb first):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_stamp.gd tools_probe.gd
##     DISPLAY=:99 $GODOT --path . --display-driver x11 --rendering-driver vulkan --audio-driver Dummy
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid
##
## Prints lines starting with PROBE. Nothing in the game references it.

const GRID := preload("res://tools/walk_grid.gd")
const JOB := preload("res://scripts/economy/stamp_job.gd")
const SHOT_DIR := "/workspace/chats/d51f7dc8157b364d2a6a4c34/snapshots"

## The middle of the desk cluster on the right of the floor plan, so the probe
## walks into the piece the station stands at.
const DESK_CENTRE_MAP := Vector2(640, 377)

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	_check_rules()
	await _check_desk()
	print("PROBE ===== RESULT: %d failed checks =====" % _fails)
	get_tree().quit()

## The rules with no screen at all: the judge's three bands, and what each kind
## of shift pays.
func _check_rules() -> void:
	var job = JOB.new()
	job.roll_band()
	var centre: float = job.band_centre()
	var perfect: bool = job.judge(centre) == JOB.Result.PERFECT
	var good: bool = job.judge(centre + JOB.BULLSEYE) == JOB.Result.GOOD
	var miss: bool = job.judge(centre + JOB.BAND) == JOB.Result.MISS
	print("PROBE rules: band at %.2f, centre PERFECT %s, edge GOOD %s, outside MISS %s" % [
		centre, perfect, good, miss])
	if not (perfect and good and miss):
		_fails += 1
		print("PROBE rules *** the judge does not read the three bands ***")

	var clean: int = JOB.pay_for([JOB.Result.PERFECT, JOB.Result.PERFECT, JOB.Result.PERFECT])
	var plain: int = JOB.pay_for([JOB.Result.GOOD, JOB.Result.GOOD, JOB.Result.GOOD])
	var nothing: int = JOB.pay_for([JOB.Result.MISS, JOB.Result.MISS, JOB.Result.MISS])
	print("PROBE rules: three clean stamps %s, three stamped %s, three smudged %s, XP %d" % [
		Wallet.format(clean), Wallet.format(plain), Wallet.format(nothing),
		JOB.xp_for([JOB.Result.PERFECT, JOB.Result.PERFECT, JOB.Result.PERFECT])])
	if clean != 3 * (JOB.PAY_PER_SHEET_CENTS + JOB.PERFECT_PAY_CENTS) \
			or plain != 3 * JOB.PAY_PER_SHEET_CENTS or nothing != 0:
		_fails += 1
		print("PROBE rules *** the sheet pay is not the job's own numbers ***")
	if JOB.MINUTES_PER_SHIFT != 60:
		_fails += 1
		print("PROBE rules *** a shift is not one hour on the clock ***")

	# THE DAY'S BUDGET: two shifts at the full rate, one at half, then shut. The
	# cap is the number that keeps the desk from being the week's whole income.
	var rates: PackedStringArray = []
	for shift in [1, 2, 3, 4]:
		rates.append("shift %d x%.2f" % [shift, JOB.shift_scale(shift)])
	var half_pay: int = JOB.shift_cents(
			[JOB.Result.PERFECT, JOB.Result.PERFECT, JOB.Result.PERFECT], JOB.HALF_PAY_SHIFT)
	print("PROBE cap: %s, three clean stamps at the half shift %s, can work 2 %s, 3 %s" % [
		", ".join(rates), Wallet.format(half_pay), str(JOB.can_work(2)), str(JOB.can_work(3))])
	var full_shift: int = 3 * (JOB.PAY_PER_SHEET_CENTS + JOB.PERFECT_PAY_CENTS)
	var cap_ok: bool = JOB.shift_scale(1) == 1.0 and JOB.shift_scale(2) == 1.0 \
			and JOB.shift_scale(JOB.HALF_PAY_SHIFT) == JOB.HALF_PAY_SCALE \
			and JOB.shift_scale(JOB.MAX_SHIFTS_PER_DAY + 1) == 0.0 \
			and JOB.can_work(JOB.MAX_SHIFTS_PER_DAY - 1) \
			and not JOB.can_work(JOB.MAX_SHIFTS_PER_DAY) \
			and half_pay == roundi(float(full_shift) * JOB.HALF_PAY_SCALE)
	if not cap_ok:
		_fails += 1
		print("PROBE cap *** the day is not two full shifts and one half pay ***")

	# Office hours: 9 AM up to, but not including, 5 PM, Monday to Friday.
	var hours: PackedStringArray = []
	for hour in [3, 8, 9, 14, 16, 17, 22]:
		hours.append("%d %s" % [hour,
				"OPEN" if JOB.is_open(hour, 0, GameClock.Weekday.WEDNESDAY) else "SHUT"])
	print("PROBE hours: %s" % ", ".join(hours))
	if not (JOB.is_open(9, 0, GameClock.Weekday.MONDAY)
			and JOB.is_open(16, 0, GameClock.Weekday.FRIDAY)
			and not JOB.is_open(8, 0, GameClock.Weekday.WEDNESDAY)
			and not JOB.is_open(17, 0, GameClock.Weekday.WEDNESDAY)
			and not JOB.is_open(3, 0, GameClock.Weekday.WEDNESDAY)):
		_fails += 1
		print("PROBE hours *** the desk's hours are not 9 AM to 5 PM ***")
	# The last shift starts at 4 PM: at 4:30 there is no hour left before closing.
	var at_four: bool = JOB.is_open(16, 0, GameClock.Weekday.WEDNESDAY)
	var at_half_four: bool = JOB.is_open(16, 30, GameClock.Weekday.WEDNESDAY)
	print("PROBE hours: 4 PM open %s, 4:30 PM open %s, last shift %s" % [
		at_four, at_half_four, JOB.last_start_text()])
	if not at_four or at_half_four:
		_fails += 1
		print("PROBE hours *** a shift can start with no hour left before closing ***")
	# The weekend: 10 AM is open on a weekday, so it must be shut on both days.
	var weekend: PackedStringArray = []
	for weekday in [GameClock.Weekday.SATURDAY, GameClock.Weekday.SUNDAY]:
		weekend.append("day %d %s" % [weekday,
				"OPEN" if JOB.is_open(10, 0, weekday) else "SHUT"])
	print("PROBE hours: 10 AM at the weekend %s" % ", ".join(weekend))
	if JOB.is_open(10, 0, GameClock.Weekday.SATURDAY) \
			or JOB.is_open(10, 0, GameClock.Weekday.SUNDAY):
		_fails += 1
		print("PROBE hours *** the desk opens at the weekend ***")

func _check_desk() -> void:
	get_tree().change_scene_to_file("res://scenes/office.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	var scene: Node = get_tree().current_scene
	var map: Sprite2D = scene.get_node("Map")
	var walls: Node = scene.get_node("Walls")
	var player: CharacterBody2D = scene.get_node("Player")
	var world: Vector2 = (map.texture.get_size() as Vector2) * map.scale
	var station: Vector2 = scene.STAMP_DESK * map.scale
	var g: Dictionary = GRID.grid(world, walls)
	var seen: PackedByteArray = GRID.flood(g, player.global_position)
	var cell: Vector2i = GRID.cell_of(station, g)
	var reach: bool = seen[cell.y * g.cols + cell.x] == 1
	var solid: bool = walls.is_blocked(DESK_CENTRE_MAP * map.scale)
	print("PROBE desk: station %s at %s, floor %s, reachable from the door %s, desk solid %s" % [
		scene.STAMP_DESK, station.round(), not walls.is_blocked(station), reach, solid])
	if not reach:
		_fails += 1
		print("PROBE desk *** the station is not floor he can reach ***")
	if walls.is_blocked(station):
		_fails += 1
		print("PROBE desk *** the station is inside the desk ***")
	if not solid:
		_fails += 1
		print("PROBE desk *** the desk can be walked over ***")

	# Office hours: at three in the morning the desk is shut, and the banner says
	# so instead of leaving the hero pressing a desk that does nothing.
	GameClock.set_time(3, 0)
	player.global_position = station
	player.facing_direction = Vector2.UP
	await get_tree().process_frame
	await _press_interact()
	var shut: bool = not scene._stamp_screen.visible
	var hint: bool = scene._level_title != null and scene._level_title.visible
	print("PROBE hours: at %s the desk opens %s, banner up %s" % [
		GameClock.time_text(), not shut, hint])
	if not shut:
		_fails += 1
		print("PROBE hours *** the desk took a shift at three in the morning ***")
	if not hint:
		_fails += 1
		print("PROBE hours *** a shut desk said nothing ***")
	await _shoot("office_stamp_shut")
	# The shut test left the clock at 3 AM, so this is a weekend morning. Monday
	# is the next office day: one day on, then forward to 10 AM, which is inside
	# office hours, so the desk opens from here on.
	GameClock.advance_hours(24)
	GameClock.advance_to(10, 0)

	# Away from the desk the interact key must do nothing: the station is the only
	# place the job is offered.
	player.global_position = scene._map_to_world(scene.ENTRY_MAP)
	await get_tree().process_frame
	await _press_interact()
	var far_open: bool = scene._stamp_screen.visible
	print("PROBE desk: interact at the door opens the desk %s" % far_open)
	if far_open:
		_fails += 1
		print("PROBE desk *** the desk opened away from the station ***")

	# At the station it opens, and the screen holds the clock.
	player.global_position = station
	player.facing_direction = Vector2.UP
	await get_tree().process_frame
	await _press_interact()
	var screen: Control = scene._stamp_screen
	print("PROBE desk: interact at the station opens the desk %s, sheet %d of %d" % [
		screen.visible, screen._results.size() + 1, JOB.SHEETS])
	if not screen.visible:
		_fails += 1
		print("PROBE desk *** the desk did not open at the station ***")
		return
	if not GameClock.is_time_blocked():
		_fails += 1
		print("PROBE desk *** the clock still runs under the desk ***")

	await _shoot("office_stamp_desk")

	# A shift, played with presses: each sheet is stamped when the marker is on
	# the middle of the band, which the judge must pay for.
	var before_money: int = Wallet.get_balance()
	var before_minutes: int = GameClock.total_minutes()
	Game.player_stats["exp"] = 0
	Game.player_stats["level"] = 1
	Stats.sync_max_hp()
	for sheet in JOB.SHEETS:
		var wait: int = 0
		while not screen._live and wait < 240:
			await get_tree().process_frame
			wait += 1
		var tries: int = 0
		while screen._live and tries < 600:
			if absf(screen._marker - screen._job.band_centre()) <= JOB.BULLSEYE * 0.25:
				break
			await get_tree().process_frame
			tries += 1
		var button: Button = screen._stamp_button
		button.grab_focus()
		await _press_interact()
		print("PROBE shift: sheet %d -> %s, marker %.2f, band %.2f, toast '%s'" % [
			sheet + 1, _result_name(screen._results[sheet]) if screen._results.size() > sheet else "none",
			screen._marker, screen._job.band_centre(), screen._toast.text])
	# The pay lands after the beat the last sheet shows its result for.
	var frames: int = 0
	while not screen._paid and frames < 240:
		await get_tree().process_frame
		frames += 1

	var paid: int = JOB.shift_cents(screen._results, screen.shift_number)
	var xp: int = JOB.xp_for(screen._results)
	var money: int = Wallet.get_balance() - before_money
	var minutes: int = GameClock.total_minutes() - before_minutes
	print("PROBE shift: %s -> paid %s, %d XP (awarded %d), %d minutes, toast '%s'" % [
		_results_text(screen._results), Wallet.format(paid), xp, screen.last_xp,
		minutes, screen._toast.text])
	if screen._results.size() != JOB.SHEETS:
		_fails += 1
		print("PROBE shift *** %d sheets of %d ***" % [screen._results.size(), JOB.SHEETS])
	if money != paid:
		_fails += 1
		print("PROBE shift *** the wallet moved %s, the sheets pay %s ***" % [
			Wallet.format(money), Wallet.format(paid)])
	if screen.last_xp != Stats.experience_award(xp) \
			or int(Game.player_stats["exp"]) != Stats.experience_award(xp):
		_fails += 1
		print("PROBE shift *** paid %d XP, the sheet's bonus says %d ***" % [
			screen.last_xp, Stats.experience_award(xp)])
	if minutes != JOB.MINUTES_PER_SHIFT:
		_fails += 1
		print("PROBE shift *** the clock moved %d minutes, want %d ***" % [
			minutes, JOB.MINUTES_PER_SHIFT])

	# The way out: LEAVE closes and gives the screen and the clock back. The
	# screen's TimeBlock follows the screen's visibility on its own frame, so the
	# clock is read a frame after the screen is gone.
	await _press_interact()
	var after: int = 0
	while screen.visible and after < 60:
		await get_tree().process_frame
		after += 1
	for _frame in 2:
		await get_tree().process_frame
	print("PROBE desk: LEAVE closed the desk %s, clock held %s, office running %s" % [
		not screen.visible, GameClock.is_time_blocked(), scene.is_processing()])
	if screen.visible or GameClock.is_time_blocked():
		_fails += 1
		print("PROBE desk *** the desk or the clock did not let go ***")

	# The shift that was just paid is one of the day's three.
	print("PROBE cap: shifts today %d of %d, flag day %s" % [
		scene.shifts_today(), JOB.MAX_SHIFTS_PER_DAY, str(Game.flags.get(scene.SHIFT_DAY_FLAG))])
	if scene.shifts_today() != 1:
		_fails += 1
		print("PROBE cap *** a paid shift did not count against the day ***")

func _result_name(result: int) -> String:
	match result:
		JOB.Result.PERFECT:
			return "PERFECT"
		JOB.Result.GOOD:
			return "STAMPED"
	return "SMUDGED"

func _results_text(results: Array[int]) -> String:
	var parts: PackedStringArray = []
	for result in results:
		parts.append(_result_name(result))
	return ", ".join(parts)

func _press_interact() -> void:
	# Both codes, the way tools/playtest.gd presses: the game's "interact" action
	# reads the physical key and the buttons' ui_accept reads the keycode.
	var down := InputEventKey.new()
	down.physical_keycode = KEY_SPACE
	down.keycode = KEY_SPACE
	down.pressed = true
	Input.parse_input_event(down)
	await get_tree().process_frame
	var up := InputEventKey.new()
	up.physical_keycode = KEY_SPACE
	up.keycode = KEY_SPACE
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().process_frame

func _shoot(shot_name: String) -> void:
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [SHOT_DIR, shot_name])
