extends Node

## Checks the gameplay music autoload: the track loads and loops, the title
## screen stays with its own theme, the song plays in the town, keeps playing
## into the city, keeps going while the tree is paused, and stops when the title
## screen comes back.
##
## HOW TO RUN, like tools/probe_social.gd:
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_music.gd tools_probe.gd
##     $GODOT --headless --path .
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

var _failed: int = 0

const MUSIC_SCRIPT := "res://scripts/autoload/music.gd"
const TRACK_PATH := "res://assets/audio/andorios-arcade_music.mp3"
const MENU_SCENE := "res://scenes/main_menu.tscn"
const TOWN_SCENE := "res://scenes/overworld.tscn"
const CITY_SCENE := "res://scenes/city1.tscn"

func _ready() -> void:
	await get_tree().process_frame
	var music: Node = get_node_or_null("/root/Music")
	var player: AudioStreamPlayer = music._player if music != null else null
	_want("the Music autoload is registered", music != null, true)
	if music == null:
		_finish()
		return
	_want("its script is the music script", music.get_script().resource_path, MUSIC_SCRIPT)
	_want("it owns one player", player != null, true)
	if player == null:
		_finish()
		return
	_want("the player is on the autoload", player.get_parent(), music)
	_want("it keeps the clock while paused", music.process_mode, Node.PROCESS_MODE_ALWAYS)
	_want("it plays the uploaded track",
		player.stream.resource_path if player.stream != null else "", TRACK_PATH)
	if player.stream != null:
		_ok("the track loops", bool(player.stream.get("loop")))
		_ok("the track is minutes long", player.stream.get_length() > 60.0)
		print("PROBE music: track length %.0f s, volume %.0f dB" % [
			player.stream.get_length(), player.volume_db])

	# The title screen owns its theme; the gameplay song waits.
	await _open(MENU_SCENE)
	await get_tree().process_frame
	var title_player: AudioStreamPlayer = get_tree().current_scene.get_node_or_null("Music")
	_ok("the title screen keeps its own theme",
		title_player != null and title_player.stream != null)
	_want("the title theme plays", title_player.playing if title_player != null else false, true)
	_want("the gameplay song waits in the menu", player.playing, false)

	# Any other scene starts it: the opening, the town, everywhere.
	await _open(TOWN_SCENE)
	await get_tree().process_frame
	_want("the town plays the song", player.playing, true)
	_want("the town adds no second music player",
		get_tree().current_scene.get_node_or_null("Music"), null)
	_want("the autoload helper agrees", music.is_playing(), true)

	# Changing area does not stop or replace the song.
	await _open(CITY_SCENE)
	await get_tree().process_frame
	_want("the city keeps the same song playing", player.playing, true)
	_want("no second player is made", music.get_child_count(), 1)

	# The pause menu pauses the tree; the song plays on under it.
	get_tree().paused = true
	await get_tree().process_frame
	await get_tree().process_frame
	_want("the song plays on while the tree is paused", player.playing, true)
	get_tree().paused = false

	# Back to the title: the gameplay song stops and the title theme takes over.
	await _open(MENU_SCENE)
	await get_tree().process_frame
	_want("the song stops back at the title", player.playing, false)
	var title_again: AudioStreamPlayer = get_tree().current_scene.get_node_or_null("Music")
	_want("the title theme plays again", title_again.playing if title_again != null else false, true)
	# Stop both songs before quitting, the way the menu does on the way to the
	# game: the probe is done, and a silent exit leaves a clean log.
	if title_again != null and title_again.stream != null:
		title_again.stop()
	music.stop()
	# Give the audio thread a moment to let the stopped playbacks go before the
	# scene tree quits; quitting in the same instant leaves them "in use".
	await get_tree().create_timer(0.4).timeout
	_finish()

func _finish() -> void:
	print("PROBE ===== RESULT: %d failed %s =====" % [_failed, "check" if _failed == 1 else "checks"])
	get_tree().quit()

func _open(path: String) -> void:
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame

func _want(label: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("PROBE music: %-44s %s (want %s) %s" % [label, str(got), str(want), "ok" if ok else "FAILED"])

func _ok(label: String, ok: bool) -> void:
	if not ok:
		_failed += 1
	print("PROBE music: %-44s %s" % [label, "ok" if ok else "FAILED"])
