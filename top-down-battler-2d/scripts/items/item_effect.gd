class_name ItemEffect
extends Resource

## What using an item does, as data instead of code inside each item.
##
## An ItemData points at one of these, so "heal 30" or "add $5" is a number in a
## .tres file rather than a special case in the bag. Adding a whole new kind of
## effect is a new value in Kind plus one branch in apply(); anything that does
## not deserve its own branch can use Kind.EVENT and be handled by whoever
## listens for `event_name` on EventBus, which means a quest or a cutscene can
## react to an item without the item knowing what a quest is.
##
## apply() returns the line the player is shown ("Recovered 30 HP."), because an
## item that reports nothing feels broken even when it worked.

enum Kind {
	NOTHING,   ## Only the message: flavour, no mechanical change.
	HEAL,      ## Restore `amount` HP, never past max_hp.
	STRESS,    ## Nudge stress by `amount`, scaled by the sheet (see Stats).
	MONEY,     ## Add `amount` cents through Wallet, so the HUD rolls and the
	           ## statement records where it came from.
	TIME,      ## Advance the clock by `amount` in-game minutes.
	EVENT,     ## Emit `event_name` on EventBus for something else to react to.
}

@export var kind: Kind = Kind.NOTHING
## Heal points, stress points, cents or minutes, depending on `kind`.
@export var amount: int = 0
## The channel to announce for Kind.EVENT.
@export var event_name: StringName = &""
## Points of food, drink and rest the item gives, 0 to 100 each. Applied before
## `kind`, so a coffee both calms the hero down and quenches thirst, and a donut
## both heals him and fills him. 0 leaves that meter alone.
@export var food: int = 0
@export var drink: int = 0
@export var rest: int = 0
## Overrides the generated line. Mark items that are supposed to be funny with
## their own wording instead of "Recovered 0 HP."
@export_multiline var message: String = ""

## Run the effect. `target` is the fighter using the item, which is how a potion
## heals the party member who drank it mid-battle; left empty, the effect picks
## the active fighter itself, which is what using an item from the bag does.
func apply(target: Dictionary = {}) -> String:
	_apply_needs()
	match kind:
		Kind.HEAL:
			return _apply_heal(target)
		Kind.STRESS:
			return _apply_stress()
		Kind.MONEY:
			Wallet.add(amount, &"item")
			return _line("Easiest money you ever made.")
		Kind.TIME:
			GameClock.advance_minutes(amount)
			return _line("Time passes.")
		Kind.EVENT:
			EventBus.game_event.emit(event_name, {"source": &"item", "amount": amount})
			return _line("Something happens.")
		_:
			return _line("Nothing happens.")

## Hand the three body points to Needs, which owns the meters and the HUD that
## shows them. Nothing here reads the result: the chip moving is the feedback.
func _apply_needs() -> void:
	if food == 0 and drink == 0 and rest == 0:
		return
	var needs: Node = _autoload("Needs")
	if needs == null:
		return
	needs.feed(food, drink, rest)

## The item's own wording when it has one, otherwise the line the effect would
## generate. Every kind ends this way, so the fallback is written once.
func _line(fallback: String) -> String:
	return message if message != "" else fallback

func _apply_heal(target: Dictionary) -> String:
	var fighter: Dictionary = target
	if fighter.is_empty():
		var game: Node = _autoload("Game")
		if game != null:
			fighter = game.get_active_fighter()
	if fighter.is_empty() or not fighter.has("current_hp"):
		return _line("There is nobody to patch up.")
	var before: int = int(fighter["current_hp"])
	fighter["current_hp"] = mini(int(fighter["max_hp"]), before + amount)
	var healed: int = int(fighter["current_hp"]) - before
	if message != "":
		return message
	if healed <= 0:
		return "You are already at full health. Delicious anyway."
	return "Recovered %d HP." % healed

## Stats owns the stress number and scales it with Endurance and Willpower, so an
## item only asks for the change and reads the result. A relief (-amount) is not
## scaled: a coffee is as calming as it says on the tin.
func _apply_stress() -> String:
	var stats: Node = _autoload("Stats")
	if stats == null:
		return _line("Nothing happens.")
	var before: int = int(stats.stress())
	var after: int = int(stats.add_stress(amount))
	if message != "":
		return message
	if after < before:
		return "Stress down. The world is briefly fine."
	if after > before:
		return "Stress up. That was not worth it."
	return "Your stress is unchanged. Somehow."

## Autoloads by path, so an effect living in a Resource does not force the whole
## project to have those singletons registered before it can be parsed.
func _autoload(node_name: String) -> Node:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		return (loop as SceneTree).root.get_node_or_null(NodePath(node_name))
	return null
