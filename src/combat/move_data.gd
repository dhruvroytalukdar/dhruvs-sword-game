class_name MoveData
extends Resource
## One attack or guard break: its timing, damage and special properties.
## All moves are defined in [MoveLibrary].

enum Kind { STRIKE, GUARD_BREAK }

@export var id: StringName
@export var display_name := ""
@export var kind := Kind.STRIKE
@export var is_heavy := false

@export_group("Timing")
## Time from pressing the button until the hit lands.
@export var windup_ms := 400.0
## Time after the hit lands before the fighter can act again.
@export var recovery_ms := 350.0
## A heavy can be cancelled with Feint during this many ms of its windup.
## Zero means the move cannot be feinted.
@export var feint_window_ms := 0.0

@export_group("Effect")
@export var damage := 10.0
## Horizontal distance, centre to centre, the move reaches.
@export var reach := 2.3
@export var stamina_cost := 8.0
## Stamina the defender loses when blocking this move.
@export var block_stamina_damage := 6.0
## How long the defender is stunned after being hit.
@export var hitstun_ms := 350.0
## How long the defender is held after blocking.
@export var blockstun_ms := 220.0
## Speed (m/s) the defender is pushed back by a hit or block.
@export var pushback := 2.0
## Unblockable moves cannot be blocked or parried (used for ripostes).
@export var unblockable := false
## Metres the attacker travels forward during the windup.
@export var lunge_distance := 0.0
## Drawn as a forward thrust instead of a swing (looks only).
@export var thrust := false


func windup_ticks(speed_mult: float = 1.0) -> int:
	return Combat.ms_to_ticks(windup_ms / speed_mult)


func recovery_ticks() -> int:
	return Combat.ms_to_ticks(recovery_ms)


func can_feint() -> bool:
	return feint_window_ms > 0.0
