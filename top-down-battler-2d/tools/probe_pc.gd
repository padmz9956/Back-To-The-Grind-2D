extends Node

## Checks the computer in Theodore's bedroom: that the hero can stand at the desk
## and reach it, that interact opens the screen, that the desktop is laid out
## with its apps, and that Esc shuts it and hands the clock back.
##
## Run like the other probes: copy this file over tools_probe.gd, add it as the
## SysProbe autoload, and run Godot headless.

const GRID := preload("res://tools/walk_grid.gd")
const PC := preload("res://scripts/ui/pc_screen.gd")
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")
const STAMP_JOB := preload("res://scripts/economy/stamp_job.gd")
const RUN := preload("res://scripts/ui/run_copy.gd")

var _failed: int = 0
var _blocks: Array[StringName] = []
var _unblocks: Array[StringName] = []

func _ready() -> void:
	await get_tree().process_frame
	EventBus.time_block_requested.connect(func(reason: StringName) -> void: _blocks.append(reason))
	EventBus.time_unblock_requested.connect(func(reason: StringName) -> void: _unblocks.append(reason))
	await _run()
	print("PROBE pc: %d failed" % _failed)
	get_tree().quit()

## A press of Esc, the way the screen sees one.
func esc_event() -> InputEventAction:
	var event := InputEventAction.new()
	event.action = "ui_cancel"
	event.pressed = true
	return event

func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
	print("PROBE pc: %s %s" % ["ok  " if ok else "FAIL", what])

func _run() -> void:
	Game.reset_run()
	# Mid-morning, so the screen has a time to show that is not the start one.
	GameClock.set_time(10, 0)

	get_tree().change_scene_to_file("res://scenes/theodore_house.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	var scene: Node = get_tree().current_scene
	_check(scene != null and scene.name == "TheodoreHouse", "the house opens")

	var screen: Control = scene._pc_screen
	_check(screen != null, "the house builds the computer screen")
	if screen == null:
		return
	_check(not screen.visible, "the screen starts shut")

	# The spot stated in the house script must be a place he can stand.
	var walls: Node = scene.walls
	var world: Vector2 = scene.map_sprite.texture.get_size() * scene.map_sprite.scale
	var grid: Dictionary = GRID.grid(world, walls)
	var seen: PackedByteArray = GRID.flood(grid, scene.player.global_position)
	var cell: Vector2i = GRID.cell_of(scene._map_to_world(scene.PC_MAP), grid)
	var reachable: bool = GRID.free_at(grid, cell.x, cell.y) \
			and seen[cell.y * grid.cols + cell.x] == 1
	_check(reachable, "the spot at PC_MAP %s is free and reachable from the door" % str(scene.PC_MAP))

	# The chip at the foot of the screen names what is in reach, and reads the
	# interact key from the binding rather than printing a fixed letter.
	var hint = scene._hint
	_check(hint != null, "the house builds the interact hint")
	scene.player.global_position = scene._map_to_world(scene.BED_MAP)
	await get_tree().process_frame
	_check(hint.visible and hint._label.text.ends_with("SLEEP IN BED"),
			"at the bed the hint reads: %s" % hint._label.text)
	scene.player.global_position = scene._map_to_world(scene.PC_MAP)
	await get_tree().process_frame
	_check(hint.visible and hint._label.text.ends_with("USE THE COMPUTER"),
			"at the computer the hint reads: %s" % hint._label.text)
	var key: String = hint._key_name()
	_check(key != "INTERACT" and hint._label.text.begins_with(key + "  "),
			"the hint names the interact key: %s" % hint._label.text)

	# Walk him there and press interact, so the wiring is the player's own.
	_check(scene._at_pc(), "the hero at PC_MAP is at the computer")
	Input.action_press("interact")
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(screen.visible, "interact opens the screen")
	_check(UI_MODAL.is_held(), "the screen holds the one-menu gate")
	_check(not get_tree().paused, "the tree keeps running, so the screen still draws")
	_check(not hint.visible, "the hint steps aside while the monitor is up")
	_check(_blocks.has(PC.BLOCK_REASON), "the clock is blocked with the screen's own reason")

	# The layout: one cell for every app in the table, with its picture and name.
	var apps_grid: GridContainer = screen.find_child("Apps", true, false)
	_check(apps_grid != null and apps_grid.get_child_count() == PC.APPS.size(),
			"the desktop shows a cell for each of its %d apps" % PC.APPS.size())
	var missing: Array[String] = []
	for app in PC.APPS:
		var button: Button = screen.find_child("%sIcon" % String(app["id"]).capitalize(), true, false)
		if button == null:
			missing.append(String(app["id"]))
	_check(missing.is_empty(), "every app has its tile (missing: %s)" % str(missing))
	var expected_clock: String = "%s  %s" % [String(GameClock.weekday_text()).to_upper(),
			String(GameClock.time_text(true))]
	_check(screen._clock.text == expected_clock, "the desktop clock reads the run: %s" % screen._clock.text)
	_check(screen._status.text == PC.NOTE_IDLE, "the status bar waits for a choice")

	# NOTES opens in a window and reads the run: the rent, the desk, the cash.
	screen._on_icon(PC.APPS[1])
	_check(screen._app_window.visible, "the NOTES icon opens its window")
	_check(screen._status.text == "NOTES", "the status bar names the open app")
	var body: VBoxContainer = screen._app_body
	var notes: Array[Dictionary] = screen._notes()
	_check(notes.size() == 5 and body.get_child_count() == notes.size() * 2,
			"the window draws a heading and a line for each of its %d notes" % notes.size())
	_check(String(notes[0]["text"]) == RUN.bill_line(), "the bills note reads the run")
	_check(String(notes[1]["text"]).contains(STAMP_JOB.hours_text()),
			"the desk note reads the job's hours")

	# Esc walks one step up: the window, then the monitor.
	screen._input(esc_event())
	await get_tree().process_frame
	_check(not screen._app_window.visible and screen.visible,
			"Esc shuts the app, not the monitor")

	# The notes are the run as it stands: another dollar shows when it reopens.
	Wallet.add(100, &"probe")
	screen._on_icon(PC.APPS[1])
	var cash_line: String = (body.get_child(5) as Label).text
	_check(cash_line == Wallet.money_text(), "a reopened note reads the new cash: %s" % cash_line)
	screen._close_app()

	# A chosen app names itself and says it is not built yet.
	var first: Dictionary = PC.APPS[0]
	screen._on_icon(first)
	_check(screen._status.text == "%s . %s" % [String(first["label"]), PC.NOTE_EMPTY],
			"a chosen app answers: %s" % screen._status.text)

	# MAIL lists the run's letters and opens one, in the same words as the phone.
	screen._on_icon(PC.APPS[2])
	_check(screen._app_window.visible and screen._window_title.text == "MAIL",
			"the MAIL icon opens the mail window")
	_check(body.get_child_count() == RUN.LETTERS.size(),
			"the window lists all %d letters" % RUN.LETTERS.size())
	(body.get_child(0) as Button).pressed.emit()
	await get_tree().process_frame
	var opened: Dictionary = RUN.LETTERS[0]
	var letter_text: String = ""
	for child in body.get_children():
		if child is Label:
			letter_text += (child as Label).text + "\n"
	_check(letter_text.contains(String(opened["subject"])) \
			and letter_text.contains(RUN.body(opened)), "the opened letter is the run's letter")
	(body.get_child(0) as Button).pressed.emit()
	await get_tree().process_frame
	_check(body.get_child_count() == RUN.LETTERS.size(), "BACK returns to the list")
	# The letters read the statement: a paid shift changes the HR letter.
	var before: String = RUN.body(RUN.LETTERS[0])
	Wallet.add(1800, &"stamp_pay")
	_check(RUN.body(RUN.LETTERS[0]) != before, "a paid shift changes the HR letter")
	screen._close_app()

	# The computer pays the rent too, at the same numbers the phone shows.
	var bills_app: Dictionary = {}
	for app in PC.APPS:
		if app["id"] == &"bills":
			bills_app = app
	_check(not bills_app.is_empty(), "the desktop has a BILLS app")
	if not bills_app.is_empty():
		screen._on_icon(bills_app)
		_check(screen._app_window.visible and screen._window_title.text == "BILLS",
				"the BILLS icon opens its window")
		var owed: int = int(Bills.owed_cents())
		_check(owed > 0, "a bill is owed when the computer opens")
		Wallet.set_balance(owed + 1000, &"probe")
		screen._pay_bills()
		_check(int(Bills.owed_cents()) == 0, "the computer pays the bill")
		_check(screen._bill_note != null and screen._bill_note.text.begins_with("PAID"),
				"the window says it paid: %s" % (screen._bill_note.text
						if screen._bill_note != null else ""))
		screen._close_app()

	# Esc shuts it and hands the clock back.
	screen._input(esc_event())
	await get_tree().process_frame
	_check(not screen.visible, "Esc shuts the screen")
	_check(not UI_MODAL.is_held(), "the gate is handed back")
	_check(_unblocks.has(PC.BLOCK_REASON), "the clock is released")

	# The press that shut it must not open it again. The guard is one frame wide,
	# so the next frame is the earliest a new press can count.
	await get_tree().process_frame
	Input.action_press("interact")
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(screen.visible, "a fresh interact opens it again")
	_check(not screen._app_window.visible, "a fresh screen opens on the desktop")

	# Away from both, the chip goes away rather than staying on screen.
	screen.close()
	await get_tree().process_frame
	scene.player.global_position = scene._map_to_world(scene.PC_MAP)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(hint.visible, "shutting the monitor brings the hint back")
	scene.player.global_position = scene._map_to_world(scene.ENTRY_MAP)
	await get_tree().process_frame
	_check(not hint.visible, "away from the bed and the desk the hint hides")
