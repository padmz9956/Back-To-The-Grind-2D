extends Node

## The music that plays through gameplay.
##
## WHY AN AUTOLOAD: the song must not restart or cut out when the town hands
## over to the city, a shop, the office, the house, the casino, the opening
## cutscene or a fight. One player at the root is the same song through every
## scene, and it keeps going while a menu holds the clock (process_mode ALWAYS).
##
## THE TITLE SCREEN IS THE ONE QUIET PLACE: main_menu.tscn owns its own theme
## (MainMenuMusic.wav, on the menu's own player), so this player stays silent
## there and starts again when any other scene opens. When play returns to the
## title, the poll stops the song so the two themes never overlap.
##
## THE TRACK LOOPS over its whole length. `loop` is set on the stream here as
## well as in the import, so a re-import with looping switched off still
## repeats instead of going silent after one play.
##
## VOLUME: every sound in the game is mixed on the Master bus, so the options
## screen's MASTER VOLUME slider moves the music too. MUSIC_DB sets the track
## below the full level as background music; change the one number to taste.

const TRACK_PATH: String = "res://assets/audio/andorios-arcade_music.mp3"
const MENU_SCENE: String = "res://scenes/main_menu.tscn"
const MUSIC_DB: float = -6.0

var _player: AudioStreamPlayer = null

func _ready() -> void:
	# Keeps the song going while the pause menu, a shop or the bag pauses the
	# tree: the music belongs to the game, not to the paused world.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.name = "GameplayMusic"
	_player.volume_db = MUSIC_DB
	_player.stream = load(TRACK_PATH)
	if _player.stream == null:
		push_warning("Music: %s is missing, so gameplay stays quiet." % TRACK_PATH)
	elif _player.stream is AudioStreamMP3:
		(_player.stream as AudioStreamMP3).loop = true
	add_child(_player)

## The current scene decides: the title screen is silent here, any other scene
## plays the song. A null current scene is the moment between two scenes; it
## neither starts nor stops anything, so an area change never makes a gap.
func _process(_delta: float) -> void:
	var scene: Node = get_tree().current_scene
	if scene == null:
		return
	if scene.scene_file_path == MENU_SCENE:
		if _player.playing:
			_player.stop()
		return
	if _player.stream != null and not _player.playing:
		_player.play()

## Let go of the stream on the way out, so a headless probe that quits mid-song
## leaves no playing stream behind for the engine to report at exit.
func _exit_tree() -> void:
	if _player != null:
		_player.stop()
		_player.stream = null

## Silence the song at once. The scene poll starts it again on the next gameplay
## frame, so this is for a probe finishing or a deliberate quiet moment.
func stop() -> void:
	if _player != null:
		_player.stop()

## True while the gameplay song is playing. Read by the music probe.
func is_playing() -> bool:
	return _player != null and _player.playing
