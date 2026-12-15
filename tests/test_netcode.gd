extends TestCase
## Online play: input packing, rewinding the simulation, and two rollback
## sessions playing each other over a fake laggy, lossy network.


func test_codec_round_trip() -> void:
	var intent := FighterIntent.new()
	intent.move = Vector2(-0.37, 1.0)
	intent.guard_held = true
	intent.guard_dir = Combat.Dir.RIGHT
	intent.heavy = true
	intent.dodge = true
	var back := InputCodec.decode(InputCodec.encode(intent))
	check(back.move.is_equal_approx(Vector2(-0.37, 1.0)), "movement survives (%s)" % back.move)
	check(back.guard_held and back.guard_dir == Combat.Dir.RIGHT, "guard survives")
	check(back.heavy and back.dodge, "presses survive")
	check(not (back.light or back.parry or back.guard_break or back.feint), "no extra presses")
	check_eq(InputCodec.decode(InputCodec.NEUTRAL).move, Vector2.ZERO, "neutral has no movement")
	check_eq(InputCodec.decode(InputCodec.NEUTRAL).guard_dir, -1, "neutral keeps the guard")
	# Encoding is stable: decoding and encoding again gives the same code.
	var code := InputCodec.encode(intent)
	check_eq(InputCodec.encode(InputCodec.decode(code)), code, "re-encoding")


func test_prediction_keeps_held_input_only() -> void:
	var intent := FighterIntent.new()
	intent.move = Vector2(0.5, 0.5)
	intent.guard_held = true
	intent.guard_dir = Combat.Dir.LEFT
	intent.light = true
	var guess := InputCodec.decode(InputCodec.predict(InputCodec.encode(intent)))
	check(guess.move.is_equal_approx(Vector2(0.5, 0.5)), "keeps moving")
	check(guess.guard_held, "keeps guarding")
	check_eq(guess.guard_dir, -1, "does not re-pick the guard")
	check(not guess.has_press(), "presses nothing new")


func test_fighter_rewind_replays_identically() -> void:
	place(2.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 40:
		step(1, _random_intent(rng), _random_intent(rng))
	var saved_a := a.save_state()
	var saved_b := b.save_state()
	var inputs: Array = []
	for i in 90:
		inputs.append([_random_intent(rng), _random_intent(rng)])
	for pair: Array in inputs:
		a.tick(pair[0], DT)
		b.tick(pair[1], DT)
	var first := RollbackSession.checksum_of([a.save_state(), b.save_state()])
	a.load_state(saved_a)
	b.load_state(saved_b)
	for pair: Array in inputs:
		a.tick(pair[0], DT)
		b.tick(pair[1], DT)
	var second := RollbackSession.checksum_of([a.save_state(), b.save_state()])
	check_eq(second, first, "replaying from a saved state gives the same result")


## Two full matches (host and client) play over a link that delays packets
## by 2 to 9 frames, reorders them and loses 15% of the input packets. Both
## must end up with exactly the state a match without any network gets from
## the same inputs.
func test_two_sessions_agree_over_bad_network() -> void:
	var result := _play_online(900, 0.15, -1)
	check(result.rollbacks > 20, "the bad network caused rollbacks (%d)" % result.rollbacks)
	check(result.compared >= 20, "checksums were compared (%d)" % result.compared)
	check_eq(result.mismatches, 0, "host and client checksums")
	check_eq(result.reference_mismatches, 0, "online result matches an offline replay")
	check_eq(result.resyncs, 0, "no repairs needed")
	check(result.host_ticks > 600, "the match kept going (%d ticks)" % result.host_ticks)


## When the client's simulation goes wrong once (as if its computer computed
## a different result), it notices from the host's checksum, takes the
## host's state and agrees again.
func test_client_repairs_a_desync() -> void:
	var result := _play_online(700, 0.05, 300)
	check_eq(result.resyncs, 1, "one repair")
	check(result.agree_after_repair >= 5, "checksums agree after the repair (%d)" % result.agree_after_repair)


# --- Helpers -------------------------------------------------------------------

## Plays [param frames] frames of an online match between two sessions. At
## tick [param glitch_tick] (if not -1) the client's simulation goes wrong.
func _play_online(frames: int, loss: float, glitch_tick: int) -> Dictionary:
	var previous_config: MatchConfig = Router.match_config
	Router.match_config = MatchConfig.local_duel()
	var host_match := _make_match()
	var client_match := _make_match()
	var reference := _make_match()
	Router.match_config = previous_config

	var now := [0.0]
	var clock := func() -> int: return int(now[0])
	var host := _make_session(host_match, 0, true, clock)
	var client := _make_session(client_match, 1, false, clock, glitch_tick)
	var sessions: Array[RollbackSession] = [host, client]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var players_rng: Array[RandomNumberGenerator] = [RandomNumberGenerator.new(), RandomNumberGenerator.new()]
	players_rng[0].seed = 101
	players_rng[1].seed = 202
	# What each player really pressed, by tick, for the offline replay.
	var pressed: Array = [{}, {}]
	for tick in RollbackSession.INPUT_DELAY:
		pressed[0][tick] = InputCodec.NEUTRAL
		pressed[1][tick] = InputCodec.NEUTRAL
	# Packets in flight to each side: [arrival frame, kind, data].
	var to_side: Array = [[], []]
	var host_checksums := {}
	var client_checksums := {}
	var compared := 0
	var mismatches := 0
	var agree_after_repair := 0

	for frame in frames:
		now[0] = frame * RollbackSession.TICK_MSEC
		for side in 2:
			var session := sessions[side]
			var arrived: Array = to_side[side].filter(func(p: Array) -> bool: return p[0] <= frame)
			to_side[side] = to_side[side].filter(func(p: Array) -> bool: return p[0] > frame)
			for packet: Array in arrived:
				match packet[1]:
					&"input":
						session.receive_input_packet(packet[2])
					&"checksum":
						session.receive_checksum(packet[2][0], packet[2][1])
					&"resync":
						var state: Variant = session.state_at(packet[2])
						if state != null:
							to_side[1].append([frame + 4, &"state", [packet[2], state]])
					&"state":
						session.receive_state(packet[2][0], packet[2][1])
			session.rtt_ms = 11.0 * RollbackSession.TICK_MSEC
			if not session.should_wait() and session.can_advance():
				var intent := _random_intent(players_rng[side])
				var code := InputCodec.encode(intent)
				pressed[side][session.current_tick + RollbackSession.INPUT_DELAY] = code
				session.advance(code)
			if rng.randf() >= loss:
				to_side[1 - side].append([frame + rng.randi_range(2, 9), &"input", session.build_input_packet()])
		for item: Array in host.take_outgoing_checksums():
			host_checksums[item[0]] = item[1]
			to_side[1].append([frame + 5, &"checksum", item])
		if client.desync_tick >= 0:
			to_side[0].append([frame + 5, &"resync", client.desync_tick])
			client.desync_tick = -1
		client_checksums.merge(client._my_checksums, true)

	for tick: int in client_checksums:
		if host_checksums.has(tick):
			compared += 1
			if host_checksums[tick] != client_checksums[tick]:
				mismatches += 1
			elif glitch_tick >= 0 and tick > glitch_tick + 120:
				agree_after_repair += 1

	# Offline replay with the real inputs, checked at every host checksum.
	var reference_mismatches := 0
	var last_tick: int = host_checksums.keys().max() if not host_checksums.is_empty() else 0
	for tick in last_tick:
		if host_checksums.has(tick) and RollbackSession.checksum_of(reference.save_state()) != host_checksums[tick]:
			reference_mismatches += 1
		reference.simulate_tick([InputCodec.decode(pressed[0][tick]), InputCodec.decode(pressed[1][tick])])

	return {
		"rollbacks": host.rollbacks + client.rollbacks,
		"compared": compared,
		"mismatches": mismatches,
		"reference_mismatches": reference_mismatches,
		"resyncs": client.resyncs,
		"agree_after_repair": agree_after_repair,
		"host_ticks": host.current_tick,
	}


## A match in its own little world, so its fighters only collide with each
## other. It is stepped by hand, not by the engine.
func _make_match() -> DuelMatch:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(64, 64)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_world.add_child(viewport)
	var duel: DuelMatch = load("res://src/match/duel.tscn").instantiate()
	viewport.add_child(duel)
	duel.set_physics_process(false)
	duel.set_process(false)
	return duel


func _make_session(duel: DuelMatch, local: int, host: bool, clock: Callable, glitch_tick: int = -1) -> RollbackSession:
	var simulate := func(codes: Array, _fresh: bool) -> void:
		duel.simulate_tick([InputCodec.decode(codes[0]), InputCodec.decode(codes[1])])
		if duel.match_tick == glitch_tick:
			duel.fighters[0].health -= 7.0
	var session := RollbackSession.new(duel.save_state, duel.load_state, simulate)
	session.local_index = local
	session.is_host = host
	session.clock = clock
	return session


## Walks in, guards somewhere and presses buttons now and then.
static func _random_intent(rng: RandomNumberGenerator) -> FighterIntent:
	var intent := FighterIntent.new()
	intent.move = Vector2(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.2, 1.0))
	intent.guard_held = rng.randf() < 0.6
	if rng.randf() < 0.08:
		intent.guard_dir = rng.randi_range(0, 2)
	var buttons := [&"light", &"heavy", &"parry", &"guard_break", &"dodge", &"feint"]
	if rng.randf() < 0.1:
		intent.set(buttons[rng.randi_range(0, buttons.size() - 1)], true)
	return intent
