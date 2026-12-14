extends Control

# The options panel is the same one the pause menu opens, so both screens
# offer the same settings. Loaded by path rather than by class name, for the
# same reason the controllers are: nothing here needs the class cache.
const OPTIONS_MENU := preload("res://scripts/ui/options_menu.gd")

@onready var new_game_button: Button = $MenuRow/NewGameButton
@onready var load_game_button: Button = $MenuRow/LoadGameButton
@onready var quit_button: Button = $MenuRow/QuitButton
@onready var options_button: Button = $MenuRow/OptionsButton
@onready var cursor: Polygon2D = $Cursor
@onready var music: AudioStreamPlayer = $Music

# Matches the triangle drawn in the scene, so the cursor can be centred on a
# button without waiting for a layout pass to measure it.
const CURSOR_SIZE: Vector2 = Vector2(13, 18)
const CURSOR_GAP: float = 12.0

# The options panel, made on first use and kept afterwards.
var _options: Control = null

func _ready():
	new_game_button.pressed.connect(start_new_game)
	load_game_button.pressed.connect(load_saved_game)
	quit_button.pressed.connect(quit_game)
	options_button.pressed.connect(open_options)

	# Check if save exists, disable load button if not. A disabled button keeps
	# its place in the D-pad chain, so take it out of focus range as well or the
	# player can land on a command that does nothing.
	if not SaveSystem.has_save():
		load_game_button.disabled = true
		load_game_button.focus_mode = Control.FOCUS_NONE

	# The row is a plain HBoxContainer laid out by the scene, so every button
	# reports its final position a frame later than _ready.
	for button in [new_game_button, load_game_button, options_button, quit_button]:
		button.focus_entered.connect(_on_button_focused.bind(button))

	# Give a button focus so the arrow keys / D-pad and Enter / A work here.
	# Without this the menu only responds to the mouse.
	new_game_button.grab_focus()
	_place_cursor.call_deferred(new_game_button)
	_start_music()

# The arrow marks the focused command; nothing else in the row is boxed, so the
# artwork stays visible behind the text.
func _on_button_focused(button: Button) -> void:
	_place_cursor.call_deferred(button)

func _place_cursor(button: Button) -> void:
	if not button.is_inside_tree():
		return
	var row_y: float = button.global_position.y + (button.size.y - CURSOR_SIZE.y) * 0.5
	cursor.position = Vector2(button.global_position.x - CURSOR_SIZE.x - CURSOR_GAP, row_y)

# Title theme. It lives on this scene's own AudioStreamPlayer, so it lasts exactly
# as long as the menu does: the WAV is imported with a forward loop over the whole
# file and nothing outside this scene plays it.
func _start_music():
	if music.stream == null:
		push_warning("Main menu music is missing from the Music player.")
		return

	# Safety net for anyone who re-imports the WAV with looping switched off:
	# loop the whole file rather than letting it play once and fall silent.
	if music.stream is AudioStreamWAV:
		var wav: AudioStreamWAV = music.stream
		if wav.loop_mode != AudioStreamWAV.LOOP_FORWARD:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * wav.mix_rate)

	if not music.playing:
		music.play()

func _stop_music():
	music.stop()

func start_new_game():
	_stop_music()
	Game.reset_run()
	# A new run opens on the cutscene, which fades into the town by itself.
	get_tree().change_scene_to_file("res://scenes/intro.tscn")

func load_saved_game():
	if not SaveSystem.load_game():
		return
	_stop_music()
	# The scene manager opens whichever area the save was made in, or the town
	# when that area is not part of this build.
	SceneManager.open_current_area()

## Opens the shared options panel over the title art. One instance is kept
## for the life of the menu, so reopening it is instant and the slider always
## shows the stored value.
func open_options() -> void:
	if _options == null:
		_options = OPTIONS_MENU.new()
		_options.name = "OptionsMenu"
		# Handing the focus back on close lands on this button, which the row's
		# own focus_entered handler already uses to move the arrow.
		_options.opened_from = options_button
		add_child(_options)
	_options.open()

func quit_game():
	_stop_music()
	get_tree().quit()
