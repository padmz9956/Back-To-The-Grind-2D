# By path, not by class name, for the same reason the controllers inherit by
# path: nothing here should need the .godot global class cache to parse.
extends "res://scripts/npc_character.gd"

const OPTIONS := preload("res://scripts/world/interaction_options.gd")

## The shopkeeper every shop uses unless it names its own art.
##
## The body and the portrait are the shared shop owner drawings, so a new shop
## only places this scene, gives it a name and a greeting, and gets the same
## face. A shop that wants its own keeper sets `sprite` and `portrait` on the
## node and this script leaves them alone.
##
## THE COUNTER stands between the owner and the customer, so the reach is longer
## than a street NPC's 48 px: 90 world px is about one counter's depth.

# Both come from the one uploaded drawing: the body is it cut to 36x64 by
# tools/shop_owner_sprite.py, so the keeper at the counter is the same person as
# the face in the dialogue box.
#
# THE BODY IS DRAWN AT THE HERO'S HEIGHT, not the NPC scene's 1.3. The art is
# 64 px against the hero's 56, so 0.96 draws it at 61 px to the hero's 62. At
# 1.3 the clerk drew 83 px to the hero's 62. The Sprite node's offset
# (-32) puts his feet on the node, the same floor line as the hero's.
const BODY := preload("res://assets/sprites/shop_owner_overworld.png")
const PORTRAIT := preload("res://assets/sprites/shop_owner_portrait.png")

## The shop's name, used in the greeting and the title of the counter screen when
## the scene does not write one.
@export var shop_name: String = "shop"

## Which shared choice list he offers once the greeting ends. &"clerk" is
## SMALL TALK / BUY / SELL / LEAVE; any role the table does not know gets the
## two plain choices, so a keeper without a shop still talks.
@export var interaction_role: StringName = &"clerk"

## What SMALL TALK says. Empty uses the cycling small talks below, so a shop can
## still write its own and say the same thing every time.
@export var small_talk: Array[Dictionary] = []

## THE GREETING TAKES TURNS. A new run opens on the first set and each
## conversation moves to the next, so a second visit is not the first visit
## again; the last set wraps to the first. Nothing here is saved: a load starts
## at the top, which is what a new run hears.
##
## HE HAS NO NAME, and nobody asks. The store is his whole life: he has been
## Employee of the Month for eleven years because he is the only employee, and
## "corporate" wants him to smile more. He says the worst things calmly, which
## is the joke. A line stays under 60 characters: the box's text field is narrow
## and a long line would run under the answers.
const GREETINGS: Array = [
	[
		{"side": "right", "text": "\"Welcome to the %s. Everything is expired or cursed.\""},
		{"side": "left", "text": "\"Which is cheaper?\""},
		{"side": "right", "text": "\"The cursed. It is always on sale.\""},
		{"side": "left", "text": "\"Why?\""},
		{"side": "right", "text": "\"Because it keeps coming back. Talk, buy, or leave.\""},
	],
	[
		{"side": "right", "text": "\"You again. Or not you. Everyone looks poor from here.\""},
		{"side": "left", "text": "\"I bought coffee yesterday.\""},
		{"side": "right", "text": "\"Then you are the coffee guy. That is your identity now.\""},
		{"side": "right", "text": "\"Talk, buy, or leave. The coffee is where you left it.\""},
	],
]

## SMALL TALK takes its own turns, counted apart from the greetings so browsing
## the shelves does not use up the hellos.
const SMALL_TALKS: Array = [
	[
		{"side": "left", "text": "\"Do you like this job?\""},
		{"side": "right", "text": "\"Employee of the Month for eleven years.\""},
		{"side": "left", "text": "\"That is impressive.\""},
		{"side": "right", "text": "\"I am the only employee. It is a participation trophy.\""},
	],
	[
		{"side": "right", "text": "\"You look like a man with a bill.\""},
		{"side": "left", "text": "\"It is due Sunday.\""},
		{"side": "right", "text": "\"They all are. This town runs on Sundays and regret.\""},
	],
	[
		{"side": "left", "text": "\"I stamp paper for a living.\""},
		{"side": "right", "text": "\"And I sell food nobody eats. We are basically doctors.\""},
		{"side": "left", "text": "\"How?\""},
		{"side": "right", "text": "\"We are not. That is the joke.\""},
	],
	[
		{"side": "right", "text": "\"The briefcase holds more now.\""},
		{"side": "left", "text": "\"It is the same briefcase.\""},
		{"side": "right", "text": "\"It is a bigger briefcase. Read the label. It says bigger.\""},
	],
	[
		{"side": "right", "text": "\"Corporate wants me to smile more.\""},
		{"side": "left", "text": "\"And?\""},
		{"side": "right", "text": "\"I smiled once. In 2019. It scared a child.\""},
	],
	[
		{"side": "left", "text": "\"What is in the tupperware?\""},
		{"side": "right", "text": "\"Food. Legally.\""},
		{"side": "left", "text": "\"What does legally mean?\""},
		{"side": "right", "text": "\"It means do not ask me again.\""},
	],
]

## AFTER DARK he stops taking turns. One late set covers every late visit, said
## while the clock is in its night stretch (21:00 to 04:59): at that hour the
## joke is not which greeting comes next, it is that he is still here.
const NIGHT_GREETING: Array = [
	{"side": "right", "text": "\"It is late. The register is asleep. The door is a liar.\""},
	{"side": "left", "text": "\"It let me in.\""},
	{"side": "right", "text": "\"It lets everyone in. That is why we lose money.\""},
	{"side": "right", "text": "\"Talk, buy, or leave. Quietly.\""},
]

## WHAT THE COUNTER SOLD HIM, in the clerk's own voice, keyed by the item's id.
## The counter asks for the line, so a new shop's keeper brings its own and this
## file never learns what a thing costs. An item with no line is sold without a
## comment, which is what he would want.
const BUY_LINES: Dictionary = {
	&"lukewarm_coffee": "\"It is lukewarm on purpose. Drink fast and go.\"",
	&"off_brand_cola": "\"It tastes like a lawsuit. Cheaper, though.\"",
	&"tap_water": "\"Water in a bottle. Bold business model.\"",
	&"sports_drink": "\"You are wearing a tie. It still counts as sport.\"",
	&"mints": "\"For the meeting you are about to ruin.\"",
	&"stale_donut": "\"That one has been here longer than I have.\"",
	&"day_old_pastry": "\"Yesterday's. The sign says fresh. The sign lies.\"",
	&"cold_pizza": "\"Breakfast, lunch and dinner. All of them wrong.\"",
	&"dry_cereal": "\"Milk is an extra purchase. I do not make the rules.\"",
	&"instant_noodles": "\"Boiling water is your problem, not mine.\"",
	&"tupperware": "\"It holds food. Legally. Wash it first.\"",
	&"energy_drink": "\"That will not help. Nothing will.\"",
	&"umbrella": "\"It will rain. It always rains here.\"",
	&"bigger_briefcase": "\"Now you can carry more of nothing.\"",
	&"evening_suit": "\"Sharp. For the funeral of your free time.\"",
	&"vacation_outfit": "\"You will never wear it. I will.\"",
	&"rolled_newspaper": "\"Today's news. Rolled tight. Section B hurts.\"",
	&"wooden_bat": "\"Sports aisle. No ball included. No refunds either.\"",
	&"sledgehammer": "\"For when the printer will not cooperate.\"",
	&"water_balloon": "\"For throwing at people. Or walls. No refunds.\"",
	&"smoke_bomb": "\"Do not light it in here. I mean it.\"",
}

## WHAT THE COUNTER BOUGHT BACK from him, in the same voice and keyed the same
## way. The counter asks for it the moment the hero sells, so the joke lands
## while the money is still moving.
const SELL_LINES: Dictionary = {
	&"lukewarm_coffee": "\"You are selling me my own coffee. Bold.\"",
	&"off_brand_cola": "\"Half a bottle. Half a price.\"",
	&"tap_water": "\"You are selling water. Back to me.\"",
	&"sports_drink": "\"You drank half of it. I noticed.\"",
	&"mints": "\"A tin with three mints in it. Fine.\"",
	&"stale_donut": "\"That came from here. It is coming back.\"",
	&"day_old_pastry": "\"Now it is two days old. The price goes down.\"",
	&"cold_pizza": "\"I will not ask where it was.\"",
	&"dry_cereal": "\"Half a box. The other half is your problem.\"",
	&"instant_noodles": "\"It came with a fork. Where is the fork?\"",
	&"tupperware": "\"The container is worth more than what was in it.\"",
	&"energy_drink": "\"Already finished? Of course it is.\"",
	&"umbrella": "\"Broken. I will fix it. I will not.\"",
	&"bigger_briefcase": "\"Selling the bigger briefcase? In this economy?\"",
	&"evening_suit": "\"Clean. Almost. I will say clean.\"",
	&"vacation_outfit": "\"You never wore it. I can tell.\"",
	&"rolled_newspaper": "\"That is yesterday's news now. Literally.\"",
	&"wooden_bat": "\"You hit something with it. I can tell.\"",
	&"sledgehammer": "\"The deposit is gone. So is my patience.\"",
	&"water_balloon": "\"It is still wet. I am not touching it.\"",
	&"smoke_bomb": "\"You did not light it in here. Good.\"",
}

## His line for a bought item, or "" when he has nothing to add.
func buy_line(id: StringName) -> String:
	return String(BUY_LINES.get(id, ""))

## His line for an item the counter bought back, or "".
func sell_line(id: StringName) -> String:
	return String(SELL_LINES.get(id, ""))

## Which set the next conversation says. Not saved: a load starts at the first
## of each, the same greeting a new run hears.
var _greeting_visit: int = 0
var _talk_visit: int = 0

## What he sells, by item id, in the order the counter lists it. Ids rather than
## ItemData resources so a .tres can be moved and the shop still finds it, and so
## a save that outlives an item simply loses that row.
##
## WHAT THE COUNTER SELLS: eight things to eat and drink, the umbrella, the
## briefcase that grows the bag, the two spare suits, so every outfit has a shop
## path, the three weapons: one held at a time, each adding its attack bonus
## through Stats.attack(), and the two standoff items: the water balloon and the
## smoke bomb, which are only spent in the standoff before a fight. The counter
## shows eight rows at once and the list scrolls, so the whole shelf is reachable.
## The bag tests' items (the stapler and the rest) keep their files and are not
## for sale.
##
## THE TUPPERWARE IS THE CHEAP FOOD: 55 food points for $2.00, against 25 for the
## $1.50 donut. Without it on the shelf a week of food cost more than a third of
## the rent, which left the desk no room to be the weekly job.
## A real stock list replaces this one on the node.
@export var stock: Array[StringName] = [
	&"lukewarm_coffee",
	&"off_brand_cola",
	&"tap_water",
	&"sports_drink",
	&"energy_drink",
	&"mints",
	&"stale_donut",
	&"day_old_pastry",
	&"cold_pizza",
	&"dry_cereal",
	&"instant_noodles",
	&"tupperware",
	&"umbrella",
	&"bigger_briefcase",
	&"evening_suit",
	&"vacation_outfit",
	&"rolled_newspaper",
	&"wooden_bat",
	&"sledgehammer",
	&"water_balloon",
	&"smoke_bomb",
]

func _ready() -> void:
	if sprite == null:
		sprite = BODY
	if portrait == null:
		portrait = PORTRAIT
	if npc_name == "Person":
		npc_name = "Shop Owner"
	interaction_range = 90.0
	super._ready()

## He always has something to say, so the reach alone decides. The base class
## asks whether `conversation` is filled, and on this clerk it is not: the
## greeting comes from the cycling sets below.
func on_interact(player_position, _player_facing) -> bool:
	return global_position.distance_to(player_position) <= interaction_range

## The greeting for this visit, moved on by one each time. A node with its own
## `conversation` says that one every visit and never moves. `hour_override` is
## for a test: -1 reads the clock, so a test can ask what a given hour says
## without moving the game's time.
func next_greeting(hour_override: int = -1) -> Array[Dictionary]:
	if not conversation.is_empty():
		return conversation
	var now: int = GameClock.hour if hour_override < 0 else hour_override
	if GameClock.period_at(now) == GameClock.Period.NIGHT:
		return _set_lines(NIGHT_GREETING)
	var lines: Array[Dictionary] = _set_lines(GREETINGS[_greeting_visit % GREETINGS.size()])
	_greeting_visit += 1
	return lines

## The small talk for this visit, on the small talk's own count.
func next_small_talk() -> Array[Dictionary]:
	if not small_talk.is_empty():
		return small_talk
	var lines: Array[Dictionary] = _set_lines(SMALL_TALKS[_talk_visit % SMALL_TALKS.size()])
	_talk_visit += 1
	return lines

## One set as the box wants it: a fresh copy each visit, with the shop's own name
## filled in, so the tables are never rewritten and every line is prepared the
## same way, whatever table it came from.
func _set_lines(set_lines: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Variant in set_lines:
		var line: Dictionary = (entry as Dictionary).duplicate(true)
		line["text"] = String(line["text"]).replace("%s", shop_name)
		out.append(line)
	return out

## The choices to offer the hero as he is now. The level is read at the moment
## the menu opens, not when the clerk was placed, so a level gained in a battle
## shows up the next time the player talks to him.
func interaction_options() -> Array[Dictionary]:
	return OPTIONS.available(interaction_role, int(Game.player_stats.get("level", 1)))
