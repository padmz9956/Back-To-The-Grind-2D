class_name BillsHud
extends "res://scripts/ui/hud_chip.gd"

## The weekly bill on the street: "BILLS  $500" with "DUE SUN NOON - 6 DAYS"
## under it, and the amount in red while missed money is still owed.
##
## Bills builds this itself (it owns the deadline), the way Wallet owns the money
## chip, so no scene has to add a node. It takes the row under the money chip.
## The box, the theme and the hiding come from HudChip.
##
## The words come from Bills.bill_text() and Bills.due_text(), so the pause menu
## and this chip read the same amount.

var _bills: Node = null
var _amount: Label = null
var _due: Label = null
## The red a late bill is printed in: the theme's own "money going out" colour.
var _late_tint: Color = THEME.get_color(&"spend_color", &"WalletHud")

func _build() -> void:
	# The row under the money chip, grown downwards with its due date.
	var panel := _build_panel(44.0)
	var column := _build_column(panel)

	_amount = Label.new()
	_amount.name = "Amount"
	_amount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_amount.add_theme_font_size_override("font_size", 12)
	column.add_child(_amount)

	_due = Label.new()
	_due.name = "Due"
	_due.theme_type_variation = &"MutedLabel"
	_due.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_due.add_theme_font_size_override("font_size", 11)
	column.add_child(_due)

func _connect_sources() -> void:
	_bills = get_node_or_null("/root/Bills")
	if _bills == null:
		push_warning("BillsHud: the Bills autoload is missing; the readout will not update.")
		return

	_bills.changed.connect(refresh)
	var clock: Node = _clock()
	if clock != null:
		# The countdown is in days and hours, so an hour is often enough.
		clock.hour_changed.connect(_on_hour_changed)

## Redraw from Bills. Safe to call at any time.
func refresh() -> void:
	if _amount == null or _bills == null:
		return
	_amount.text = String(_bills.bill_text())
	_amount.modulate = _late_tint if _bills.is_late() else Color.WHITE
	_due.text = String(_bills.due_text())
	_sync_visibility()

## The lines a player would read, for the play test.
func reading_text() -> String:
	if _amount == null:
		return ""
	return "%s  %s" % [_amount.text, _due.text]

func _on_hour_changed(_hour: int, _day: int) -> void:
	refresh()
