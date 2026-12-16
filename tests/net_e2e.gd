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

const PORT := 7788
const DUMMY_SOURCE := preload("res://src/input/dummy_source.gd")
const TICKS := 1200

var _role := "host"
var _shots := ""
var _matches := 1
var _started_msec := 0
var _connected_msec := 0
var _reported_match := 0
var _said_hosting := false
var _shot_ticks := {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			_role = arg.get_slice("=", 1)
		elif arg.begins_with("--shots="):
			_shots = arg.get_slice("=", 1)
		elif arg.begins_with("--matches="):
			_matches = arg.get_slice("=", 1).to_int()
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
	if duel.sources[local].get_script() != DUMMY_SOURCE:
		var bot: Variant = DUMMY_SOURCE.new(duel.fighters[local])
		bot.mode = 3  # Sparring.
		duel.sources[local] = bot
	if not _shots.is_empty():
		_take_match_shots(driver)
	if driver.session.current_tick >= TICKS and _reported_match != online.match_id:
		_reported_match = online.match_id
		_report(duel, driver.session, online)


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
