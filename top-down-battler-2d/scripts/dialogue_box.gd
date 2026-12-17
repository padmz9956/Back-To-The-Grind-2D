extends CanvasLayer

# Bottom-of-screen conversation panel: two character portraits above a framed
# box that shows the last two lines of an exchange, speaker names over a rule,
# a typewriter reveal and a blinking "next" triangle.
#
# A conversation is plain data so any NPC can drive it:
#   {
#     "participants": {
#       "left":  {"name": "TOMMY", "texture": preload(...), "crop": 118},
#       "right": {"name": "RIVAL", "texture": preload(...), "crop": 118},
#     },
#     "lines": [{"side": "left", "text": "\"...\""}, {"side": "right", "text": "\"...\""}]
#   }
# "crop" is how many source pixels down from the top of the texture to show, so
# a full-body sprite becomes a chest-up portrait; "scale" and "feet_y" are
# optional overrides for art that is not drawn at the same size.
#
# THE ANSWERS SHARE THIS BOX: a conversation can end in a set of choices, and
# they are drawn inside the same frame, beside the last line, which stays where
# it is. One panel for the whole exchange, so nothing on screen jumps when the
# player goes from reading to answering.
#
# A LIST CAN BRING A NOTE: a list whose answers depend on a number the player
# cannot see (the phrase list's standing with the enemy) hands that note over.
# It takes the slot above the question while the answers are up, and the line
# that was there comes back when the list closes.
#
# A LIST CAN SCROLL: `ask(options, note, true)` puts the answers in a fixed-height
# window, one wide row each, with a vertical scroll. Every row stays in the list,
# so a long list (the standoff phrases) is never cut at four slots; Up and Down
# walk the rows, and the window scrolls to keep the focused row in sight.
#
# STYLE: every colour and font size in the box — the outer frame, the inner
# panel, the speaker names, the lines, the rules under the names, the next-line
# arrow, the answers and the portrait tints — comes from
# resources/ui/retro_theme.tres, so restyling the box is editing the theme, not
# this script or its scene.

signal dialogue_finished
## The answer the player picked. The box stays open with the last line: the scene
## that owns the conversation closes it, or asks again after the counter.
signal choice_chosen(id: StringName)

## The one-menu rule: a conversation takes the screen too, so the pause menu
## waits until it is over rather than opening on top of it.
const UI_MODAL := preload("res://scripts/ui/ui_modal.gd")

const PORTRAIT_SCALE: float = 2.0
const PORTRAIT_FEET_Y: float = 336.0
const PORTRAIT_CENTER_RIGHT: float = 476.0
const PORTRAIT_CENTER_LEFT: float = 152.0
const REVEAL_CPS: float = 55.0
const THEME := preload("res://resources/ui/retro_theme.tres")

# Answers: a 2 x 2 grid on the right of the inner panel, clear of the text on the
# left, which narrows to leave them room.
const CHOICE_LEFT: float = 306.0
const CHOICE_TOP: float = 28.0
const CHOICE_CELL := Vector2(128, 62)
const CHOICE_GAP: int = 8
# The height the answers may use, whatever their number: one more answer makes
# the cells shorter rather than making the box taller.
const CHOICE_BAND: float = 162.0
# A scrolling list: one column of fixed-height rows in a fixed-height window.
# Three rows are in sight at once, and the rest wait below the scroll.
const LIST_ROW_HEIGHT: float = 52.0
const LIST_SEPARATION: int = 2
const LIST_ROWS: int = 3
const LIST_HEIGHT: float = LIST_ROW_HEIGHT * LIST_ROWS + LIST_SEPARATION * (LIST_ROWS - 1)
const LIST_WIDTH: float = 264.0
const HINT_DEFAULT: String = "ARROWS MOVE   ENTER OK   ESC BACK"
const HINT_SCROLL: String = "UP/DOWN   ENTER   ESC"
const TEXT_RIGHT: float = 572.0
const NARROW_TEXT_RIGHT: float = 292.0
## The speaker name over a note: the note is the game talking, not a person.
const NOTE_NAME: String = "STANDING"

@onready var portrait_left: Sprite2D = $Root/PortraitLeft
@onready var portrait_right: Sprite2D = $Root/PortraitRight
@onready var top_name: Label = $Root/Frame/Inner/TopName
@onready var top_rule: Panel = $Root/Frame/Inner/TopRule
@onready var top_text: Label = $Root/Frame/Inner/TopText
@onready var bottom_name: Label = $Root/Frame/Inner/BottomName
@onready var bottom_rule: Panel = $Root/Frame/Inner/BottomRule
@onready var bottom_text: Label = $Root/Frame/Inner/BottomText
@onready var arrow: Polygon2D = $Root/Frame/Inner/Arrow

var is_displaying: bool = false
## True while the answers are up. The scene that owns the conversation reads it
## to know where the exchange is.
var asking: bool = false
## True between an answer being taken and the owner's next move. The box keeps
## the last line up and takes no key while the owner opens the counter or ends
## the exchange, so the press that picked the answer does nothing else.
var awaiting_owner: bool = false

var _choices: GridContainer = null
## The fixed-height scrolling list, used when ask() is called with `scroll`.
var _list_scroll: ScrollContainer = null
var _list_box: VBoxContainer = null
var _scrolling: bool = false
var _choice_hint: Label = null
var _cursor: Label = null
var _choice_buttons: Array[Button] = []
var _participants: Dictionary = {}
var _lines: Array = []
## The answers to show when the last line is done, taken from the conversation.
## They wait here so the box can turn into its answer state without closing:
## one panel for the whole exchange.
var _pending: Array[Dictionary] = []
var _index: int = -1
var _opened_on_frame: int = -1
var _typing: bool = false
var _revealed: float = 0.0
## Portrait tints, read out of the theme, so they are vars rather than consts:
## the speaker in full colour, the listener dimmed.
var _speaker_tint: Color = THEME.get_color(&"speaker_tint", &"DialogueBox")
var _listener_tint: Color = THEME.get_color(&"listener_tint", &"DialogueBox")

func _ready() -> void:
	visible = false
	set_process(false)
	# The arrow is drawn geometry, so it takes its colour from the theme by hand;
	# _clear_entries() below hides it.
	arrow.color = THEME.get_color(&"next_arrow_color", &"DialogueBox")
	_build_choices()
	_clear_entries()

	# Slow pulse on the next-line triangle
	var blink := create_tween().set_loops()
	blink.tween_property(arrow, "modulate:a", 0.25, 0.55).set_trans(Tween.TRANS_SINE)
	blink.tween_property(arrow, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_SINE)

# --- Opening ---------------------------------------------------------------

func start_conversation(conversation: Dictionary) -> void:
	var lines: Array = conversation.get("lines", [])
	if lines.is_empty():
		return

	_participants = conversation.get("participants", {})
	_lines = lines
	# A new conversation replaces the old one whole: answers left over from the
	# last exchange would otherwise stay on screen and keep the keys.
	if asking:
		_hide_answers()
	awaiting_owner = false
	_pending.assign(conversation.get("choices", []))
	_index = -1
	is_displaying = true
	visible = true
	UI_MODAL.claim(self)
	_opened_on_frame = Engine.get_process_frames()
	_clear_entries()
	_apply_participants()
	set_process(true)
	_advance()

func close() -> void:
	if not is_displaying:
		return
	is_displaying = false
	_hide_answers()
	_pending.clear()
	visible = false
	set_process(false)
	arrow.visible = false
	# Released before the signal, so a screen the conversation opens (the clerk's
	# choices) can claim the gate straight away.
	UI_MODAL.release(self)
	dialogue_finished.emit()

# --- Input / reveal --------------------------------------------------------

func _process(delta: float) -> void:
	if not is_displaying:
		return
	# The answers own the keys while they are up, and the box is idle after one is
	# taken: a Button moves and picks itself, and the owner decides what is next.
	if asking or awaiting_owner:
		return

	if _typing:
		_revealed += delta * REVEAL_CPS
		bottom_text.visible_characters = mini(int(_revealed), bottom_text.text.length())
		if bottom_text.visible_characters >= bottom_text.text.length():
			_finish_typing()

	# The press that opened the box belongs to the overworld, not to us.
	if Engine.get_process_frames() == _opened_on_frame:
		return

	if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("ui_accept"):
		_advance()

func _advance() -> void:
	if _typing:
		_finish_typing()
		return

	_index += 1
	if _index >= _lines.size():
		# The answers take the place of the next line, in this same box and beside
		# the line that was just read. Only a conversation with no answers ends.
		if _pending.is_empty():
			close()
		else:
			ask(_pending)
		return
	_display_entry()

func _finish_typing() -> void:
	_typing = false
	bottom_text.visible_characters = -1
	arrow.visible = true

# --- Answers ---------------------------------------------------------------

## Show the answers beside the last line. The conversation must still be up: the
## last line is the question the player answers, and it keeps its place. `note`
## is game state the choice needs, shown above the question; it is empty for
## every list that does not need one. With `scroll`, the answers go in the
## fixed-height one-column scrolling list instead of the grid.
func ask(options: Array[Dictionary], note: String = "", scroll: bool = false) -> void:
	if not is_displaying or asking:
		return
	asking = true
	awaiting_owner = false
	# Finished before the answers are built, so nobody reads half a question
	# beside them.
	_finish_typing()
	arrow.visible = false
	_narrow_text()
	_show_note(note)
	_fill_choices(options, scroll)
	# The press that ended the conversation belongs to it: taking the focus on
	# the next frame keeps it from also pressing the first answer.
	_focus_first_choice.call_deferred()
	UI_MODAL.claim(self)

## The answers go away and the last line stays. The scene that owns the exchange
## then asks again (the counter closing) or closes the box (LEAVE).
func _hide_answers() -> void:
	asking = false
	awaiting_owner = false
	_clear_choices()
	_widen_text()

func _build_choices() -> void:
	var inner: Node = bottom_text.get_parent()
	_choices = GridContainer.new()
	_choices.name = "Choices"
	_choices.columns = 2
	_choices.add_theme_constant_override("h_separation", CHOICE_GAP)
	_choices.add_theme_constant_override("v_separation", CHOICE_GAP)
	_choices.position = Vector2(CHOICE_LEFT, CHOICE_TOP)
	_choices.visible = false
	inner.add_child(_choices)

	# The scrolling list sits in the same answer band as the grid, so the box
	# keeps its size and the last line stays where it is. Its height is fixed:
	# extra rows scroll instead of pushing the list out of the box.
	_list_scroll = ScrollContainer.new()
	_list_scroll.name = "ScrollList"
	_list_scroll.position = Vector2(CHOICE_LEFT, CHOICE_TOP)
	_list_scroll.size = Vector2(LIST_WIDTH, LIST_HEIGHT)
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# The focused row has to come into view when the arrow keys move past the
	# visible rows, or the player can pick a phrase he cannot see.
	_list_scroll.follow_focus = true
	_list_scroll.visible = false
	inner.add_child(_list_scroll)
	_list_box = VBoxContainer.new()
	_list_box.name = "Rows"
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", LIST_SEPARATION)
	_list_scroll.add_child(_list_box)
	# The cursor is a label beside the answers, so it follows the scroll too.
	_list_scroll.get_v_scroll_bar().value_changed.connect(_on_list_scrolled)

	_choice_hint = Label.new()
	_choice_hint.name = "ChoiceHint"
	_choice_hint.theme_type_variation = &"MutedLabel"
	_choice_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_choice_hint.add_theme_font_size_override("font_size", 10)
	_choice_hint.visible = false
	inner.add_child(_choice_hint)

	# The gold cell already marks the answer; the arrow names it the way the rest
	# of the game's menus do.
	_cursor = Label.new()
	_cursor.name = "ChoiceCursor"
	_cursor.text = "\u25b6"
	_cursor.add_theme_font_size_override("font_size", 11)
	_cursor.add_theme_color_override("font_color",
			THEME.get_color(&"answer_cursor_color", &"DialogueBox"))
	_cursor.visible = false
	inner.add_child(_cursor)

## One button per answer, in the order the NPC handed them over. A locked answer
## stays on screen, greyed and named with its level. With `scroll` the answers
## go in the fixed-height one-column list, whose rows scroll under Up and Down.
func _fill_choices(options: Array[Dictionary], scroll: bool) -> void:
	_clear_choices()
	_scrolling = scroll
	_choices.visible = not scroll
	_list_scroll.visible = scroll
	_choice_hint.visible = true
	var container: Control = _choices
	var cell_width: float = CHOICE_CELL.x
	var cell_height: float = CHOICE_CELL.y
	if scroll:
		container = _list_box
		_list_scroll.scroll_vertical = 0
		# The list reaches lower than the grid, so the hint sits in the gap
		# between the level chip and the list instead of over the last row.
		_choice_hint.text = HINT_SCROLL
		_choice_hint.position = Vector2(152.0, 172.0)
		_choice_hint.size = Vector2(150.0, 14.0)
	else:
		# One or two answers stand in a single column, like the short list a
		# passer-by offers; three or more use the 2 x 2 grid. Both fill the same
		# band, so the box does not change size with the number of answers. An
		# answer that asks for `wide` keeps the whole list in one column: a bag
		# item's name is longer than a 128-wide cell can show.
		_choice_hint.text = HINT_DEFAULT
		_choice_hint.position = Vector2(210.0, 172.0)
		_choice_hint.size = Vector2(300.0, 14.0)
		var wide: bool = false
		for option in options:
			if bool(option.get("wide", false)):
				wide = true
				break
		_choices.columns = 1 if wide or options.size() <= 2 else 2
		cell_width = CHOICE_CELL.x if _choices.columns == 2 \
				else CHOICE_CELL.x * 2.0 + float(CHOICE_GAP)
		var rows: int = ceili(float(options.size()) / float(_choices.columns))
		cell_height = minf(CHOICE_CELL.y,
				(CHOICE_BAND - float(CHOICE_GAP) * float(rows - 1)) / float(rows))
	for option in options:
		var id: StringName = StringName(str(option.get("id", "")))
		if id == &"":
			continue
		var label: String = String(option.get("label", String(id)))
		var locked: bool = bool(option.get("locked", false))
		var button := Button.new()
		button.name = "%sButton" % String(id).capitalize()
		button.text = "%s\nNEEDS LV %d" % [label, int(option.get("min_level", 1))] \
				if locked else label
		button.disabled = locked
		button.theme_type_variation = &"DialogueAnswer"
		if scroll:
			button.custom_minimum_size = Vector2(0, LIST_ROW_HEIGHT)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			button.custom_minimum_size = Vector2(cell_width, cell_height)
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER
		# A press picks, not a release: the player hits the answer with the same
		# key he talks with, so one tap is one choice.
		button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		button.mouse_entered.connect(button.grab_focus)
		button.focus_entered.connect(_on_choice_focused.bind(button))
		button.pressed.connect(_choose.bind(id))
		container.add_child(button)
		_choice_buttons.append(button)

func _clear_choices() -> void:
	for button in _choice_buttons:
		# Out of the container now: a row freed later would still be a child while
		# the next set is named.
		button.get_parent().remove_child(button)
		button.queue_free()
	_choice_buttons.clear()
	_scrolling = false
	_choices.visible = false
	_list_scroll.visible = false
	_choice_hint.visible = false
	_cursor.visible = false

func _on_choice_focused(button: Button) -> void:
	if not asking:
		return
	_place_cursor(button)

## The arrow beside the focused answer is drawn over the box, not inside the
## list, so it is placed from the button's place on screen: the same sums work for
## the grid and for a row the scrolling list has moved.
func _place_cursor(button: Button) -> void:
	if not asking or not is_instance_valid(button) or not button.is_inside_tree():
		return
	var inner: Control = bottom_text.get_parent()
	var top_left: Vector2 = button.get_global_rect().position - inner.get_global_rect().position
	_cursor.position = top_left + Vector2(6.0, button.size.y * 0.5 - 9.0)
	_cursor.visible = true

## Called when the scrolling list moves: the cursor keeps its row. The list's
## rows move after the scroll value changes, so the cursor is placed next idle.
func _on_list_scrolled(_value: float) -> void:
	if asking and _scrolling:
		_place_cursor_on_focus.call_deferred()

func _place_cursor_on_focus() -> void:
	if not asking or not _scrolling:
		return
	var focused: Control = get_viewport().gui_get_focus_owner()
	if focused is Button:
		_place_cursor(focused as Button)

## The first answer that can be picked: the first one itself may be locked.
## The call is deferred, so the box or its answers may have closed or left the
## tree before it runs: there is nothing to focus then.
func _focus_first_choice() -> void:
	if not asking or not is_inside_tree():
		return
	for button in _choice_buttons:
		if not button.disabled and button.is_inside_tree():
			button.grab_focus()
			return

func _choose(id: StringName) -> void:
	if not asking:
		return
	# Shut before the id is reported: the counter may open on this same press, and
	# it must not find live answers behind it. The box then waits, last line up,
	# for the owner's next move.
	_hide_answers()
	awaiting_owner = true
	choice_chosen.emit(id)

## The note takes the slot above the question; a list with no note gets the line
## that was there back, so a standing never outlives the list that asked for it.
## The index runs past the last line once the answers take over, so it is held at
## that line: the slot above the question is the one before it.
func _show_note(note: String) -> void:
	var last: int = mini(_index, _lines.size() - 1)
	if note.is_empty():
		_show_top_line(last - 1)
		return
	top_name.text = NOTE_NAME
	top_text.text = note
	_fit_rule(top_rule, top_name)

# The text column gives the answers room, and takes it back when they leave.
func _narrow_text() -> void:
	top_text.offset_right = NARROW_TEXT_RIGHT
	bottom_text.offset_right = NARROW_TEXT_RIGHT

func _widen_text() -> void:
	top_text.offset_right = TEXT_RIGHT
	bottom_text.offset_right = TEXT_RIGHT

# --- Rendering -------------------------------------------------------------

func _display_entry() -> void:
	var entry: Dictionary = _lines[_index]
	var side: String = String(entry.get("side", "right"))

	bottom_name.text = _speaker_name(side)
	bottom_text.text = String(entry.get("text", ""))
	_fit_rule(bottom_rule, bottom_name)

	# The previous line stays on screen above, like a scrolling conversation
	_show_top_line(_index - 1)

	_highlight(side)

	bottom_text.visible_characters = 0
	_revealed = 0.0
	_typing = true
	arrow.visible = false

func _clear_entries() -> void:
	_clear_top_line()
	bottom_name.text = ""
	bottom_text.text = ""
	bottom_rule.size.x = 0.0
	arrow.visible = false

## The line one above the question, painted by the same code that puts it back
## when a note gives the slot back. An index under 0 empties the slot.
func _show_top_line(index: int) -> void:
	if index < 0:
		_clear_top_line()
		return
	var line: Dictionary = _lines[index]
	top_name.text = _speaker_name(String(line.get("side", "right")))
	top_text.text = String(line.get("text", ""))
	_fit_rule(top_rule, top_name)

## The top slot only ever holds the previous line, so opening, closing and the
## first line of a conversation all empty it the same way.
func _clear_top_line() -> void:
	top_name.text = ""
	top_text.text = ""
	top_rule.size.x = 0.0

func _speaker_name(side: String) -> String:
	var participant: Dictionary = _participants.get(side, {})
	return String(participant.get("name", "")).to_upper()

# Underline sits just under the name, a little wider than the text
func _fit_rule(rule: Control, name_label: Label) -> void:
	if name_label.text.is_empty():
		rule.size.x = 0.0
		return
	rule.size.x = name_label.get_minimum_size().x + 10.0

# --- Portraits -------------------------------------------------------------

func _apply_participants() -> void:
	_setup_portrait(portrait_left, _participants.get("left", {}), PORTRAIT_CENTER_LEFT)
	_setup_portrait(portrait_right, _participants.get("right", {}), PORTRAIT_CENTER_RIGHT)

func _setup_portrait(sprite: Sprite2D, participant: Dictionary, center_x: float) -> void:
	var texture: Texture2D = participant.get("texture")
	if texture == null:
		sprite.visible = false
		return

	var crop: int = mini(int(participant.get("crop", 118)), texture.get_height())
	var texture_scale: float = float(participant.get("scale", PORTRAIT_SCALE))
	var feet_y: float = float(participant.get("feet_y", PORTRAIT_FEET_Y))

	sprite.texture = texture
	sprite.region_enabled = true
	sprite.region_rect = Rect2(0, 0, texture.get_width(), crop)
	sprite.centered = false
	sprite.scale = Vector2(texture_scale, texture_scale)

	var drawn: Vector2 = Vector2(texture.get_width(), crop) * texture_scale
	sprite.position = Vector2(center_x - drawn.x * 0.5, feet_y - drawn.y)
	sprite.modulate = _listener_tint
	sprite.visible = true

func _highlight(side: String) -> void:
	_tint_portrait(portrait_left, _speaker_tint if side == "left" else _listener_tint)
	_tint_portrait(portrait_right, _speaker_tint if side == "right" else _listener_tint)

func _tint_portrait(sprite: Sprite2D, target: Color) -> void:
	if not sprite.visible:
		return
	create_tween().tween_property(sprite, "modulate", target, 0.12)

# --- Input while answering ------------------------------------------------

func _input(event: InputEvent) -> void:
	if not asking:
		return
	# A scrolling list walks its rows with Up and Down; follow_focus scrolls the
	# window, and the ends stop instead of wrapping.
	if _scrolling and not _choice_buttons.is_empty() \
			and (event.is_action_pressed("ui_up", true) \
			or event.is_action_pressed("ui_down", true)):
		var step: int = -1 if event.is_action_pressed("ui_up", true) else 1
		var focused: Control = get_viewport().gui_get_focus_owner()
		var current: int = maxi(_choice_buttons.find(focused), 0)
		var next: int = clampi(current + step, 0, _choice_buttons.size() - 1)
		_choice_buttons[next].grab_focus()
		get_viewport().set_input_as_handled()
		return
	# Esc leaves, which is the last answer on every list.
	if event.is_action_pressed("ui_cancel"):
		_choose(&"leave")
		get_viewport().set_input_as_handled()
