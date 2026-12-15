extends Node

## The music that plays through gameplay.
##
## WHY AN AUTOLOAD: the song must not restart or cut out when the town hands
## over to the city, a shop, the office, the house, the casino, the opening
## cutscene or a fight. One player at the root is the same song through every
## scene, and it keeps going while a menu holds the clock (process_mode ALWAYS).
##
## ONE TABLE, ONE SONG PER AREA: AREA_TRACKS maps a scene file to the track that
## plays in it. An empty row, or a scene missing from the table, plays
## DEFAULT_TRACK, so no area is ever silent. To give an area its own song: put
## the file in assets/audio/ and write its path in that area's row. Nothing else
## needs to change.
##
## CHANGING AREA ON THE SAME TRACK KEEPS IT PLAYING: the poll compares the track
## the new scene wants with the one that is loaded, and only switches when they
## differ. A switch stops the old song, loads and loops the new one, and starts
## it at once (no fade).
##
## THE TITLE SCREEN IS THE ONE QUIET PLACE: main_menu.tscn owns its own theme
## (MainMenuMusic.wav, on the menu's own player), so this player stays silent
## there and starts again when any other scene opens. When play returns to the
## title, the poll stops the song so the two themes never overlap.
##
## THE TRACK LOOPS over its whole length. Looping is set here on mp3, ogg and wav
## streams alike, so a newly dropped track loops without extra import work.
##
## VOLUME: every sound in the game is mixed on the Master bus, so the options
## screen's MASTER VOLUME slider moves the music too. MUSIC_DB sets the tracks
## below the full level as background music; change the one number to taste.

const MENU_SCENE: String = "res://scenes/main_menu.tscn"
const MUSIC_DB: float = -6.0

## THE DEFAULT: played in every area without a track of its own.
const DEFAULT_TRACK: String = "res://assets/audio/andorios-arcade_music.mp3"

## THE AREA TABLE: scene file -> track file. An empty value plays DEFAULT_TRACK.
## A later track is one line here: the file in assets/audio/, and its path in the
## row of the scene it should play in. Rows for other scenes can be added the
## same way; every scene not listed plays the default.
const AREA_TRACKS: Dictionary = {
	"res://scenes/overworld.tscn": "",   # the town
	"res://scenes/city1.tscn": "",       # the city street
	"res://scenes/mart.tscn": "",        # the mart
	"res://scenes/casino.tscn": "",      # the casino
	"res://scenes/battle.tscn": "",      # fights
}

## Working copy of the table, so the music probe (or a future script) can swap a
## row for the length of a test without touching the constant.
var area_tracks: Dictionary = AREA_TRACKS.duplicate()

var _player: AudioStreamPlayer = null
## Loaded tracks by path, so an area the hero keeps returning to is not read
## from disk again.
var _streams: Dictionary = {}
## The track path the player is set up for; "" before the first gameplay scene.
var _current_track: String = ""

func _ready() -> void:
	# Keeps the song going while the pause menu, a shop or the bag pauses the
	# tree: the music belongs to the game, not to the paused world.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.name = "GameplayMusic"
	_player.volume_db = MUSIC_DB
	add_child(_player)

## The track an area plays: its row when it has one, otherwise the default. The
## title screen never reaches this: the poll handles it before asking.
func track_for(scene_path: String) -> String:
	var listed: String = String(area_tracks.get(scene_path, ""))
	return listed if not listed.is_empty() else DEFAULT_TRACK

## The current scene decides: the title screen is silent here, any other scene
## plays the track its row names. A null current scene is the moment between
## two scenes; it neither starts nor stops anything, so an area change never
## makes a gap. A switch only happens when the wanted track differs from the
## one loaded, so walking from the town to the city on the same song keeps it
## playing without a break.
func _process(_delta: float) -> void:
	var scene: Node = get_tree().current_scene
	if scene == null:
		return
	if scene.scene_file_path == MENU_SCENE:
		if _player.playing:
			_player.stop()
		return
	var wanted: String = track_for(scene.scene_file_path)
	if wanted != _current_track:
		_switch_to(wanted)
		return
	if _player.stream != null and not _player.playing:
		_player.play()

## Load and start the track for the current area, falling back to the default
## when the listed file is missing.
func _switch_to(path: String) -> void:
	var stream: AudioStream = _stream_for(path)
	if stream == null and path != DEFAULT_TRACK:
		push_warning("Music: %s is missing, so this area plays the default track." % path)
		path = DEFAULT_TRACK
		stream = _stream_for(path)
	_current_track = path
	if stream == null:
		push_warning("Music: %s is missing, so gameplay stays quiet." % DEFAULT_TRACK)
		_player.stop()
		_player.stream = null
		return
	_player.stop()
	_player.stream = stream
	_player.play()

## The stream for a track path, loaded once and made to loop. Null when the file
## does not exist or is not an audio stream. A null answer is cached too, so a
## missing track is not looked for on every frame.
func _stream_for(path: String) -> AudioStream:
	if _streams.has(path):
		return _streams[path]
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
		if stream != null:
			_loop_whole_file(stream)
	_streams[path] = stream
	return stream

## Loop a track over its whole length, whatever format it was saved in. WAV keeps
## its loop in samples; mp3 and ogg have a loop flag.
func _loop_whole_file(stream: AudioStream) -> void:
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamWAV:
		var wav: AudioStreamWAV = stream
		if wav.loop_mode != AudioStreamWAV.LOOP_FORWARD:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * wav.mix_rate)

## Let go of the streams on the way out, so a headless probe that quits mid-song
## leaves no playing stream behind for the engine to report at exit.
func _exit_tree() -> void:
	if _player != null:
		_player.stop()
		_player.stream = null
	_streams.clear()

## Silence the song at once. The scene poll starts it again on the next gameplay
## frame, so this is for a probe finishing or a deliberate quiet moment.
func stop() -> void:
	if _player != null:
		_player.stop()

## True while the gameplay song is playing. Read by the music probe.
func is_playing() -> bool:
	return _player != null and _player.playing

## The track path the player is set up for, "" before the first gameplay scene.
## Read by the music probe.
func current_track() -> String:
	return _current_track
