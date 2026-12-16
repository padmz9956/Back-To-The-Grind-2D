# The opening: Theodore in the park on a Sunday afternoon, before the town is
# shown. Started by NEW GAME in the main menu (scripts/main_menu.gd).
extends Node2D

## WHY A SCENE OF ITS OWN: it is shown once, has no player and no walls, and is
## not reachable from the town, so none of that lives in the overworld.
##
## THE PARK IS THE TOWN'S OWN ART, not a separate drawing: the map, the camera
## position and the zoom are the ones the town opens on (Settings.camera_zoom),
## so the last frame of the cutscene and the first frame of the run are the same
## picture and the fade hands over without showing a second art style.
##
## THE BOX IS THE CONVERSATION: the same DialogueBox the shops use, with one
## speaker and no portrait, because Theodore stands in the park above it and two
## pictures of him would read as two people.
##
## FADE: a black ColorRect above everything on its own CanvasLayer, cleared at the
## start and filled at the end. The scene file paints it black and code never
## does, so picture and colour cannot disagree. The fade out finishes before the
## scene changes, because a scene cannot fade after it is gone.
##
## THE STREET CHIPS HIDE for the whole scene through the TimeBlock in intro.tscn:
## the reason &"cutscene" is in HudChip's HIDDEN_WHILE and in ClockHud's own
## check. The hold ends when the scene is freed, so the town's chips come back
## with no code there.
##
## SKIP: Esc leaves at any moment, fade or lines, and hands over to the town. The
## one-menu gate is held for the whole scene because Esc is also the pause key:
## without it a skip during the fade would open the menu over a frozen picture.
## The gate is claimed again before the fade out, since the box takes it while it
## is open, and it frees itself when this scene leaves the tree (UiModal).

const GAME_SCENE := "res://scenes/overworld.tscn"

## The one-menu gate the pause menu asks before it opens.
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")

const FADE_IN_SECONDS: float = 1.6
const FADE_OUT_SECONDS: float = 1.0
## A held breath after the fade, so the park is seen before the box covers it.
const BEAT_BEFORE_LINES: float = 0.7

## What he says, out loud and to himself. The box prints speech in quotes, so
## each line carries its own pair, the way every other conversation does.
const LINES: Array[Dictionary] = [
	{"side": "right", "text": "\"Sunday afternoon already. Where the fuck did my weekend go?\""},
	{"side": "right", "text": "\"Five hundred dollars, due next Sunday at noon. Guess I could just work all week like a dumbass.\""},
	{"side": "right", "text": "\"Or find another way to get some cash. Either way, I need to get moving.\""},
]

@onready var dialogue_box = $DialogueBox
@onready var fade: ColorRect = $Fade/Screen
@onready var camera: Camera2D = $Camera

## True once the cutscene is on its way out. The closing line, a skip and a key
## pressed on the very frame the box closes all reach _leave, and it leaves once.
var _leaving: bool = false
## Kept so a skip can stop the fade in, which would otherwise keep clearing the
## black while the fade out fills it again.
var _fade_in: Tween = null

func _ready() -> void:
	UI_MODAL.claim(self)
	_apply_view_zoom()
	# The window can be resized while the cutscene plays, and the town follows
	# that: the two must still hand over at the same scale.
	Settings.changed.connect(_apply_view_zoom)
	dialogue_box.dialogue_finished.connect(_leave)
	_fade_in = create_tween()
	_fade_in.tween_property(fade, "color:a", 0.0, FADE_IN_SECONDS)
	await _fade_in.finished
	await get_tree().create_timer(BEAT_BEFORE_LINES).timeout
	# A skip during the fade or the beat already handed the game over.
	if _leaving:
		return
	dialogue_box.start_conversation({
		"participants": {"right": {"name": "THEODORE"}},
		"lines": LINES,
	})

## The framing the town opens on, taken from the one place that states it, so a
## zoom copied into this scene can never fall behind the window's own factor.
func _apply_view_zoom() -> void:
	camera.zoom = Vector2.ONE * Settings.camera_zoom()

## Polled, not taken from _unhandled_input: the box and the street already read
## their keys this way, and a poll cannot be swallowed by a Control above it.
func _process(_delta: float) -> void:
	if not Input.is_action_just_pressed("ui_cancel"):
		return
	# The box reports the close itself when it is up; this also covers a skip
	# during the fade, when there is nothing to close yet.
	dialogue_box.close()
	_leave()

## Fade to black, then hand over to the town, where the hero stands in the park
## by the fountain. Also runs when the last line is dismissed.
func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	# No more skipping once the cutscene is on its way out.
	set_process(false)
	if _fade_in != null and _fade_in.is_valid():
		_fade_in.kill()
	# The box released the gate when it closed; the cutscene still owns the fade.
	UI_MODAL.claim(self)
	var tween := create_tween()
	tween.tween_property(fade, "color:a", 1.0, FADE_OUT_SECONDS)
	await tween.finished
	get_tree().change_scene_to_file(GAME_SCENE)
