extends Node

## Player settings that outlive a run: master volume, window size, fullscreen
## and any control bindings the player has changed. Registered as the Settings autoload, applied as soon as the game
## starts, so the title screen is already at the chosen size and volume.
##
## They live in their own file (user://settings.cfg) rather than inside
## SaveSystem's slot: options are not part of a run. They have to survive "new
## game", they have to be changeable on the title screen where there is no run to
## save, and a corrupt save file must not take the window settings with it.
##
## Everything read back from disk is clamped, so a hand-edited or half-written
## config cannot leave the window bigger than the desktop or the audio muted with
## no way to find out why.

signal changed

const CONFIG_PATH: String = "user://settings.cfg"
const CONFIG_SECTION: String = "options"
const BINDINGS_SECTION: String = "bindings"

## Window sizes offered by the options menu. All 4:3 like the 640x480 canvas the
## art is drawn for, so the canvas_items stretch never letterboxes the picture.
## A size the monitor cannot fit is shrunk by set_window_size() rather than being
## hidden from the menu, so the list is the same on every machine.
const RESOLUTIONS := [
	Vector2i(640, 480),
	Vector2i(960, 720),
	Vector2i(1280, 960),
	Vector2i(1600, 1200),
	Vector2i(1920, 1440),
]

## The canvas every screen is laid out for. The window stretches it; the map
## camera zooms out against it, so a bigger window shows more ground.
const CANVAS := Vector2i(640, 480)

const DEFAULT_VOLUME: float = 1.0
const DEFAULT_RESOLUTION: Vector2i = Vector2i(640, 480)
const MIN_WINDOW: Vector2i = Vector2i(320, 240)

var master_volume: float = DEFAULT_VOLUME
var window_size: Vector2i = DEFAULT_RESOLUTION
var fullscreen: bool = false

## Actions the player has rebound, action -> one event dictionary (see
## event_to_dict). Empty until something is changed, and while it is empty the
## game runs on project.godot's bindings, so a fresh install lists exactly the
## keys the project ships with.
var bindings: Dictionary[StringName, Dictionary] = {}

func _ready() -> void:
	load_settings()
	_apply_volume()
	_apply_window()

# --- Setters: change, apply, remember -----------------------------------
## Linear 0.0 - 1.0, applied to the Master bus that every sound in the game ends
## up on. At 0 the bus is muted outright, because a -inf dB volume still leaves
## the mix running for no audible benefit.
func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	_apply_volume()
	_remember()

func set_window_size(size: Vector2i) -> void:
	window_size = _fit_to_screen(size)
	_apply_window()
	_remember()

func set_fullscreen(on: bool) -> void:
	fullscreen = on
	_apply_window()
	_remember()

## "1280 x 960": the text the options menu lists and confirms with.
func resolution_text(size: Vector2i) -> String:
	return "%d x %d" % [size.x, size.y]

# --- Applying -----------------------------------------------------------
func _apply_volume() -> void:
	var bus: int = AudioServer.get_bus_index("Master")
	if bus < 0:
		push_warning("Settings: there is no Master audio bus to set the volume on.")
		return
	AudioServer.set_bus_mute(bus, master_volume <= 0.001)
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(master_volume, 0.001)))

## True while the game runs in the editor's Game tab. The editor owns that
## window: Godot refuses any mode but windowed there, and resizing the attached
## window does not resize the viewport, so the size and fullscreen choices are
## stored but cannot be applied. The options menu says so rather than pretending.
func window_is_controlled_by_editor() -> bool:
	return Engine.is_embedded_in_editor()

func _apply_window() -> void:
	# The canvas is pinned to the size every screen is laid out for. It does not
	# depend on the window, so it is set even where the window cannot be touched.
	_apply_canvas()
	# Headless runs (the import pass and a test probe) have no window; asking for
	# one there only prints errors.
	if DisplayServer.get_name() == "headless":
		return
	if window_is_controlled_by_editor():
		return
	_apply_window_now()

## Pin the canvas at 640x480 and let the window stretch it. Stated here rather
## than left to project.godot so the size the screens are laid out for cannot
## drift from the size the camera zooms against.
func _apply_canvas() -> void:
	var window := get_window()
	if window == null:
		return
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	window.content_scale_size = CANVAS

## How far the map camera zooms out, so a bigger window shows more of the map
## instead of the same picture enlarged.
##
## The canvas stays 640x480, because every screen in the game is laid out for it,
## and the canvas is stretched to the window. Zooming the camera by the same
## factor the canvas is stretched by puts one world pixel on one screen pixel:
## the art keeps its size and the view covers more ground. At 640x480 the factor
## is 1 and the picture is exactly what it always was.
##
## The height is the measure because the canvas is 4:3 and the stretch keeps its
## aspect, so the height is what limits the scale on a wider window.
func view_zoom() -> float:
	var height: int = window_size.y
	if DisplayServer.get_name() != "headless":
		height = maxi(DisplayServer.window_get_size().y, 1)
	if height <= 0:
		return 1.0
	return float(CANVAS.y) / float(height)

## How much closer than the window's own factor the camera sits. At 640x480 the
## view covers 512x384 world pixels instead of 640x480, so the town reads bigger
## on screen.
##
## Stated here, beside the window factor it is used with, because more than one
## scene frames the world: every map area and the opening cutscene. A copy of the
## number in a scene file would let the cutscene's last frame and the town's
## first frame drift apart as soon as the window changed.
const VIEW_CLOSE_IN: float = 1.25

## The zoom every scene that frames the world uses: the window's own factor, then
## the one step closer. Follow Settings.changed to keep it right while the game
## runs, because a window resize changes the factor.
func camera_zoom() -> float:
	return view_zoom() * VIEW_CLOSE_IN

## Put the window into the chosen mode and size.
##
## Leaving fullscreen or maximized takes a frame: the window manager restores
## the old size on the mode change and drops a size set in the same frame. That
## is why a size picked while the window was maximized used to do nothing. The
## size is set again after the frame if the window did not take it.
func _apply_window_now() -> void:
	if fullscreen:
		# Borderless fullscreen at the desktop's own size, drawn at that size: the
		# canvas follows the screen, so fullscreen shows more of the map rather
		# than the windowed picture enlarged.
		if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			await get_tree().process_frame
		# The window is the screen now, so the camera's zoom has to follow it.
		changed.emit()
		return
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		await get_tree().process_frame
	DisplayServer.window_set_size(window_size)
	await get_tree().process_frame
	if (DisplayServer.window_get_size() - window_size).length() > 2.0:
		DisplayServer.window_set_size(window_size)
	_centre_window()
	# The camera's zoom is read from the window, so tell the map it changed.
	changed.emit()

## Put the window in the middle of the usable desktop, so a size change does not
## leave it hanging off the bottom-right of the screen.
func _centre_window() -> void:
	var screen: int = DisplayServer.window_get_current_screen()
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen)
	if usable.size.x <= 0 or usable.size.y <= 0:
		return
	DisplayServer.window_set_position(usable.position + (usable.size - window_size) / 2)

## Shrink a request that does not fit the monitor, keeping the 4:3 shape rather
## than squashing the picture.
func _fit_to_screen(size: Vector2i) -> Vector2i:
	var wanted: Vector2i = size.max(MIN_WINDOW)
	if DisplayServer.get_name() == "headless":
		return wanted
	var usable: Vector2i = DisplayServer.screen_get_usable_rect(
			DisplayServer.window_get_current_screen()).size
	if usable.x <= 0 or usable.y <= 0:
		return wanted
	if wanted.x <= usable.x and wanted.y <= usable.y:
		return wanted
	var factor: float = minf(float(usable.x) / float(wanted.x), float(usable.y) / float(wanted.y))
	return Vector2i(int(wanted.x * factor), int(wanted.y * factor)).max(MIN_WINDOW)

# --- Saving and loading -------------------------------------------------
## Written immediately on every change: there is no Apply button to forget to
## press, and a crash mid-game cannot lose the volume the player just set.
func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value(CONFIG_SECTION, "master_volume", master_volume)
	config.set_value(CONFIG_SECTION, "window_width", window_size.x)
	config.set_value(CONFIG_SECTION, "window_height", window_size.y)
	config.set_value(CONFIG_SECTION, "fullscreen", fullscreen)
	# Only what the player changed: a file with no [bindings] section means the
	# project.godot defaults, and that is the state a fresh install is in.
	for action: StringName in bindings.keys():
		config.set_value(BINDINGS_SECTION, String(action), bindings[action])
	var error: int = config.save(CONFIG_PATH)
	if error != OK:
		push_warning("Settings: could not write %s (error %d)." % [CONFIG_PATH, error])

## A missing or unreadable file is not an error: the defaults above are a
## perfectly good first-launch state.
func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) != OK:
		return
	master_volume = clampf(
			float(config.get_value(CONFIG_SECTION, "master_volume", DEFAULT_VOLUME)), 0.0, 1.0)
	var width: int = int(config.get_value(CONFIG_SECTION, "window_width", DEFAULT_RESOLUTION.x))
	var height: int = int(config.get_value(CONFIG_SECTION, "window_height", DEFAULT_RESOLUTION.y))
	window_size = Vector2i(maxi(width, MIN_WINDOW.x), maxi(height, MIN_WINDOW.y))
	fullscreen = bool(config.get_value(CONFIG_SECTION, "fullscreen", false))

	bindings.clear()
	if config.has_section(BINDINGS_SECTION):
		for key: String in config.get_section_keys(BINDINGS_SECTION):
			var stored: Variant = config.get_value(BINDINGS_SECTION, key)
			if stored is Dictionary:
				bindings[StringName(key)] = stored
	_apply_bindings()
	changed.emit()

func _remember() -> void:
	save_settings()
	changed.emit()

# --- Controls -----------------------------------------------------------
## Bind one action to one key or joypad button, remember it and save it.
##
## The action keeps everything else it was bound to: the new event takes the
## place of the first event of its own kind (keyboard, pad button, pad axis), so
## rebinding "move up" to T leaves UP ARROW and the stick working. Returns false
## for anything that cannot be stored, such as a mouse click.
func set_binding(action: StringName, event: InputEvent) -> bool:
	if not InputMap.has_action(action):
		push_warning("Settings: there is no \"%s\" action to bind." % action)
		return false
	var stored: Dictionary = event_to_dict(event)
	if stored.is_empty():
		push_warning("Settings: only a key or a joypad button can be bound.")
		return false
	_apply_event(action, event)
	bindings[action] = stored
	_remember()
	return true

## The event dictionary for a key or pad button, ready for the config file.
## Keys are kept by physical position when the engine reported one, which is
## what project.godot's own defaults use, so a rebind survives a layout change
## the same way the shipped bindings do.
func event_to_dict(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		var key: InputEventKey = event
		var code: int = key.physical_keycode if key.physical_keycode != 0 else key.keycode
		if code == 0:
			return {}
		return {"type": "key", "code": code}
	if event is InputEventJoypadButton:
		return {"type": "button", "index": int((event as InputEventJoypadButton).button_index)}
	return {}

## The event a dictionary describes, or null when it is missing or unknown.
func event_from_dict(data: Dictionary) -> InputEvent:
	match str(data.get("type", "")):
		"key":
			var code: int = int(data.get("code", 0))
			if code == 0:
				return null
			var key := InputEventKey.new()
			key.physical_keycode = code
			return key
		"button":
			var button := InputEventJoypadButton.new()
			button.button_index = int(data.get("index", 0))
			return button
	return null

## Put every stored binding back into InputMap. Runs after the file is read, so
## a restart picks the rebound keys up before anything polls the input map.
func _apply_bindings() -> void:
	for action: StringName in bindings.keys():
		if not InputMap.has_action(action):
			continue
		var event: InputEvent = event_from_dict(bindings[action])
		if event != null:
			_apply_event(action, event)

## Swap the first event of `event`'s kind for `event`, leaving the action's other
## keys and its pad bindings alone. The list is rebuilt in place rather than
## erased and re-appended, so the table keeps the primary binding first.
func _apply_event(action: StringName, event: InputEvent) -> void:
	var events: Array[InputEvent] = InputMap.action_get_events(action)
	var index: int = -1
	for i in events.size():
		if _same_kind(events[i], event):
			index = i
			break
	if index < 0:
		InputMap.action_add_event(action, event)
		return
	events[index] = event
	InputMap.action_erase_events(action)
	for entry: InputEvent in events:
		InputMap.action_add_event(action, entry)

## Keys and pad buttons are replaced separately: rebinding a key must not throw
## away the stick that drives the same action. A stick (a joypad motion) is never
## stored as a binding, so it never replaces anything either.
func _same_kind(a: InputEvent, b: InputEvent) -> bool:
	if a is InputEventKey:
		return b is InputEventKey
	return a is InputEventJoypadButton and b is InputEventJoypadButton
