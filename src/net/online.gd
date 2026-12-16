extends Node
## The connection to your friend for online matches (autoload "Online").
##
## Two ways to connect:
## [br]- Room code: the host registers with a free public noray server, which
##   hands out a code. The friend enters the code, and noray helps the two
##   computers reach each other directly (NAT punch-through). If that fails,
##   noray relays the traffic instead. See addons/netfox.noray.
## [br]- Direct: the friend types the host's IP address. Works on the same
##   network, over a VPN such as Tailscale or Radmin VPN, or with port
##   [constant DIRECT_PORT] (UDP) forwarded on the host's router.
##
## Once connected, everything goes through [method send]: small messages for
## the lobby, and the inputs, checksums and states [OnlineDriver] exchanges
## during a match. This node also measures the connection ([member stats]).

signal state_changed
## Progress while connecting, for the lobby screen.
signal status_changed(text: String)
signal friend_changed
## The connection ended; [param reason] says why, for the player.
signal disconnected(reason: String)

enum State { IDLE, CONNECTING, HOSTING, CONNECTED }
enum Route { NONE, DIRECT, NAT, RELAY }
enum Msg {
	HELLO, PICK, START, LOADED, GO, LEAVE,
	PING, PONG,
	INPUT, CHECKSUM, RESYNC_REQUEST, STATE,
}

## Raise this when online play changes in a way older builds cannot follow.
const PROTOCOL_VERSION := 1
const DIRECT_PORT := 7777
## Free public noray servers, tried in order: [host, port].
const NORAY_SERVERS := [["foxssake.studio", 8890], ["tomfol.io", 8890]]
const ROUTE_NAMES := {
	Route.NONE: "-",
	Route.DIRECT: "Direct (IP address)",
	Route.NAT: "Direct (NAT punch-through)",
	Route.RELAY: "Relay server",
}
const PING_INTERVAL_MSEC := 250
const CONNECT_TIMEOUT_SEC := 12.0
## Messages that belong to a match; kept until [OnlineDriver] takes them.
const MATCH_MESSAGES := [Msg.INPUT, Msg.CHECKSUM, Msg.RESYNC_REQUEST, Msg.STATE]

var state := State.IDLE
var is_host := false
var route := Route.NONE
## Host with a room code: the code to give your friend.
var room_code := ""
## Why the last attempt failed or the connection ended, for the lobby.
var last_error := ""
var stats := NetStats.new()

## Your pick and your friend's, as fighter ids (see [constant MatchConfig.FIGHTERS]).
var my_fighter: StringName = &"gladiator"
var friend_fighter: StringName = &""
## The arena the host picked (index into [constant MatchConfig.ARENAS]).
var arena_index := 0

## True from the start of a match until leaving it.
var in_match := false
## True once both computers loaded the match and it may begin.
var match_go := false
## Increases with every match, so late packets from the last one are ignored.
var match_id := 0

# Fake network trouble for testing, from the command line, e.g.
# "-- --fake-lag=120 --fake-jitter=20 --fake-loss=5" (one-way ms, ms, %).
var fake_lag_ms := 0
var fake_jitter_ms := 0
var fake_loss := 0.0

var _friend_id := 0
var _attempt := 0
var _noray_ids_received := 0
var _noray_answered := false
var _send_seq := 0
var _last_ping_msec := 0
var _match_inbox: Array = []
var _loaded_here := false
var _loaded_there := false
var _delayed: Array = []  # [[send at msec, bytes, mode], ...] for fake lag
var _last_reliable_at := 0  # Fake lag never lets a reliable message overtake another.
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var api := _api()
	api.peer_connected.connect(_on_peer_connected)
	api.peer_disconnected.connect(_on_peer_disconnected)
	api.server_disconnected.connect(_on_server_disconnected)
	api.peer_packet.connect(_on_peer_packet)
	api.connection_failed.connect(_on_connection_failed)
	Noray.on_pid.connect(func(_pid: String) -> void: _noray_ids_received += 1)
	Noray.on_oid.connect(func(_oid: String) -> void: _noray_ids_received += 1)
	Noray.on_connect_nat.connect(_on_noray_connect.bind(Route.NAT))
	Noray.on_connect_relay.connect(_on_noray_connect.bind(Route.RELAY))
	_read_command_line()


func _process(_delta: float) -> void:
	if state == State.CONNECTED:
		var now := Time.get_ticks_msec()
		if now - _last_ping_msec >= PING_INTERVAL_MSEC:
			_last_ping_msec = now
			send(Msg.PING, [now, stats.loss_in], false)
		stats.update()
	_flush_delayed()


func is_connected_to_friend() -> bool:
	return state == State.CONNECTED


func route_name() -> String:
	return ROUTE_NAMES[route]


# --- Connecting -----------------------------------------------------------------

## Hosts a game with a room code. Emits [signal status_changed] along the way;
## [member room_code] is set once the room is ready.
func host_with_code() -> void:
	var attempt := _begin(State.CONNECTING, true)
	var server := await _register_with_noray(attempt)
	if attempt != _attempt:
		return
	if server < 0:
		_fail("Couldn't reach the free matchmaking servers. Check your internet connection, " +
				"or use a direct connection instead.")
		return
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(Noray.local_port, 1)
	if err != OK:
		_fail("Couldn't open a network port (%s)." % error_string(err))
		return
	_api().multiplayer_peer = peer
	room_code = "%d-%s" % [server + 1, Noray.oid]
	_set_state(State.HOSTING)
	_status("Room ready. Send the code to your friend.")


## Joins the friend who is hosting with [param code].
func join_with_code(code: String) -> void:
	code = code.strip_edges()
	var server := 0
	var oid := code
	var dash := code.find("-")
	if dash > 0 and code.substr(0, dash).is_valid_int():
		server = clampi(code.substr(0, dash).to_int() - 1, 0, NORAY_SERVERS.size() - 1)
		oid = code.substr(dash + 1)
	if oid.is_empty():
		_fail("Enter the room code your friend sent you.")
		return
	var attempt := _begin(State.CONNECTING, false)
	if await _register_with_noray(attempt, server) < 0:
		if attempt == _attempt:
			_fail("Couldn't reach the matchmaking server. Check your internet connection.")
		return
	if attempt != _attempt:
		return
	room_code = code
	_status("Looking for your friend's game...")
	route = Route.NAT
	_noray_answered = false
	Noray.connect_nat(oid)
	# _on_noray_connect continues from here. If noray never answers, the
	# code is wrong or the host left; if it answers but the direct route is
	# blocked, _nat_failed switches to the relay.
	var waited := 0.0
	while attempt == _attempt and state == State.CONNECTING:
		if not _noray_answered and waited >= CONNECT_TIMEOUT_SEC and route == Route.NAT:
			_status("No answer yet, trying the relay server...")
			route = Route.RELAY
			Noray.connect_relay(oid)
		if not _noray_answered and waited >= CONNECT_TIMEOUT_SEC * 2.0:
			_fail("Couldn't find that room. Check the code, and make sure your friend is still hosting.")
		elif waited >= CONNECT_TIMEOUT_SEC * 4.0:
			_fail("Couldn't connect to your friend. Try again, or use a direct connection.")
		await get_tree().create_timer(0.25).timeout
		waited += 0.25


## Hosts a game that your friend joins with your IP address.
func host_direct(port: int = DIRECT_PORT) -> void:
	_begin(State.CONNECTING, true)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, 1)
	if err != OK:
		_fail("Couldn't open port %d (%s). Is another copy of the game hosting?" % [port, error_string(err)])
		return
	_api().multiplayer_peer = peer
	route = Route.DIRECT
	room_code = ""
	_set_state(State.HOSTING)
	_status("Waiting for your friend to connect to port %d..." % port)


## Joins a game hosted with [method host_direct]. [param address] is an IP
## address or host name, optionally followed by ":port".
func join_direct(address: String) -> void:
	address = address.strip_edges()
	var port := DIRECT_PORT
	var colon := address.rfind(":")
	if colon > 0 and address.count(":") == 1:
		port = address.substr(colon + 1).to_int()
		address = address.substr(0, colon)
	if address.is_empty() or port <= 0:
		_fail("Enter your friend's IP address, like 192.168.1.20 or 100.64.0.5.")
		return
	var attempt := _begin(State.CONNECTING, false)
	route = Route.DIRECT
	_status("Connecting to %s:%d..." % [address, port])
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		_fail("Couldn't start connecting (%s)." % error_string(err))
		return
	_api().multiplayer_peer = peer
	await get_tree().create_timer(CONNECT_TIMEOUT_SEC).timeout
	if attempt == _attempt and state == State.CONNECTING:
		_fail("No answer from %s:%d. Check the address, and that your friend is hosting a direct game." % [address, port])


## Ends any connection or attempt and tells the friend you left.
func leave() -> void:
	if state == State.CONNECTED:
		send(Msg.LEAVE, [], true)
		_flush_delayed(true)
		_flush_now()
	_close()
	last_error = ""
	_set_state(State.IDLE)


## IPv4 addresses of this computer, for direct connections.
func local_addresses() -> PackedStringArray:
	var found := PackedStringArray()
	for address in IP.get_local_addresses():
		if address.count(".") == 3 and not address.begins_with("127.") and not address.begins_with("169.254."):
			found.append(address)
	return found


# --- Lobby -----------------------------------------------------------------------

func pick_fighter(id: StringName) -> void:
	my_fighter = id
	if state == State.CONNECTED:
		send(Msg.PICK, [String(my_fighter), arena_index], true)


## Host only.
func pick_arena(index: int) -> void:
	arena_index = index
	if state == State.CONNECTED:
		send(Msg.PICK, [String(my_fighter), arena_index], true)


## Host only: starts a match on both computers.
func start_match() -> void:
	if not is_host or state != State.CONNECTED:
		return
	match_id += 1
	send(Msg.START, [match_id, arena_index, String(my_fighter), String(friend_fighter)], true)
	_begin_match(match_id, arena_index, [my_fighter, friend_fighter])


## Called by [OnlineDriver] when this computer has loaded the match.
func report_loaded() -> void:
	_loaded_here = true
	send(Msg.LOADED, [match_id], true)
	_maybe_go()


## Called when going back to the lobby after a match.
func end_match() -> void:
	in_match = false
	match_go = false
	_match_inbox.clear()


## Messages for the running match since the last call, as [code][kind, data][/code].
func take_match_messages() -> Array:
	var messages := _match_inbox
	_match_inbox = []
	return messages


## Sends a message that belongs to the current match (see [OnlineDriver]).
func send_match(kind: Msg, payload: Variant, reliable: bool) -> void:
	send(kind, [match_id, payload], reliable)


## Sends [param data] to the friend. Reliable messages always arrive, in
## order; unreliable ones are faster but may be lost.
func send(kind: Msg, data: Array, reliable: bool) -> void:
	if _api().multiplayer_peer is OfflineMultiplayerPeer or _friend_id == 0:
		return
	var seq := 0
	if not reliable:
		_send_seq += 1
		seq = _send_seq
		stats.packet_sent()
		if fake_loss > 0.0 and _rng.randf() < fake_loss:
			return
	var bytes := var_to_bytes([kind, seq, data])
	var mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	if fake_lag_ms > 0 or fake_jitter_ms > 0:
		var delay := fake_lag_ms + _rng.randi_range(-fake_jitter_ms, fake_jitter_ms)
		var send_at := Time.get_ticks_msec() + maxi(delay, 0)
		if reliable:
			send_at = maxi(send_at, _last_reliable_at)
			_last_reliable_at = send_at
		_delayed.append([send_at, bytes, mode])
		return
	_api().send_bytes(bytes, _friend_id, mode)


# --- Internals -------------------------------------------------------------------

func _begin(new_state: State, host: bool) -> int:
	_close()
	_attempt += 1
	is_host = host
	last_error = ""
	room_code = ""
	friend_fighter = &""
	route = Route.NONE
	stats.reset()
	_set_state(new_state)
	return _attempt


## Connects to a noray server and registers this computer's address. Returns
## the index of the server used, or -1. Tries every server when
## [param only] is -1.
func _register_with_noray(attempt: int, only: int = -1) -> int:
	for i in NORAY_SERVERS.size():
		if only >= 0 and i != only:
			continue
		var server: Array = NORAY_SERVERS[i]
		_status("Contacting matchmaking server %d..." % (i + 1))
		var err: Error = await Noray.connect_to_host(server[0], server[1])
		if attempt != _attempt:
			return -1
		if err != OK:
			continue
		# noray answers with two ids: the room code (oid) and a private id.
		_noray_ids_received = 0
		Noray.register_host()
		var waited := 0.0
		while _noray_ids_received < 2 and waited < 6.0:
			await get_tree().create_timer(0.1).timeout
			waited += 0.1
		if attempt != _attempt:
			return -1
		if _noray_ids_received < 2:
			Noray.disconnect_from_host()
			continue
		err = await Noray.register_remote()
		if attempt != _attempt:
			return -1
		if err == OK:
			return i
		Noray.disconnect_from_host()
	return -1


## noray asks both computers to connect to each other (over NAT or relay).
func _on_noray_connect(address: String, port: int, via: Route) -> void:
	var attempt := _attempt
	if is_host and state == State.HOSTING:
		var peer := _api().multiplayer_peer as ENetMultiplayerPeer
		if peer != null:
			await PacketHandshake.over_enet_peer(peer, address, port)
			if attempt == _attempt and state == State.HOSTING:
				route = via
		return
	if is_host or state != State.CONNECTING:
		return
	_noray_answered = true
	route = via
	_status("Connecting through the relay server..." if via == Route.RELAY else "Connecting to your friend...")
	var udp := PacketPeerUDP.new()
	udp.bind(Noray.local_port)
	udp.set_dest_address(address, port)
	var err: Error = await PacketHandshake.over_packet_peer(udp)
	udp.close()
	if attempt != _attempt:
		return
	if err != OK and err != ERR_BUSY:
		_nat_failed(via)
		return
	var peer := ENetMultiplayerPeer.new()
	err = peer.create_client(address, port, 0, 0, 0, Noray.local_port)
	if err != OK:
		_nat_failed(via)
		return
	_api().multiplayer_peer = peer
	var waited := 0.0
	while peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING and waited < 8.0:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	if attempt != _attempt:
		return
	if peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		_api().multiplayer_peer = OfflineMultiplayerPeer.new()
		_nat_failed(via)


func _nat_failed(via: Route) -> void:
	if via == Route.NAT:
		_status("Direct route blocked, trying the relay server...")
		route = Route.RELAY
		Noray.connect_relay(room_code.substr(room_code.find("-") + 1))
	else:
		_fail("Couldn't connect, even through the relay server. Try again, or use a direct connection.")


func _on_peer_connected(id: int) -> void:
	if _friend_id != 0:
		return  # Only two players.
	_friend_id = id
	var enet := _api().multiplayer_peer as ENetMultiplayerPeer
	if enet != null and enet.get_peer(id) != null:
		var link := enet.get_peer(id)
		# Notice a lost connection within seconds (the default is 30), but
		# not too soon: a pause while loading a match or compiling shaders
		# holds back acknowledgements, and must not count as a lost link.
		link.set_timeout(32, 10000, 15000)
		# ENet drops unreliable packets on purpose when the ping wobbles. The
		# inputs are small and every one matters, so turn that off.
		link.throttle_configure(5000, 2, 0)
	send(Msg.HELLO, [PROTOCOL_VERSION, String(my_fighter), route, arena_index], true)


func _on_peer_disconnected(id: int) -> void:
	if id != _friend_id:
		return
	_friend_id = 0
	friend_fighter = &""
	if is_host and state == State.CONNECTED:
		_set_state(State.HOSTING)
		_status("Your friend left. Waiting for them to join again...")
		_lost_friend("Your friend left the game.")


func _on_server_disconnected(reason: String = "Lost the connection to your friend's game.") -> void:
	if state == State.IDLE:
		return
	_close()
	_set_state(State.IDLE)
	_lost_friend(reason)


func _on_connection_failed() -> void:
	if state == State.CONNECTING and route == Route.DIRECT:
		_fail("No answer from your friend's computer. Check the address, and that they are hosting a direct game.")


func _lost_friend(reason: String) -> void:
	last_error = reason
	end_match()
	friend_changed.emit()
	disconnected.emit(reason)


func _on_peer_packet(id: int, bytes: PackedByteArray) -> void:
	if id != _friend_id:
		return
	var message: Variant = bytes_to_var(bytes)
	if not message is Array or message.size() != 3 or not message[2] is Array:
		return
	var kind: int = message[0]
	var seq: int = message[1]
	var data: Array = message[2]
	if seq > 0:
		stats.packet_received(seq)
	match kind:
		Msg.PING:
			stats.loss_out = data[1]
			send(Msg.PONG, [data[0], stats.loss_in], false)
		Msg.PONG:
			stats.rtt_sample(Time.get_ticks_msec() - int(data[0]))
			stats.loss_out = data[1]
		Msg.HELLO:
			_on_hello(data)
		Msg.PICK:
			friend_fighter = StringName(data[0])
			if not is_host:
				arena_index = data[1]
			friend_changed.emit()
		Msg.START:
			if not is_host:
				_begin_match(data[0], data[1], [StringName(data[2]), StringName(data[3])])
		Msg.LOADED:
			if data[0] == match_id:
				_loaded_there = true
				_maybe_go()
		Msg.GO:
			if data[0] == match_id and in_match:
				match_go = true
		Msg.LEAVE:
			if is_host:
				_on_peer_disconnected(_friend_id)
			else:
				_on_server_disconnected("The host left the game.")
		_:
			if kind in MATCH_MESSAGES and in_match and data.size() == 2 and data[0] == match_id:
				_match_inbox.append([kind, data[1]])


func _on_hello(data: Array) -> void:
	if data.size() < 4 or data[0] != PROTOCOL_VERSION:
		last_error = "Your friend has a different version of the game. Both of you need the same version."
		var reason := last_error
		leave()
		last_error = reason
		disconnected.emit(reason)
		return
	friend_fighter = StringName(data[1])
	if not is_host:
		arena_index = data[3]
	elif data[2] != Route.NONE:
		route = data[2]  # The friend knows how they reached us.
	_last_ping_msec = 0
	_set_state(State.CONNECTED)
	_status("Connected to your friend!")
	friend_changed.emit()


func _begin_match(id: int, arena: int, fighter_ids: Array) -> void:
	match_id = id
	arena_index = arena
	in_match = true
	match_go = false
	_loaded_here = false
	_loaded_there = false
	_match_inbox.clear()
	var arena_path: String = MatchConfig.ARENAS[clampi(arena, 0, MatchConfig.ARENAS.size() - 1)][1]
	Router.start_online_match(MatchConfig.online(arena_path, fighter_ids, 0 if is_host else 1))


## The host starts the match once both computers have loaded it. It waits
## half a round trip so both start at about the same moment.
func _maybe_go() -> void:
	if not is_host or not _loaded_here or not _loaded_there or match_go:
		return
	send(Msg.GO, [match_id], true)
	var id := match_id
	await get_tree().create_timer(maxf(stats.rtt_ms, 0.0) * 0.0005).timeout
	if id == match_id and in_match:
		match_go = true


func _close() -> void:
	_attempt += 1
	_friend_id = 0
	end_match()
	_delayed.clear()
	var peer := _api().multiplayer_peer
	if not peer is OfflineMultiplayerPeer:
		peer.close()
	_api().multiplayer_peer = OfflineMultiplayerPeer.new()
	if Noray.is_connected_to_host():
		Noray.disconnect_from_host()


func _fail(reason: String) -> void:
	_close()
	last_error = reason
	_set_state(State.IDLE)
	_status(reason)


func _set_state(new_state: State) -> void:
	state = new_state
	state_changed.emit()


func _status(text: String) -> void:
	status_changed.emit(text)


func _flush_delayed(everything: bool = false) -> void:
	if _delayed.is_empty():
		return
	var now := Time.get_ticks_msec()
	var keep: Array = []
	for item: Array in _delayed:
		if everything or item[0] <= now:
			if _friend_id != 0:
				_api().send_bytes(item[1], _friend_id, item[2])
		else:
			keep.append(item)
	_delayed = keep


## Pushes queued packets out now (before closing the connection).
func _flush_now() -> void:
	var enet := _api().multiplayer_peer as ENetMultiplayerPeer
	if enet != null and enet.host != null:
		enet.host.flush()


func _api() -> SceneMultiplayer:
	return get_tree().get_multiplayer() as SceneMultiplayer


func _read_command_line() -> void:
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		if arg.begins_with("--fake-lag="):
			fake_lag_ms = value.to_int()
		elif arg.begins_with("--fake-jitter="):
			fake_jitter_ms = value.to_int()
		elif arg.begins_with("--fake-loss="):
			fake_loss = value.to_float() / 100.0
