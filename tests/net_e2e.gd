extends SceneTree
## End-to-end online test: two copies of the game connect over localhost,
## start a match, and let the practice dummy's AI fight for both players.
## Each copy prints its checksums so the two can be compared.
##
##   godot --headless --path . --script res://tests/net_e2e.gd -- --role=host
##   godot --headless --path . --script res://tests/net_e2e.gd -- --role=join
##
## Add --fake-lag=60 --fake-jitter=15 --fake-loss=5 for a bad network,
## --matches=2 to go back to the lobby and play again, and
## --shots=<folder> (with a display) to save screenshots of the lobby and the
## connection panel. tests/net_e2e.sh runs both and compares the results.
##
## --pad=host (or --pad=join) tests the controller instead: that copy's
## player is driven by simulated controller input through the real input
## path (stick back, forward, left, right, guard, a little stick drift, and a
## second "phantom" controller with a stuck stick) while the other player
## stands still, and it prints how far and how fast its fighter moved in each
## step ("E2E PAD" lines). --pad=both drives both copies with the same
## controller, as when two copies run on one PC.

const PORT := 7788
const DUMMY_SOURCE := preload("res://src/input/dummy_source.gd")
## Loaded when needed: it uses the InputHub autoload, which doesn't exist yet
## when this script compiles.
const GAMEPAD_SOURCE_PATH := "res://src/input/gamepad_source.gd"
const TICKS := 1200
## Controller test steps: [name, left stick x, left stick y, left trigger,
## expected speed as a share of walk speed (guarding walks slower)].
const PAD_STEP_TICKS := 90
const PAD_STEPS := [
	["idle", 0.0, 0.0, 0.0, 0.0],
	["back", 0.0, 1.0, 0.0, 1.0],
	["idle", 0.0, 0.0, 0.0, 0.0],
	["forward", 0.0, -1.0, 0.0, 1.0],
	["idle", 0.0, 0.0, 0.0, 0.0],
	["left", -1.0, 0.0, 0.0, 1.0],
	["idle", 0.0, 0.0, 0.0, 0.0],
	["right", 1.0, 0.0, 0.0, 1.0],
	["idle", 0.0, 0.0, 0.0, 0.0],
	["guard_back", 0.0, 1.0, 1.0, -1.0],
	["guard_idle", 0.0, 0.0, 1.0, 0.0],
	["drift", 0.06, 0.18, 0.08, 0.0],
	["idle", 0.0, 0.0, 0.0, 0.0],
]

var _role := "host"
var _shots := ""
var _matches := 1
var _started_msec := 0
var _connected_msec := 0
var _reported_match := 0
var _said_hosting := false
var _shot_ticks := {}
var _pad_role := ""
var _ticks := TICKS
var _pad_step := -1
var _pad_start_tick := -1
var _pad_mark := []
var _pad_failures := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			_role = arg.get_slice("=", 1)
		elif arg.begins_with("--shots="):
			_shots = arg.get_slice("=", 1)
		elif arg.begins_with("--matches="):
			_matches = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--pad="):
			_pad_role = arg.get_slice("=", 1)
			_matches = 1
			_ticks = 1500  # Long enough for every controller step.
	_started_msec = Time.get_ticks_msec()
	process_frame.connect(_begin, CONNECT_ONE_SHOT)


func _begin() -> void:
	var online: Node = root.get_node(^"/root/Online")
	change_scene_to_file("res://src/ui/online_lobby.tscn")
	if _role == "host":
		online.my_fighter = &"barbarian"
		online.host_direct(PORT)
	else:
		online.my_fighter = &"ranger"
		online.join_direct("127.0.0.1:%d" % PORT)
	process_frame.connect(_watch)


func _watch() -> void:
	var online: Node = root.get_node(^"/root/Online")
	if Time.get_ticks_msec() - _started_msec > 90000:
		print("E2E TIMEOUT")
		quit(2)
		return
	# tests/net_e2e.sh starts the joining copy once the host is listening.
	if online.state == online.State.HOSTING and not _said_hosting:
		_said_hosting = true
		print("E2E HOSTING")
	if online.state == online.State.CONNECTED and _connected_msec == 0:
		_connected_msec = Time.get_ticks_msec()
	# With screenshots, stay in the lobby a few seconds so ping is measured.
	var lobby_wait := 4000 if not _shots.is_empty() else 0
	if _role == "host" and online.state == online.State.CONNECTED and not online.in_match \
			and Time.get_ticks_msec() - _connected_msec >= lobby_wait:
		if not _shots.is_empty():
			_shot("lobby")
		online.pick_arena(0)
		online.start_match()
	# Game classes are used untyped: this script compiles before the
	# autoloads they need exist.
	var duel: Node = current_scene
	if duel == null or not duel.has_method(&"simulate_tick"):
		return
	var driver: Node = duel.get_node_or_null(^"OnlineDriver")
	if driver == null:
		return
	var local: int = duel.config.local_player
	if not _pad_role.is_empty():
		# Keep the real input sources (keyboard and mouse plus controllers);
		# headless has no controller, so add simulated device 0.
		if (_pad_role == _role or _pad_role == "both") and _pad_step < 0:
			_pad_step = 0
			var gamepad_source: GDScript = load(GAMEPAD_SOURCE_PATH)
			duel.sources[local].sources.append(gamepad_source.new(0))
			# Plus a "phantom" device with its stick pinned back and its
			# trigger pinned down, like a gaming keyboard or a duplicate pad
			# that Windows lists as a controller. It must change nothing.
			duel.sources[local].sources.append(gamepad_source.new(1))
			_send_axis(JOY_AXIS_LEFT_Y, 0.6, 1)
			_send_axis(JOY_AXIS_TRIGGER_LEFT, 1.0, 1)
		if _pad_role == _role or _pad_role == "both":
			_drive_pad(duel, driver.session)
	elif duel.sources[local].get_script() != DUMMY_SOURCE:
		var bot: Variant = DUMMY_SOURCE.new(duel.fighters[local])
		bot.mode = 3  # Sparring.
		duel.sources[local] = bot
	if not _shots.is_empty():
		_take_match_shots(driver)
	if driver.session.current_tick >= _ticks and _reported_match != online.match_id:
		_reported_match = online.match_id
		_report(duel, driver.session, online)


## Steps through PAD_STEPS once the fight has started, measuring how the
## local fighter moved during each step.
func _drive_pad(duel: Node, session: Variant) -> void:
	if duel.phase != 1 or _pad_step >= PAD_STEPS.size():  # 1 = FIGHTING.
		return
	var tick: int = session.current_tick
	if _pad_start_tick < 0:
		_pad_start_tick = tick
		_begin_pad_step(duel, tick)
		return
	if tick - _pad_start_tick < (_pad_step + 1) * PAD_STEP_TICKS:
		return
	_end_pad_step(duel, tick)
	_pad_step += 1
	if _pad_step < PAD_STEPS.size():
		_begin_pad_step(duel, tick)
	else:
		print("E2E PAD %s" % ("PASS" if _pad_failures == 0 else "FAIL (%d steps)" % _pad_failures))


func _begin_pad_step(duel: Node, tick: int) -> void:
	var step: Array = PAD_STEPS[_pad_step]
	_send_axis(JOY_AXIS_LEFT_X, step[1])
	_send_axis(JOY_AXIS_LEFT_Y, step[2])
	_send_axis(JOY_AXIS_TRIGGER_LEFT, step[3])
	var me: Node3D = duel.fighters[duel.config.local_player]
	_pad_mark = [tick, Time.get_ticks_msec(), me.global_position, me.direction_to_opponent()]


func _end_pad_step(duel: Node, tick: int) -> void:
	var step: Array = PAD_STEPS[_pad_step]
	var me: Node3D = duel.fighters[duel.config.local_player]
	var ticks: int = tick - _pad_mark[0]
	var moved: Vector3 = me.global_position - _pad_mark[2]
	var forward: Vector3 = _pad_mark[3]
	var right := forward.cross(Vector3.UP)
	var seconds := ticks / 60.0
	var speed := Vector2(moved.x, moved.z).length() / seconds
	var walk: float = me.profile.walk_speed
	var share: float = step[4]
	var ok: bool
	if share == 0.0:
		# The previous step's input still acts for the 2 ticks of input delay.
		ok = Vector2(moved.x, moved.z).length() < 0.15
	elif share < 0.0:  # Guarding: slower than walking, but moving.
		ok = speed > 0.2 * walk and speed < 0.95 * walk
	else:
		ok = speed > 0.8 * walk and speed < 1.1 * walk
	var direction_ok := true
	match step[0]:
		"back", "guard_back":
			direction_ok = moved.dot(forward) < 0.0
		"forward":
			direction_ok = moved.dot(forward) > 0.0
		"left":
			direction_ok = moved.dot(right) < 0.0
		"right":
			direction_ok = moved.dot(right) > 0.0
	if not (ok and direction_ok):
		_pad_failures += 1
	var ms_per_tick := float(Time.get_ticks_msec() - _pad_mark[1]) / maxi(ticks, 1)
	print("E2E PAD step=%s ticks=%d forward=%.2f right=%.2f speed=%.2f walk=%.2f ms_per_tick=%.1f %s" % [
		step[0], ticks, moved.dot(forward), moved.dot(right), speed, walk, ms_per_tick,
		"ok" if ok and direction_ok else "WRONG"])


func _send_axis(axis: JoyAxis, value: float, device := 0) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = device
	ev.axis = axis
	ev.axis_value = value
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _take_match_shots(driver: Node) -> void:
	var tick: int = driver.session.current_tick
	if tick >= 420 and not _shot_ticks.has(420):
		_shot_ticks[420] = true
		_shot("match_compact")
		driver.toggle_details()
	elif tick >= 560 and not _shot_ticks.has(560):
		_shot_ticks[560] = true
		_shot("match_details")


func _shot(shot_name: String) -> void:
	var image := root.get_texture().get_image()
	image.save_png("%s/%s_%s.png" % [_shots, _role, shot_name])
	print("E2E SHOT ", shot_name)


func _report(duel: Node, session: Variant, online: Node) -> void:
	var ticks: Array = session._my_checksums.keys()
	ticks.sort()
	for tick: int in ticks:
		print("E2E CHECKSUM %d:%d %d" % [online.match_id, tick, session._my_checksums[tick]])
	print("E2E STATS match=%d role=%s ticks=%d rollbacks=%d longest=%d waits=%d resyncs=%d rtt=%.0f loss_in=%.3f loss_out=%.3f hits=%d,%d health=%.0f,%.0f round=%d" % [
		online.match_id, _role, session.current_tick, session.rollbacks, session.largest_rollback, session.waits,
		session.resyncs, online.stats.rtt_ms, online.stats.loss_in, online.stats.loss_out,
		duel.stats[0].hits, duel.stats[1].hits, duel.fighters[0].health, duel.fighters[1].health,
		duel.round_number])
	await create_timer(3.0).timeout
	if online.match_id < _matches:
		if _role == "host":
			root.get_node(^"/root/Router").go_to_online_lobby()  # Starts the next one.
		return
	quit(0)
