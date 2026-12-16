class_name WorldPickup
extends Area2D

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const ItemData := preload("res://scripts/items/item_data.gd")

## Something lying on the map that the player can pick up: an item, a stack of
## one, standing in the world until collected.
##
## HOW IT IS INTERACTED WITH — two ways, deliberately.
##
## 1. On its own. It watches the `interact` action and collects when the player
##    is within `pickup_range`. The map controllers (overworld_controller,
##    theodore_house) poll `Input.is_action_just_pressed("interact")` and call
##    their own NPCs directly rather than asking the scene, so a pickup that only
##    offered `on_interact` would never be called in a shipped map. Working by
##    itself means a pickup can be dropped into any scene with no controller
##    change at all.
## 2. Through a controller. `on_interact(player_position, facing) -> bool` is the
##    same signature npc_character.gd uses, so a controller that walks the scene
##    for interactables picks this up for free, and it answers true when it took
##    the press (so the controller stops looking).
##
## Both can fire on the same press, so collecting is guarded against a second
## call within a few milliseconds. Nothing is consumed or marked handled either:
## the game's own controllers poll the action, and swallowing it would blind
## them.
##
## FULL BAG: Inventory.add_item() reports what did not fit. Whatever fits comes
## off the ground, the rest stays on the pickup, and the player is told in amber
## so they can make room and come back — nothing is ever silently lost.
##
## COLLECTED STATE lives in Game.flags (which SaveSystem already writes) under
## "pickup_<id>", so a collected pickup stays collected after a save and a
## reload without this node needing its own save block. `respawn = true` skips
## that: the pickup hides now and is simply there again next time the scene
## loads, which is what an herb patch or a vending machine wants.
##
## PLACEHOLDER ART: the icon is ItemData.icon_texture() (a tinted square, or the
## item's real texture once it has one) over a soft tinted disc drawn here. When
## there is proper item art, only the icon path changes; the disc can stay as the
## "there is something here" marker.

## What is lying here. An id rather than an ItemData reference so a scene file
## does not hold a resource reference that breaks when the item is edited.
@export var item_id: StringName = &""
@export var quantity: int = 1
## True for things that come back after the scene is reloaded (herbs, vending
## drops). False means collected for good, in the save.
@export var respawn: bool = false
## Unique across the game, used for the saved flag. Leave empty to derive one
## from the scene and node path; set it by hand for anything whose parent node
## might be renamed, since the derived id would move with it.
@export var pickup_id: StringName = &""
## Colour of the "picked up" line. The "no room" line has its own colour.
@export var message_color: Color = Color(0.93, 0.96, 0.86, 1)

## How close the player has to be. Matches player_character.gd's interact_reach,
## so a pickup is reachable exactly from where the player's own interact looks.
@export var pickup_range: float = 40.0

const ICON_PX: int = 24
## Amber, not red: the bag being full is a chore, not a failure.
const NO_ROOM_COLOR: Color = Color(1.0, 0.76, 0.36, 1)
const MESSAGE_SECONDS: float = 1.4
const MESSAGE_RISE: float = 14.0
## Two interaction paths can see one key press; a second collect inside this
## window is the same press, not the player asking twice.
const REPEAT_GUARD_MSEC: int = 150
const BOB_PIXELS: float = 2.0
const BOB_SECONDS: float = 0.9

var _icon: Sprite2D = null
var _glow: Color = Color(1, 1, 1, 0.16)
var _collected: bool = false
var _last_collect_msec: int = -REPEAT_GUARD_MSEC

func _ready() -> void:
	# Already taken in this save: it should not exist at all, and leaving an
	# invisible node behind would keep answering interactions.
	if not respawn and is_collected():
		queue_free()
		return
	_build_icon()

# --- Reading -------------------------------------------------------------
## True when this pickup's flag is set in the current save.
func is_collected() -> bool:
	return Game.get_flag(_flag_key())

## Remember it as taken. Respawning pickups do not call this.
func mark_collected() -> void:
	Game.set_flag(_flag_key(), true)

## What the save remembers this pickup by. Not the node path: that changes when
## a parent is renamed, and a hand-set id is the way out of that.
func _flag_key() -> String:
	return "pickup_" + String(_resolved_id())

func _resolved_id() -> StringName:
	if pickup_id != &"":
		return pickup_id
	# Derived from where it is, hashed to a short stable key. The scene file
	# keeps two maps with a pickup at the same path apart.
	var scene: String = ""
	if is_inside_tree() and get_tree().current_scene != null:
		scene = get_tree().current_scene.scene_file_path.get_file().get_basename()
	var path: String = str(get_path()) if is_inside_tree() else str(name)
	return StringName("%s_%s" % [scene, (scene + path).sha256_text().substr(0, 8)])

# --- Drawing (placeholder art) -------------------------------------------
func _build_icon() -> void:
	var item: ItemData = ItemDB.item(item_id)
	if item == null:
		push_warning("WorldPickup: \"%s\" is not an item, so there is nothing to draw." % item_id)
		set_process_unhandled_input(false)
		return
	_glow = Color(item.tint.r, item.tint.g, item.tint.b, 0.16)
	_icon = Sprite2D.new()
	_icon.name = "Icon"
	_icon.texture = item.icon_texture(ICON_PX)
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_icon)
	# A slow bob reads as "this is a thing you can take" without an animation.
	var bob := create_tween().set_loops()
	bob.tween_property(_icon, "position:y", -BOB_PIXELS, BOB_SECONDS).set_trans(Tween.TRANS_SINE)
	bob.tween_property(_icon, "position:y", 0.0, BOB_SECONDS).set_trans(Tween.TRANS_SINE)
	queue_redraw()

func _draw() -> void:
	# Drawn on the node itself, so it lands behind the icon child.
	draw_circle(Vector2(0, 6), ICON_PX * 0.6, _glow)
	draw_arc(Vector2(0, 6), ICON_PX * 0.6, 0.0, TAU, 24, Color(_glow.r, _glow.g, _glow.b, 0.5), 1.0)

# --- Interacting ---------------------------------------------------------
## The controller seam, same shape as npc_character.on_interact(). Returns true
## when this pickup was in reach, whether or not the item fitted, because the
## press was still spent here and a controller should stop looking.
func on_interact(player_position: Vector2, _player_facing: Vector2) -> bool:
	if not _can_take(player_position):
		return false
	collect()
	return true

## Take what fits. Returns true when at least one item moved into the bag.
func collect() -> bool:
	var item: ItemData = ItemDB.item(item_id)
	if item == null:
		push_warning("WorldPickup: \"%s\" is not an item." % item_id)
		return false
	if quantity <= 0:
		return false
	var now: int = Time.get_ticks_msec()
	if now - _last_collect_msec < REPEAT_GUARD_MSEC:
		return false
	_last_collect_msec = now

	var leftover: int = Inventory.add_item(item, quantity)
	var taken: int = quantity - leftover
	quantity = leftover

	if taken > 0:
		EventBus.game_event.emit(&"item_picked_up", {
			"item": item.id,
			"quantity": taken,
			"pickup": _resolved_id(),
		})
		if leftover > 0:
			_float_message("+ %s x%d (bag full)" % [item.display_name, taken], NO_ROOM_COLOR)
		else:
			_float_message("+ %s x%d" % [item.display_name, taken], message_color)
		if leftover <= 0:
			_finish()
		return true

	# Nothing fitted: the pickup keeps everything and can be tried again.
	_float_message("No room for %s." % item.display_name, NO_ROOM_COLOR)
	return false

func _can_take(player_position: Vector2) -> bool:
	if _collected or quantity <= 0:
		return false
	if not is_inside_tree() or get_tree().paused:
		return false
	if ItemDB.item(item_id) == null:
		return false
	# A conversation holds the clock; its own keys are the dialogue's business,
	# and picking something up mid-sentence would be a surprise.
	if _dialogue_is_open():
		return false
	return global_position.distance_to(player_position) <= pickup_range

func _finish() -> void:
	_collected = true
	set_process_unhandled_input(false)
	visible = false
	set_deferred("monitoring", false)
	if not respawn:
		mark_collected()

func _dialogue_is_open() -> bool:
	var clock: Node = get_node_or_null("/root/GameClock")
	return clock != null and clock.blocked_reasons().has(&"dialogue")

## Standing near a pickup is not asking for it: the press is. The game's own
## controllers poll the action instead of routing events, so this listens as a
## second path and leaves the event unhandled for them.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact"):
		return
	var player: Node2D = _player()
	if player == null:
		return
	on_interact(player.global_position, _facing(player))

func _player() -> Node2D:
	var scene: Node = get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null("Player") as Node2D

func _facing(player: Node2D) -> Vector2:
	if player.has_method("get_facing_direction"):
		return player.get_facing_direction()
	return Vector2.ZERO

# --- The floating line ---------------------------------------------------
## A short line that rises and fades, parented to the scene rather than to this
## node: the pickup hides as soon as it is empty, and a child would vanish with
## it before the player could read it.
func _float_message(text: String, color: Color) -> void:
	var host: Node = get_tree().current_scene
	if host == null:
		host = get_parent()
	if host == null:
		return
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 100
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 4)
	label.position = global_position + Vector2(-8, -36)
	host.add_child(label)

	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - MESSAGE_RISE, MESSAGE_SECONDS) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(label, "modulate:a", 0.0, MESSAGE_SECONDS)
	tween.chain().tween_callback(label.queue_free)
