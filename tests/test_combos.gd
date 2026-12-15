extends TestCase
## Every combo from the plan doc triggers from its inputs.

const TOP := Combat.Dir.TOP
const LEFT := Combat.Dir.LEFT
const RIGHT := Combat.Dir.RIGHT


func _impacted() -> bool:
	return a.state == Fighter.State.ATTACK and a.move_impacted


## A attacks with each press as soon as the previous attack lands.
func _chain(presses: Array, guard_b: FighterIntent) -> void:
	for i in presses.size():
		if i > 0:
			step_until(_impacted, 80, null, guard_b)
		step(1, presses[i], guard_b)


func test_triple_strike() -> void:
	place(2.0)
	_chain([press(&"light", TOP), press(&"light", TOP), press(&"light", TOP)], guarding(TOP))
	check_eq(a.move.id, &"triple_strike", "third light becomes Triple Strike")
	check_eq(a.move_windup, Combat.ms_to_ticks(300), "and is 25% faster")


func test_rising_cleave() -> void:
	place(2.0)
	_chain([press(&"light", TOP), press(&"light", TOP), press(&"heavy", TOP)], guarding(TOP))
	check_eq(a.move.id, &"rising_cleave", "light, light, heavy")
	check_eq(a.move_windup, Combat.ms_to_ticks(500), "500 ms windup")


func test_crusher_needs_top_heavies() -> void:
	place(2.0)
	_chain([press(&"heavy", TOP), press(&"heavy", TOP)], guarding(TOP))
	check_eq(a.move.id, &"crusher", "two top heavies")


func test_side_heavies_are_not_crusher() -> void:
	place(2.0)
	_chain([press(&"heavy", LEFT), press(&"heavy", LEFT)], guarding(RIGHT))
	check_eq(a.move.id, &"heavy", "left heavies stay plain heavies")


func test_feint_trap() -> void:
	place(1.6)
	var guard := guarding(TOP)
	step(1, press(&"heavy", TOP), guard)
	step(5, null, guard)
	step(1, press(&"feint"), guard)
	check_eq(a.state, Fighter.State.RECOVERY, "feint cancels the heavy")
	step_until(func() -> bool: return a.state == Fighter.State.IDLE, 30, null, guard)
	step(1, press(&"guard_break"), guard)
	check_eq(a.move.id, &"feint_trap", "guard break after a feint is the Feint Trap")
	step_until(func() -> bool: return b.state == Fighter.State.GRABBED, 30, null, guard)
	check_eq(b.state, Fighter.State.GRABBED, "and it grabs the blocking defender")


func test_riposte_flurry_after_parry() -> void:
	place(2.0)
	step(1, press(&"heavy", TOP), guarding(TOP))
	step_until(func() -> bool: return a.state_tick >= a.move_windup - 4, 100, null, guarding(TOP))
	step(1, null, press(&"parry", TOP))
	step_until(func() -> bool: return a.state == Fighter.State.STAGGERED, 20)
	# B ripostes; A tries to guard but the riposte is unblockable.
	step(1, guarding(TOP), press(&"light", TOP))
	check_eq(b.move.id, &"riposte", "first riposte")
	step_until(func() -> bool: return b.move_impacted, 40, guarding(TOP))
	step(1, guarding(TOP), press(&"light", TOP))
	check_eq(b.move_combo.id, &"riposte_flurry", "second riposte completes the flurry")
	step_until(func() -> bool: return b.move_impacted, 40, guarding(TOP))
	check_eq(a.health, a.profile.max_health - 22.0, "both ripostes land for 22 damage")


func test_lunge_slash() -> void:
	place(3.5)
	var forward := press(&"dodge")
	forward.move = Vector2(0, 1)
	step(1, forward)
	check(a.dodge_forward, "forward dodge")
	step(4)
	step(1, press(&"light", TOP))
	check_eq(a.move.id, &"lunge_slash", "light out of a forward dodge")


func test_throw_punish() -> void:
	place(1.6)
	step(1, press(&"guard_break"))
	step_until(func() -> bool: return b.state == Fighter.State.KNOCKDOWN, 80)
	step(1, press(&"heavy", TOP))
	check_eq(a.move.id, &"throw_punish", "heavy after a throw")
	step_until(func() -> bool: return a.move_impacted, 80)
	check_eq(last_outcome(), Combat.Outcome.HIT, "lands on the downed opponent")


func test_chain_expires() -> void:
	place(2.0)
	step(1, press(&"light", TOP), guarding(TOP))
	step_until(_impacted, 60, null, guarding(TOP))
	step(60, null, guarding(TOP))
	check(a.chain.is_empty(), "chain resets after the window")
