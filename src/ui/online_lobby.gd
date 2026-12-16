extends Control
## The online screen: connect to your friend (room code or IP address), pick
## your fighter, and, as the host, pick the arena and start the match.
##
## The screen follows the Online autoload's state: not connected, connecting,
## hosting (waiting for the friend) and connected. The connection panel on
## the right shows ping and packet loss as soon as the friend is connected.

var _status: Label
var _body: VBoxContainer
var _net_panel: NetStatsPanel
var _code_field: LineEdit
var _address_field: LineEdit
var _friend_label: Label
var _arena_label: Label
var _backdrop: MenuBackdrop


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Music.play_menu()
	# Load every fighter now, while not connected: loading pauses the game,
	# and a long pause once connected can drop the connection.
	for id: StringName in MatchConfig.FIGHTERS:
		MatchConfig.fighter_profile(id)
	_build()
	Online.state_changed.connect(_rebuild)
	Online.status_changed.connect(_set_status)
	Online.friend_changed.connect(_update_friend)
	Online.disconnected.connect(_set_status)
	_rebuild()
	if not Online.last_error.is_empty():
		_set_status(Online.last_error)
	elif Online.state == Online.State.IDLE:
		_set_status("Host a game and send the room code to your friend, or join theirs.")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		_back()
		get_viewport().set_input_as_handled()


func _back() -> void:
	if Online.state == Online.State.IDLE:
		Router.go_to_main_menu()
	else:
		Online.leave()
		_set_status("")


func _set_status(text: String) -> void:
	_status.text = text


# --- One view per connection state ------------------------------------------------

func _rebuild() -> void:
	for child in _body.get_children():
		child.queue_free()
	_friend_label = null
	_arena_label = null
	var first: Control
	match Online.state:
		Online.State.IDLE:
			first = _build_idle()
		Online.State.CONNECTING:
			first = _build_connecting()
		Online.State.HOSTING:
			first = _build_hosting()
		Online.State.CONNECTED:
			first = _build_connected()
	_net_panel.visible = Online.state == Online.State.CONNECTED
	if first != null:
		_focus.call_deferred(first)


## The state can change twice in one frame (hosting directly), so the
## control may already be gone when the deferred call runs.
func _focus(control: Control) -> void:
	if is_instance_valid(control) and control.is_inside_tree():
		control.grab_focus()


func _build_idle() -> Control:
	_body.add_child(_fighter_picker())

	_body.add_child(_heading("Play over the internet"))
	var host := UiStyle.button("Host a game (get a room code)", Online.host_with_code)
	_body.add_child(host)
	var join_row := _row()
	_code_field = _field("Paste your friend's room code", 360)
	join_row.add_child(_code_field)
	join_row.add_child(_small_button("Paste", func() -> void:
		_code_field.text = DisplayServer.clipboard_get().strip_edges()))
	join_row.add_child(_small_button("Join", func() -> void: Online.join_with_code(_code_field.text)))
	_code_field.text_submitted.connect(func(text: String) -> void: Online.join_with_code(text))
	_body.add_child(join_row)

	_body.add_child(_heading("Direct connection"))
	_body.add_child(_hint("Same Wi-Fi, a VPN such as Tailscale or Radmin VPN, or port %d (UDP) forwarded on the host's router." % Online.DIRECT_PORT))
	_body.add_child(UiStyle.button("Host directly", Online.host_direct))
	var direct_row := _row()
	_address_field = _field("Friend's IP address", 360)
	direct_row.add_child(_address_field)
	direct_row.add_child(_small_button("Connect", func() -> void: Online.join_direct(_address_field.text)))
	_address_field.text_submitted.connect(func(text: String) -> void: Online.join_direct(text))
	_body.add_child(direct_row)

	_body.add_child(_firewall_hint())
	_body.add_child(UiStyle.button("Back to main menu", _back))
	return host


func _build_connecting() -> Control:
	_body.add_child(_heading("Connecting..."))
	_body.add_child(_hint("This can take up to half a minute when the direct route is blocked and the relay server is used."))
	_body.add_child(_firewall_hint())
	var cancel := UiStyle.button("Cancel", _back)
	_body.add_child(cancel)
	return cancel


func _build_hosting() -> Control:
	_body.add_child(_fighter_picker())
	var first: Control
	if Online.route == Online.Route.DIRECT:
		_body.add_child(_heading("Your friend connects to one of these addresses"))
		var addresses := Online.local_addresses()
		var text := ", ".join(addresses) if not addresses.is_empty() else "(no network found)"
		_body.add_child(UiStyle.label(text, 26, UiStyle.TEXT))
		_body.add_child(_hint("Use the Tailscale or Radmin VPN address if you both use one. Port %d." % Online.DIRECT_PORT))
	else:
		_body.add_child(_heading("Room code"))
		var code_row := _row()
		var code := _field("", 460)
		code.text = Online.room_code
		code.editable = false
		code_row.add_child(code)
		first = _small_button("Copy", func() -> void:
			DisplayServer.clipboard_set(Online.room_code)
			_set_status("Room code copied. Paste it to your friend in a chat."))
		code_row.add_child(first)
		_body.add_child(code_row)
		_body.add_child(_hint("Send the code to your friend; they paste it under \"Play over the internet\"."))
	_body.add_child(_hint("Waiting for your friend to join..."))
	_body.add_child(_firewall_hint())
	var stop := UiStyle.button("Stop hosting", _back)
	_body.add_child(stop)
	return first if first != null else stop


func _build_connected() -> Control:
	_body.add_child(_heading("Match setup"))
	_body.add_child(_fighter_picker())
	_friend_label = UiStyle.label("", 20)
	_body.add_child(_friend_label)

	var first: Control
	if Online.is_host:
		var arena_row := _row()
		arena_row.add_child(UiStyle.label("Arena", 20, UiStyle.MUTED))
		var arenas := OptionButton.new()
		arenas.add_theme_font_size_override(&"font_size", 20)
		for arena: Array in MatchConfig.ARENAS:
			arenas.add_item(arena[0])
		arenas.selected = Online.arena_index
		arenas.item_selected.connect(Online.pick_arena)
		arena_row.add_child(arenas)
		_body.add_child(arena_row)
		first = UiStyle.button("Start match", Online.start_match)
		_body.add_child(first)
	else:
		_arena_label = UiStyle.label("", 20)
		_body.add_child(_arena_label)
		_body.add_child(_hint("Waiting for the host to start the match..."))
	var leave := UiStyle.button("Leave", _back)
	_body.add_child(leave)
	_update_friend()
	return first if first != null else leave


func _update_friend() -> void:
	if _friend_label != null:
		var pick := _fighter_name(Online.friend_fighter) if Online.friend_fighter != &"" else "-"
		_friend_label.text = "Your friend's fighter: %s" % pick
	if _arena_label != null:
		_arena_label.text = "Arena: %s" % MatchConfig.ARENAS[Online.arena_index][0]


# --- Building blocks -------------------------------------------------------------

func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop = MenuBackdrop.new()
	add_child(_backdrop)
	_backdrop.focus_fighter(Online.my_fighter)
	add_child(MainMenu.shade())

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		margin.add_theme_constant_override(side, 48)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override(&"separation", 18)
	margin.add_child(page)

	page.add_child(UiStyle.heading("Play online", 52, UiStyle.TEXT))
	page.add_child(UiStyle.divider(560))
	_status = UiStyle.label("", 20, UiStyle.ACCENT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_status)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 48)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(columns)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override(&"separation", 12)
	_body.custom_minimum_size.x = 640
	columns.add_child(_body)

	var right := VBoxContainer.new()
	right.add_theme_constant_override(&"separation", 8)
	columns.add_child(right)
	_net_panel = NetStatsPanel.new()
	_net_panel.detailed = true
	right.add_child(_net_panel)


func _fighter_picker() -> Control:
	var row := _row()
	row.add_child(UiStyle.label("Your fighter", 20, UiStyle.MUTED))
	var picker := OptionButton.new()
	picker.add_theme_font_size_override(&"font_size", 20)
	var ids: Array = MatchConfig.FIGHTERS.keys()
	for id: StringName in ids:
		picker.add_item(_fighter_name(id))
	picker.selected = maxi(ids.find(Online.my_fighter), 0)
	picker.item_selected.connect(func(index: int) -> void:
		Online.pick_fighter(ids[index])
		_backdrop.focus_fighter(ids[index]))
	row.add_child(picker)
	return row


static func _fighter_name(id: StringName) -> String:
	return MatchConfig.fighter_profile(id).display_name if MatchConfig.FIGHTERS.has(id) else String(id)


static func _heading(text: String) -> Label:
	return UiStyle.heading(text, 24)


static func _hint(text: String) -> Label:
	var label := UiStyle.label(text, 16, UiStyle.MUTED)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 600
	return label


static func _firewall_hint() -> Label:
	return _hint("If Windows asks whether to let the game through the firewall, click Allow.")


static func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	return row


static func _field(placeholder: String, width: float) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = placeholder
	field.custom_minimum_size = Vector2(width, 48)
	field.add_theme_font_size_override(&"font_size", 20)
	return field


static func _small_button(text: String, on_pressed: Callable) -> Button:
	var button := UiStyle.button(text, on_pressed)
	button.custom_minimum_size.x = 120
	return button
