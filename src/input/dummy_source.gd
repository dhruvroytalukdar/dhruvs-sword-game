class_name DummySource
extends InputSource
## A simple opponent for the training arena. Cycle its behaviour with
## [method next_mode].

enum Mode { STAND, BLOCK, ATTACK, SPAR }

const MODE_NAMES := {
	Mode.STAND: "Standing still: free hits, try your combos",
	Mode.BLOCK: "Always blocks: break its guard or feint it",
	Mode.ATTACK: "Attacks you: practise blocking and parrying",
	Mode.SPAR: "Sparring: a bit of everything",
}

## Ticks the dummy waits before reacting to an attack it can see coming.
const REACTION_TICKS := 10

var mode: Mode = Mode.BLOCK
var dummy: Fighter

var _tick := 0
var _next_action_tick := 90
var _windup_seen_tick := -1
var _will_block := true
var _rng := RandomNumberGenerator.new()


func _init(fighter: Fighter) -> void:
	dummy = fighter
	_rng.seed = 7


func next_mode() -> void:
	mode = ((mode + 1) % Mode.size()) as Mode
	_tick = 0
	_next_action_tick = 90


func mode_name() -> String:
	return MODE_NAMES[mode]


func _read(intent: FighterIntent) -> void:
	_tick += 1
	var player := dummy.opponent
	if player == null:
		return
	match mode:
		Mode.STAND:
			intent.guard_held = false
		Mode.BLOCK:
			intent.guard_held = true
			intent.guard_dir = _block_side(player)
		Mode.ATTACK:
			intent.guard_held = false
			_attack_on_schedule(intent, 120, 0.0)
		Mode.SPAR:
			intent.guard_held = true
			intent.guard_dir = _block_side(player)
			if dummy.distance_to_opponent() > 2.6:
				intent.move = Vector2(0, 1)
			_attack_on_schedule(intent, _rng.randi_range(80, 160), 0.2)


## Matches the player's incoming attack after a human-like delay. While
## sparring it only tries to block some of the time.
func _block_side(player: Fighter) -> int:
	if not player.is_in_windup():
		_windup_seen_tick = -1
		return -1
	if _windup_seen_tick == -1:
		_windup_seen_tick = _tick
		_will_block = mode == Mode.BLOCK or _rng.randf() < 0.6
	if not _will_block or _tick - _windup_seen_tick < REACTION_TICKS:
		return -1
	return Combat.mirror(player.move_dir)


## Picks a stance, shows it briefly, then attacks.
func _attack_on_schedule(intent: FighterIntent, interval: int, guard_break_chance: float) -> void:
	var until_action := _next_action_tick - _tick
	if until_action == 12:
		intent.guard_dir = _rng.randi_range(0, 2)
	elif until_action <= 0:
		if _rng.randf() < guard_break_chance:
			intent.guard_break = true
		elif _rng.randf() < 0.5:
			intent.light = true
		else:
			intent.heavy = true
		_next_action_tick = _tick + interval
