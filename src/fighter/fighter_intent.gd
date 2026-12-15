class_name FighterIntent
extends RefCounted
## What a player wants their fighter to do on one simulation tick.
## Produced by an [InputSource] (keyboard, gamepad, training dummy, and in
## step 2 the network), consumed by [method Fighter.tick].

## Movement relative to the opponent: x = strafe right, y = step forward.
var move := Vector2.ZERO
var guard_held := false
## New guard direction ([enum Combat.Dir]) or -1 to keep the current one.
var guard_dir := -1

# One-shot button presses (true only on the tick they were pressed).
var light := false
var heavy := false
var parry := false
var guard_break := false
var dodge := false
var feint := false


## Folds [param other] into this intent. Held values take the newest sample;
## presses are kept until someone consumes them.
func merge(other: FighterIntent) -> void:
	move = other.move
	guard_held = other.guard_held
	if other.guard_dir != -1:
		guard_dir = other.guard_dir
	light = light or other.light
	heavy = heavy or other.heavy
	parry = parry or other.parry
	guard_break = guard_break or other.guard_break
	dodge = dodge or other.dodge
	feint = feint or other.feint


## Combines two devices used by the same player on the same tick: the
## stronger movement wins and any button pressed on either counts.
func combine(other: FighterIntent) -> void:
	if other.move.length() > move.length():
		move = other.move
	guard_held = guard_held or other.guard_held
	if other.guard_dir != -1:
		guard_dir = other.guard_dir
	light = light or other.light
	heavy = heavy or other.heavy
	parry = parry or other.parry
	guard_break = guard_break or other.guard_break
	dodge = dodge or other.dodge
	feint = feint or other.feint


func has_press() -> bool:
	return light or heavy or parry or guard_break or dodge or feint
