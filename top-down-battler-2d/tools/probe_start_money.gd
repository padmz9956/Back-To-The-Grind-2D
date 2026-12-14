extends Node

## Checks the money a new run starts with, both in the wallet and on the HUD.
##
## HOW TO RUN, like tools/playtest.gd:
##
##     cp project.godot /tmp/pg.bak
##     sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
##     cp tools/probe_start_money.gd tools_probe.gd
##     $GODOT --headless --path .
##     cp /tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid

const WANT_CENTS: int = 10000

func _ready() -> void:
	await get_tree().process_frame
	get_node("/root/Game").reset_run()
	await get_tree().process_frame
	await get_tree().process_frame

	var label: Node = Wallet.hud.find_child("Amount", true, false) if Wallet.hud != null else null
	var hud_text: String = label.text if label != null else "(no label)"
	var ok: bool = Wallet.get_balance() == WANT_CENTS and Wallet.STARTING_BALANCE_CENTS == WANT_CENTS \
		and hud_text == "$100"
	print("PROBE start: wallet %s (%d cents), HUD '%s', want $100 => %s" % [
		Wallet.money_text(), Wallet.get_balance(), hud_text, "OK" if ok else "WRONG"])
	print("PROBE ===== RESULT: %d failed %s =====" % [
		0 if ok else 1, "check" if ok else "checks"])
	get_tree().quit()
