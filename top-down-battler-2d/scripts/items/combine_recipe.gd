class_name CombineRecipe
extends Resource

## One line of the combine table: item A plus item B makes something else.
##
## The match is order-independent (`a + b` and `b + a` are the same recipe), so
## the bag does not have to know which item the player picked first. Recipes are
## resources (resources/items/combine_recipes.tres) so a new one is a new entry in
## the inspector rather than a change to the bag's code.

## Ids, not ItemData references: a recipe that points at a resource breaks when
## that resource is edited, while an id that no longer exists is simply ignored
## at load time.
@export var a: StringName = &""
@export var b: StringName = &""
@export var result: StringName = &""
@export var result_quantity: int = 1
## One line for the bag, so combining something absurd acknowledges itself.
@export_multiline var flavor: String = ""

func matches(first: StringName, second: StringName) -> bool:
	if first == &"" or second == &"":
		return false
	return (first == a and second == b) or (first == b and second == a)

## True when this recipe mentions `item_id`, either way round — what the context
## menu asks to decide whether COMBINE is worth offering at all.
func mentions(item_id: StringName) -> bool:
	return item_id != &"" and (item_id == a or item_id == b)
