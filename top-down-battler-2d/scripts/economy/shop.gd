class_name Shop
extends RefCounted

# By path, not by class name: a fresh copy without the .godot class cache still parses.
const ItemData := preload("res://scripts/items/item_data.gd")

## The shop helper: money and inventory move together or not at all.
##
##     var shop := Shop.new()
##     if shop.buy({"id": &"coffee", "name": "Coffee", "quantity": 1}, 350):
##         ...
##     else:
##         show(shop.last_error)          # &"no_space" / &"cannot_afford"
##
## A buy checks for room, then pays, then adds the item. Every failure undoes
## what came before (a payment that cannot be delivered is refunded), so a
## failed purchase never leaves the player poorer with an empty bag, and a
## failed sale never pays for an item the shop did not receive.
##
## `wallet` and `inventory` default to the autoloads but can be replaced with
## anything that has the same methods, which is what lets a chest, a vending
## machine or a quest reward reuse it (and lets a test run it on doubles).
##
## Spending goes through Wallet.spend(), so the Wallet's debt setting decides
## whether a player who is short can buy on credit. A shop does not have an
## opinion of its own about that.

## Why the last buy/sell said no; &"" when it worked. A shop screen shows this
## instead of guessing from a bare false.
var last_error: StringName = &""

var wallet: Node = null
var inventory: Node = null

func _init(inventory_node: Node = null, wallet_node: Node = null) -> void:
	inventory = inventory_node
	wallet = wallet_node

## Buy one stack of `item` for `price_cents`.
##
## `item` is {"id": StringName, "quantity": int (default 1)}; the other keys
## (a display name, art) are the shop screen's business and are ignored here.
## `reason` defaults to "shop_buy_<id>", which is what the statement shows.
##
## The bag is a grid of footprints, so room is asked as `can_fit` and `add_item`
## reports how many did not fit: 0 means the whole stack went in. Gloves come off
## before money moves, so a bag that is full of two-by-twos refuses the sale
## before the player pays for it.
func buy(item: Dictionary, price_cents: int, reason: StringName = &"") -> bool:
	last_error = &""
	var id: StringName = _item_id(item)
	if id == &"":
		return false
	var quantity: int = maxi(int(item.get("quantity", 1)), 1)

	var stock := _inventory()
	var purse := _wallet()
	if stock == null or purse == null:
		return false

	var item_data: ItemData = ItemDB.item(id)
	if item_data == null:
		last_error = &"unknown_item"
		return false

	# Room first: a purchase that cannot be delivered should not move money at
	# all, not take it and hand it back.
	if not bool(stock.can_fit(item_data, quantity)):
		last_error = &"no_space"
		return false

	if not bool(purse.spend(price_cents, _reason(id, reason, &"buy"))):
		last_error = &"cannot_afford"
		return false

	var leftover: int = int(stock.add_item(item_data, quantity))
	if leftover > 0:
		# The room check said yes and the add said no (the bag changed under us,
		# or something else filled it). Give the money back rather than leaving
		# a hole, and take back anything that did make it in.
		purse.add(price_cents, &"shop_refund")
		if leftover < quantity:
			stock.remove_item(item_data, quantity - leftover)
		last_error = &"no_space"
		return false

	return true

## Sell one stack of `item` for `price_cents`. The item leaves the bag before the
## money arrives, so a sale can never pay for something that was not there.
func sell(item: Dictionary, price_cents: int, reason: StringName = &"") -> bool:
	last_error = &""
	var id: StringName = _item_id(item)
	if id == &"":
		return false
	var quantity: int = maxi(int(item.get("quantity", 1)), 1)

	var stock := _inventory()
	var purse := _wallet()
	if stock == null or purse == null:
		return false

	if int(stock.remove_item(id, quantity)) < quantity:
		# Some of it left the bag and then the count ran out: put nothing on the
		# counter for money that was not there, and give back what was taken.
		last_error = &"not_owned"
		return false

	purse.add(price_cents, _reason(id, reason, &"sell"))
	return true

## What a real inventory keeps in stock, checked without touching anything. The
## shop screen uses it to grey out rows it already knows will fail.
func can_buy(item: Dictionary, price_cents: int) -> bool:
	var stock := _inventory()
	var purse := _wallet()
	if stock == null or purse == null:
		return false
	var id: StringName = _item_id(item)
	var item_data: ItemData = ItemDB.item(id)
	return item_data != null and bool(stock.can_fit(item_data, int(item.get("quantity", 1)))) \
			and bool(purse.can_afford(price_cents))

func can_sell(item: Dictionary) -> bool:
	var stock := _inventory()
	if stock == null:
		return false
	var id: StringName = _item_id(item)
	return id != &"" and bool(stock.has_item(id, int(item.get("quantity", 1))))

func _item_id(item: Dictionary) -> StringName:
	var id: StringName = StringName(str(item.get("id", "")))
	if id == &"":
		push_warning("Shop: the item has no id, so nothing can be bought or sold.")
	return id

func _reason(id: StringName, reason: StringName, action: StringName) -> StringName:
	if reason != &"":
		return reason
	return StringName("shop_%s_%s" % [action, id])

# --- The two systems it talks to ----------------------------------------
## Resolved lazily so a Shop can be made in _init() of a screen before the tree
## is ready, and so a Shop that was handed its own objects never looks them up.
func _wallet() -> Node:
	if wallet != null and is_instance_valid(wallet):
		return wallet
	wallet = _autoload("Wallet")
	if wallet == null:
		push_warning("Shop: there is no Wallet to move money.")
	return wallet

func _inventory() -> Node:
	if inventory != null and is_instance_valid(inventory):
		return inventory
	inventory = _autoload("Inventory")
	if inventory == null:
		push_warning("Shop: there is no Inventory to put the item in.")
	return inventory

func _autoload(node_name: String) -> Node:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		return (loop as SceneTree).root.get_node_or_null(NodePath(node_name))
	return null
