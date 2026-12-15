class_name RollbackSession
extends RefCounted
## Rollback netcode for two players, in the style of GGPO.
##
## Both computers run the same simulation. Each one sends its player's input
## for every tick to the other. When the other player's input for a tick has
## not arrived yet, the session guesses it (they keep doing what they did) and
## carries on, so nobody waits for the network. When the real input arrives
## and differs from the guess, the session rewinds to that tick and replays
## the ticks since then with the right inputs. At normal ping this takes a
## few ticks and is hard to notice.
##
## This class only does the bookkeeping. It does not know about sockets (see
## [OnlineDriver] and the Online autoload) or about the game: the game is
## reached through three callables given to [method _init].
## [br]- save_state() -> Variant: the whole simulation state as plain values.
## [br]- load_state(state: Variant): puts a saved state back.
## [br]- simulate(codes: Array, fresh: bool): runs one tick with one input code
##   ([InputCodec]) per player. [param fresh] is false while replaying.
##
## To catch the two simulations drifting apart, the host sends a checksum of
## the state every [constant CHECKSUM_INTERVAL] ticks. If the other computer's
## state differs, it asks for the host's state and continues from it.

## Ticks between pressing a button and the press taking effect. Inputs are
## sent ahead of time, so at normal ping the other computer rarely has to
## guess. Two ticks is 33 ms, hard to feel.
const INPUT_DELAY := 2
## How many ticks the simulation may run past the last input received from
## the other player. Past this, the game waits for the network.
const MAX_PREDICTION := 10
## Ticks between state checksums.
const CHECKSUM_INTERVAL := 30
## Ticks of inputs and saved states kept for rewinding and resyncing.
const HISTORY_TICKS := 300
## Inputs sent per packet at most (the oldest the other side still needs).
const MAX_INPUTS_PER_PACKET := 40
## How many ticks ahead of the other player this computer may get before it
## waits a frame to let them catch up.
const AHEAD_LIMIT := 1.5
## Frames between two waits, so slowing down stays smooth.
const FRAMES_BETWEEN_WAITS := 4

const TICK_MSEC := 1000.0 / 60.0

## Which player (0 or 1) this computer controls.
var local_index := 0
var is_host := true
## Round-trip time to the other computer, kept up to date by the caller.
var rtt_ms := 0.0
## Current time in milliseconds. Tests replace it with a fake clock.
var clock: Callable = Time.get_ticks_msec

## Ticks simulated so far. The next tick to simulate has this number.
var current_tick := 0
## Every input of the other player up to this tick has arrived.
var remote_confirmed := INPUT_DELAY - 1
## Estimate of how many ticks this computer is ahead of the other (negative
## means behind).
var ahead := 0.0
## Client only: set to a tick when this computer's state turned out different
## from the host's. The caller asks the host for its state at that tick and
## sets this back to -1.
var desync_tick := -1

# Statistics for the connection panel.
var rollbacks := 0
var rollback_ticks := 0
var largest_rollback := 0
var waits := 0
var resyncs := 0

var _save: Callable
var _load: Callable
var _simulate: Callable

var _local := {}  # tick -> this player's input code
var _remote := {}  # tick -> other player's input code (arrived)
var _used := {}  # tick -> other player's code the simulation used for it
var _snapshots := {}  # tick -> state before that tick was simulated
var _rollback_from := -1
var _acked_by_remote := INPUT_DELAY - 1
var _remote_tick := 0
var _remote_tick_msec := 0
var _frames_since_wait := 0

var _next_checksum_tick := CHECKSUM_INTERVAL
var _my_checksums := {}  # tick -> int
var _host_checksums := {}  # tick -> int (client only)
var _outgoing_checksums: Array = []  # [[tick, checksum], ...] (host only)
var _resync_requested_tick := -1


func _init(save_state: Callable, load_state: Callable, simulate: Callable) -> void:
	_save = save_state
	_load = load_state
	_simulate = simulate
	for tick in INPUT_DELAY:
		_local[tick] = InputCodec.NEUTRAL
		_remote[tick] = InputCodec.NEUTRAL


## False when the other player's inputs are too far behind; the game should
## skip this frame and try again on the next.
func can_advance() -> bool:
	return current_tick - remote_confirmed <= MAX_PREDICTION


## True when this computer is ahead of the other one and should skip a
## frame so they can catch up. Call once per frame.
func should_wait() -> bool:
	_update_ahead()
	_frames_since_wait += 1
	if ahead > AHEAD_LIMIT and _frames_since_wait > FRAMES_BETWEEN_WAITS:
		_frames_since_wait = 0
		waits += 1
		return true
	return false


## Simulates one more tick. [param local_code] is this player's input now; it
## takes effect [constant INPUT_DELAY] ticks later.
func advance(local_code: int) -> void:
	_rewind_if_needed()
	_local[current_tick + INPUT_DELAY] = local_code
	_snapshots[current_tick] = _save.call()
	_run_tick(current_tick, true)
	current_tick += 1
	_update_checksums()
	if current_tick % 60 == 0:
		_forget_old_ticks()


## Ticks currently guessed for the other player.
func predicted_ticks() -> int:
	return maxi(0, current_tick - 1 - remote_confirmed)


# --- Inputs over the network ---------------------------------------------------

## The input packet to send to the other computer this frame:
## [code][current tick, last tick received from them, first tick, codes][/code].
## It repeats every input they have not confirmed, so a lost packet is
## covered by the next one.
func build_input_packet() -> Array:
	var first := _acked_by_remote + 1
	var last := mini(current_tick - 1 + INPUT_DELAY, first + MAX_INPUTS_PER_PACKET - 1)
	var codes := PackedInt32Array()
	for tick in range(first, last + 1):
		codes.append(_local[tick])
	return [current_tick, remote_confirmed, first, codes]


## Takes an input packet from the other computer (see [method build_input_packet]).
func receive_input_packet(packet: Array) -> void:
	if packet.size() != 4:
		return
	if not packet[3] is PackedInt32Array:
		return
	var their_tick: int = packet[0]
	var their_ack: int = packet[1]
	var first: int = packet[2]
	var codes: PackedInt32Array = packet[3]
	if their_tick >= _remote_tick:
		_remote_tick = their_tick
		_remote_tick_msec = clock.call()
	_acked_by_remote = maxi(_acked_by_remote, their_ack)
	for i in codes.size():
		var tick := first + i
		if tick <= remote_confirmed:
			continue
		if tick != remote_confirmed + 1:
			break  # A gap; the next packet repeats these ticks.
		_remote[tick] = codes[i]
		remote_confirmed = tick
		if _used.has(tick) and _used[tick] != codes[i]:
			_rollback_from = tick if _rollback_from < 0 else mini(_rollback_from, tick)


# --- Checksums and resync ------------------------------------------------------

## Host only: checksums to send, as [code][[tick, checksum], ...][/code].
func take_outgoing_checksums() -> Array:
	var out := _outgoing_checksums
	_outgoing_checksums = []
	return out


## Client only: a checksum of the host's state before [param tick].
func receive_checksum(tick: int, checksum: int) -> void:
	_host_checksums[tick] = checksum
	_compare_checksum(tick)


## Host only: the saved state before [param tick], or null if it is too old.
func state_at(tick: int) -> Variant:
	return _snapshots.get(tick)


## Client only: the host's state before [param tick]. The simulation
## continues from it at the next [method advance].
func receive_state(tick: int, state: Variant) -> void:
	if tick >= current_tick or not _snapshots.has(tick):
		_resync_requested_tick = -1
		return
	_snapshots[tick] = state
	_rollback_from = tick if _rollback_from < 0 else mini(_rollback_from, tick)
	resyncs += 1
	_resync_requested_tick = -1
	# Checksums after this tick were made from the wrong state.
	for old_tick: int in _my_checksums.keys():
		if old_tick > tick:
			_my_checksums.erase(old_tick)
	_next_checksum_tick = tick + CHECKSUM_INTERVAL


static func checksum_of(state: Variant) -> int:
	return hash(var_to_bytes(state))


# --- Internals -----------------------------------------------------------------

func _run_tick(tick: int, fresh: bool) -> void:
	var remote_code: int = _remote.get(tick, _guess(tick))
	_used[tick] = remote_code
	var codes := [0, 0]
	codes[local_index] = _local[tick]
	codes[1 - local_index] = remote_code
	_simulate.call(codes, fresh)


func _guess(_tick: int) -> int:
	return InputCodec.predict(_remote[remote_confirmed])


func _rewind_if_needed() -> void:
	if _rollback_from < 0:
		return
	var from := _rollback_from
	_rollback_from = -1
	if from >= current_tick or not _snapshots.has(from):
		return
	_load.call(_snapshots[from])
	for tick in range(from, current_tick):
		if tick > from:
			_snapshots[tick] = _save.call()
		_run_tick(tick, false)
	var replayed := current_tick - from
	rollbacks += 1
	rollback_ticks += replayed
	largest_rollback = maxi(largest_rollback, replayed)


## Checksums the states whose inputs are all known on both sides.
func _update_checksums() -> void:
	var newest := mini(current_tick - 1, remote_confirmed + 1)
	while _next_checksum_tick <= newest:
		var tick := _next_checksum_tick
		_next_checksum_tick += CHECKSUM_INTERVAL
		if not _snapshots.has(tick):
			continue
		var checksum := checksum_of(_snapshots[tick])
		_my_checksums[tick] = checksum
		if is_host:
			_outgoing_checksums.append([tick, checksum])
		else:
			_compare_checksum(tick)


func _compare_checksum(tick: int) -> void:
	if is_host or _resync_requested_tick >= 0:
		return
	if not _my_checksums.has(tick) or not _host_checksums.has(tick):
		return
	if _my_checksums[tick] != _host_checksums[tick]:
		_resync_requested_tick = tick
		desync_tick = tick


## Updates [member ahead] from the other player's last reported tick.
func _update_ahead() -> void:
	if _remote_tick_msec == 0:
		return
	var since_ms: float = clock.call() - _remote_tick_msec
	var remote_now := _remote_tick + (rtt_ms * 0.5 + since_ms) / TICK_MSEC
	ahead = lerpf(ahead, current_tick - remote_now, 0.1)


func _forget_old_ticks() -> void:
	var oldest := current_tick - HISTORY_TICKS
	for table: Dictionary in [_remote, _used, _snapshots, _my_checksums, _host_checksums]:
		for tick: int in table.keys():
			if tick < oldest and tick != remote_confirmed:
				table.erase(tick)
	# Inputs the other side has not confirmed are still needed for sending.
	for tick: int in _local.keys():
		if tick < oldest and tick <= _acked_by_remote:
			_local.erase(tick)
