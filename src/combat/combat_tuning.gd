class_name CombatTuning
extends Resource
## Global combat rules that are not tied to one move: parry, dodge, guard
## break, stamina and game feel. Tweak these first when playtesting.

@export_group("Parry")
## Parry is active for this long after pressing it. An attack from the
## guarded side that lands inside the window is parried.
@export var parry_window_ms := 150.0
## Recovery after a parry that caught nothing.
@export var parry_whiff_ms := 400.0
## How long a parried attacker is staggered.
@export var parried_stagger_ms := 600.0
@export var parried_stamina_loss := 25.0

@export_group("Guard")
## Walking speed multiplier while guard is held.
@export var guard_walk_mult := 0.7

@export_group("Guard break")
## Time a grabbed fighter has to press guard break to counter.
@export var guard_break_counter_ms := 300.0
## How long a thrown fighter lies on the ground.
@export var knockdown_ms := 1000.0
@export var throw_distance := 0.8
@export var guard_break_whiff_ms := 500.0

@export_group("Dodge")
@export var dodge_duration_ms := 300.0
@export var dodge_iframes_ms := 200.0
@export var dodge_distance := 2.2
@export var dodge_stamina := 12.0

@export_group("Feint")
@export var feint_stamina := 6.0
@export var feint_recovery_ms := 80.0

@export_group("Stamina")
@export var max_stamina := 100.0
@export var stamina_regen_per_second := 22.0
@export var stamina_regen_delay_ms := 600.0
@export var exhausted_ms := 2000.0
@export var exhausted_walk_mult := 0.6

@export_group("Combos")
## A combo continues if the next action starts within this long of the last
## hit or block.
@export var chain_window_ms := 300.0
## Longer window to start a riposte after a successful parry.
@export var riposte_window_ms := 500.0

@export_group("Input")
## Presses this early are remembered until the fighter can act.
@export var input_buffer_ms := 140.0

@export_group("Feel")
@export var hitstop_hit_ms := 60.0
@export var hitstop_heavy_hit_ms := 90.0
@export var hitstop_block_ms := 40.0
@export var hitstop_parry_ms := 120.0
@export var knockback_friction := 14.0


func ticks(ms: float) -> int:
	return Combat.ms_to_ticks(ms)
