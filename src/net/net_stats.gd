class_name NetStats
extends RefCounted
## Measures the connection to the other player: ping, jitter and packet loss
## in both directions. Shown by [NetStatsPanel].
##
## [br]- Ping: the time a small "ping" message takes to come back.
## [br]- Jitter: how much the ping changes from one message to the next.
##   High jitter feels like lag even when the average ping is low.
## [br]- Packet loss: every unreliable packet carries a sequence number, so
##   gaps show the packets that never arrived. Each side reports its own
##   number back, so loss is known in both directions.

enum Quality { NONE, POOR, FAIR, GOOD, EXCELLENT }

const QUALITY_NAMES := {
	Quality.NONE: "No connection",
	Quality.POOR: "Poor",
	Quality.FAIR: "Fair",
	Quality.GOOD: "Good",
	Quality.EXCELLENT: "Excellent",
}
## Loss is measured over this many recent intervals of [constant INTERVAL_MSEC].
const LOSS_INTERVALS := 6
const INTERVAL_MSEC := 500
## Ping samples kept for the graph (one per [constant INTERVAL_MSEC]).
const HISTORY_SIZE := 60
## Without a packet for this long, the connection counts as stalled.
const STALL_MSEC := 1000

## Smoothed round-trip time in milliseconds (-1 until measured).
var rtt_ms := -1.0
## Average change between two ping samples, in milliseconds.
var jitter_ms := 0.0
## Share of the other player's packets that did not arrive (0 to 1).
var loss_in := 0.0
## Share of this computer's packets that the other player did not get, as
## they report it (0 to 1).
var loss_out := 0.0
var packets_in_per_second := 0.0
var packets_out_per_second := 0.0
## Recent ping samples for the graph, oldest first.
var rtt_history: Array[float] = []
## Recent packet loss (in) samples for the graph, oldest first.
var loss_history: Array[float] = []

var _last_packet_msec := 0
var _highest_seq := -1
var _interval_start_seq := -1
var _interval_received := 0
var _interval_sent := 0
var _interval_start_msec := 0
var _windows: Array = []  # [[expected, received], ...]


func reset() -> void:
	rtt_ms = -1.0
	jitter_ms = 0.0
	loss_in = 0.0
	loss_out = 0.0
	packets_in_per_second = 0.0
	packets_out_per_second = 0.0
	rtt_history.clear()
	loss_history.clear()
	_last_packet_msec = 0
	_highest_seq = -1
	_interval_start_seq = -1
	_interval_received = 0
	_interval_sent = 0
	_interval_start_msec = Time.get_ticks_msec()
	_windows.clear()


## Call for every unreliable packet received, with its sequence number.
func packet_received(seq: int) -> void:
	_last_packet_msec = Time.get_ticks_msec()
	_interval_received += 1
	if _interval_start_seq < 0:
		_interval_start_seq = seq - 1
	_highest_seq = maxi(_highest_seq, seq)


func packet_sent() -> void:
	_interval_sent += 1


## Call with each measured round trip.
func rtt_sample(ms: float) -> void:
	if rtt_ms < 0.0:
		rtt_ms = ms
		return
	jitter_ms = lerpf(jitter_ms, absf(ms - rtt_ms), 0.2)
	rtt_ms = lerpf(rtt_ms, ms, 0.2)


## Call every frame; closes a measuring interval every [constant INTERVAL_MSEC].
func update() -> void:
	var now := Time.get_ticks_msec()
	var elapsed := now - _interval_start_msec
	if elapsed < INTERVAL_MSEC:
		return
	var seconds := elapsed / 1000.0
	packets_in_per_second = _interval_received / seconds
	packets_out_per_second = _interval_sent / seconds
	if _interval_start_seq >= 0:
		var expected := _highest_seq - _interval_start_seq
		if expected > 0:
			_windows.append([expected, mini(_interval_received, expected)])
			if _windows.size() > LOSS_INTERVALS:
				_windows.pop_front()
		_interval_start_seq = _highest_seq
	var expected_total := 0
	var received_total := 0
	for window: Array in _windows:
		expected_total += window[0]
		received_total += window[1]
	if expected_total > 0:
		loss_in = 1.0 - float(received_total) / expected_total
	_interval_received = 0
	_interval_sent = 0
	_interval_start_msec = now
	_push(rtt_history, maxf(rtt_ms, 0.0))
	_push(loss_history, loss_in)


func is_stalled() -> bool:
	return _last_packet_msec == 0 or Time.get_ticks_msec() - _last_packet_msec > STALL_MSEC


## Overall connection strength from ping, jitter and loss.
func quality() -> Quality:
	if rtt_ms < 0.0 or is_stalled():
		return Quality.NONE
	var loss := maxf(loss_in, loss_out)
	var lag := rtt_ms + jitter_ms * 2.0
	if lag < 70.0 and loss < 0.01:
		return Quality.EXCELLENT
	if lag < 130.0 and loss < 0.03:
		return Quality.GOOD
	if lag < 220.0 and loss < 0.08:
		return Quality.FAIR
	return Quality.POOR


func quality_name() -> String:
	return QUALITY_NAMES[quality()]


static func _push(history: Array[float], value: float) -> void:
	history.append(value)
	if history.size() > HISTORY_SIZE:
		history.pop_front()
