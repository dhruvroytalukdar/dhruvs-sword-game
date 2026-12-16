class_name DuelMatch
extends Node3D
## Runs one match: loads the arena, spawns both fighters, feeds input to the
## simulation every physics tick, and handles rounds, hit stop and the end of
## the match. Used for the local split-screen duel, the training arena and
## online matches.
##
## The match is split in two halves:
## [br]- The simulation ([method simulate_tick]): fighters, hit stop, rounds
##   and stats. It only depends on the inputs it is given, and
##   [method save_state] / [method load_state] can rewind it. Online play
##   replays ticks with it when a late input arrives (see [OnlineDriver]).
## [br]- Presentation (banners, sounds, sparks, results): it follows the
##   simulation's state, so it never shows a replayed moment twice.

enum Phase { INTRO, FIGHTING, ROUND_OVER, MATCH_OVER }

const FIGHTER_SCENE := preload("res://src/fighter/fighter.tscn")
const INTRO_TICKS := 110
const ROUND_OVER_TICKS := 150
## Effects of events this many ticks old are no longer shown (online, a late
## input can reveal a hit that already happened a few ticks ago).
const LATE_EVENT_TICKS := 12

var config: MatchConfig
var fighters: Array[Fighter] = []
var sources: Array[InputSource] = []
var cameras: Array[FollowCamera] = []
var hud: Hud

# --- Simulation state (saved and restored by save_state/load_state). ---
var stats: Array[MatchStats] = [MatchStats.new(), MatchStats.new()]
var round_number := 0
var round_winner := -1
var phase: Phase = Phase.INTRO
var phase_tick := 0
## Ticks simulated since the match started, including hit stop.
var match_tick := 0
## While above zero the fighters are frozen for impact (hit stop).
var hitstop_ticks := 0
## Inputs received during hit stop, applied when the fighters move again.
var _held_back: Array[FighterIntent] = [FighterIntent.new(), FighterIntent.new()]

var _feedback: CombatFeedback
var _results: ResultsScreen
var _training: TrainingPanel
var _pause: PauseMenu
var _dummy: DummySource
var _online: OnlineDriver
var _spawns: Array[Transform3D] = []
var _shown_phase := ""
var _shown_events := {}
var _newest_tick_shown := 0


func _ready() -> void:
	config = Router.match_config if Router.match_config != null else MatchConfig.local_duel()
	_load_arena()
	_spawn_fighters()
	_build_views()
	_build_ui()
	_assign_inputs()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	InputHub.device_first_used.connect(_on_device_first_used)
	if config.is_training():
		_start_training()
		Music.play_menu()
	else:
		_start_round()
		Music.play_fight()
	if config.is_online():
		_online = OnlineDriver.new(self)
		add_child(_online)


func _physics_process(_delta: float) -> void:
	if _online != null:
		_online.step()
	else:
		for source in sources:
			source.sample()
		simulate_tick([sources[0].take_intent(), sources[1].take_intent()])
	_update_mouse_capture()


func _process(_delta: float) -> void:
	if _online != null and not _online.started:
		return  # Online: the round starts once both computers are ready.
	_present_phase()


func _unhandled_input(event: InputEvent) -> void:
	if config.is_online() and event.is_action_pressed(&"training_toggle_help"):
		_online.toggle_details()
		get_viewport().set_input_as_handled()
	if not config.is_training():
		return
	if event.is_action_pressed(&"training_next_mode"):
		_dummy.next_mode()
		_training.set_dummy_mode(_dummy.mode_name())
		fighters[1].reset_state()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"training_toggle_help"):
		_training.toggle_help()
		get_viewport().set_input_as_handled()


## The fighter this computer's player controls (online), or player 1.
func local_fighter() -> Fighter:
	return fighters[config.local_player]


func is_paused_by_menu() -> bool:
	return _pause != null and _pause.is_open()


# --- Simulation ----------------------------------------------------------------

## Advances the whole match by one tick with one intent per player.
func simulate_tick(intents: Array) -> void:
	match_tick += 1
	phase_tick += 1
	_advance_phase()
	for i in fighters.size():
		_held_back[i].merge(intents[i])
	if hitstop_ticks > 0:
		hitstop_ticks -= 1
		return
	for i in fighters.size():
		var intent: FighterIntent = _held_back[i]
		_held_back[i] = FighterIntent.new()
		if phase != Phase.FIGHTING:
			intent = _held_only(intent)
		fighters[i].tick(intent, Combat.TICK_SECONDS)
	if phase == Phase.FIGHTING and not config.is_training():
		_check_round_over()


## The match's whole simulation state as plain values.
func save_state() -> Array:
	var stat_values := []
	for stat in stats:
		stat_values.append([stat.hits, stat.damage, stat.blocks, stat.parries, stat.throws, stat.combos, stat.rounds_won])
	return [
		round_number, round_winner, phase, phase_tick, match_tick, hitstop_ticks,
		[InputCodec.encode(_held_back[0]), InputCodec.encode(_held_back[1])],
		stat_values,
		fighters[0].save_state(), fighters[1].save_state(),
	]


func load_state(saved: Array) -> void:
	round_number = saved[0]
	round_winner = saved[1]
	phase = saved[2]
	phase_tick = saved[3]
	match_tick = saved[4]
	hitstop_ticks = saved[5]
	for i in 2:
		_held_back[i] = InputCodec.decode(saved[6][i])
		var values: Array = saved[7][i]
		var stat := stats[i]
		stat.hits = values[0]
		stat.damage = values[1]
		stat.blocks = values[2]
		stat.parries = values[3]
		stat.throws = values[4]
		stat.combos = values[5]
		stat.rounds_won = values[6]
	fighters[0].load_state(saved[8])
	fighters[1].load_state(saved[9])


func _start_training() -> void:
	_reset_fighters()
	_set_phase(Phase.FIGHTING)
	_training.set_dummy_mode(_dummy.mode_name())


func _start_round() -> void:
	round_number += 1
	round_winner = -1
	_reset_fighters()
	_set_phase(Phase.INTRO)


func _reset_fighters() -> void:
	for i in fighters.size():
		fighters[i].global_transform = _spawns[i]
		fighters[i].reset_state()
		_held_back[i] = FighterIntent.new()
	hitstop_ticks = 0


func _advance_phase() -> void:
	match phase:
		Phase.INTRO:
			if phase_tick >= INTRO_TICKS:
				_set_phase(Phase.FIGHTING)
		Phase.ROUND_OVER:
			if phase_tick >= ROUND_OVER_TICKS:
				_next_round_or_finish()


func _check_round_over() -> void:
	for i in fighters.size():
		if fighters[i].is_dead():
			round_winner = 1 - i
			stats[round_winner].rounds_won += 1
			_set_phase(Phase.ROUND_OVER)
			return


func _next_round_or_finish() -> void:
	for stat in stats:
		if stat.rounds_won >= config.rounds_to_win:
			_set_phase(Phase.MATCH_OVER)
			return
	_start_round()


func _set_phase(new_phase: Phase) -> void:
	phase = new_phase
	phase_tick = 0


## Before a round starts and after it ends, players can only hold guard.
static func _held_only(intent: FighterIntent) -> FighterIntent:
	var held := FighterIntent.new()
	held.guard_held = intent.guard_held
	held.guard_dir = intent.guard_dir
	return held


func _on_combat_event(kind: StringName, data: Dictionary) -> void:
	var fighter: Fighter = data.fighter
	var tuning := fighter.tuning
	match kind:
		&"strike":
			var move: MoveData = data.move
			var defender: Fighter = data.defender
			match data.outcome:
				Combat.Outcome.HIT:
					var hitstop_ms := tuning.hitstop_heavy_hit_ms if move.is_heavy else tuning.hitstop_hit_ms
					_hitstop(tuning.ticks(hitstop_ms))
					stats[fighter.player_index].hits += 1
					stats[fighter.player_index].damage += move.damage * fighter.profile.damage_mult
					if data.combo != null:
						stats[fighter.player_index].combos += 1
				Combat.Outcome.BLOCKED:
					_hitstop(tuning.ticks(tuning.hitstop_block_ms))
					stats[defender.player_index].blocks += 1
				Combat.Outcome.PARRIED:
					_hitstop(tuning.ticks(tuning.hitstop_parry_ms))
					stats[defender.player_index].parries += 1
		&"guard_break_landed":
			if data.combo != null:
				stats[fighter.player_index].combos += 1
		&"thrown":
			stats[fighter.player_index].throws += 1
	if _should_show(kind, data):
		_show_event(kind, data)


func _hitstop(ticks: int) -> void:
	hitstop_ticks = maxi(hitstop_ticks, ticks)


# --- Presentation --------------------------------------------------------------

## Shows each combat event once: replayed ticks (online) produce the same
## events again, and only new or changed ones are shown.
func _should_show(kind: StringName, data: Dictionary) -> bool:
	if match_tick < _newest_tick_shown - LATE_EVENT_TICKS:
		return false
	var fighter: Fighter = data.fighter
	var key := "%d|%s|%d|%d" % [match_tick, kind, fighter.player_index, data.get("outcome", -1)]
	if _shown_events.has(key):
		return false
	_shown_events[key] = match_tick
	_newest_tick_shown = maxi(_newest_tick_shown, match_tick)
	if _shown_events.size() > 200:
		for old_key in _shown_events.keys():
			if _shown_events[old_key] < match_tick - 120:
				_shown_events.erase(old_key)
	return true


func _show_event(kind: StringName, data: Dictionary) -> void:
	_feedback.show_event(kind, data)
	var fighter: Fighter = data.fighter
	match kind:
		&"strike":
			if data.outcome == Combat.Outcome.PARRIED:
				hud.show_callout(data.defender.player_index, "Parry!")
			if data.outcome == Combat.Outcome.HIT and data.combo != null:
				hud.show_callout(fighter.player_index, data.combo.display_name + "!")
		&"guard_break_landed":
			if data.combo != null:
				hud.show_callout(fighter.player_index, data.combo.display_name + "!")
		&"exhausted":
			hud.show_callout(fighter.player_index, "Exhausted")


## Banners, sounds and screens for round changes. They follow the state, so
## they stay right even when online play rewinds a few ticks.
func _present_phase() -> void:
	var key := "%d:%d" % [round_number, phase]
	if key == _shown_phase or config.is_training():
		return
	var previous := _shown_phase
	_shown_phase = key
	hud.set_round_wins(stats[0].rounds_won, stats[1].rounds_won)
	match phase:
		Phase.INTRO:
			hud.show_banner("Round %d" % round_number, 1.4)
			Sfx.play(&"gong", -2.0, 0.0)
			for camera in cameras:
				camera.snap()
		Phase.FIGHTING:
			if previous.ends_with(":%d" % Phase.INTRO):
				hud.show_banner("Fight!", 0.8)
		Phase.ROUND_OVER:
			hud.show_banner("%s wins the round" % _player_name(round_winner), 2.0)
			Sfx.play(&"round_end", 0.0, 0.0)
		Phase.MATCH_OVER:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			Sfx.play(&"gong", 0.0, 0.0)
			var winner := 0 if stats[0].rounds_won >= config.rounds_to_win else 1
			var names: Array[String] = [_player_name(0), _player_name(1)]
			_results.show_results(winner, stats, fighters, names, config.is_online())


func _player_name(index: int) -> String:
	if config.is_online():
		return "You" if index == config.local_player else "Your friend"
	return "Player %d" % (index + 1)


func _update_mouse_capture() -> void:
	var want_capture := phase != Phase.MATCH_OVER and not get_tree().paused and not is_paused_by_menu()
	var mode := Input.MOUSE_MODE_CAPTURED if want_capture else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode


# --- Setup ---------------------------------------------------------------------

func _load_arena() -> void:
	var arena: Node3D = load(config.arena_path).instantiate()
	add_child(arena)
	for marker_name in ["Spawn1", "Spawn2"]:
		var marker := arena.get_node_or_null(marker_name) as Node3D
		_spawns.append(marker.global_transform if marker != null else Transform3D.IDENTITY)


func _spawn_fighters() -> void:
	for i in 2:
		var fighter: Fighter = FIGHTER_SCENE.instantiate()
		fighter.name = "Player%d" % (i + 1)
		fighter.player_index = i
		fighter.profile = config.fighter_profiles[i]
		fighter.can_die = not config.is_training()
		add_child(fighter)
		fighter.global_transform = _spawns[i]
		fighters.append(fighter)
	fighters[0].opponent = fighters[1]
	fighters[1].opponent = fighters[0]
	for fighter in fighters:
		fighter.combat_event.connect(_on_combat_event)


## One over-the-shoulder view per player at this computer: split screen for
## the local duel, full screen in training and online.
func _build_views() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override(&"separation", 4)
	layer.add_child(row)

	var viewers: Array[int] = [0, 1]
	if config.is_training():
		viewers = [0]
	elif config.is_online():
		viewers = [config.local_player]
	for i in viewers:
		var container := SubViewportContainer.new()
		container.stretch = true
		container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(container)
		var viewport := SubViewport.new()
		viewport.msaa_3d = Viewport.MSAA_2X
		viewport.audio_listener_enable_3d = false
		container.add_child(viewport)
		var camera := FollowCamera.new()
		camera.target = fighters[i]
		# Your own fighter is see-through; the opponent is solid and outlined.
		camera.cull_mask = ViewLayers.camera_mask(i)
		viewport.add_child(camera)
		camera.current = true
		cameras.append(camera)


func _build_ui() -> void:
	hud = Hud.new()
	add_child(hud)
	var titles: Array[String] = []
	for i in fighters.size():
		var title := "Player %d · %s" % [i + 1, fighters[i].profile.display_name]
		if config.is_training():
			title = "You" if i == 0 else fighters[i].profile.display_name
		elif config.is_online():
			title = "%s · %s" % [_player_name(i), fighters[i].profile.display_name]
		titles.append(title)
	var split_screen := cameras.size() > 1
	hud.setup(fighters, titles, split_screen, not config.is_training())

	_feedback = CombatFeedback.new()
	_feedback.cameras = cameras
	_feedback.hud = hud
	add_child(_feedback)
	for fighter in fighters:
		_feedback.watch(fighter)

	_pause = PauseMenu.new()
	add_child(_pause)

	_results = ResultsScreen.new()
	add_child(_results)

	if config.is_training():
		_training = TrainingPanel.new()
		add_child(_training)
		_training.watch(fighters[0])


## Player 1 uses keyboard and mouse (plus a gamepad if there are two);
## player 2 uses a gamepad. In training and online, every device controls
## this computer's player.
func _assign_inputs() -> void:
	var pads := Input.get_connected_joypads()
	sources.clear()
	if config.is_training() or config.is_online():
		var devices: Array[InputSource] = [KeyboardMouseSource.new()]
		for pad in pads:
			devices.append(GamepadSource.new(pad))
		var everything := CompositeSource.new(devices)
		if config.is_training():
			sources.append(everything)
			_dummy = DummySource.new(fighters[1])
			sources.append(_dummy)
		else:
			sources = [InputSource.new(), InputSource.new()]
			sources[config.local_player] = everything
		return
	if pads.size() >= 2:
		var p1_devices: Array[InputSource] = [KeyboardMouseSource.new(), GamepadSource.new(pads[0])]
		sources.append(CompositeSource.new(p1_devices))
		sources.append(GamepadSource.new(pads[1]))
	elif pads.size() == 1:
		sources.append(KeyboardMouseSource.new())
		sources.append(GamepadSource.new(pads[0]))
	else:
		sources.append(KeyboardMouseSource.new())
		sources.append(InputSource.new())
		hud.toast("Connect a controller for player 2", 6.0)


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if not connected:
		return
	if config.is_training() or config.is_online():
		(sources[config.local_player] as CompositeSource).sources.append(GamepadSource.new(device))
	elif not (sources[1] is GamepadSource):
		sources[1] = GamepadSource.new(device)
		hud.toast("Controller connected: it controls player 2", 3.0)


func _on_device_first_used(kind: StringName) -> void:
	if config.is_training():
		InputHub.pending_first_uses.erase(kind)  # Already in the right place.
	else:
		hud.toast("First time with %s? Try the training arena from the main menu." % InputHub.device_label(kind), 5.0)
