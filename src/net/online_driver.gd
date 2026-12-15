class_name OnlineDriver
extends Node
## Runs a [DuelMatch] online. Added by the match when its config is online.
##
## Every physics tick it reads this player's input, lets the
## [RollbackSession] advance the match (rewinding when the friend's real
## input differs from the guess), and sends inputs and checksums through the
## Online autoload. It also shows the connection panel and the "waiting for
## your friend" notices, and goes back to the lobby if the friend leaves.

## Frames without progress before telling the player the game is waiting.
const STALL_NOTICE_FRAMES := 20
## Seconds the "friend left" notice stays before going back to the lobby.
const LEAVE_DELAY_SEC := 3.0

## False until both computers have loaded the match and the host said go.
var started := false
var session: RollbackSession

var _match: DuelMatch
var _panel: NetStatsPanel
var _notice: Label
var _stalled_frames := 0
var _leaving := false


func _init(duel: DuelMatch) -> void:
	_match = duel
	name = "OnlineDriver"


func _ready() -> void:
	session = RollbackSession.new(_match.save_state, _match.load_state, _simulate)
	session.local_index = _match.config.local_player
	session.is_host = Online.is_host
	_build_ui()
	Online.disconnected.connect(_on_disconnected)
	Online.report_loaded()


## Called by the match every physics tick instead of simulating directly.
func step() -> void:
	if _leaving:
		return
	_read_messages()
	var source: InputSource = _match.sources[_match.config.local_player]
	source.sample()
	if not started:
		started = Online.match_go
		if not started:
			_set_notice("Waiting for your friend to load the arena...")
			return
	session.rtt_ms = maxf(Online.stats.rtt_ms, 0.0)
	var wait := session.should_wait()
	if not wait and session.can_advance():
		session.advance(InputCodec.encode(_local_intent(source)))
		_stalled_frames = 0
	elif not wait:
		_stalled_frames += 1
	_set_notice("Waiting for your friend's connection..." if _stalled_frames > STALL_NOTICE_FRAMES else "")
	_send()


func toggle_details() -> void:
	_panel.detailed = not _panel.detailed


func _local_intent(source: InputSource) -> FighterIntent:
	var intent := source.take_intent()
	if _match.is_paused_by_menu():
		# The menu is open: stand still with the guard up.
		intent = FighterIntent.new()
		intent.guard_held = true
	return intent


## One tick of the match, called by the session (also when replaying).
## Replayed ticks repeat combat events; the match shows each one only once.
func _simulate(codes: Array, _fresh: bool) -> void:
	_match.simulate_tick([InputCodec.decode(codes[0]), InputCodec.decode(codes[1])])


func _send() -> void:
	Online.send_match(Online.Msg.INPUT, session.build_input_packet(), false)
	for item: Array in session.take_outgoing_checksums():
		Online.send_match(Online.Msg.CHECKSUM, item, true)
	if session.desync_tick >= 0:
		Online.send_match(Online.Msg.RESYNC_REQUEST, session.desync_tick, true)
		session.desync_tick = -1


func _read_messages() -> void:
	for message: Array in Online.take_match_messages():
		var data: Variant = message[1]
		match message[0]:
			Online.Msg.INPUT:
				session.receive_input_packet(data)
			Online.Msg.CHECKSUM:
				if not Online.is_host:
					session.receive_checksum(data[0], data[1])
			Online.Msg.RESYNC_REQUEST:
				var state: Variant = session.state_at(data) if Online.is_host else null
				if state != null:
					Online.send_match(Online.Msg.STATE, [data, state], true)
			Online.Msg.STATE:
				if not Online.is_host:
					session.receive_state(data[0], data[1])


func _on_disconnected(reason: String) -> void:
	if _leaving:
		return
	_leaving = true
	if _match.phase == DuelMatch.Phase.MATCH_OVER:
		_match.hud.toast(reason, 4.0)
		return  # Leave the results up; their buttons still work.
	_set_notice(reason + "\nBack to the lobby in a moment...")
	await get_tree().create_timer(LEAVE_DELAY_SEC).timeout
	Router.go_to_online_lobby()


func _set_notice(text: String) -> void:
	_notice.text = text
	_notice.visible = not text.is_empty()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)

	_panel = NetStatsPanel.new()
	_panel.session = session
	_panel.toggle_hint = "H / View"
	layer.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.offset_top = 150

	_notice = UiStyle.label("", 30, UiStyle.TEXT)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.anchor_left = 0.0
	_notice.anchor_right = 1.0
	_notice.anchor_top = 0.62
	_notice.anchor_bottom = 0.62
	_notice.add_theme_constant_override(&"outline_size", 6)
	_notice.visible = false
	layer.add_child(_notice)
