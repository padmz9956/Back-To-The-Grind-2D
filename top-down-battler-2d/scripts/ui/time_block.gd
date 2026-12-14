class_name TimeBlock
extends Node

## Stops the clock while something is open, without a line of code in the thing
## that opens.
##
## Drop this node into a scene and give it a `reason`. In "While this node
## exists" mode it blocks the moment it enters the tree and releases when it
## leaves — right for a battle scene or the title menu. In "While the parent is
## visible" mode it follows the parent's `visible` flag, which is right for a
## dialogue box or any CanvasLayer that is shown and hidden rather than freed.
##
## It talks to GameClock only through EventBus, so the clock has no idea which
## scenes exist. Several blocks can be open at once; each is counted separately,
## so a battle ending can never release a dialogue box's hold.

const MODE_PRESENT: int = 0
const MODE_PARENT_VISIBLE: int = 1

## Must be stable: it is what GameClock counts, not a label to print.
@export var reason: StringName = &"ui"
@export_enum("While this node exists", "While the parent is visible") var mode: int = MODE_PRESENT

var _holding: bool = false
var _parent_visible: bool = false

func _ready() -> void:
	if mode == MODE_PARENT_VISIBLE:
		if not _parent_has_visibility():
			push_warning(
				"TimeBlock: parent of \"%s\" has no visibility to follow; blocking while it exists."
				% name
			)
			mode = MODE_PRESENT
		else:
			_parent_visible = _read_parent_visible()
			_sync(_parent_visible)
			set_process(true)
			return
	_sync(true)

func _process(_delta: float) -> void:
	if mode != MODE_PARENT_VISIBLE:
		set_process(false)
		return
	var visible_now: bool = _read_parent_visible()
	if visible_now == _parent_visible:
		return
	_parent_visible = visible_now
	_sync(visible_now)

func _exit_tree() -> void:
	_sync(false)

func _sync(should_block: bool) -> void:
	if should_block == _holding:
		return
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus == null:
		_holding = should_block
		return
	_holding = should_block
	if should_block:
		bus.time_block_requested.emit(reason)
	else:
		bus.time_unblock_requested.emit(reason)

func _parent_has_visibility() -> bool:
	var parent: Node = get_parent()
	return parent is CanvasItem or parent is CanvasLayer

func _read_parent_visible() -> bool:
	var parent: Node = get_parent()
	if parent is CanvasItem:
		return (parent as CanvasItem).visible
	if parent is CanvasLayer:
		return (parent as CanvasLayer).visible
	return true
