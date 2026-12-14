extends Node

## EventBus — the one place systems talk to each other.
##
## Nothing here holds a reference to anything: a system emits a signal, whoever
## cares listens. That keeps GameClock, the HUD, the battle scene and any future
## system from having to know about each other.
##
## Autoloaded as `EventBus`, before `GameClock` (the clock listens to it).
##
## Adding a channel is one line: declare the signal, then emit it from wherever
## the event happens and connect to it wherever it matters.

# --- Time ---------------------------------------------------------------
## Ask GameClock to stop counting. `reason` is a stable name (&"dialogue",
## &"battle", &"menu", or anything of your own), so several requests can be open
## at once without cancelling each other. GameClock keeps a count per reason.
##
## Scenes drive these through the TimeBlock node (scripts/ui/time_block.gd) and
## need no code at all; anything else can emit them directly:
##
##     EventBus.time_block_requested.emit(&"shop_menu")
##     EventBus.time_unblock_requested.emit(&"shop_menu")
signal time_block_requested(reason: StringName)
signal time_unblock_requested(reason: StringName)

# --- Everything else ----------------------------------------------------
## A general channel for events that do not deserve their own signal yet, e.g.
##     EventBus.game_event.emit(&"shop_opened", {"shop": "corner_store"})
## Give an event its own typed signal once more than one system listens to it;
## this is the cheap way to decouple a one-off announcement.
signal game_event(event_name: StringName, payload: Dictionary)
