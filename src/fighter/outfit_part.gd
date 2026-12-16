class_name OutfitPart
extends Resource
## One piece of a fighter's outfit: clothes, armour or hair, worn over the
## body. It is a scene whose meshes are skinned to the same skeleton as the
## body (the Quaternius outfit and hair packs are).

## The scene the meshes come from.
@export var scene: PackedScene
## Names of the meshes to wear from [member scene]; empty wears all of them.
@export var meshes := PackedStringArray()
## Hair comes in grey: when set, the part takes the fighter's hair colour.
@export var is_hair := false
## Multiplies the part's colours. White keeps them.
@export var color := Color.WHITE
