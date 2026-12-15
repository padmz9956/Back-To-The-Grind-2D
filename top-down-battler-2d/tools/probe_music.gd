extends Node

## Checks the gameplay music autoload: the area table and its fallback, the
## default track loading and looping, the title screen staying with its own
## theme, the song playing in the town, staying on the same song into the city,
## switching when an area row names another track, keep playing while the tree
## is paused, and stopping when the title screen comes back.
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
## A second real audio file, only for the switch check: the title theme stands in
## for a future area track, then the table row is put back.
const SECOND_TRACK := "res://assets/audio/MainMenuMusic.wav"
const MENU_SCENE := "res://scenes/main_menu.tscn"
const TOWN_SCENE := "res://scenes/overworld.tscn"
const CITY_SCENE := "res://scenes/city1.tscn"
const AREA_SCENES := [
	"res://scenes/overworld.tscn",
	"res://scenes/city1.tscn",
	"res://scenes/mart.tscn",
	"res://scenes/casino.tscn",
	"res://scenes/battle.tscn",
]
const UNLISTED_SCENE := "res://scenes/office.tscn"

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
	_want("it starts with no track loaded", music.current_track(), "")

	# THE AREA TABLE: the five gameplay areas have rows, an empty row uses the
	# default, and a scene with no row at all uses the default too.
	for scene_path in AREA_SCENES:
		var area: String = String(scene_path).get_file()
		_ok("the table has a row for %s" % area, music.area_tracks.has(scene_path))
		_want("an empty row for %s gives the default" % area,
			music.track_for(scene_path), TRACK_PATH)
	_want("a scene not in the table gives the default",
		music.track_for(UNLISTED_SCENE), TRACK_PATH)

	# The title screen owns its theme; the gameplay song waits.
	await _open(MENU_SCENE)
	await get_tree().process_frame
	var title_player: AudioStreamPlayer = get_tree().current_scene.get_node_or_null("Music")
	_ok("the title screen keeps its own theme",
		title_player != null and title_player.stream != null)
	_want("the title theme plays", title_player.playing if title_player != null else false, true)
	_want("the gameplay song waits in the menu", player.playing, false)
	_want("and nothing is loaded for it yet", music.current_track(), "")

	# Any other scene starts the default track.
	await _open(TOWN_SCENE)
	await get_tree().process_frame
	_want("the town plays the song", player.playing, true)
	_want("the town plays the default track",
		player.stream.resource_path if player.stream != null else "", TRACK_PATH)
	_want("the autoload names the track playing", music.current_track(), TRACK_PATH)
	_want("the town adds no second music player",
		get_tree().current_scene.get_node_or_null("Music"), null)
	_want("the autoload helper agrees", music.is_playing(), true)
	if player.stream != null:
		_ok("the default track loops", bool(player.stream.get("loop")))
		_ok("the default track is minutes long", player.stream.get_length() > 60.0)
		_want("the music sits under full level", player.volume_db, music.MUSIC_DB)
		print("PROBE music: default track %.0f s, volume %.0f dB" % [
			player.stream.get_length(), player.volume_db])

	# Walking to another area on the same default track keeps it playing, with
	# no restart and no second player.
	await get_tree().create_timer(0.25).timeout
	var before: float = player.get_playback_position()
	await _open(CITY_SCENE)
	await get_tree().process_frame
	_want("the city keeps the same song playing", player.playing, true)
	_want("the city still plays the default track",
		player.stream.resource_path if player.stream != null else "", TRACK_PATH)
	_want("the city reuses the loaded track", music.current_track(), TRACK_PATH)
	_want("no second player is made", music.get_child_count(), 1)
	_ok("and the song is not restarted", player.get_playback_position() >= before)

	# A row naming another track switches when that area opens. The title WAV
	# stands in for a future city theme; the row is restored after the check.
	music.area_tracks[CITY_SCENE] = SECOND_TRACK
	_want("a filled row names its own track", music.track_for(CITY_SCENE), SECOND_TRACK)
	await _open(TOWN_SCENE)
	await get_tree().process_frame
	_want("the town is still on the default track",
		music.current_track(), TRACK_PATH)
	await _open(CITY_SCENE)
	await get_tree().process_frame
	_want("the city now plays its own track",
		player.stream.resource_path if player.stream != null else "", SECOND_TRACK)
	_want("the autoload names the city track", music.current_track(), SECOND_TRACK)
	_want("and it is playing", player.playing, true)
	_ok("the switched track is looped",
		player.stream is AudioStreamWAV
		and (player.stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD)
	music.area_tracks[CITY_SCENE] = ""
	await _open(TOWN_SCENE)
	await get_tree().process_frame
	_want("back in the town the default plays again",
		player.stream.resource_path if player.stream != null else "", TRACK_PATH)
	_want("and it is playing", player.playing, true)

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
	print("PROBE music: %-46s %s (want %s) %s" % [label, str(got), str(want), "ok" if ok else "FAILED"])

func _ok(label: String, ok: bool) -> void:
	if not ok:
		_failed += 1
	print("PROBE music: %-46s %s" % [label, "ok" if ok else "FAILED"])
