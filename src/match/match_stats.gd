class_name MatchStats
extends RefCounted
## Counters for one player, shown on the results screen.

var hits := 0
var damage := 0.0
var blocks := 0
var parries := 0
var throws := 0
var combos := 0
var rounds_won := 0


## Rows for the results screen: [label, value].
func rows() -> Array:
	return [
		["Rounds won", str(rounds_won)],
		["Hits landed", str(hits)],
		["Damage dealt", str(roundi(damage))],
		["Attacks blocked", str(blocks)],
		["Parries", str(parries)],
		["Throws", str(throws)],
		["Combos", str(combos)],
	]
