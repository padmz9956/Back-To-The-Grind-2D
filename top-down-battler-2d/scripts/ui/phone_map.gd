extends Control

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const UiSound := preload("res://scripts/ui/ui_sound.gd")

## The GPS app: a full-screen map of the two streets the game walks on, opened
## from the phone's home screen. The phone steps aside while this is up, so the
## map has the whole 640x480 page the way a real navigation screen fills a phone.
##
## TWO STEPS DOWN: the first page lists the two overworlds, the town and the city.
## Choosing one opens the second page, which lists the places inside that level —
## the mart, his house, the road out, the casino, the office. A place is shown
## where it stands on the street, never as a picture of the room behind the door:
## the GPS answers "where is it", and walking there is what shows the inside.
##
## THE MAP IS THE LEVEL'S OWN PAINTING, not a second drawing of it: the texture is
## the one the scene draws under the hero, scaled to fit this window. A redrawn
## map therefore reaches the GPS by itself, and the two can never disagree about
## the shape of the streets.
##
## WHERE HE IS: a marker at Game.player_position, turned back into art pixels by
## the level's own draw scale (the painted streets are drawn at 2.5x), so the pin
## lands on the spot he stands on. It shows only on the level whose scene is open,
## so the map never claims he is somewhere he is not.
##
## LOOK AROUND: the whole level fits at zoom 1. Choosing a place zooms to 2x on
## that spot; the mouse wheel or Z/X zoom in to 3x; a drag on the map or W/A/S/D
## pans, and the pan is clamped so the map cannot be dragged off its own window.

signal closed

const THEME := preload("res://resources/ui/retro_theme.tres")
## The desk's hours, so the GPS note and the sign on the desk agree.
const STAMP_JOB := preload("res://scripts/economy/stamp_job.gd")
const STYLE := preload("res://scripts/ui/phone_style.gd")
## The GPS app's colour, the same as its tile on the phone's home screen.
const GPS_ACCENT := Color(0.08, 0.71, 0.79)

const PAN_STEP: float = 24.0
const ZOOM_MIN: float = 1.0
const ZOOM_MAX: float = 3.0
const ZOOM_STEP: float = 0.25
## What a chosen place zooms to: close enough to read the building, wide enough
## to keep the streets round it in sight.
const PLACE_ZOOM: float = 2.0
const SPOT_SIZE: Vector2 = Vector2(18, 18)
const PIN_SIZE: Vector2 = Vector2(22, 22)

## The two overworlds, and the places inside each. `point` is in the painting's
## own pixels, taken from the door patches the controllers already use, so a
## place sits on the doorway the hero actually steps into. `texture` is loaded on
## first use: two map paintings are not worth carrying through the title screen.
const LEVELS: Array[Dictionary] = [
	{
		"id": "overworld", "name": "THE TOWN", "scale": 2.5,
		"texture": "res://assets/maps/gameMaptopdown.png",
		"note": "The road east leads to the city. Hoodlums hold the corners.",
		"places": [
			{
				"name": "THE MART", "point": Vector2(490, 251),
				"note": "Food, drink and a bigger bag. On the north row.",
			},
			{
				"name": "THEODORE'S HOUSE", "point": Vector2(792, 601),
				"note": "The bed ends the day and brings the next one on.",
			},
			{
				"name": "ROAD TO THE CITY", "point": Vector2(1186, 776),
				"note": "Walk off the south-east edge and the city opens.",
			},
		],
	},
	{
		"id": "city1", "name": "THE CITY", "scale": 2.5,
		"texture": "res://assets/maps/city1.png",
		"note": "City hall, the 777 and the office stand on these streets.",
		"places": [
			{
				"name": "THE 777", "point": Vector2(750, 268),
				"note": "Slots and tables, under the marquee on the north row.",
			},
			{
				"name": "THE OFFICE", "point": Vector2(985, 288),
				"note": "The stamp desk. {HOURS}, Monday to Friday.",
			},
			{
				"name": "ROAD TO THE TOWN", "point": Vector2(14, 340),
				"note": "The west end of the road, back the way he came.",
			},
		],
	},
]

var _area_name: Label = null
var _card_title: Label = null
var _note: Label = null
var _status: Label = null
var _view: Control = null
var _canvas: TextureRect = null
var _pin: Control = null
var _column: VBoxContainer = null
var _buttons: Array[Button] = []
var _spots: Array[Control] = []
var _textures: Dictionary = {}

## &"levels" is the two overworlds; &"places" is what stands inside the chosen
## one. One value drives which list is built and which markers show.
var _page: StringName = &"levels"
var _selected: String = ""
var _place: int = -1
var _zoom: float = ZOOM_MIN
var _offset: Vector2 = Vector2.ZERO
var _dragging: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = THEME
	_build()
	visible = false

# --- Building -------------------------------------------------------------
func _build() -> void:
	var dim := Panel.new()
	dim.name = "Dim"
	dim.theme_type_variation = &"DimOverlay"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var board := Panel.new()
	board.name = "Board"
	board.theme_type_variation = &"PhoneScreen"
	board.position = Vector2(8, 8)
	board.size = Vector2(624, 464)
	board.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(board)

	var title := Label.new()
	title.name = "Title"
	title.theme_type_variation = &"PhoneTitle"
	title.text = "GPS"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", GPS_ACCENT.lightened(0.35))
	title.position = Vector2(20, 14)
	board.add_child(title)

	_area_name = Label.new()
	_area_name.name = "AreaName"
	_area_name.theme_type_variation = &"PhoneTitle"
	_area_name.position = Vector2(76, 19)
	board.add_child(_area_name)

	var hint := Label.new()
	hint.name = "Hint"
	hint.theme_type_variation = &"PhoneHint"
	hint.text = "DRAG OR WASD LOOK   Z X ZOOM   C CLOSE"
	hint.add_theme_color_override("font_color", GPS_ACCENT.lightened(0.25))
	hint.position = Vector2(300, 21)
	board.add_child(hint)

	_build_view(board)
	_build_column(board)

func _build_view(board: Panel) -> void:
	var frame := Panel.new()
	frame.name = "Frame"
	frame.add_theme_stylebox_override("panel", STYLE.card_style(GPS_ACCENT))
	frame.position = Vector2(20, 52)
	frame.size = Vector2(404, 400)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(frame)

	# The window the painting is seen through: it clips, so a zoomed map fills
	# the frame instead of drawing over the lists.
	_view = Control.new()
	_view.name = "View"
	_view.position = frame.position
	_view.size = frame.size
	_view.clip_contents = true
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.gui_input.connect(_on_view_input)
	board.add_child(_view)

	_canvas = TextureRect.new()
	_canvas.name = "Painting"
	_canvas.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_canvas.stretch_mode = TextureRect.STRETCH_SCALE
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(_canvas)

	# One marker per place, reused as the chosen level changes.
	for index in _most_places():
		var spot := Marker.new()
		spot.name = "Spot%d" % index
		spot.size = SPOT_SIZE
		spot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spot.visible = false
		_view.add_child(spot)
		_spots.append(spot)

	_pin = Marker.new()
	_pin.name = "You"
	_pin.size = PIN_SIZE
	# His own marker is always the ringed one; the places grow a ring when chosen.
	_pin.selected = true
	_pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin.visible = false
	_view.add_child(_pin)

func _build_column(board: Panel) -> void:
	_column = VBoxContainer.new()
	_column.name = "Column"
	_column.position = Vector2(440, 52)
	_column.size = Vector2(164, 400)
	_column.add_theme_constant_override("separation", 5)
	board.add_child(_column)

# --- Opening and closing --------------------------------------------------
func open() -> void:
	if visible:
		return
	visible = true
	_dragging = false
	_selected = _here_id() if _here_id() != "" else String(LEVELS[0]["id"])
	_show_page(&"levels")
	UiSound.play(UiSound.SELECT)

func close() -> void:
	if not visible:
		return
	visible = false
	_dragging = false
	UiSound.play(UiSound.CANCEL)
	closed.emit()

# --- The two pages --------------------------------------------------------
## Show one of the two pages: the two levels, or the places inside the chosen
## one. Every way into a page comes through here, so the zoom and the pan start
## whole and the first row takes the focus whatever order the pages are reached.
func _show_page(page: StringName) -> void:
	_page = page
	_place = -1
	_zoom = ZOOM_MIN
	_offset = Vector2.ZERO
	_show_level()
	_fill_column()
	_focus_first()

## The places inside the level on the map, with the way back to the level list.
func _open_places() -> void:
	_show_page(&"places")
	UiSound.play(UiSound.SELECT)

## Back to the level list. From there, Esc and C close the map.
func _back_page() -> void:
	if _page != &"places":
		return
	_show_page(&"levels")
	UiSound.play(UiSound.CANCEL)

func _select_level(id: String) -> void:
	if _level(id).is_empty():
		return
	_selected = id
	_show_page(&"levels")
	UiSound.play(UiSound.SELECT)

## Zoom to a place and say what it is. The painting is the level's own, so this
## only moves the view: nothing behind the door is shown.
func _select_place(index: int) -> void:
	var places: Array = _level(_selected).get("places", [])
	if index < 0 or index >= places.size():
		return
	_place = index
	_zoom = PLACE_ZOOM
	_center_on(places[index]["point"])
	_update_card()
	UiSound.play(UiSound.SELECT)
	# The chosen row keeps the focus (BACK is the row above the places), so Enter
	# on it again does not walk the player back out of the page.
	var row: int = index + 1
	if row < _buttons.size():
		_buttons[row].grab_focus.call_deferred()

# --- Drawing the chosen level --------------------------------------------
func _show_level() -> void:
	var level := _level(_selected)
	if level.is_empty():
		return
	_canvas.texture = _texture(String(level["texture"]))
	_area_name.text = String(level["name"])
	_layout_map()

## The card under the list: the level on the first page, the chosen place on the
## second one.
func _update_card() -> void:
	var level := _level(_selected)
	if _page == &"places" and _place >= 0:
		var place: Dictionary = (level["places"] as Array)[_place]
		_card_title.text = "THE PLACE"
		_note.text = _place_note(place)
		_status.text = _place_name(_place).to_upper()
		_status.modulate = THEME.get_color(&"accent", &"Phone")
		return
	_card_title.text = "WHAT IS HERE"
	_note.text = String(level["note"])
	var here: bool = _selected == _here_id()
	_status.text = "YOU ARE HERE" if here else "NOT YOUR AREA"
	_status.modulate = THEME.get_color(&"good", &"Phone") if here else Color(1, 1, 1, 0.7)

## A place note, with the desk's hours asked of the job that keeps them: the GPS
## cannot print different hours from the sign on the desk.
func _place_note(place: Dictionary) -> String:
	return String(place["note"]).replace("{HOURS}", STAMP_JOB.hours_text())

## Both lists are built from the level table every time the page changes, so a
## third street or a new place is one entry in LEVELS and nothing else.
func _fill_column() -> void:
	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	_buttons.clear()

	if _page == &"levels":
		_add_heading("LEVELS")
		var here: String = _here_id()
		for level in LEVELS:
			var id: String = String(level["id"])
			_add_button(String(level["name"]) + ("   HERE" if id == here else ""),
					_select_level.bind(id))
	else:
		var level := _level(_selected)
		_add_heading("PLACES IN " + String(level["name"]))
		_add_button("BACK TO LEVELS", _back_page)
		var places: Array = level["places"]
		for index in places.size():
			_add_button(_place_name(index), _select_place.bind(index))

	# The card comes after the list on both pages, so it sits at the same height.
	var card := PanelContainer.new()
	card.name = "Card"
	card.add_theme_stylebox_override("panel", STYLE.card_style(GPS_ACCENT))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	card.add_child(box)

	_card_title = Label.new()
	_card_title.theme_type_variation = &"PhoneHint"
	_card_title.add_theme_color_override("font_color", GPS_ACCENT.lightened(0.35))
	box.add_child(_card_title)

	_note = Label.new()
	_note.name = "Note"
	_note.theme_type_variation = &"PhoneText"
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_note)

	_status = Label.new()
	_status.name = "Status"
	_status.theme_type_variation = &"PhoneHint"
	box.add_child(_status)

	_update_card()

func _add_heading(text: String) -> void:
	var heading := Label.new()
	heading.theme_type_variation = &"PhoneHint"
	heading.text = text
	_column.add_child(heading)

func _add_button(text: String, action: Callable) -> void:
	var button := Button.new()
	# Numbered, not named after the label: "THE 777" and "THE MART" would share
	# the name "The" and the second one would be renamed by the tree.
	button.name = "Row%d" % _buttons.size()
	button.custom_minimum_size = Vector2(0, 28)
	button.add_theme_font_size_override("font_size", 10)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text = text
	button.pressed.connect(action)
	button.mouse_entered.connect(button.grab_focus)
	STYLE.apply_row(button, GPS_ACCENT)
	_column.add_child(button)
	_buttons.append(button)

func _focus_first() -> void:
	if _buttons.is_empty():
		return
	_buttons[0].grab_focus.call_deferred()

# --- The map window -------------------------------------------------------
## Fit the painting in the window at zoom 1, then scale it by the zoom and move
## it by the pan. The pan is held inside the slack, so the map cannot be dragged
## off its own window when it is bigger than the window, and does not move at all
## when it fits.
func _layout_map() -> void:
	if _canvas.texture == null:
		return
	var fit: float = _fit()
	var drawn: Vector2 = Vector2(_canvas.texture.get_size()) * fit * _zoom
	var slack: Vector2 = (drawn - _view.size) * 0.5
	_offset = Vector2(
		clampf(_offset.x, -maxf(slack.x, 0.0), maxf(slack.x, 0.0)),
		clampf(_offset.y, -maxf(slack.y, 0.0), maxf(slack.y, 0.0)))
	_canvas.size = drawn
	_canvas.position = (_view.size - drawn) * 0.5 + _offset
	for index in _spots.size():
		_spot_position(index, fit)
		# The chosen place is ringed wherever the layout runs, so a zoom or a pan
		# cannot leave the marker and the card pointing at different spots.
		_spots[index].selected = index == _place
		_spots[index].queue_redraw()
	_place_pin(fit)

## The scale that fits the whole painting in the window.
func _fit() -> float:
	if _canvas.texture == null:
		return 1.0
	var art := Vector2(_canvas.texture.get_size())
	return minf(_view.size.x / art.x, _view.size.y / art.y)

## Put the pan where an art point sits in the middle of the window, then let
## _layout_map keep it inside the painting.
func _center_on(point: Vector2) -> void:
	var fit: float = _fit()
	var drawn: Vector2 = Vector2(_canvas.texture.get_size()) * fit * _zoom
	_offset = _view.size * 0.5 - (_view.size - drawn) * 0.5 - point * fit * _zoom
	_layout_map()

## A place is marked where it stands on the street. The markers belong to the
## second page: the first one shows the street and where the hero is.
func _spot_position(index: int, fit: float) -> void:
	var spot: Control = _spots[index]
	var places: Array = _level(_selected).get("places", [])
	spot.visible = _page == &"places" and index < places.size()
	if not spot.visible:
		return
	var point: Vector2 = places[index]["point"]
	spot.position = _canvas.position + point * fit * _zoom - spot.size * 0.5

## The hero's spot, in the window. Game.player_position is in the level's world
## pixels, and the painting is drawn at the level's own scale, so dividing by that
## scale lands on the same spot of the art the scene draws him over.
func _place_pin(fit: float) -> void:
	var here: bool = _selected == _here_id()
	_pin.visible = here
	if not here:
		return
	var art: Vector2 = Game.player_position / float(_level(_selected)["scale"])
	_pin.position = _canvas.position + art * fit * _zoom - _pin.size * 0.5

func _zoom_by(step: float) -> void:
	var zoomed: float = clampf(_zoom + step, ZOOM_MIN, ZOOM_MAX)
	if is_equal_approx(zoomed, _zoom):
		return
	_zoom = zoomed
	_layout_map()

func _on_view_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mouse.pressed
		elif mouse.pressed and mouse.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(ZOOM_STEP)
		elif mouse.pressed and mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(-ZOOM_STEP)
	elif event is InputEventMouseMotion and _dragging:
		_offset += (event as InputEventMouseMotion).relative
		_layout_map()

# --- Input ----------------------------------------------------------------
## C closes the map and gives the phone back. Esc goes back to the level list
## first, the way BACK does; on the level list it closes too. The map is a child
## of the phone, so it is called before the phone's own handlers and marks the
## press taken: the phone does not close under the map.
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("phone"):
		close()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		if _page == &"places":
			_back_page()
		else:
			close()
		get_viewport().set_input_as_handled()
		return
	# Z and X zoom, and the arrow keys are left to the lists for focus.
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			match key.physical_keycode:
				KEY_Z:
					_zoom_by(ZOOM_STEP)
					get_viewport().set_input_as_handled()
				KEY_X:
					_zoom_by(-ZOOM_STEP)
					get_viewport().set_input_as_handled()
	var pan := Vector2.ZERO
	if event.is_action_pressed("left"):
		pan.x += PAN_STEP
	elif event.is_action_pressed("right"):
		pan.x -= PAN_STEP
	elif event.is_action_pressed("up"):
		pan.y += PAN_STEP
	elif event.is_action_pressed("down"):
		pan.y -= PAN_STEP
	if pan == Vector2.ZERO:
		return
	_offset += pan
	_layout_map()
	get_viewport().set_input_as_handled()

# --- Reading the game -----------------------------------------------------
## The id of the level whose scene is open, or "" when there is none (a battle,
## the title screen). Asked of the scene rather than Game.current_location, which
## still names the street a fight started on.
func _here_id() -> String:
	var scene: Node = get_tree().current_scene
	if scene == null:
		return ""
	var id: String = scene.scene_file_path.get_file().get_basename()
	return id if not _level(id).is_empty() else ""

func _level(id: String) -> Dictionary:
	for level in LEVELS:
		if String(level["id"]) == id:
			return level
	return {}

## How many place markers the map needs: the most any level lists.
func _most_places() -> int:
	var most: int = 0
	for level in LEVELS:
		most = maxi(most, (level["places"] as Array).size())
	return most

func _place_name(index: int) -> String:
	var places: Array = _level(_selected).get("places", [])
	if index < 0 or index >= places.size():
		return ""
	return String(places[index]["name"])

func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(path)
	return _textures[path]

# --- Markers --------------------------------------------------------------
## A dot on the painting: the hero's own spot, or a place on the street. A place
## is a small dot until it is chosen and the card names it; the hero's marker is
## the ringed one, so it reads on grass, road and water alike.
class Marker extends Control:
	var selected: bool = false

	func _draw() -> void:
		var accent: Color = get_theme_color(&"accent", &"Phone")
		var ink: Color = get_theme_color(&"ink", &"Phone")
		var centre: Vector2 = size * 0.5
		if not selected:
			draw_circle(centre, 7.0, Color(0, 0, 0, 0.45))
			draw_circle(centre, 5.5, Color(1, 1, 1, 0.92))
			draw_circle(centre, 3.4, accent)
			return
		draw_circle(centre, 10.5, Color(0, 0, 0, 0.35))
		draw_circle(centre, 9.0, Color(1, 1, 1, 1))
		draw_circle(centre, 6.5, accent)
		draw_circle(centre, 2.2, ink)
