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

## THE GREETING TAKES TURNS: each conversation moves to the next set, the last
## wraps to the first, and nothing is saved. He is a jittery, gloomy shop owner
## in the spirit of the nervous TV pharmacist: whiny, cheap, quick to overshare,
## and sure that life, the store and his own face are all a slow slide downhill.
## Theodore talks like a real person. Keep every line under 60 characters.
const GREETINGS: Array = [
	[
		{"side": "right", "text": "\"Welcome to the %s. I'm sorry in advance.\""},
		{"side": "left", "text": "\"Sorry for what, man?\""},
		{"side": "right", "text": "\"The store. The food. The lighting. My face.\""},
		{"side": "left", "text": "\"Wow. Okay. That's a lot, man.\""},
		{"side": "right", "text": "\"I'm the owner. Don't ask why. I don't know either.\""},
		{"side": "right", "text": "\"Everything here's expired or sad. Like me.\""},
		{"side": "right", "text": "\"So, uh, buy something. Or don't. I get it.\""},
	],
	[
		{"side": "right", "text": "\"Oh. You're back. I didn't scare you off?\""},
		{"side": "left", "text": "\"You okay in here, buddy?\""},
		{"side": "right", "text": "\"No. The register's been weird. I think it hates me.\""},
		{"side": "left", "text": "\"It's a machine, man. It doesn't hate you.\""},
		{"side": "right", "text": "\"Then why does it sigh when I touch it?\""},
		{"side": "left", "text": "\"Man, that's probably just the drawer.\""},
		{"side": "right", "text": "\"Look, buy something. Or don't. I'm used to it.\""},
	],
]

## SMALL TALK takes its own turns, counted apart from the greetings so browsing
## the shelves does not use up the hellos.
const SMALL_TALKS: Array = [
	[
		{"side": "left", "text": "\"Do you even like working here?\""},
		{"side": "right", "text": "\"No. But I'm the only one who shows up.\""},
		{"side": "left", "text": "\"Wait, you're the only employee?\""},
		{"side": "right", "text": "\"Eleven years straight, Employee of the Month.\""},
		{"side": "left", "text": "\"So... a participation trophy.\""},
		{"side": "right", "text": "\"It's a plaque with my face on it. I hate it.\""},
	],
	[
		{"side": "right", "text": "\"You've got that look. The 'I owe money' look.\""},
		{"side": "left", "text": "\"Man, don't remind me. It's due Sunday.\""},
		{"side": "right", "text": "\"Sunday doesn't care. It's coming anyway.\""},
		{"side": "left", "text": "\"Yeah. I'm trying not to think about it.\""},
		{"side": "right", "text": "\"I stopped opening my mail. It's so calm now.\""},
		{"side": "left", "text": "\"That's... not healthy, buddy.\""},
		{"side": "right", "text": "\"Yeah. Everything's sad if you think too long.\""},
	],
	[
		{"side": "left", "text": "\"I stamp paper all day. That's my whole job.\""},
		{"side": "right", "text": "\"I sell expired food. We're basically doctors.\""},
		{"side": "left", "text": "\"How do you figure?\""},
		{"side": "right", "text": "\"We're not. I just wanted to sound important.\""},
		{"side": "left", "text": "\"That's the saddest thing I've heard today.\""},
		{"side": "right", "text": "\"You should hear me after closing.\""},
	],
	[
		{"side": "right", "text": "\"You know what you need? A bigger briefcase.\""},
		{"side": "left", "text": "\"I already have a briefcase, man.\""},
		{"side": "right", "text": "\"Not like this one. It's got a label. Look.\""},
		{"side": "left", "text": "\"What does the label say?\""},
		{"side": "right", "text": "\"It says bigger. That's it. That's the whole plan.\""},
		{"side": "left", "text": "\"That's the worst sales pitch I've ever heard.\""},
	],
	[
		{"side": "right", "text": "\"Corporate called. They want me to smile more.\""},
		{"side": "left", "text": "\"What did you tell them?\""},
		{"side": "right", "text": "\"I smiled once. In 2019. A kid started crying.\""},
		{"side": "left", "text": "\"You're joking, right?\""},
		{"side": "right", "text": "\"I don't laugh anymore. It hurts my face.\""},
		{"side": "left", "text": "\"Okay, that's bleak even for you.\""},
	],
	[
		{"side": "left", "text": "\"Okay, seriously, what's in the tupperware?\""},
		{"side": "right", "text": "\"Food. Legally it's food. Don't sniff it too hard.\""},
		{"side": "left", "text": "\"That is not helping, man.\""},
		{"side": "right", "text": "\"I've eaten it for years. I'm still standing. Barely.\""},
		{"side": "left", "text": "\"I'll just grab the cereal.\""},
		{"side": "right", "text": "\"Smart. The cereal's from this year. I think.\""},
	],
]

## AFTER DARK he stops taking turns: every late visit gets this set, from 21:00
## to 04:59.
const NIGHT_GREETING: Array = [
	{"side": "right", "text": "\"It's late. Why are you here? Why am I here?\""},
	{"side": "left", "text": "\"I just need something to eat, man.\""},
	{"side": "right", "text": "\"Nobody comes in this late. Not even my family.\""},
	{"side": "left", "text": "\"Wait, you have a family?\""},
	{"side": "right", "text": "\"On paper. They call on Sundays. Sometimes.\""},
	{"side": "left", "text": "\"Man, that's... really sad.\""},
	{"side": "right", "text": "\"Grab your food. Go home. I live here now.\""},
]

## WHAT THE COUNTER SOLD HIM, in the clerk's own voice, keyed by the item's id.
## An item with no line is sold without a comment, which is what he would want.
const BUY_LINES: Dictionary = {
	&"lukewarm_coffee": "\"It's lukewarm on purpose. Keeps you humble.\"",
	&"off_brand_cola": "\"Tastes like a lawsuit. Cheap, though. Like me.\"",
	&"tap_water": "\"It's tap water in a bottle. I'm a genius.\"",
	&"sports_drink": "\"Sports drink. For all the sports you don't play.\"",
	&"energy_drink": "\"That won't help. Nothing does. Still, drink up.\"",
	&"mints": "\"Mints. For the meeting you'll ruin anyway.\"",
	&"stale_donut": "\"That donut's been here longer than I have.\"",
	&"day_old_pastry": "\"It's from yesterday. The sign says fresh. It lies.\"",
	&"cold_pizza": "\"Cold pizza. Works for every meal. That's the problem.\"",
	&"dry_cereal": "\"Milk's extra. I don't make the rules. I wish I did.\"",
	&"instant_noodles": "\"Boiling water's on you. I only sell the noodles.\"",
	&"tupperware": "\"It holds food. Mostly. Wash it twice.\"",
	&"umbrella": "\"It'll rain. It always rains. You'll see.\"",
	&"bigger_briefcase": "\"Now you can carry more of nothing. Like me.\"",
	&"evening_suit": "\"Sharp. Great for the funeral of your free time.\"",
	&"vacation_outfit": "\"You'll never wear it. I won't either. Take it.\"",
	&"rolled_newspaper": "\"Today's news. Rolled tight. It's a weapon now.\"",
	&"wooden_bat": "\"Sports aisle. No ball. Not for sports. Trust me.\"",
	&"sledgehammer": "\"For when the printer won't cooperate. I get it.\"",
	&"water_balloon": "\"Throw it at someone. Or a wall. No refunds.\"",
	&"smoke_bomb": "\"Please don't light it in here. I'm begging you.\"",
}

## WHAT THE COUNTER BOUGHT BACK from him, keyed the same way.
const SELL_LINES: Dictionary = {
	&"lukewarm_coffee": "\"You're selling me my own coffee. Bold. Really.\"",
	&"off_brand_cola": "\"Half a bottle. I'll sell it as new. I have before.\"",
	&"tap_water": "\"Selling me water. That's my whole business model.\"",
	&"sports_drink": "\"Half gone. I'll water it down. Nobody notices.\"",
	&"energy_drink": "\"Already empty? Yeah. That tracks. That's fine.\"",
	&"mints": "\"Three mints left. The rest is evidence.\"",
	&"stale_donut": "\"That came from here. Now it's coming back. Great.\"",
	&"day_old_pastry": "\"Two days old now. Finally ripe. I'll take it.\"",
	&"cold_pizza": "\"I won't ask where it's been. I don't want to know.\"",
	&"dry_cereal": "\"Half a box. The other half is your business now.\"",
	&"instant_noodles": "\"It had a fork. Where's the fork? Never mind.\"",
	&"tupperware": "\"Container's worth more than what was in it.\"",
	&"umbrella": "\"Broken. I could fix it. I'm not going to.\"",
	&"bigger_briefcase": "\"Selling the bigger briefcase? In this economy?\"",
	&"evening_suit": "\"Clean. Almost. I'll call it clean. I'm tired.\"",
	&"vacation_outfit": "\"You never wore it. I can tell. I'm so sorry.\"",
	&"rolled_newspaper": "\"You did the crossword. In pen. Bold.\"",
	&"wooden_bat": "\"You hit something with this. I don't blame you.\"",
	&"sledgehammer": "\"The deposit's gone. So is my patience. And my will.\"",
	&"water_balloon": "\"It's still wet. I'm not touching it. Gross.\"",
	&"smoke_bomb": "\"You didn't light it in here. Thank you. Really.\"",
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
