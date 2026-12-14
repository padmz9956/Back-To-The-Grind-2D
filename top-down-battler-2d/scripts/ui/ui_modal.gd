extends RefCounted

## Which full-screen menu owns the screen right now, if any.
##
## WHY: the pause menu listens for Tab and Esc on the autoload, so without a gate
## it opens on top of a shop counter, the choices an NPC offers, or a
## conversation, and two menus end up fighting over the same keys. A screen that
## takes the whole window claims the gate when it opens and gives it back when it
## closes; the pause menu asks before it opens. One menu is up at a time.
##
## WHY AN OWNER, NOT A COUNT: a screen freed while it is open (a scene change in
## the middle of a shop) would leave a counter stuck above zero and the pause menu
## shut forever. is_held() checks that the owner is still alive and still in the
## tree, so a lost owner frees the gate by itself.
##
## The static state lives with this script, like UiSound's streams: no autoload,
## no node in a scene, nothing to wire up.

static var _holder: Node = null

## Take the gate for `owner`. A screen that is already out of the tree cannot
## hold it, and nothing changes in that case.
static func claim(owner: Node) -> void:
	if owner != null and owner.is_inside_tree():
		_holder = owner

## Give the gate back. Only the holder can release it, so a late release from a
## screen that has already lost the gate cannot free it under the one that holds
## it now.
static func release(owner: Node) -> void:
	if _holder == owner:
		_holder = null

## True while a screen holds the gate. A holder that was freed or removed from
## the tree is dropped here, so the gate never outlives its owner.
static func is_held() -> bool:
	if _holder == null:
		return false
	if not is_instance_valid(_holder) or not _holder.is_inside_tree():
		_holder = null
		return false
	return true
