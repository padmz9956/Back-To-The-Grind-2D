extends CharacterBody2D

@export var walk_speed: float = 125.0
# How far in front of him `interact()` looks for something to talk to.
@export var interact_reach: float = 40.0
# How far one tap moves him, in world pixels. This used to be `tile_size`
# (40 px), which is wider than several doorways in the painted maps: a step
# aimed at a door could only start from one exact lane, and brushing a wall
# mid-step stopped the whole step. Small steps thread 30 px gaps.
@export var step_distance: float = 12.0

# --- The walk -------------------------------------------------------------
# Three strips cut from the GIFs by tools/make_walk_sheets.py: he walks to the
# right in one, towards the camera in another and away in the third. Left is the
# right strip mirrored, so the GIFs only had to show one side.
#
# ONE TABLE, ONE PLACE FOR THE NUMBERS: the pictures in a strip are what the
# cutting tool prints, and the scene carries no picture of its own, so nothing
# can disagree about how many pictures a strip has.
#
# THE STILL IS THE OLD HERO. The drawings he was made from are one picture of
# him facing the camera, so it stands for every direction: it is what he looks
# like when he is not moving, and the strips run only while he walks. It is a
# smaller drawing than the strips, so it brings its own scale and place.
const PICTURES := {
	&"stand": {"texture": preload("res://assets/sprites/protagonist_overworld.png"),
			"frames": 1, "scale": 1.1, "offset": Vector2(0, -25)},
	&"side": {"texture": preload("res://assets/sprites/theodore_walk_side.png"),
			"frames": 14, "scale": 1.0, "offset": Vector2(0, -24)},
	&"front": {"texture": preload("res://assets/sprites/theodore_walk_front.png"),
			"frames": 24, "scale": 1.0, "offset": Vector2(0, -24)},
	&"back": {"texture": preload("res://assets/sprites/theodore_walk_back.png"),
			"frames": 15, "scale": 1.0, "offset": Vector2(0, -24)},
}
## The pace the GIFs hold their pictures at: one picture every 100 ms.
const WALK_FPS: float = 10.0

# A refused direction waits this long before it is tried again. Short, so a
# kerb that catches one step costs a bump and not a stop: at 0.3 s the hero
# stood still for a third of a second with the key held, which reads as stuck.
const BLOCKED_RETRY_SECONDS: float = 0.12

# His feet: the same 16 by 8 box as CollisionShape2D, which sits at (0, -4).
# The physics space is asked about this box when he may be standing in a wall.
const FOOT_BOX := Vector2(16.0, 8.0)
const FOOT_OFFSET := Vector2(0.0, -4.0)
## How often a standing hero checks that he is not inside a wall.
const WALL_CHECK_SECONDS: float = 0.5

var facing_direction: Vector2 = Vector2(0, -1)  # Start facing up
var is_moving: bool = false
var move_target: Vector2 = Vector2.ZERO

# A step stopped by a wall refuses that direction for a moment, so holding
# the key neither grinds him against the wall nor stutters the walk.
var _blocked_direction: Vector2 = Vector2.ZERO  # which way was refused
var _blocked_retry: float = 0.0  # seconds left before it is tried again
var _wall_check: float = 0.0  # seconds counted towards the next check
# One shape and one query, kept and reused: an escape can ask the space a
# hundred times, and a new pair each time is work thrown away.
var _foot_shape: RectangleShape2D = RectangleShape2D.new()
var _foot_query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
## How far through the strip the picture is, in frames.
var _walk_time: float = 0.0
## The pose and the suit on the sprite now. The texture alone is no key, because
## two suits can share a file.
var _shown: String = ""
## Found once: the walk asks for the speed scale every physics frame, so a tree
## lookup per frame would be silly.
var _needs: Node = null
## The bag, found once for the same reason: the sprite asks it for the suit and
## its art every frame.
var _inventory: Node = null

@onready var sprite: Sprite2D = $Sprite

func _ready():
	_needs = get_node_or_null("/root/Needs")
	_inventory = get_node_or_null("/root/Inventory")
	# The scene carries no picture, so the first frame is set here; every frame
	# after asks again through _process.
	_set_picture()

func _physics_process(delta: float) -> void:
	if not is_moving:
		velocity = Vector2.ZERO
		move_and_slide()
		# Nothing in the physics pushes a body off a wall, so a hero handed into one
		# (a save, a doorstep) is put back on open ground from here.
		_wall_check += delta
		if _wall_check >= WALL_CHECK_SECONDS:
			_wall_check = 0.0
			_escape_wall()
		return

	var direction: Vector2 = (move_target - global_position).normalized()
	var speed: float = move_speed()
	velocity = direction * speed
	if absf(direction.x) > 0.1 or absf(direction.y) > 0.1:
		facing_direction = direction

	var before := global_position
	move_and_slide()

	# A wall is in the way: give up on this step instead of pushing into it
	# forever and locking the player out of new input. Brushing along a wall
	# still moves us, so only a step that barely advanced counts as blocked.
	if get_slide_collision_count() > 0 and global_position.distance_to(before) < speed * delta * 0.25:
		_finish_step()
		_blocked_direction = direction
		_blocked_retry = BLOCKED_RETRY_SECONDS
		# A step that barely moved may have left him inside the shape it hit.
		_escape_wall()
		return

	# Close enough to the step target: stop where the body actually is. This
	# used to snap `global_position = move_target`, which could drop the body
	# inside a wall; move_and_slide cannot push back out of an overlap, so
	# the player stayed frozen in place for good.
	if global_position.distance_to(move_target) < speed * delta + 2:
		_finish_step()

## Step out of a wall he is standing in, to the nearest spot his feet fit in.
## A hero who is already clear of the walls costs one shape query and stays put.
func _escape_wall() -> void:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if space == null or not _feet_overlap(space, global_position, 2.0):
		return
	# A spot in reach has to clear his whole foot box, not just the middle of it:
	# landing with a corner in a fence leaves the next step refused.
	for radius in [6.0, 10.0, 16.0, 24.0, 34.0, 48.0, 64.0]:
		for step in 16:
			var offset: Vector2 = Vector2.RIGHT.rotated(TAU * float(step) / 16.0) * radius
			if not _feet_overlap(space, global_position + offset, 0.0):
				global_position += offset
				velocity = Vector2.ZERO
				return

## True when his feet are inside a wall at `at`. `margin` px come off each side of
## the box, so standing right against a wall does not count as standing in one.
func _feet_overlap(space: PhysicsDirectSpaceState2D, at: Vector2, margin: float) -> bool:
	_foot_shape.size = FOOT_BOX - Vector2(margin, margin)
	_foot_query.shape = _foot_shape
	_foot_query.transform = Transform2D(0.0, at + FOOT_OFFSET)
	_foot_query.collide_with_areas = false
	_foot_query.collide_with_bodies = true
	_foot_query.exclude = [get_rid()]
	return not space.intersect_shape(_foot_query, 1).is_empty()

## Walk speed after the body's state: a hungry, thirsty or worn-out hero is
## slower (scripts/autoload/needs.gd). Asked here once, so the step, the stopping
## distance and the blocked test all use the same speed.
func move_speed() -> float:
	if _needs == null:
		return walk_speed
	return walk_speed * float(_needs.speed_scale())

## Ends the current step; `is_moving` is the only thing that says he walks.
func _finish_step() -> void:
	is_moving = false
	velocity = Vector2.ZERO

func _process(delta: float) -> void:
	if _blocked_retry > 0.0:
		_blocked_retry = maxf(0.0, _blocked_retry - delta)
	# The strip runs only while he walks; standing puts the still back, so every
	# step starts on the same foot.
	if is_moving:
		_walk_time += delta * WALK_FPS
	else:
		_walk_time = 0.0
	_set_picture()
	sprite.frame = int(_walk_time) % sprite.hframes

## Puts the picture of the moment on the sprite: the still while he stands, the
## walk for the way he faces while he moves, drawn with the art of the suit he
## wears. The pose and the suit are kept as what the sprite shows, so a turn, a
## stop or another suit changes it once and not every frame.
func _set_picture() -> void:
	var pose: StringName = _pose_for_state()
	var shown: String = "%s:%s" % [pose, _worn_outfit()]
	if shown != _shown:
		_shown = shown
		var picture: Dictionary = _picture(pose)
		sprite.texture = picture["texture"]
		# Setting hframes puts the frame back to 0, so it comes before the frame
		# is written for this step.
		sprite.hframes = int(picture["frames"])
		sprite.scale = Vector2.ONE * float(picture["scale"])
		sprite.offset = picture["offset"]
	# Only the side walk has a left and a right, and the still faces the camera.
	sprite.flip_h = is_moving and facing_direction.x < -0.1

## The pose of the moment: the still while he stands; left and right share the
## side walk, mirrored for the left; up and down have a strip each.
func _pose_for_state() -> StringName:
	if not is_moving:
		return &"stand"
	if absf(facing_direction.x) > 0.1:
		return &"side"
	return &"back" if facing_direction.y < 0.0 else &"front"

## The picture of one pose: the worn suit's own drawing when it has a file for it,
## today's art otherwise, at the size and the place that art always had.
func _picture(pose: StringName) -> Dictionary:
	# The bag finds the file of the suit he wears by its id, and the file's own name
	# says how many drawings it holds, so the sprite needs no count of its own.
	var found: Dictionary = _inventory.outfit_picture(String(pose)) if _inventory != null else {}
	if found.is_empty():
		return PICTURES[pose]
	var picture: Dictionary = PICTURES[pose].duplicate()
	picture["texture"] = found["texture"]
	picture["frames"] = int(found["frames"])
	return picture

## The outfit id he wears, from the bag. Empty when there is no bag to ask, which
## reads as a suit with no art of its own.
func _worn_outfit() -> StringName:
	if _inventory == null:
		return &""
	return StringName(_inventory.outfit)

func handle_input() -> void:
	# A refused direction stays refused for a moment: retrying it every frame
	# makes the walk cycle stutter in place. Any other direction is taken at
	# once, so walking along a wall never needs the keys released first, which
	# is what used to trap the player in the hallways.
	var dir := current_input_direction()
	if dir != Vector2.ZERO and dir == _blocked_direction and _blocked_retry > 0.0:
		return
	if not is_moving and dir != Vector2.ZERO:
		start_move(dir)

## The direction being asked for this frame. One axis at a time, and left or
## right beats up or down when both are held, as before.
func current_input_direction() -> Vector2:
	if Input.is_action_pressed("left"):
		return Vector2.LEFT
	if Input.is_action_pressed("right"):
		return Vector2.RIGHT
	if Input.is_action_pressed("up"):
		return Vector2.UP
	if Input.is_action_pressed("down"):
		return Vector2.DOWN
	return Vector2.ZERO

func start_move(direction: Vector2) -> void:
	if direction == Vector2.ZERO:
		return
	_blocked_direction = Vector2.ZERO
	_blocked_retry = 0.0
	move_target = global_position + direction * step_distance
	is_moving = true

func get_facing_direction():
	return facing_direction

func interact():
	# Check for NPCs or objects in front of player
	var check_pos: Vector2 = global_position + (facing_direction * interact_reach)
	
	# Emit signal that overworld can listen to
	emit_signal("player_interacted", check_pos, facing_direction)
