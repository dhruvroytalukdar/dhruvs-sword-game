class_name DuelMatch
extends Node3D
## Runs one match: loads the arena, spawns both fighters, feeds input to the
## simulation every physics tick, and handles rounds, hit stop and the end of
## the match. Used for the local split-screen duel and the training arena.

enum Phase { INTRO, FIGHTING, ROUND_OVER, MATCH_OVER }

const FIGHTER_SCENE := preload("res://src/fighter/fighter.tscn")
const INTRO_TICKS := 110
const ROUND_OVER_TICKS := 150

var config: MatchConfig
var fighters: Array[Fighter] = []
var sources: Array[InputSource] = []
var cameras: Array[FollowCamera] = []
var stats: Array[MatchStats] = [MatchStats.new(), MatchStats.new()]
var round_number := 0
var phase: Phase = Phase.INTRO
var phase_tick := 0
## While above zero the simulation is frozen for impact (hit stop).
var hitstop_ticks := 0

var hud: Hud
var _feedback: CombatFeedback
var _results: ResultsScreen
var _training: TrainingPanel
var _dummy: DummySource
var _spawns: Array[Transform3D] = []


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
	else:
		_start_round()


func _physics_process(delta: float) -> void:
	for source in sources:
		source.sample()
	phase_tick += 1
	_advance_phase()
	if hitstop_ticks > 0:
		hitstop_ticks -= 1
		return
	for i in fighters.size():
		var intent := sources[i].take_intent()
		if phase != Phase.FIGHTING:
			intent = _held_only(intent)
		fighters[i].tick(intent, delta)
	if phase == Phase.FIGHTING and not config.is_training():
		_check_round_over()
	_update_mouse_capture()


func _unhandled_input(event: InputEvent) -> void:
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


## One over-the-shoulder view per human player: split screen for the local
## duel, full screen in training.
func _build_views() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override(&"separation", 4)
	layer.add_child(row)

	var viewers := 1 if config.is_training() else 2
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
	hud.setup(fighters, config.is_training())

	_feedback = CombatFeedback.new()
	_feedback.cameras = cameras
	_feedback.hud = hud
	add_child(_feedback)
	for fighter in fighters:
		_feedback.watch(fighter)

	add_child(PauseMenu.new())

	_results = ResultsScreen.new()
	add_child(_results)

	if config.is_training():
		_training = TrainingPanel.new()
		add_child(_training)
		_training.watch(fighters[0])


## Player 1 uses keyboard and mouse (plus a gamepad if there are two);
## player 2 uses a gamepad. In training, every device controls player 1.
func _assign_inputs() -> void:
	var pads := Input.get_connected_joypads()
	sources.clear()
	if config.is_training():
		var devices: Array[InputSource] = [KeyboardMouseSource.new()]
		for pad in pads:
			devices.append(GamepadSource.new(pad))
		sources.append(CompositeSource.new(devices))
		_dummy = DummySource.new(fighters[1])
		sources.append(_dummy)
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
	if config.is_training():
		(sources[0] as CompositeSource).sources.append(GamepadSource.new(device))
	elif not (sources[1] is GamepadSource):
		sources[1] = GamepadSource.new(device)
		hud.toast("Controller connected: it controls player 2", 3.0)


func _on_device_first_used(kind: StringName) -> void:
	if config.is_training():
		InputHub.pending_first_uses.erase(kind)  # Already in the right place.
	else:
		hud.toast("First time with %s? Try the training arena from the main menu." % InputHub.device_label(kind), 5.0)


# --- Rounds --------------------------------------------------------------------

func _start_training() -> void:
	_reset_fighters()
	_set_phase(Phase.FIGHTING)
	_training.set_dummy_mode(_dummy.mode_name())


func _start_round() -> void:
	round_number += 1
	_reset_fighters()
	_set_phase(Phase.INTRO)
	hud.show_banner("Round %d" % round_number, 1.4)
	Sfx.play(&"gong", -2.0, 0.0)


func _reset_fighters() -> void:
	for i in fighters.size():
		fighters[i].global_transform = _spawns[i]
		fighters[i].reset_state()
	for camera in cameras:
		camera.snap()
	hitstop_ticks = 0


func _advance_phase() -> void:
	match phase:
		Phase.INTRO:
			if phase_tick >= INTRO_TICKS:
				_set_phase(Phase.FIGHTING)
				hud.show_banner("Fight!", 0.8)
		Phase.ROUND_OVER:
			if phase_tick >= ROUND_OVER_TICKS:
				_next_round_or_finish()


func _check_round_over() -> void:
	for i in fighters.size():
		if fighters[i].is_dead():
			var winner := 1 - i
			stats[winner].rounds_won += 1
			hud.set_round_wins(stats[0].rounds_won, stats[1].rounds_won)
			hud.show_banner("Player %d wins the round" % (winner + 1), 2.0)
			Sfx.play(&"round_end", 0.0, 0.0)
			_set_phase(Phase.ROUND_OVER)
			return


func _next_round_or_finish() -> void:
	for i in stats.size():
		if stats[i].rounds_won >= config.rounds_to_win:
			_set_phase(Phase.MATCH_OVER)
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			Sfx.play(&"gong", 0.0, 0.0)
			_results.show_results(i, stats, fighters)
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


# --- Combat events -------------------------------------------------------------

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
						_on_combo(fighter, data.combo)
				Combat.Outcome.BLOCKED:
					_hitstop(tuning.ticks(tuning.hitstop_block_ms))
					stats[defender.player_index].blocks += 1
				Combat.Outcome.PARRIED:
					_hitstop(tuning.ticks(tuning.hitstop_parry_ms))
					stats[defender.player_index].parries += 1
					hud.show_callout(defender.player_index, "Parry!")
		&"guard_break_landed":
			if data.combo != null:
				_on_combo(fighter, data.combo)
		&"thrown":
			stats[fighter.player_index].throws += 1
		&"exhausted":
			hud.show_callout(fighter.player_index, "Exhausted")


func _on_combo(fighter: Fighter, combo: ComboData) -> void:
	stats[fighter.player_index].combos += 1
	hud.show_callout(fighter.player_index, combo.display_name + "!")


func _hitstop(ticks: int) -> void:
	hitstop_ticks = maxi(hitstop_ticks, ticks)


func _update_mouse_capture() -> void:
	var want_capture := phase != Phase.MATCH_OVER and not get_tree().paused
	var mode := Input.MOUSE_MODE_CAPTURED if want_capture else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode
