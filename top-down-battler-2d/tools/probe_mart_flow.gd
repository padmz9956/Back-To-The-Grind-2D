extends Node

## A headless probe of the MART conversation, driven by real key presses rather
## than by calling the scene's functions. It checks four things:
##
##   1. one press of the interact key opens the clerk's greeting;
##   2. the answers appear inside that same box, with the last line still up;
##   3. Tab cannot open the pause menu over the answers or the counter;
##   4. Esc closes the exchange and does not leave the pause menu behind.
##
## HOW TO RUN (there is no display on the build machine):
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_mart_flow.gd tools_probe.gd
##     $GODOT --headless --path .
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid
##
## It prints lines that start with PROBE; every one of them is an assertion the
## change was checked against. It is not an autoload and no scene uses it, so
## leaving it here changes nothing about the game.

const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")

var _mart: Node = null
var _box: CanvasLayer = null
var _shop: Control = null
var _pause: Node = null

func _ready() -> void:
	await get_tree().process_frame
	_pause = get_node("/root/PauseMenu")
	_mart = load("res://scenes/mart.tscn").instantiate()
	add_child(_mart)
	await get_tree().process_frame
	await get_tree().process_frame

	_box = _mart.get_node("DialogueBox")
	_shop = _mart.get_node("Menus/ShopScreen")

	var clerk: Node2D = _mart.get_node("Shopkeeper")
	var player: Node2D = _mart.get_node("Player")
	player.global_position = clerk.global_position + Vector2(0, 40)
	await get_tree().process_frame

	print("PROBE start: dialogue ", _box.is_displaying, " asking ", _box.asking,
		" shop ", _shop.visible, " pause ", _pause.visible, " gate ", UI_MODAL.is_held())

	# 1. One real press of the interact key (Space) opens the greeting.
	await _tap(KEY_SPACE)
	var lines: Array = _box.get("_lines")
	print("PROBE after 1 interact press: dialogue ", _box.is_displaying,
		" lines ", lines.size(), " first '",
		String((lines[0] as Dictionary).get("text", "")) if lines.size() > 0 else "none",
		"' gate ", UI_MODAL.is_held())

	# 2. Press through the greeting until the answers are up, in the same box.
	var up: bool = await _walk_to_choices()
	print("PROBE answers up: asking ", up, " dialogue ", _box.is_displaying,
		" last line '", _bottom_line(), "'")

	# 3. Tab must not open the pause menu over the answers.
	await _tap(KEY_TAB)
	print("PROBE Tab with answers up: pause ", _pause.visible, " asking ", _box.asking)

	# 4. Esc leaves, so the whole box closes and the pause menu stays shut.
	await _tap(KEY_ESCAPE)
	print("PROBE Esc with answers up: asking ", _box.asking, " dialogue ",
		_box.is_displaying, " pause ", _pause.visible, " gate ", UI_MODAL.is_held())

	# 5. Talk again, then pick LEAVE with one real press. The press is also the
	#    interact key, so this is the frame the guard exists for.
	await _greet()
	print("PROBE back at the answers: asking ", _box.asking)
	var leave := _option_button("LEAVE")
	print("PROBE LEAVE button '", leave.name, "'")
	leave.grab_focus()
	Input.parse_input_event(_key_event(KEY_SPACE, true))
	await get_tree().process_frame
	print("PROBE at the press frame: interact ",
		Input.is_action_just_pressed("interact"), " asking ", _box.asking,
		" dialogue ", _box.is_displaying, " gate ", UI_MODAL.is_held())
	await get_tree().process_frame
	print("PROBE after the closing press: asking ", _box.asking,
		" dialogue ", _box.is_displaying, " pause ", _pause.visible)
	await _release(KEY_SPACE)

	# 6. The counter: Tab must not open the pause menu over it, and Esc returns
	#    to the answers instead of pausing.
	await _greet()
	var buy := _option_button("BUY")
	buy.grab_focus()
	await _tap(KEY_SPACE)
	print("PROBE BUY pressed: shop ", _shop.visible, " asking ", _box.asking,
		" dialogue ", _box.is_displaying, " pause ", _pause.visible,
		" gate ", UI_MODAL.is_held())
	await _tap(KEY_TAB)
	print("PROBE Tab with shop up: pause ", _pause.visible, " shop ", _shop.visible)
	await _tap(KEY_ESCAPE)
	print("PROBE Esc with shop up: shop ", _shop.visible, " asking ", _box.asking,
		" pause ", _pause.visible, " gate ", UI_MODAL.is_held())

	# 7. With every screen closed the pause menu opens and closes as before.
	await _tap(KEY_ESCAPE)
	print("PROBE all closed: asking ", _box.asking, " shop ", _shop.visible,
		" pause ", _pause.visible, " gate ", UI_MODAL.is_held())
	await _tap(KEY_TAB)
	print("PROBE Tab with nothing up: pause ", _pause.visible)
	await _tap(KEY_ESCAPE)
	print("PROBE Esc closes the pause menu: pause ", _pause.visible)

	get_tree().quit()

func _bottom_line() -> String:
	return _box.get_node("Root/Frame/Inner/BottomText").text

## One of the answer buttons, found by the words on it rather than by node name.
func _option_button(label: String) -> Button:
	for node in _box.find_children("*", "Button", true, false):
		var button: Button = node
		if button.text == label:
			return button
	return null

## Press Space once to greet, then until the answers are up.
func _greet() -> void:
	await _tap(KEY_SPACE)
	var up: bool = await _walk_to_choices()
	print("PROBE walked to the answers: ", up)

func _walk_to_choices() -> bool:
	var presses: int = 0
	while not _box.asking and presses < 16:
		await _tap(KEY_SPACE)
		presses += 1
	return _box.asking

func _key_event(key: Key, pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	return event

## Press a key for one frame, then let it go: the same two events a player makes.
func _tap(key: Key) -> void:
	Input.parse_input_event(_key_event(key, true))
	await get_tree().process_frame
	await _release(key)

func _release(key: Key) -> void:
	Input.parse_input_event(_key_event(key, false))
	await get_tree().process_frame
