extends TestCase
## Core rules: hits, blocks, parries, guard breaks, dodges, stamina, death.

const TOP := Combat.Dir.TOP
const LEFT := Combat.Dir.LEFT
const RIGHT := Combat.Dir.RIGHT


func _has_strike() -> bool:
	return not strikes().is_empty()


func _has_event(kind: StringName) -> bool:
	return events.any(func(e: Array) -> bool: return e[0] == kind)


func test_light_hits_open_defender() -> void:
	place(2.0)
	step(1, press(&"light", TOP))
	check_eq(a.state, Fighter.State.ATTACK, "attacker starts the attack")
	step_until(_has_strike)
	check_eq(last_outcome(), Combat.Outcome.HIT, "outcome")
	check_eq(b.health, b.profile.max_health - 10.0, "a light deals 10 damage")
	check_eq(b.state, Fighter.State.HITSTUN, "defender reels")


func test_light_lands_400ms_after_press() -> void:
	place(2.0)
	step(1, press(&"light", TOP))
	var ticks := 1
	while not _has_strike() and ticks < 100:
		step()
		ticks += 1
	check_eq(ticks, 1 + Combat.ms_to_ticks(400), "ticks from press to impact")


func test_guard_on_matching_side_blocks() -> void:
	place(2.0)
	# A swing from A's left stance lands on B's right side.
	var guard := guarding(RIGHT)
	step(1, press(&"light", LEFT), guard)
	step_until(_has_strike, 100, null, guard)
	check_eq(last_outcome(), Combat.Outcome.BLOCKED, "outcome")
	check_eq(b.health, b.profile.max_health, "no damage through a block")
	check(b.stamina < b.tuning.max_stamina, "blocking costs stamina")


func test_guard_on_wrong_side_is_hit() -> void:
	place(2.0)
	var guard := guarding(LEFT)
	step(1, press(&"light", LEFT), guard)
	step_until(_has_strike, 100, null, guard)
	check_eq(last_outcome(), Combat.Outcome.HIT, "outcome")


func test_parry_in_window_staggers_attacker() -> void:
	place(2.0)
	var guard := guarding(TOP)
	step(1, press(&"heavy", TOP), guard)
	step_until(func() -> bool: return a.state_tick >= a.move_windup - 5, 100, null, guard)
	step(1, null, press(&"parry", TOP))
	step_until(_has_strike, 30)
	check_eq(last_outcome(), Combat.Outcome.PARRIED, "outcome")
	check_eq(a.state, Fighter.State.STAGGERED, "attacker is staggered")
	check_eq(b.chain, PackedStringArray(["PARRY"]), "defender can riposte")
	check_eq(b.health, b.profile.max_health, "no damage on a parry")
	check(a.stamina <= a.tuning.max_stamina - 25.0, "getting parried drains stamina")


func test_early_parry_whiffs_and_is_punished() -> void:
	place(2.0)
	step(1, press(&"heavy", TOP), press(&"parry", TOP))
	step_until(_has_strike, 100)
	check(_has_event(&"parry_whiffed"), "parry window expired")
	check_eq(last_outcome(), Combat.Outcome.HIT, "heavy lands after the whiffed parry")


func test_guard_break_beats_blocking_and_throws() -> void:
	place(1.6)
	var guard := guarding(TOP)
	step(1, press(&"guard_break"), guard)
	step_until(func() -> bool: return b.state == Fighter.State.GRABBED, 60, null, guard)
	check_eq(b.state, Fighter.State.GRABBED, "blocking defender is grabbed")
	step_until(func() -> bool: return b.state == Fighter.State.KNOCKDOWN, 60, null, guard)
	check_eq(b.state, Fighter.State.KNOCKDOWN, "defender is thrown down")
	check(a.chain.size() > 0 and a.chain[-1] == "THROW", "throw continues the combo chain")


func test_guard_break_can_be_countered() -> void:
	place(1.6)
	step(1, press(&"guard_break"))
	step_until(func() -> bool: return b.state == Fighter.State.GRABBED, 60)
	step(1, null, press(&"guard_break"))
	check(_has_event(&"guard_break_countered"), "counter event")
	check_eq(b.state, Fighter.State.RECOVERY, "defender breaks free")
	check_eq(a.state, Fighter.State.RECOVERY, "grabber is pushed off")


func test_guard_break_loses_to_attack_windup() -> void:
	place(1.6)
	step(1, press(&"guard_break"), press(&"heavy", TOP))
	step_until(func() -> bool: return _has_event(&"guard_break_whiffed"), 40)
	check(_has_event(&"guard_break_whiffed"), "grab fails against an attack in its windup")


func test_exhausted_fighter_cannot_counter_guard_break() -> void:
	place(1.6)
	b._spend_stamina(1000.0)
	check(b.is_exhausted(), "defender is exhausted")
	step(1, press(&"guard_break"))
	step_until(func() -> bool: return b.state == Fighter.State.GRABBED, 60)
	step(1, null, press(&"guard_break"))
	step_until(func() -> bool: return b.state == Fighter.State.KNOCKDOWN, 60)
	check_eq(b.state, Fighter.State.KNOCKDOWN, "exhausted defender is thrown")


func test_dodge_avoids_light() -> void:
	place(2.0)
	step(1, press(&"light", TOP))
	step(14)
	var sidestep := press(&"dodge")
	sidestep.move = Vector2(1, 0)
	step(1, null, sidestep)
	step_until(_has_strike, 30)
	check(last_outcome() == Combat.Outcome.DODGED or last_outcome() == Combat.Outcome.WHIFF, "attack misses")
	check_eq(b.health, b.profile.max_health, "no damage")


func test_out_of_reach_whiffs() -> void:
	place(4.0)
	step(1, press(&"light", TOP))
	step_until(_has_strike)
	check_eq(last_outcome(), Combat.Outcome.WHIFF, "outcome")


func test_stamina_is_spent_and_regenerates() -> void:
	place(4.0)
	step(1, press(&"light", TOP))
	check_eq(a.stamina, a.tuning.max_stamina - 8.0, "light costs 8 stamina")
	step(240)
	check_eq(a.stamina, a.tuning.max_stamina, "stamina refills")


func test_lethal_hit_kills() -> void:
	place(2.0)
	b.health = 5.0
	step(1, press(&"light", TOP))
	step_until(_has_strike)
	check(b.is_dead(), "defender is dead")
	check(_has_event(&"died"), "died event")


func test_training_fighters_refill_instead_of_dying() -> void:
	place(2.0)
	b.can_die = false
	b.health = 5.0
	step(1, press(&"light", TOP))
	step_until(_has_strike)
	check(not b.is_dead(), "still alive")
	check_eq(b.health, b.profile.max_health, "health refilled")
