class_name WalletHud
extends "res://scripts/ui/hud_chip.gd"

## The money display: "$1,234" in the top-left corner, rolling from the old
## balance to the new one and flashing green on a gain, red on a spend.
##
## Wallet builds this itself (it owns one instance), the way GameClock owns the
## clock HUD, so no scene has to add a node. Show or hide it with
## Wallet.set_hud_visible() / toggle_hud().
##
## The roll is display only: it animates a float towards the new balance for a
## third of a second while Wallet keeps the exact integer cents. refresh() snaps
## back to the real value, which is what a load and a new run use.
##
## Top-left because the clock HUD already has the top-right, with the bills chip
## on the row below. The box, the theme and the hiding come from HudChip.

const ROLL_SECONDS: float = 0.45

var _wallet: Node = null
var _label: Label = null
var _roll_tween: Tween = null
var _flash_tween: Tween = null
## The flash tints, read out of the theme, so they are vars rather than consts.
var _gain_tint: Color = THEME.get_color(&"gain_color", &"WalletHud")
var _spend_tint: Color = THEME.get_color(&"spend_color", &"WalletHud")

func _build() -> void:
	# The first row of the left margin, grown from the left, so a wider string
	# ("$1,234,567.89") pushes outwards, not inwards.
	var panel := _build_panel(10.0)
	_label = Label.new()
	_label.name = "Amount"
	_label.text = "$0"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_label)

func _connect_sources() -> void:
	_wallet = get_node_or_null("/root/Wallet")
	if _wallet == null:
		push_warning("WalletHud: the Wallet autoload is missing; the money display will not update.")
		return
	_wallet.balance_changed.connect(_on_balance_changed)

## The roll has to finish in a shop menu, which pauses the tree.
func _runs_while_paused() -> bool:
	return true

## The money chip can be switched off on its own, without a menu or a battle.
func _chip_allowed() -> bool:
	return _wallet != null and bool(_wallet.hud_visible)

## Show the real balance, no animation. Safe to call at any time; Wallet calls
## it on load, on a new run and whenever the display settings change.
func refresh() -> void:
	if _label == null or _wallet == null:
		return
	_label.text = _wallet.format(_wallet.get_balance())
	_label.modulate = Color.WHITE
	_sync_visibility()

func _on_balance_changed(old_cents: int, new_cents: int, delta_cents: int, reason: StringName) -> void:
	# A load or a new run is not a purchase: snap, never roll through a number
	# that was never really in the account.
	if reason == &"load" or reason == &"new_run":
		refresh()
		return
	_flash(delta_cents)
	_roll(old_cents, new_cents)

func _roll(from_cents: int, to_cents: int) -> void:
	if _roll_tween != null and _roll_tween.is_valid():
		_roll_tween.kill()
	if from_cents == to_cents:
		_set_amount(float(to_cents))
		return
	_roll_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_roll_tween.tween_method(_set_amount, float(from_cents), float(to_cents), ROLL_SECONDS)

func _set_amount(value: float) -> void:
	if _label == null or _wallet == null:
		return
	_label.text = _wallet.format(roundi(value))

func _flash(delta_cents: int) -> void:
	if _label == null:
		return
	# Green for money in, red for money out. A spend that only borrowed (balance
	# already at zero) still reads as a spend, which is the point.
	_label.modulate = _gain_tint if delta_cents > 0 else _spend_tint
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_property(_label, "modulate", Color.WHITE, ROLL_SECONDS)
