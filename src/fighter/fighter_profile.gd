class_name FighterProfile
extends Resource
## Per-fighter stats. All fighters share one move set; profiles only scale it.

@export var id: StringName
@export var display_name := "Knight"
@export_multiline var description := ""
@export var max_health := 120.0
## Walking speed in metres per second.
@export var walk_speed := 3.0
@export var damage_mult := 1.0
## Above 1.0 makes windups shorter (faster attacks).
@export var attack_speed_mult := 1.0
@export var body_color := Color(0.35, 0.4, 0.5)
## Visual size of the fighter's body.
@export var body_scale := 1.0
