class_name HitResolver
## Decides what happens when an attack or guard break reaches its impact
## frame, and applies the result to both fighters.
##
## Priority for a strike: out of reach -> WHIFF, dodging -> DODGED,
## parry on the right side -> PARRIED, guard on the right side -> BLOCKED,
## otherwise HIT. Unblockable moves skip parry and block.


static func resolve_strike(attacker: Fighter, defender: Fighter, move: MoveData, stance: Combat.Dir) -> Combat.Outcome:
	var side := Combat.mirror(stance)
	var outcome := strike_outcome(attacker, defender, move, side)
	match outcome:
		Combat.Outcome.HIT:
			defender.take_hit(attacker, move)
		Combat.Outcome.BLOCKED:
			defender.block_strike(attacker, move)
		Combat.Outcome.PARRIED:
			attacker.get_parried()
			defender.parry_succeeded()
	attacker.report(&"strike", {
		"defender": defender,
		"move": move,
		"stance": stance,
		"side": side,
		"outcome": outcome,
		"combo": attacker.move_combo,
	})
	return outcome


## Pure rule check, no side effects. [param side] is the defender's side
## being hit.
static func strike_outcome(attacker: Fighter, defender: Fighter, move: MoveData, side: Combat.Dir) -> Combat.Outcome:
	if defender == null or defender.is_dead():
		return Combat.Outcome.WHIFF
	if attacker.distance_to(defender) > move.reach:
		return Combat.Outcome.WHIFF
	if defender.is_invulnerable():
		return Combat.Outcome.DODGED
	if not move.unblockable:
		if defender.is_parrying(side):
			return Combat.Outcome.PARRIED
		if defender.can_block(side):
			return Combat.Outcome.BLOCKED
	return Combat.Outcome.HIT


## A guard break beats blocking and recovery, but loses to attacks in their
## windup, dodges and knockdowns.
static func resolve_guard_break(attacker: Fighter, defender: Fighter, move: MoveData) -> bool:
	if defender == null or defender.is_dead():
		return false
	if attacker.distance_to(defender) > move.reach:
		return false
	return defender.can_be_grabbed()
