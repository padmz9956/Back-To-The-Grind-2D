class_name CombineBook
extends Resource

## The whole combine table in one resource, so the bag loads one file instead of
## one per recipe, and a new recipe is a new entry in the inspector.
##
## Recipes live here as ids rather than as ItemData references: a table that
## points at other resources has to be re-saved whenever one of them moves, while
## a recipe naming an id that no longer exists is simply ignored.

@export var recipes: Array[CombineRecipe] = []
