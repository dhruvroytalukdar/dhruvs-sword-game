class_name NetStatsPanel
extends PanelContainer
## The connection section: signal-strength bars, ping, jitter and packet loss
## in both directions, with a graph of the last 30 seconds.
##
## Compact, it is one line ("Good · 48 ms · 0% loss"). Detailed, it adds a
## row per number and the graph. During a match it also shows how often the
## game had to correct a guess about your friend's input (rollbacks).

## Shows every number and the graph instead of one line.
var detailed := false:
	set(value):
		detailed = value
		if _details != null:
			_details.visible = value
			_hint.text = _hint_text()
## In a match: the netcode, for the rollback rows.
var session: RollbackSession
## Text after the compact line, telling how to show or hide the details.
var toggle_hint := ""

var _bars: SignalBars
var _summary: Label
var _hint: Label
var _details: VBoxContainer
var _values := {}
var _graph: ConnectionGraph
var _next_refresh_msec := 0
var _rollbacks_before := 0
var _rollback_rate := 0.0
var _rate_started_msec := 0


func _ready() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.55)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	add_theme_stylebox_override(&"panel", style)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 6)
	add_child(column)

	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 10)
	column.add_child(line)
	_bars = SignalBars.new()
	line.add_child(_bars)
	_summary = UiStyle.label("", 18)
	line.add_child(_summary)
	_hint = UiStyle.label("", 14, UiStyle.MUTED)
	_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(_hint)

	_details = VBoxContainer.new()
	_details.visible = detailed
	column.add_child(_details)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 24)
	_details.add_child(grid)
	var rows := [
		["strength", "Connection"],
		["ping", "Ping (there and back)"],
		["jitter", "Jitter (ping changes)"],
		["loss_in", "Packet loss, friend to you"],
		["loss_out", "Packet loss, you to friend"],
		["route", "Route"],
	]
	if session != null:
		rows.append_array([
			["delay", "Input delay"],
			["rollbacks", "Corrections (rollbacks)"],
			["resyncs", "Out-of-sync repairs"],
		])
	for row: Array in rows:
		grid.add_child(UiStyle.label(row[1], 16, UiStyle.MUTED))
		var value := UiStyle.label("-", 16)
		grid.add_child(value)
		_values[row[0]] = value
	_graph = ConnectionGraph.new()
	_details.add_child(_graph)
	var legend := UiStyle.label("Last 30 s: ping (line), packet loss (red)", 13, UiStyle.MUTED)
	_details.add_child(legend)
	_hint.text = _hint_text()
	_rate_started_msec = Time.get_ticks_msec()
	_refresh()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now < _next_refresh_msec:
		return
	_next_refresh_msec = now + 250
	_refresh()


func _refresh() -> void:
	var stats := Online.stats
	var quality := stats.quality()
	_bars.level = quality
	var color := _quality_color(quality)
	_bars.color = color
	if quality == NetStats.Quality.NONE:
		_summary.text = "Connecting..." if Online.is_connected_to_friend() else "Not connected"
	else:
		_summary.text = "%s · %d ms · %s loss" % [stats.quality_name(), roundi(stats.rtt_ms),
				_percent(maxf(stats.loss_in, stats.loss_out))]
	_summary.add_theme_color_override(&"font_color", color)
	if not detailed:
		return
	_set_value("strength", stats.quality_name(), color)
	_set_value("ping", "-" if stats.rtt_ms < 0.0 else "%d ms" % roundi(stats.rtt_ms))
	_set_value("jitter", "%d ms" % roundi(stats.jitter_ms))
	_set_value("loss_in", _percent(stats.loss_in), _loss_color(stats.loss_in))
	_set_value("loss_out", _percent(stats.loss_out), _loss_color(stats.loss_out))
	_set_value("route", Online.route_name())
	if session != null:
		_update_rollback_rate()
		_set_value("delay", "%d ticks (%d ms)" % [RollbackSession.INPUT_DELAY,
				roundi(RollbackSession.INPUT_DELAY * RollbackSession.TICK_MSEC)])
		_set_value("rollbacks", "%.1f per second, longest %d ticks" % [_rollback_rate, session.largest_rollback])
		_set_value("resyncs", str(session.resyncs))
	_graph.queue_redraw()


func _update_rollback_rate() -> void:
	var now := Time.get_ticks_msec()
	var seconds := (now - _rate_started_msec) / 1000.0
	if seconds < 2.0:
		return
	_rollback_rate = (session.rollbacks - _rollbacks_before) / seconds
	_rollbacks_before = session.rollbacks
	_rate_started_msec = now


func _set_value(key: String, text: String, color: Color = UiStyle.TEXT) -> void:
	var label: Label = _values.get(key)
	if label == null:
		return
	label.text = text
	label.add_theme_color_override(&"font_color", color)


func _hint_text() -> String:
	if toggle_hint.is_empty():
		return ""
	return "(%s: %s)" % [toggle_hint, "hide details" if detailed else "details"]


static func _percent(share: float) -> String:
	return "%.1f%%" % (share * 100.0) if share > 0.0 else "0%"


static func _quality_color(quality: NetStats.Quality) -> Color:
	match quality:
		NetStats.Quality.EXCELLENT, NetStats.Quality.GOOD:
			return UiStyle.DONE
		NetStats.Quality.FAIR:
			return UiStyle.STAMINA
		NetStats.Quality.POOR:
			return UiStyle.HEALTH
	return UiStyle.MUTED


static func _loss_color(share: float) -> Color:
	if share >= 0.05:
		return UiStyle.HEALTH
	if share >= 0.01:
		return UiStyle.STAMINA
	return UiStyle.TEXT


## Four bars like a phone's signal indicator.
class SignalBars extends Control:
	var level := 0:
		set(value):
			level = value
			queue_redraw()
	var color := Color.WHITE

	func _init() -> void:
		custom_minimum_size = Vector2(30, 22)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var bar_width := 5.0
		for i in 4:
			var height := 6.0 + i * 5.0
			var rect := Rect2(i * (bar_width + 2.0), size.y - height, bar_width, height)
			draw_rect(rect, color if i < level else Color(1, 1, 1, 0.18))


## Ping over time as a line, packet loss as red columns.
class ConnectionGraph extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(320, 70)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.05))
		var stats := Online.stats
		var count := NetStats.HISTORY_SIZE
		var step := size.x / (count - 1)
		var offset := count - stats.rtt_history.size()
		for i in stats.loss_history.size():
			var loss := stats.loss_history[i]
			if loss > 0.0:
				var height := minf(loss * 4.0, 1.0) * size.y  # 25% loss fills it.
				draw_rect(Rect2((offset + i) * step - 1.5, size.y - height, 3.0, height), Color(0.9, 0.25, 0.2, 0.8))
		var top := 150.0
		for rtt in stats.rtt_history:
			top = maxf(top, rtt * 1.1)
		var points := PackedVector2Array()
		for i in stats.rtt_history.size():
			points.append(Vector2((offset + i) * step, size.y - stats.rtt_history[i] / top * size.y))
		if points.size() >= 2:
			draw_polyline(points, Color(0.55, 0.85, 1.0), 2.0, true)
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(4, 13), "%d ms" % roundi(top), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.5))
