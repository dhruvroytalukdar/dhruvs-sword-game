class_name Fighter
extends CharacterBody3D
## One duelist: health, stamina, guard and the combat state machine.
##
## The simulation is advanced only by [method tick], once per physics tick,
## with a [FighterIntent]. It never reads input devices, timers or animation
## state directly, so it is deterministic and can be replayed by the rollback
## netcode in step 2. [FighterVisuals] reads this state to draw and animate
## the fighter.
##
## Direction rule: an attack thrown from the attacker's LEFT stance swings in
## from the attacker's left, so it hits the defender's RIGHT side. The defender
## blocks it with a RIGHT guard. See [method Combat.mirror].

## Emitted for everything the rest of the game reacts to (sounds, sparks,
## HUD, stats, training tasks). [param data] always contains "fighter".
signal combat_event(kind: StringName, data: Dictionary)

enum State {
	IDLE,         ## Free to walk, guard and act.
	ATTACK,       ## Winding up, striking or recovering from a strike.
	PARRY,        ## Parry window is open.
	GUARD_BREAK,  ## Reaching out to grab.
	GRAB_HOLD,    ## Holding a grabbed opponent while they may counter.
	GRABBED,      ## Grabbed; press guard break quickly to counter.
	RECOVERY,     ## Short helpless moment after a whiff or feint.
	BLOCKSTUN,    ## Held after blocking.
	HITSTUN,      ## Reeling from a hit.
	STAGGERED,    ## Got parried.
	KNOCKDOWN,    ## Thrown to the ground.
	DODGE,        ## Dodging, briefly invulnerable.
	DEAD,
}

enum Action { NONE, LIGHT, HEAVY, PARRY, GUARD_BREAK, DODGE }

## Lunges stop when this close to the opponent.
const LUNGE_STOP_DISTANCE := 1.1

@export var profile: FighterProfile
@export var tuning: CombatTuning

var player_index := 0
var opponent: Fighter
## The training dummy and player cannot die; health refills instead.
var can_die := true

# --- Simulation state. Everything below is plain data advanced by tick(). ---
var health := 0.0
var stamina := 0.0
var state: State = State.IDLE
## Ticks spent in the current state.
var state_tick := 0
## Ticks simulated in total. Visuals use it to notice hit stop and pauses.
var ticks_run := 0
## Length of timed states (stuns, recovery), in ticks.
var state_duration := 0
var guard_dir: Combat.Dir = Combat.Dir.TOP
var guard_up := false

## The attack or guard break in progress (also kept for visuals afterwards).
var move: MoveData
## The attacker's stance when the move started.
var move_dir: Combat.Dir = Combat.Dir.TOP
## The combo this move finishes, if any.
var move_combo: ComboData
var move_windup := 0
var move_impacted := false
var move_outcome: Combat.Outcome = Combat.Outcome.WHIFF

## Recent actions used to detect combos, e.g. ["L@TOP", "L@LEFT"].
var chain := PackedStringArray()
## While above zero the chain can be continued.
var chain_timer := 0

var exhausted_timer := 0
var regen_delay := 0
var knockback := Vector3.ZERO
var dodge_velocity := Vector3.ZERO
var dodge_forward := false

var _buffered: Action = Action.NONE
var _buffer_timer := 0


func _ready() -> void:
	if profile == null:
		profile = FighterProfile.new()
	if tuning == null:
		tuning = CombatTuning.new()
	# Arenas are flat: no gravity or floor state, which keeps the movement
	# identical on both players' machines and easy to rewind.
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	reset_state()


## Full health and stamina, standing idle. Used at the start of each round.
func reset_state() -> void:
	health = profile.max_health
	stamina = tuning.max_stamina
	velocity = Vector3.ZERO
	knockback = Vector3.ZERO
	dodge_velocity = Vector3.ZERO
	chain.clear()
	chain_timer = 0
	exhausted_timer = 0
	regen_delay = 0
	_buffered = Action.NONE
	_buffer_timer = 0
	move = null
	move_combo = null
	move_impacted = false
	guard_dir = Combat.Dir.TOP
	guard_up = false
	_enter(State.IDLE)


## Advances the fighter by one physics tick.
func tick(intent: FighterIntent, delta: float) -> void:
	ticks_run += 1
	state_tick += 1
	if state != State.DEAD:
		_update_guard(intent)
		_buffer_action(intent)
		_tick_state(intent)
		_tick_chain()
		_tick_stamina()
	var walk_input := intent.move if state == State.IDLE else Vector2.ZERO
	_move_body(walk_input, delta)
	_face_opponent()


# --- Saving and restoring (rollback netcode) ---------------------------------

## Everything [method tick] depends on, as plain values. Restoring it with
## [method load_state] puts the fighter back exactly as it was, which is how
## online play rewinds and replays ticks when a late input arrives.
func save_state() -> Array:
	return [
		global_transform, velocity, health, stamina,
		state, state_tick, ticks_run, state_duration, guard_dir, guard_up,
		move.id if move != null else &"", move_dir,
		move_combo.id if move_combo != null else &"",
		move_windup, move_impacted, move_outcome,
		chain.duplicate(), chain_timer, exhausted_timer, regen_delay,
		knockback, dodge_velocity, dodge_forward, _buffered, _buffer_timer,
	]


func load_state(saved: Array) -> void:
	global_transform = saved[0]
	velocity = saved[1]
	health = saved[2]
	stamina = saved[3]
	state = saved[4]
	state_tick = saved[5]
	ticks_run = saved[6]
	state_duration = saved[7]
	guard_dir = saved[8]
	guard_up = saved[9]
	move = MoveLibrary.get_move(saved[10]) if saved[10] != &"" else null
	move_dir = saved[11]
	move_combo = MoveLibrary.get_combo(saved[12]) if saved[12] != &"" else null
	move_windup = saved[13]
	move_impacted = saved[14]
	move_outcome = saved[15]
	chain = (saved[16] as PackedStringArray).duplicate()
	chain_timer = saved[17]
	exhausted_timer = saved[18]
	regen_delay = saved[19]
	knockback = saved[20]
	dodge_velocity = saved[21]
	dodge_forward = saved[22]
	_buffered = saved[23]
	_buffer_timer = saved[24]


# --- Queries used by HitResolver, visuals and the HUD -----------------------

func is_dead() -> bool:
	return state == State.DEAD


func is_exhausted() -> bool:
	return exhausted_timer > 0


func is_invulnerable() -> bool:
	if state == State.DEAD:
		return true
	return state == State.DODGE and state_tick <= tuning.ticks(tuning.dodge_iframes_ms)


func is_parrying(side: Combat.Dir) -> bool:
	return state == State.PARRY and guard_dir == side


func can_block(side: Combat.Dir) -> bool:
	return guard_up and guard_dir == side


func is_in_windup() -> bool:
	return state == State.ATTACK and not move_impacted


func can_be_grabbed() -> bool:
	match state:
		State.IDLE, State.BLOCKSTUN, State.RECOVERY, State.PARRY, State.HITSTUN, State.STAGGERED:
			return true
		State.ATTACK:
			return move_impacted
		_:
			return false


## 0..1 progress through the current windup (attack or guard break).
func windup_progress() -> float:
	if move_windup <= 0:
		return 0.0
	return clampf(float(state_tick) / move_windup, 0.0, 1.0)


## 0..1 progress through the recovery after an attack landed.
func recovery_progress() -> float:
	if state != State.ATTACK or not move_impacted or move == null:
		return 0.0
	return clampf(float(state_tick - move_windup) / move.recovery_ticks(), 0.0, 1.0)


## 0..1 progress through a timed state such as a stun.
func timed_progress() -> float:
	if state_duration <= 0:
		return 0.0
	return clampf(float(state_tick) / state_duration, 0.0, 1.0)


func direction_to_opponent() -> Vector3:
	if opponent != null:
		var to := opponent.global_position - global_position
		to.y = 0.0
		if to.length_squared() > 0.0001:
			return to.normalized()
	var forward := -global_basis.z
	forward.y = 0.0
	return forward.normalized()


func distance_to(other: Fighter) -> float:
	var to := other.global_position - global_position
	to.y = 0.0
	return to.length()


func distance_to_opponent() -> float:
	return INF if opponent == null else distance_to(opponent)


# --- Called by HitResolver ---------------------------------------------------

func take_hit(attacker: Fighter, hit_move: MoveData) -> void:
	health = maxf(0.0, health - hit_move.damage * attacker.profile.damage_mult)
	_break_chain()
	knockback = attacker.direction_to_opponent() * hit_move.pushback
	if health <= 0.0:
		if can_die:
			_enter(State.DEAD)
			report(&"died", {"attacker": attacker})
			return
		health = profile.max_health
	_enter(State.HITSTUN, Combat.ms_to_ticks(hit_move.hitstun_ms))


func block_strike(attacker: Fighter, blocked_move: MoveData) -> void:
	_spend_stamina(blocked_move.block_stamina_damage)
	knockback = attacker.direction_to_opponent() * blocked_move.pushback
	_enter(State.BLOCKSTUN, Combat.ms_to_ticks(blocked_move.blockstun_ms))


func get_parried() -> void:
	_spend_stamina(tuning.parried_stamina_loss)
	_break_chain()
	_enter(State.STAGGERED, tuning.ticks(tuning.parried_stagger_ms))


func parry_succeeded() -> void:
	_push_chain("PARRY", false)
	chain_timer = tuning.ticks(tuning.riposte_window_ms)
	_enter(State.IDLE)


func get_grabbed() -> void:
	_break_chain()
	_buffered = Action.NONE
	_enter(State.GRABBED, tuning.ticks(tuning.guard_break_counter_ms))


## Emits [signal combat_event] with this fighter filled in.
func report(kind: StringName, data: Dictionary = {}) -> void:
	data["fighter"] = self
	combat_event.emit(kind, data)


# --- State machine -----------------------------------------------------------

func _tick_state(intent: FighterIntent) -> void:
	match state:
		State.IDLE:
			_act_from_neutral(intent)
		State.ATTACK:
			_tick_attack(intent)
		State.PARRY:
			if state_tick >= tuning.ticks(tuning.parry_window_ms):
				report(&"parry_whiffed")
				_enter(State.RECOVERY, tuning.ticks(tuning.parry_whiff_ms))
		State.GUARD_BREAK:
			_tick_guard_break()
		State.GRABBED:
			_tick_grabbed()
		State.GRAB_HOLD:
			# The grabbed fighter decides the outcome; this is only a safety net.
			if state_tick >= state_duration:
				_enter(State.IDLE)
		State.DODGE:
			_tick_dodge()
		_:
			# Timed states: RECOVERY, BLOCKSTUN, HITSTUN, STAGGERED, KNOCKDOWN.
			if state_tick >= state_duration:
				_enter(State.IDLE)


func _act_from_neutral(intent: FighterIntent) -> void:
	match _take_buffered():
		Action.LIGHT:
			_start_attack(false)
		Action.HEAVY:
			_start_attack(true)
		Action.PARRY:
			_enter(State.PARRY)
			report(&"parry_started")
		Action.GUARD_BREAK:
			_start_guard_break()
		Action.DODGE:
			_start_dodge(intent.move)


func _start_attack(heavy: bool) -> void:
	var token := ("H@" if heavy else "L@") + Combat.dir_name(guard_dir)
	var pick := MoveLibrary.pick(_push_chain(token, chain_timer > 0), &"heavy" if heavy else &"light")
	move = pick.move
	move_combo = pick.combo
	move_dir = guard_dir
	move_windup = move.windup_ticks(profile.attack_speed_mult)
	move_impacted = false
	_spend_stamina(move.stamina_cost)
	_enter(State.ATTACK)
	report(&"attack_started", {"move": move, "dir": move_dir})


func _tick_attack(intent: FighterIntent) -> void:
	if not move_impacted:
		var in_feint_window := state_tick <= Combat.ms_to_ticks(move.feint_window_ms)
		if intent.feint and move.can_feint() and in_feint_window:
			_feint()
		elif state_tick >= move_windup:
			_impact()
		return

	# Recovery: the next attack of a combo may cancel it.
	if chain_timer > 0 and (_buffered == Action.LIGHT or _buffered == Action.HEAVY):
		_start_attack(_take_buffered() == Action.HEAVY)
	elif state_tick - move_windup >= move.recovery_ticks():
		_enter(State.IDLE)


func _impact() -> void:
	move_impacted = true
	move_outcome = HitResolver.resolve_strike(self, opponent, move, move_dir)
	if state != State.ATTACK:
		return  # Parried: we are staggered now.
	var landed := move_outcome == Combat.Outcome.HIT or move_outcome == Combat.Outcome.BLOCKED
	if landed and (move_combo == null or not move_combo.ends_chain):
		chain_timer = tuning.ticks(tuning.chain_window_ms)
	else:
		_break_chain()


func _feint() -> void:
	_spend_stamina(tuning.feint_stamina)
	_push_chain("FEINT", true)
	chain_timer = tuning.ticks(tuning.chain_window_ms)
	_enter(State.RECOVERY, tuning.ticks(tuning.feint_recovery_ms))
	report(&"feint", {"move": move})


func _start_guard_break() -> void:
	var pick := MoveLibrary.pick(_push_chain("GB", chain_timer > 0), &"guard_break")
	move = pick.move
	move_combo = pick.combo
	move_windup = move.windup_ticks(profile.attack_speed_mult)
	move_impacted = false
	_spend_stamina(move.stamina_cost)
	_enter(State.GUARD_BREAK)
	report(&"guard_break_started", {"move": move})


func _tick_guard_break() -> void:
	if state_tick < move_windup:
		return
	move_impacted = true
	if HitResolver.resolve_guard_break(self, opponent, move):
		opponent.get_grabbed()
		_enter(State.GRAB_HOLD, tuning.ticks(tuning.guard_break_counter_ms) + 2)
		report(&"guard_break_landed", {"defender": opponent, "combo": move_combo})
	else:
		_break_chain()
		_enter(State.RECOVERY, tuning.ticks(tuning.guard_break_whiff_ms))
		report(&"guard_break_whiffed")


func _tick_grabbed() -> void:
	var grabber := opponent
	if _buffered == Action.GUARD_BREAK and not is_exhausted():
		_take_buffered()
		knockback = grabber.direction_to_opponent() * 4.0
		_enter(State.RECOVERY, tuning.ticks(200))
		grabber._on_grab_countered()
		report(&"guard_break_countered", {"attacker": grabber})
	elif state_tick >= state_duration:
		# Too slow: thrown to the ground. v = sqrt(2 * friction * distance).
		var throw_speed := sqrt(2.0 * tuning.knockback_friction * tuning.throw_distance)
		knockback = grabber.direction_to_opponent() * throw_speed
		_enter(State.KNOCKDOWN, tuning.ticks(tuning.knockdown_ms))
		grabber._on_throw_landed(self)


func _on_grab_countered() -> void:
	knockback = -direction_to_opponent() * 4.0
	_break_chain()
	_enter(State.RECOVERY, tuning.ticks(300))


func _on_throw_landed(victim: Fighter) -> void:
	# The throw keeps the combo chain alive for a Throw Punish heavy.
	_push_chain("THROW", true)
	chain_timer = tuning.ticks(tuning.knockdown_ms)
	_enter(State.IDLE)
	report(&"thrown", {"defender": victim})


func _start_dodge(input: Vector2) -> void:
	var forward := direction_to_opponent()
	var right := forward.cross(Vector3.UP)
	var direction := -forward  # No direction held: dodge back.
	if input.length() > 0.3:
		direction = (forward * input.y + right * input.x).normalized()
	dodge_forward = input.y > 0.5 and input.y > absf(input.x)
	var duration := tuning.ticks(tuning.dodge_duration_ms)
	if dodge_forward:
		_push_chain("DODGE_F", false)
		chain_timer = tuning.ticks(tuning.chain_window_ms)
	_spend_stamina(tuning.dodge_stamina)
	_enter(State.DODGE, duration)
	dodge_velocity = direction * tuning.dodge_distance / (duration * Combat.TICK_SECONDS)
	report(&"dodge", {"forward": dodge_forward})


func _tick_dodge() -> void:
	# A light attack out of a forward dodge becomes the Lunge Slash.
	if dodge_forward and state_tick >= 3 and _buffered == Action.LIGHT:
		_take_buffered()
		_start_attack(false)
	elif state_tick >= state_duration:
		_enter(State.IDLE)


func _enter(new_state: State, duration: int = 0) -> void:
	if state == State.DODGE:
		dodge_velocity = Vector3.ZERO
	state = new_state
	state_tick = 0
	state_duration = duration


# --- Guard, input buffer, combos, stamina -----------------------------------

func _update_guard(intent: FighterIntent) -> void:
	var can_guard := state == State.IDLE or state == State.BLOCKSTUN
	guard_up = intent.guard_held and can_guard
	var can_turn_guard := state != State.ATTACK and state != State.GUARD_BREAK
	if intent.guard_dir != -1 and can_turn_guard:
		guard_dir = intent.guard_dir as Combat.Dir


func _buffer_action(intent: FighterIntent) -> void:
	var action := Action.NONE
	if intent.parry:
		action = Action.PARRY
	elif intent.heavy:
		action = Action.HEAVY
	elif intent.light:
		action = Action.LIGHT
	elif intent.guard_break:
		action = Action.GUARD_BREAK
	elif intent.dodge:
		action = Action.DODGE

	if action != Action.NONE:
		_buffered = action
		_buffer_timer = tuning.ticks(tuning.input_buffer_ms)
	elif _buffer_timer > 0:
		_buffer_timer -= 1
		if _buffer_timer == 0:
			_buffered = Action.NONE


func _take_buffered() -> Action:
	var action := _buffered
	_buffered = Action.NONE
	_buffer_timer = 0
	return action


## Adds an action to the combo chain (starting a new chain unless
## [param extend] is true) and returns the chain.
func _push_chain(token: String, extend: bool) -> PackedStringArray:
	if not extend:
		chain.clear()
	chain.append(token)
	return chain


func _break_chain() -> void:
	chain.clear()
	chain_timer = 0


func _tick_chain() -> void:
	if chain_timer <= 0:
		return
	# The window only runs while the fighter is free to continue the chain.
	var waiting := state == State.IDLE or state == State.RECOVERY \
			or (state == State.ATTACK and move_impacted)
	if waiting:
		chain_timer -= 1
		if chain_timer == 0:
			chain.clear()


func _spend_stamina(amount: float) -> void:
	if amount <= 0.0:
		return
	stamina -= amount
	regen_delay = tuning.ticks(tuning.stamina_regen_delay_ms)
	if stamina <= 0.0:
		stamina = 0.0
		if exhausted_timer == 0:
			exhausted_timer = tuning.ticks(tuning.exhausted_ms)
			report(&"exhausted")


func _tick_stamina() -> void:
	if exhausted_timer > 0:
		exhausted_timer -= 1
	if regen_delay > 0:
		regen_delay -= 1
		return
	stamina = minf(tuning.max_stamina, stamina + tuning.stamina_regen_per_second * Combat.TICK_SECONDS)


# --- Movement ----------------------------------------------------------------

func _move_body(walk_input: Vector2, delta: float) -> void:
	var forward := direction_to_opponent()
	var right := forward.cross(Vector3.UP)
	var speed := profile.walk_speed
	if guard_up:
		speed *= tuning.guard_walk_mult
	if is_exhausted():
		speed *= tuning.exhausted_walk_mult
	var walk := (forward * walk_input.y + right * walk_input.x).limit_length(1.0) * speed

	var lunge := Vector3.ZERO
	var lunging := is_in_windup() and move.lunge_distance > 0.0
	if lunging and distance_to_opponent() > LUNGE_STOP_DISTANCE:
		lunge = forward * move.lunge_distance / (move_windup * Combat.TICK_SECONDS)

	var planar := walk + knockback + dodge_velocity + lunge
	velocity.x = planar.x
	velocity.z = planar.z
	velocity.y = 0.0
	move_and_slide()
	knockback = knockback.move_toward(Vector3.ZERO, tuning.knockback_friction * delta)


func _face_opponent() -> void:
	if state == State.KNOCKDOWN or state == State.DEAD:
		return
	var to := direction_to_opponent()
	# Set the basis directly rather than through rotation (Euler angles):
	# it depends only on this tick's positions, so a replayed tick (online
	# rollback) turns the fighter by exactly the same amount.
	basis = Basis(Vector3.UP, atan2(-to.x, -to.z))
