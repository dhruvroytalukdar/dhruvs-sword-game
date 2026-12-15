class_name MoveLibrary
## Every move and combo in the game, defined in one place so balance changes
## are easy to find. Values match the "Combat" section of the plan doc and are
## starting points for playtesting.

static var _moves: Dictionary = {}
static var _combos: Array[ComboData] = []


## Returns the move with this id: a base move (&"light", &"heavy",
## &"guard_break") or a combo finisher such as &"riposte".
static func get_move(id: StringName) -> MoveData:
	_ensure_built()
	return _moves[id]


## Returns the combo with this id.
static func get_combo(id: StringName) -> ComboData:
	_ensure_built()
	for combo in _combos:
		if combo.id == id:
			return combo
	return null


static func all_combos() -> Array[ComboData]:
	_ensure_built()
	return _combos


## Chooses the move for the newest action in [param chain]. If the chain
## completes a combo, the combo's finisher is used; otherwise the base move.
## Returns { "move": MoveData, "combo": ComboData or null }.
static func pick(chain: PackedStringArray, base_id: StringName) -> Dictionary:
	_ensure_built()
	for combo in _combos:  # Sorted longest first, so the most specific wins.
		if combo.matches(chain):
			return {"move": combo.finisher, "combo": combo}
	return {"move": _moves[base_id], "combo": null}


static func _ensure_built() -> void:
	if not _moves.is_empty():
		return
	_build_base_moves()
	_build_combos()
	_combos.sort_custom(func(a: ComboData, b: ComboData) -> bool:
		return a.sequence.size() > b.sequence.size())


static func _build_base_moves() -> void:
	var light := MoveData.new()
	light.id = &"light"
	light.display_name = "Light attack"
	light.windup_ms = 400
	light.recovery_ms = 350
	light.damage = 10
	light.reach = 2.3
	light.stamina_cost = 8
	light.block_stamina_damage = 5
	light.hitstun_ms = 380
	light.blockstun_ms = 200
	light.pushback = 1.5
	_moves[light.id] = light

	var heavy := MoveData.new()
	heavy.id = &"heavy"
	heavy.display_name = "Heavy attack"
	heavy.is_heavy = true
	heavy.windup_ms = 700
	heavy.recovery_ms = 500
	heavy.feint_window_ms = 450
	heavy.damage = 25
	heavy.reach = 2.5
	heavy.stamina_cost = 14
	heavy.block_stamina_damage = 12
	heavy.hitstun_ms = 600
	heavy.blockstun_ms = 350
	heavy.pushback = 4.0
	heavy.lunge_distance = 0.4
	_moves[heavy.id] = heavy

	var guard_break := MoveData.new()
	guard_break.id = &"guard_break"
	guard_break.display_name = "Guard break"
	guard_break.kind = MoveData.Kind.GUARD_BREAK
	guard_break.windup_ms = 300
	guard_break.recovery_ms = 500
	guard_break.reach = 1.9
	guard_break.stamina_cost = 10
	_moves[guard_break.id] = guard_break


static func _build_combos() -> void:
	var light: MoveData = _moves[&"light"]
	var heavy: MoveData = _moves[&"heavy"]

	# Light, light, light: the third hit is 25% faster and hits harder.
	var triple := _variant(light, &"triple_strike", "Triple Strike")
	triple.windup_ms = 300
	triple.damage = 15
	_add_combo(&"triple_strike", "Triple Strike", ["L", "L", "L"], triple)

	# Light, light, heavy: a heavy finisher with a much shorter windup.
	var cleave := _variant(heavy, &"rising_cleave", "Rising Cleave")
	cleave.windup_ms = 500
	cleave.damage = 24
	cleave.feint_window_ms = 0
	_add_combo(&"rising_cleave", "Rising Cleave", ["L", "L", "H"], cleave)

	# Heavy top, heavy top: the second one drains double stamina when blocked.
	var crusher := _variant(heavy, &"crusher", "Crusher")
	crusher.block_stamina_damage = heavy.block_stamina_damage * 2
	crusher.feint_window_ms = 0
	_add_combo(&"crusher", "Crusher", ["H@TOP", "H@TOP"], crusher)

	# Heavy, feint, guard break: the guard break comes out faster.
	var trap := _variant(_moves[&"guard_break"], &"feint_trap", "Feint Trap")
	trap.windup_ms = 180
	_add_combo(&"feint_trap", "Feint Trap", ["H", "FEINT", "GB"], trap)

	# After a parry: two fast, unblockable lights.
	var riposte := _variant(light, &"riposte", "Riposte")
	riposte.windup_ms = 200
	riposte.damage = 11
	riposte.unblockable = true
	riposte.hitstun_ms = 450
	riposte.thrust = true
	var riposte_combo := _add_combo(&"riposte_flurry_1", "Riposte Flurry", ["PARRY", "L"], riposte)
	riposte_combo.ends_chain = false
	_add_combo(&"riposte_flurry", "Riposte Flurry", ["PARRY", "L", "L"], riposte)

	# Dodge forward, then light: a fast lunging thrust.
	var lunge := _variant(light, &"lunge_slash", "Lunge Slash")
	lunge.windup_ms = 250
	lunge.damage = 12
	lunge.reach = 2.6
	lunge.lunge_distance = 1.6
	lunge.thrust = true
	_add_combo(&"lunge_slash", "Lunge Slash", ["DODGE_F", "L"], lunge)

	# Guard break, throw, heavy: the thrown opponent cannot block in time.
	var punish := _variant(heavy, &"throw_punish", "Throw Punish")
	punish.damage = 28
	punish.feint_window_ms = 0
	_add_combo(&"throw_punish", "Throw Punish", ["GB", "THROW", "H"], punish)


static func _variant(base: MoveData, id: StringName, display_name: String) -> MoveData:
	var move: MoveData = base.duplicate()
	move.id = id
	move.display_name = display_name
	_moves[id] = move
	return move


static func _add_combo(id: StringName, display_name: String, sequence: Array, finisher: MoveData) -> ComboData:
	var combo := ComboData.new()
	combo.id = id
	combo.display_name = display_name
	combo.sequence = PackedStringArray(sequence)
	combo.finisher = finisher
	_combos.append(combo)
	return combo
