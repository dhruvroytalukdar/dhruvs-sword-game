class_name FighterProfile
extends Resource
## Per-fighter stats and looks. All fighters share one move set; profiles only
## scale it.

@export var id: StringName
@export var display_name := "Gladiator"
@export_multiline var description := ""
@export var max_health := 120.0
## Walking speed in metres per second.
@export var walk_speed := 3.0
@export var damage_mult := 1.0
## Above 1.0 makes windups shorter (faster attacks).
@export var attack_speed_mult := 1.0

@export_group("Looks")
## The body. It must use the Quaternius (Unreal mannequin) skeleton that the
## fighter animations are made for (see [FighterModel]).
@export var body: PackedScene
## Replaces the body's skin texture (for a lighter or darker skin). Empty
## keeps the body's own.
@export var skin: Texture2D
## Clothes, armour and hair worn over the body.
@export var outfit: Array[OutfitPart] = []
## Skin that moves with these bones is not drawn, so it cannot poke through
## the clothes that cover them (e.g. thighs and calves under trousers).
@export var covered_bones := PackedStringArray()
## Colour of the eyebrows and of outfit parts that are hair.
@export var hair_color := Color(0.2, 0.13, 0.08)
## Sword held in the right hand.
@export var weapon: PackedScene
## Length of the sword from pommel to tip, in metres.
@export var weapon_length := 1.0
## Multiplies the model's colours. White keeps the original colours.
@export var tint := Color.WHITE
## Visual size of the fighter's body (1.0 is about 1.9 m tall).
@export var body_scale := 1.0
