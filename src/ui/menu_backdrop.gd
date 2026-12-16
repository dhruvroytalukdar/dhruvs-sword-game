class_name MenuBackdrop
extends Node3D
## The living scene behind the menus: the fighters standing in the castle
## courtyard at sunset, breathing, twirling their swords now and then, while
## the camera drifts slowly around them.
##
## Menus are drawn on the left, so the fighters stand right of centre. Call
## [method focus_fighter] to turn the camera to one of them (the online lobby
## does this for the fighter you pick).

const ARENA := "res://src/arenas/castle_courtyard.tscn"
const IDLE := &"Sword_Idle"
## Clips a fighter may show off with now and then.
const FLOURISHES: Array[StringName] = [&"Sword_Regular_A", &"Sword_Regular_B", &"Melee_Hook", &"Sword_Attack"]
const FLOURISH_SPEED := 0.75
const FADE := 0.25
## Where each fighter stands (x, z) and how far it turns from the camera.
const SPOTS := [Vector3(-1.7, 0.0, 0.5), Vector3(0.0, 0.0, 0.0), Vector3(1.7, 0.0, 0.5)]
const TURNS := [0.45, 0.15, -0.2]

## How far the group sits right of the screen's centre, in metres.
@export var screen_offset := 2.5
@export var camera_distance := 8.8

var _camera: Camera3D
var _fighters: Array[Dictionary] = []
var _time := 0.0
## The point the camera looks at, and where it is heading.
var _look := Vector3.ZERO
var _look_target := Vector3.ZERO
var _distance := 0.0
var _distance_target := 0.0


func _ready() -> void:
	add_child((load(ARENA) as PackedScene).instantiate())
	var ids: Array = MatchConfig.FIGHTERS.keys()
	for i in ids.size():
		_add_fighter(ids[i], SPOTS[i % SPOTS.size()], TURNS[i % TURNS.size()], i)

	_add_lights()

	_camera = Camera3D.new()
	_camera.fov = 38.0
	_camera.cull_mask = ViewLayers.spectator_mask()
	add_child(_camera)
	_camera.current = true
	_look_target = Vector3(-screen_offset, 1.35, 0.2)
	_look = _look_target
	_distance_target = camera_distance
	_distance = _distance_target
	_update_camera(0.0)


func _process(delta: float) -> void:
	_time += delta
	for fighter in _fighters:
		_animate(fighter, delta)
	_update_camera(delta)


## Turns the camera to the fighter [param id] (see [constant MatchConfig.FIGHTERS]),
## or back to the whole group when [param id] is empty.
func focus_fighter(id: StringName) -> void:
	for fighter in _fighters:
		if fighter.id == id:
			var spot: Vector3 = fighter.model.position
			_look_target = Vector3(spot.x - screen_offset * 0.55, 1.2, spot.z)
			_distance_target = camera_distance * 0.62
			return
	_look_target = Vector3(-screen_offset, 1.35, 0.2)
	_distance_target = camera_distance


## A warm key light from the front left and an orange rim light from behind,
## so the fighters stand out from the courtyard.
func _add_lights() -> void:
	var key := SpotLight3D.new()
	key.light_color = Color(1.0, 0.82, 0.62)
	key.light_energy = 6.0
	key.spot_range = 20.0
	key.spot_angle = 30.0
	key.shadow_enabled = true
	add_child(key)
	key.look_at_from_position(Vector3(-5.0, 4.5, 7.0), Vector3(0.0, 1.0, 0.3))
	var rim := OmniLight3D.new()
	rim.light_color = Color(1.0, 0.5, 0.2)
	rim.light_energy = 4.0
	rim.omni_range = 7.0
	rim.position = Vector3(0.5, 2.6, -2.8)
	add_child(rim)


func _add_fighter(id: StringName, spot: Vector3, turn: float, index: int) -> void:
	var model := FighterModel.new()
	add_child(model)
	model.setup(MatchConfig.fighter_profile(id), 0)
	model.hide_outline()
	model.position = spot
	# Models face -Z; turn them towards the camera.
	model.rotation.y = PI + turn
	_fighters.append({
		id = id,
		model = model,
		sampler = PoseSampler.new(model.skeleton, FighterModel.ANIMATIONS, model.skeleton_path),
		idle_offset = index * 0.55,
		idle_speed = 0.9 + 0.08 * index,
		clip = &"",
		clip_time = 0.0,
		next_flourish = 3.0 + index * 2.7,
	})


func _animate(fighter: Dictionary, delta: float) -> void:
	var sampler: PoseSampler = fighter.sampler
	sampler.begin()
	sampler.mix(IDLE, fighter.idle_offset + _time * fighter.idle_speed, 1.0)

	if fighter.clip == &"" and _time >= fighter.next_flourish:
		fighter.clip = FLOURISHES[randi() % FLOURISHES.size()]
		fighter.clip_time = 0.0
	if fighter.clip != &"":
		fighter.clip_time += delta * FLOURISH_SPEED
		var length := sampler.clip_length(fighter.clip)
		var time: float = fighter.clip_time
		var weight := minf(time / FADE, (length - time) / FADE)
		sampler.mix(fighter.clip, time, clampf(weight, 0.0, 1.0))
		if time >= length:
			fighter.clip = &""
			fighter.next_flourish = _time + randf_range(5.0, 9.0)
	sampler.apply()


func _update_camera(delta: float) -> void:
	var blend := 1.0 - exp(-delta * 2.5) if delta > 0.0 else 1.0
	_look = _look.lerp(_look_target, blend)
	_distance = lerpf(_distance, _distance_target, blend)
	# A slow sway around the fighters, a little above eye level.
	var angle := sin(_time * 0.11) * 0.22
	var offset := Vector3(sin(angle), 0.0, cos(angle)) * _distance
	_camera.position = _look + offset + Vector3(0.0, -0.25 + 0.08 * sin(_time * 0.17), 0.0)
	_camera.look_at(_look, Vector3.UP)
