class_name UiSound
extends RefCounted

## The menu's three sounds, in one place so every screen sounds the same.
##
## WHY STATIC: a cursor blip is not state. Nothing needs a node in a scene, an
## autoload, or a line of setup to play one — a screen calls UiSound.play() and
## either hears something or does not.
##
## PLACEHOLDER: the project ships no menu sounds yet, so `_streams` is empty and
## play() is silent. Assign the three streams once (from a menu's _ready, or a
## settings screen later) and every cursor move, confirm and cancel in the game
## starts making noise with no other change:
##
##     UiSound.set_streams(cursor_ogg, select_ogg, cancel_ogg)
##
## The player is created lazily under the scene tree root and runs while the tree
## is paused, because that is exactly when menus are open.

const CURSOR: StringName = &"cursor"
const SELECT: StringName = &"select"
const CANCEL: StringName = &"cancel"

static var _streams: Dictionary[StringName, AudioStream] = {}
static var _player_node: AudioStreamPlayer = null

## Assign all three at once. Null is allowed and means "stay silent", so a
## half-finished sound set never turns a missing file into a crash.
static func set_streams(cursor: AudioStream, select: AudioStream, cancel: AudioStream) -> void:
	set_stream(CURSOR, cursor)
	set_stream(SELECT, select)
	set_stream(CANCEL, cancel)

static func set_stream(kind: StringName, stream: AudioStream) -> void:
	if stream == null:
		_streams.erase(kind)
	else:
		_streams[kind] = stream

static func play(kind: StringName) -> void:
	var stream: AudioStream = _streams.get(kind)
	if stream == null:
		return
	var player := _player()
	if player == null:
		return
	# One player, cut short: a menu blip that overlaps itself is noise, and the
	# player is only ever asked for cursor/select/cancel.
	player.stream = stream
	player.play()

static func _player() -> AudioStreamPlayer:
	if _player_node != null and is_instance_valid(_player_node):
		return _player_node
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null:
		return null
	_player_node = AudioStreamPlayer.new()
	_player_node.name = "UiSoundPlayer"
	# Menus run on a paused tree; a pausable player would never make a sound.
	_player_node.process_mode = Node.PROCESS_MODE_ALWAYS
	loop.root.add_child(_player_node)
	return _player_node
