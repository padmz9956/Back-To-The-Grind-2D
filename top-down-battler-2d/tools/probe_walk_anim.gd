extends Node

## Checks the hero's pictures: the still he shows while he stands, the walk strip
## for each way he faces, the left walk mirrored from the right, the pictures
## running only while he walks, and a real key press choosing the strip.
##
## Then the suit he wears, in each place he is seen: the still and the walk in the
## world, the face in a conversation and the back view in a fight. Every suit's
## walk count against its file is checked in the play test, the run that happens
## most often.
##
## Run like the other probes: copy this file over tools_probe.gd, add it as the
## SysProbe autoload, and run Godot headless.

const STAND := preload("res://assets/sprites/protagonist_overworld.png")
const SIDE := preload("res://assets/sprites/theodore_walk_side.png")
const FRONT := preload("res://assets/sprites/theodore_walk_front.png")
const BACK := preload("res://assets/sprites/theodore_walk_back.png")
# The second suit's own pictures, found by its id and not by a list here.
const VACATION_STAND := preload("res://assets/sprites/outfits/vacation_outfit/stand.png")
const VACATION_PORTRAIT := preload("res://assets/sprites/outfits/vacation_outfit/portrait.png")
const VACATION_BACK := preload("res://assets/sprites/outfits/vacation_outfit/battle_back.png")

var _failed: int = 0

func _ready() -> void:
	await get_tree().process_frame
	Game.reset_run()
	get_tree().change_scene_to_file("res://scenes/overworld.tscn")
	await get_tree().create_timer(1.0).timeout
	var scene: Node = get_tree().current_scene
	var player: CharacterBody2D = scene.player
	var sprite: Sprite2D = player.sprite
	_check(sprite != null, "the hero has a walk sprite")
	if sprite == null:
		_finish()
		return

	# Standing still: the old hero drawing, whichever way he faces.
	_check(sprite.texture == STAND and sprite.hframes == 1 and not sprite.flip_h
			and sprite.frame == 0, "standing facing up shows the still")

	# A SUIT'S OWN ART: the vacation suit has its own drawings, found by its id
	# under assets/sprites/outfits, so putting it on changes the hero with no list
	# of suits anywhere in the game.
	Inventory.wear_outfit(&"vacation_outfit")
	player._process(0.05)
	_check(sprite.texture == VACATION_STAND and sprite.hframes == 1 and sprite.frame == 0,
			"the suit he wears puts its own still on him")
	player.is_moving = true
	player.facing_direction = Vector2.RIGHT
	player._walk_time = 0.0
	player._process(0.3)
	# The walk file's own name says how many pictures it holds, so the check reads
	# the art the bag found rather than a name written here as well.
	var suit_walk: Texture2D = Inventory.outfit_picture("side")["texture"]
	_check(sprite.texture == suit_walk and sprite.hframes == 24 and sprite.frame >= 1,
			"the suit he wears brings its own walk (frame %d)" % sprite.frame)
	player.is_moving = false
	# The same id finds his face in a conversation.
	_check(Inventory.hero_portrait() == VACATION_PORTRAIT,
			"the worn suit's face for a conversation")

	# A suit with no pictures of its own falls back to today's art.
	Inventory.wear_outfit(Inventory.DEFAULT_OUTFIT)
	player._process(0.05)
	_check(sprite.texture == STAND and sprite.hframes == 1,
			"a suit with no art keeps today's still")
	_check(Inventory.hero_portrait() == Inventory.REGULAR_PORTRAIT,
			"and the face he always had")

	# The strip runs while he walks: a quarter second at ten pictures a second.
	player.facing_direction = Vector2.RIGHT
	player.is_moving = true
	player._walk_time = 0.0
	player._process(0.25)
	_check(sprite.texture == SIDE and sprite.hframes == 14 and not sprite.flip_h,
			"walking right shows the side strip")
	_check(is_equal_approx(sprite.scale.x, 1.0) and sprite.offset == Vector2(0, -24),
			"a walk strip brings its own size and place")
	_check(sprite.frame >= 1, "the pictures run while he walks (frame %d)" % sprite.frame)

	# Left is the same strip, mirrored.
	player.facing_direction = Vector2.LEFT
	player._process(0.05)
	_check(sprite.texture == SIDE and sprite.flip_h, "walking left mirrors the side strip")

	player.facing_direction = Vector2.DOWN
	player._process(0.05)
	_check(sprite.texture == FRONT and sprite.hframes == 24 and not sprite.flip_h,
			"walking down shows the front strip")

	player.facing_direction = Vector2.UP
	player._process(0.05)
	_check(sprite.texture == BACK and sprite.hframes == 15 and not sprite.flip_h,
			"walking up shows the back strip")

	# Stopping puts the still back, at its own size, facing the camera again.
	player.is_moving = false
	player._process(0.05)
	_check(sprite.texture == STAND and not sprite.flip_h and sprite.frame == 0
			and is_equal_approx(sprite.scale.x, 1.1),
			"standing again shows the still, at the still's size")

	# A real key press chooses the strip, not only a hand-set facing.
	Input.action_press("right")
	await get_tree().create_timer(0.25).timeout
	Input.action_release("right")
	_check(player.facing_direction == Vector2.RIGHT and sprite.texture == SIDE,
			"the right key walks him right on the side strip")
	await get_tree().create_timer(0.4).timeout
	_check(sprite.texture == STAND, "the still is back once the step ends")

	# THE SUIT IS DRAWN EVERYWHERE HE IS SEEN: the back view in a fight, and the
	# face at a counter. Both read the same id, so the drawn screen proves it.
	Inventory.wear_outfit(&"vacation_outfit")
	get_tree().change_scene_to_file("res://scenes/mart.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	var shop: Node = get_tree().current_scene
	shop._start_conversation(shop.PURPOSE_GREETING)
	await get_tree().process_frame
	_check(shop.dialogue_box.portrait_left.texture == VACATION_PORTRAIT,
			"a conversation at the counter draws the suit's face")
	get_tree().change_scene_to_file("res://scenes/battle.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	var fight: Node = get_tree().current_scene
	var back: Sprite2D = fight.get_node_or_null("Fighters/Player")
	_check(back != null and back.texture == VACATION_BACK,
			"a fight draws the suit's back view")
	_finish()

func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
	print("PROBE walk: %s %s" % ["ok  " if ok else "FAIL", what])

func _finish() -> void:
	print("PROBE walk: %d failed" % _failed)
	get_tree().quit()
