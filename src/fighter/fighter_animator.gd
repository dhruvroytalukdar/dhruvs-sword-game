class_name FighterAnimator
extends RefCounted
## Poses a [FighterModel] from its [Fighter]'s combat state.
##
## Three layers are mixed, bottom to top:
## [br]1. Movement: idle, or jogging in the direction the fighter moves.
## [br]2. Guard: arms holding the sword on the guarded side (upper body only).
## [br]3. Action: attacks, parries, hits, dodges, falls (whole body).
##
## Clips for timed actions are not played at their own speed: their time is
## computed from the simulation (windup progress, stun progress...), so a
## sword passes through the target exactly on the tick the hit is resolved.
## A clip played backwards turns a swing from one side into a swing from the
## other. Clip names are from [constant FighterModel.ANIMATIONS] (Quaternius'
## Universal Animation Library, plus retargeted KayKit dodges and strafes).

const IDLE := &"Sword_Idle"
## Played forwards to move forwards and backwards to back away.
const JOG := &"Jog_Fwd"
const STRAFE_LEFT := &"Running_Strafe_Left"
const STRAFE_RIGHT := &"Running_Strafe_Right"
const KNOCKDOWN_FALL := &"Hit_Knockback"
const KNOCKDOWN_GET_UP := &"LayToIdle"
const DEATH := &"Death01"
const HIT_LIGHT := &"Hit_Head"
const HIT_HEAVY := &"Hit_Chest"
const STAGGER := &"Idle_Shield_Break"

## Part of a windup (0..1) after which the blade snaps through to the target.
const SNAP_START := 0.72

## Metres covered by one cycle of the jog clip.
const STRIDE_LENGTH := 2.6

## Guard poses: [clip, time] holding the sword on each side.
const GUARD_POSES := {
	Combat.Dir.LEFT: [&"Sword_Block", 0.35],
	Combat.Dir.TOP: [&"Sword_Regular_A", 0.4],
	Combat.Dir.RIGHT: [&"Sword_Attack", 0.23],
}

# Seconds to blend between poses.
const FADE_ACTION_IN := 0.07
const FADE_ACTION_OUT := 0.16
const FADE_GUARD := 0.1


## How one strike is drawn, as times in a clip: at rest, with the blade
## drawn back, passing through the target, and back at rest. When [member
## start] is later than [member finish] the clip plays backwards.
class Swing:
	var clip: StringName
	var start: float
	var drawn: float
	var contact: float
	var finish: float

	func _init(clip_name: StringName, start_time: float, drawn_time: float, contact_time: float, finish_time: float) -> void:
		clip = clip_name
		start = start_time
		drawn = drawn_time
		contact = contact_time
		finish = finish_time

	## Clip time during the windup: draw back for most of it, then snap
	## through so the blade arrives at [member contact] at the end.
	func windup_time(progress: float) -> float:
		if progress < SNAP_START:
			return lerpf(start, drawn, ease(progress / SNAP_START, 0.5))
		return snap_time((progress - SNAP_START) / (1.0 - SNAP_START))

	## Clip time while swinging from drawn back to the target.
	func snap_time(progress: float) -> float:
		return lerpf(drawn, contact, ease(progress, 1.8))

	## Clip time while returning to rest after the strike.
	func recovery_time(progress: float) -> float:
		return lerpf(contact, finish, ease(progress, 0.6))


# Times below were measured from where the sword tip is in each clip: drawn is
# when it is furthest back on the attacking side, contact when it crosses the
# middle in front of the body.
static var _light_swings := {
	# Cuts down from high on the left (the rising cut, backwards).
	Combat.Dir.LEFT: Swing.new(&"Sword_Regular_A", 0.43, 0.285, 0.247, 0.0),
	# A quick chop from over the head.
	Combat.Dir.TOP: Swing.new(&"Melee_Hook", 0.0, 0.215, 0.25, 0.42),
	# Rises from low on the right.
	Combat.Dir.RIGHT: Swing.new(&"Sword_Regular_A", 0.0, 0.2, 0.247, 0.43),
}
static var _heavy_swings := {
	# A crouching sweep from the left.
	Combat.Dir.LEFT: Swing.new(&"Sword_Regular_B", 0.0, 0.215, 0.253, 0.34),
	# Raised over the head, then cut down across the body.
	Combat.Dir.TOP: Swing.new(&"Sword_Attack", 0.0, 0.31, 0.42, 0.8),
	# The same sweep from the right (backwards).
	Combat.Dir.RIGHT: Swing.new(&"Sword_Regular_B", 0.53, 0.3, 0.253, 0.21),
}
static var _thrust := Swing.new(&"Sword_Dash_RM", 0.15, 0.235, 0.3, 0.32)
## Guard break: a shove with the free arm.
static var _shove := Swing.new(&"Shield_OneShot", 0.0, 0.1, 0.22, 0.83)


## One layer's clip, with a fade from the clip it replaced.
class Layer:
	var clip := &""
	var time := 0.0
	var weight := 0.0
	var old_clip := &""
	var old_time := 0.0
	var old_weight := 0.0

	## Switches to [param new_clip], fading the current clip out.
	func change_to(new_clip: StringName) -> void:
		if weight > 0.01 and clip != &"":
			old_clip = clip
			old_time = time
			old_weight = weight
		clip = new_clip
		weight = 0.0

	## Moves the weight towards [param target]. The replaced clip stays fully
	## underneath until then, so a change is a clean cross-fade.
	func fade(target: float, delta: float, seconds: float) -> void:
		var step := delta / seconds if seconds > 0.0 else 1.0
		weight = move_toward(weight, target, step)
		if is_equal_approx(weight, target):
			old_weight = move_toward(old_weight, 0.0, step)

	func mix_into(sampler: PoseSampler, mask := PackedFloat32Array()) -> void:
		if old_weight > 0.0 and old_clip != &"":
			sampler.mix(old_clip, old_time, old_weight, mask)
		if clip != &"":
			sampler.mix(clip, time, weight, mask)


var fighter: Fighter

var _sampler: PoseSampler
var _upper_body := PackedFloat32Array()
var _legs := PackedFloat32Array()
var _guard := Layer.new()
var _action := Layer.new()
var _action_key := ""
var _guard_dir := -1
var _idle_time := 0.0
var _walk_phase := 0.0
var _walk_weight := 0.0

var _last_state := -1
var _last_entered_at := -1
## The state before the current one, to tell what a recovery follows.
var _previous_state := -1
var _dodge_clip := &"Dodge_Backward"


func _init(target: Fighter, model: FighterModel) -> void:
	fighter = target
	_sampler = PoseSampler.new(model.skeleton, FighterModel.ANIMATIONS, model.skeleton_path)
	_upper_body = _sampler.make_mask({"spine_03": 1.0, "spine_02": 0.75, "spine_01": 0.5})
	_legs = _sampler.make_mask({"thigh_l": 1.0, "thigh_r": 1.0})


## Poses the model for the fighter's current state. [param delta] is the
## time the simulation advanced (zero during hit stop, which freezes poses).
func update(delta: float) -> void:
	_track_state()
	_update_movement(delta)
	_update_guard(delta)
	_update_action(delta)

	_sampler.begin()
	_mix_movement()
	_guard.mix_into(_sampler, _upper_body)
	_action.mix_into(_sampler)
	_sampler.apply()


## The whole-body clip being shown ("" when none), for tests and debugging.
func action_clip() -> StringName:
	return _action.clip if _action.weight > 0.0 else &""


## Time in [method action_clip], in seconds.
func action_time() -> float:
	return _action.time


## The swing that draws [param move] thrown from [param stance].
static func swing_for(move: MoveData, stance: Combat.Dir) -> Swing:
	if move.thrust:
		return _thrust
	return _heavy_swings[stance] if move.is_heavy else _light_swings[stance]


# --- Layer 1: movement -------------------------------------------------------

func _update_movement(delta: float) -> void:
	_idle_time += delta
	var speed := _local_velocity().length()
	var moving := fighter.state == Fighter.State.IDLE and speed > 0.2
	_walk_weight = move_toward(_walk_weight, 1.0 if moving else 0.0, delta / 0.15)
	var walk_speed := maxf(fighter.profile.walk_speed, 0.1)
	var stride_speed := clampf(speed, walk_speed * 0.4, walk_speed * 1.3)
	_walk_phase = fposmod(_walk_phase + delta * stride_speed / STRIDE_LENGTH, 1.0)


func _mix_movement() -> void:
	_sampler.mix(IDLE, fposmod(_idle_time, _sampler.clip_length(IDLE)), 1.0)
	if _walk_weight <= 0.0:
		return
	var local := _local_velocity()
	var forward := -local.z
	var right := local.x
	var total := absf(forward) + absf(right)
	if total < 0.001:
		return
	# Backing away is the jog played backwards.
	var jog_phase := _walk_phase if forward >= 0.0 else 1.0 - _walk_phase
	_sampler.mix(JOG, jog_phase * _sampler.clip_length(JOG), _walk_weight)
	# Side steps move the legs only; the arms keep the jog's swing (or the guard).
	var sideways := STRAFE_RIGHT if right >= 0.0 else STRAFE_LEFT
	var side_share := absf(right) / total
	_sampler.mix(sideways, _walk_phase * _sampler.clip_length(sideways), _walk_weight * side_share, _legs)


## Velocity in the fighter's own frame (-Z is towards the opponent).
func _local_velocity() -> Vector3:
	var planar := Vector3(fighter.velocity.x, 0.0, fighter.velocity.z)
	return fighter.global_basis.inverse() * planar


# --- Layer 2: guard ----------------------------------------------------------

func _update_guard(delta: float) -> void:
	if fighter.guard_dir != _guard_dir:
		_guard_dir = fighter.guard_dir
		var pose: Array = GUARD_POSES[_guard_dir]
		_guard.change_to(pose[0])
		_guard.time = pose[1]
	var guarding := fighter.guard_up or fighter.state == Fighter.State.BLOCKSTUN
	_guard.fade(1.0 if guarding else 0.0, delta, FADE_GUARD)


# --- Layer 3: actions --------------------------------------------------------

func _track_state() -> void:
	# The tick the current state began; it changes even when a state is
	# entered again (one attack chained into the next).
	var entered_at := fighter.ticks_run - fighter.state_tick
	if fighter.state != _last_state or entered_at != _last_entered_at:
		_previous_state = _last_state
		_on_state_entered()
	_last_state = fighter.state
	_last_entered_at = entered_at


func _on_state_entered() -> void:
	if fighter.state == Fighter.State.DODGE:
		_dodge_clip = _pick_dodge_clip()
	# Each new action blends in from the previous one, even the same clip.
	_action_key = ""


func _update_action(delta: float) -> void:
	var action := _current_action()
	if action.is_empty():
		_action.fade(0.0, delta, FADE_ACTION_OUT)
		return
	var clip: StringName = action[0]
	var key := "%d:%s" % [fighter.state, clip]
	if key != _action_key:
		_action_key = key
		_action.change_to(clip)
	_action.time = action[1]
	_action.fade(action[2], delta, FADE_ACTION_IN)


## The action clip for the current state: [clip, time, weight], or empty
## when the fighter is free (movement and guard show instead).
func _current_action() -> Array:
	var progress := fighter.timed_progress()
	match fighter.state:
		Fighter.State.ATTACK:
			var swing := swing_for(fighter.move, fighter.move_dir)
			if fighter.move_impacted:
				return [swing.clip, swing.recovery_time(fighter.recovery_progress()), 1.0]
			return [swing.clip, swing.windup_time(fighter.windup_progress()), 1.0]
		Fighter.State.PARRY:
			var swing := _parry_swing()
			var window := fighter.tuning.ticks(fighter.tuning.parry_window_ms)
			return [swing.clip, swing.snap_time(clampf(float(fighter.state_tick) / window, 0.0, 1.0)), 1.0]
		Fighter.State.GUARD_BREAK:
			return [_shove.clip, _shove.windup_time(fighter.windup_progress()), 1.0]
		Fighter.State.GRAB_HOLD:
			return [_shove.clip, _shove.contact, 1.0]
		Fighter.State.GRABBED:
			return [HIT_HEAVY, lerpf(0.05, 0.2, progress), 1.0]
		Fighter.State.RECOVERY:
			return _recovery_action(progress)
		Fighter.State.BLOCKSTUN:
			# A small flinch; the guard layer keeps the sword up.
			return [HIT_HEAVY, progress * _sampler.clip_length(HIT_HEAVY), 0.35]
		Fighter.State.HITSTUN:
			var clip := HIT_HEAVY if fighter.state_duration >= Combat.ms_to_ticks(450) else HIT_LIGHT
			return [clip, progress * _sampler.clip_length(clip), 1.0]
		Fighter.State.STAGGERED:
			# Guard knocked open: the sword flies up and is pulled back.
			return [STAGGER, progress * _sampler.clip_length(STAGGER), 1.0]
		Fighter.State.KNOCKDOWN:
			return _knockdown_action(progress)
		Fighter.State.DODGE:
			return [_dodge_clip, progress * _sampler.clip_length(_dodge_clip), 1.0]
		Fighter.State.DEAD:
			return [DEATH, fighter.state_tick * Combat.TICK_SECONDS, 1.0]
	return []


func _recovery_action(progress: float) -> Array:
	match _previous_state:
		Fighter.State.PARRY:
			var swing := _parry_swing()
			return [swing.clip, swing.recovery_time(progress), 1.0]
		Fighter.State.GUARD_BREAK:
			return [_shove.clip, _shove.recovery_time(progress), 1.0]
		Fighter.State.GRAB_HOLD, Fighter.State.GRABBED:
			return [HIT_LIGHT, progress * _sampler.clip_length(HIT_LIGHT), 1.0]
	# After a feint: just blend back to the guard.
	return []


## Thrown: knocked off the feet, lie for a moment, then get back up in time.
func _knockdown_action(progress: float) -> Array:
	const FALL_END := 0.3
	const GET_UP_START := 0.45
	var fall_length := _sampler.clip_length(KNOCKDOWN_FALL)
	if progress < FALL_END:
		return [KNOCKDOWN_FALL, fall_length * progress / FALL_END, 1.0]
	if progress < GET_UP_START:
		return [KNOCKDOWN_FALL, fall_length, 1.0]
	var rising := (progress - GET_UP_START) / (1.0 - GET_UP_START)
	return [KNOCKDOWN_GET_UP, _sampler.clip_length(KNOCKDOWN_GET_UP) * ease(rising, 0.8), 1.0]


## A parry is a quick strike into the incoming attack from the guarded side.
func _parry_swing() -> Swing:
	return _heavy_swings[fighter.guard_dir]


func _pick_dodge_clip() -> StringName:
	var local := fighter.global_basis.inverse() * fighter.dodge_velocity
	if absf(local.x) > absf(local.z):
		return &"Dodge_Right" if local.x > 0.0 else &"Dodge_Left"
	return &"Dodge_Backward" if local.z > 0.0 else &"Dodge_Forward"
