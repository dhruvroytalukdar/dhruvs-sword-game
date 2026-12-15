class_name FighterProfile
extends Resource
## Per-fighter stats and looks. All fighters share one move set; profiles only
## scale it.

@export var id: StringName
@export var display_name := "Knight"
@export_multiline var description := ""
@export var max_health := 120.0
## Walking speed in metres per second.
@export var walk_speed := 3.0
@export var damage_mult := 1.0
## Above 1.0 makes windups shorter (faster attacks).
@export var attack_speed_mult := 1.0

@export_group("Looks")
## Animated character model. It must use the KayKit Adventurers skeleton and
## animation names (see [FighterAnimator]).
@export var model: PackedScene
## Parts held in the model's hands that stay visible (e.g. "1H_Sword");
## every other hand-held part (shields, axes, crossbows) is hidden.
@export var keep_hand_parts := PackedStringArray()
## Extra weapon attached to the right hand, for models without a sword.
@export var weapon: PackedScene
## Multiplies the model's colours. White keeps the original colours.
@export var tint := Color.WHITE
## Visual size of the fighter's body (1.0 is about 1.9 m tall).
@export var body_scale := 1.0
