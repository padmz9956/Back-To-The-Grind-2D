class_name StatsHud
extends "res://scripts/ui/hud_chip.gd"

## The XP readout outside battle: "LV 2   XP 1/100", and under it, while points
## wait, "2 SKILL POINTS - MENU". A level's reward is then seen on the street,
## not only after opening the pause menu.
##
## Stats builds this itself (it owns the sheet), the way Wallet owns the money
## chip, so no scene has to add a node. It sits in the bottom-left corner, clear
## of the money and bills chips at the top left: the battle has its own XP bar
## and its own level-up line. The box, the theme and the hiding come from
## HudChip.
##
## Nothing here keeps a number. The level and the XP are Game's, the points are
## Stats', and the text is redrawn from those when their signals say they moved.

var _game: Node = null
var _stats: Node = null
var _level: Label = null
var _points: Label = null

func _build() -> void:
	# The opposite corner, 44 px up from the bottom edge: the bills chip grows with
	# its due date, so a row under it would be overlapped. The anchor keeps the
	# corner clear at any window size.
	var panel := _build_panel(44.0, true)
	var column := _build_column(panel)

	_level = Label.new()
	_level.name = "Level"
	_level.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level.add_theme_font_size_override("font_size", 12)
	column.add_child(_level)

	_points = Label.new()
	_points.name = "Points"
	# Gold, the accent every other "there is something for you" line uses.
	_points.theme_type_variation = &"AccentLabel"
	_points.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_points.add_theme_font_size_override("font_size", 11)
	column.add_child(_points)

func _connect_sources() -> void:
	_game = get_node_or_null("/root/Game")
	_stats = get_node_or_null("/root/Stats")
	if _game == null or _stats == null:
		push_warning("StatsHud: Game or Stats is missing; the readout will not update.")
		return

	_game.xp_changed.connect(_on_xp_changed)
	_game.level_gained.connect(_on_level_gained)
	# A load and a new run both put the hero back together through this signal,
	# so the readout of the last run never survives into the next one.
	_game.party_updated.connect(refresh)
	_stats.changed.connect(refresh)

## Redraw from Game and Stats. The XP is clamped to the level's target so a
## saved number above it can never read as "51/50".
func refresh() -> void:
	if _level == null or _game == null or _stats == null:
		return
	var needed: int = int(_game.exp_to_next_level())
	var exp: int = clampi(int(_game.player_stats.get("exp", 0)), 0, needed)
	_level.text = "LV %d   XP %d/%d" % [int(_game.player_stats.get("level", 1)), exp, needed]

	var points: int = int(_stats.free_points)
	_points.visible = points > 0
	_points.text = "%d SKILL POINT%s - MENU" % [points, "" if points == 1 else "S"]
	_sync_visibility()

## The lines a player would read, for the play test.
func reading_text() -> String:
	if _level == null:
		return ""
	return "%s  %s" % [_level.text, _points.text] if _points.visible else _level.text

func _on_xp_changed(_exp: int, _needed: int) -> void:
	refresh()

func _on_level_gained(_level_now: int, _levels: int) -> void:
	refresh()
