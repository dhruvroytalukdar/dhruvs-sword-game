class_name FighterVisuals
extends Node3D
## Draws a [Fighter] as a simple placeholder knight built from primitive
## meshes and poses it every frame from the fighter's combat state.
##
## This node only reads the simulation; it never changes it. Step 3 replaces
## the placeholder body with real animated models without touching Fighter.

const PLAYER_COLORS: Array[Color] = [Color(0.2, 0.45, 0.95), Color(0.9, 0.25, 0.2)]
const SHOULDER := Vector3(0.28, 1.45, -0.05)

# Sword poses, in fighter space (-Z is towards the opponent):
# [hand position, direction the blade points].
const RELAXED_POSE := [Vector3(0.38, 1.0, -0.35), Vector3(0.15, 0.35, -1.0)]
const GUARD_POSES := {
	Combat.Dir.LEFT: [Vector3(-0.3, 1.15, -0.5), Vector3(-0.25, 1.0, -0.35)],
	Combat.Dir.TOP: [Vector3(0.3, 1.75, -0.4), Vector3(-1.0, 0.15, -0.25)],
	Combat.Dir.RIGHT: [Vector3(0.45, 1.15, -0.5), Vector3(0.25, 1.0, -0.35)],
}
const RAISED_POSES := {
	Combat.Dir.LEFT: [Vector3(-0.55, 1.6, 0.05), Vector3(-0.8, 0.6, 0.5)],
	Combat.Dir.TOP: [Vector3(0.2, 2.05, 0.1), Vector3(0.0, 0.5, 1.0)],
	Combat.Dir.RIGHT: [Vector3(0.7, 1.6, 0.05), Vector3(0.8, 0.6, 0.5)],
}
const STRIKE_POSES := {
	Combat.Dir.LEFT: [Vector3(0.55, 1.15, -0.65), Vector3(1.0, -0.1, -0.7)],
	Combat.Dir.TOP: [Vector3(0.15, 0.95, -0.75), Vector3(0.0, -0.7, -1.0)],
	Combat.Dir.RIGHT: [Vector3(-0.45, 1.15, -0.65), Vector3(-1.0, -0.1, -0.7)],
}
const REELING_POSE := [Vector3(0.5, 1.7, 0.2), Vector3(0.6, 1.0, 0.6)]

# Guard indicator colours.
const COLOR_IDLE_SIDE := Color(1, 1, 1, 0.1)
const COLOR_GUARD_DOWN := Color(1, 1, 1, 0.35)
const COLOR_GUARD_UP := Color(0.55, 0.8, 1.0, 0.95)
const COLOR_PARRY := Color(1.0, 0.85, 0.2, 1.0)
const COLOR_ATTACK := Color(1.0, 0.15, 0.1, 1.0)
const COLOR_UNBLOCKABLE := Color(0.8, 0.3, 1.0, 1.0)

var fighter: Fighter

var _body: Node3D
var _sword: Node3D
var _arm: MeshInstance3D
var _body_material: StandardMaterial3D
var _blade_material: StandardMaterial3D
var _arrows := {}
var _hand := Vector3.ZERO
var _blade := Vector3.UP
var _lean := 0.0
var _sink := 0.0
var _flash := 0.0
var _last_state := -1


func _ready() -> void:
	fighter = get_parent() as Fighter
	_build_body()
	_build_guard_indicator()
	_hand = RELAXED_POSE[0]
	_blade = RELAXED_POSE[1].normalized()


func _process(delta: float) -> void:
	if fighter == null:
		return
	_detect_state_change()
	_pose_sword(delta)
	_pose_body(delta)
	_update_guard_indicator()


# --- Posing ------------------------------------------------------------------

func _detect_state_change() -> void:
	if fighter.state == _last_state:
		return
	_last_state = fighter.state
	if fighter.state == Fighter.State.HITSTUN or fighter.state == Fighter.State.DEAD:
		_flash = 1.0


func _pose_sword(delta: float) -> void:
	var target := _target_pose()
	var rate := 45.0 if fighter.state == Fighter.State.ATTACK else 14.0
	var weight := 1.0 - exp(-rate * delta)
	_hand = _hand.lerp(target[0], weight)
	_blade = _blade.lerp((target[1] as Vector3).normalized(), weight).normalized()

	_sword.position = _hand
	_sword.basis = Basis(Quaternion(Vector3.UP, _blade))

	var arm_vector := _hand - SHOULDER
	_arm.position = SHOULDER + arm_vector * 0.5
	_arm.basis = Basis(Quaternion(Vector3.UP, arm_vector.normalized())).scaled(Vector3(1, arm_vector.length(), 1))

	# The blade glows as a strike is about to land.
	var glow := 0.0
	if fighter.is_in_windup():
		glow = clampf((fighter.windup_progress() - 0.6) / 0.4, 0.0, 1.0)
	_blade_material.emission_energy_multiplier = glow * 2.5


func _target_pose() -> Array:
	match fighter.state:
		Fighter.State.ATTACK:
			return _attack_pose()
		Fighter.State.PARRY:
			var pose: Array = GUARD_POSES[fighter.guard_dir]
			return [pose[0] + Vector3(0, 0, -0.25), pose[1]]
		Fighter.State.STAGGERED, Fighter.State.HITSTUN:
			return REELING_POSE
		Fighter.State.IDLE, Fighter.State.BLOCKSTUN:
			return GUARD_POSES[fighter.guard_dir] if fighter.guard_up else RELAXED_POSE
		_:
			return RELAXED_POSE


func _attack_pose() -> Array:
	var stance := fighter.move_dir
	if fighter.move_impacted:
		var back_to: Array = GUARD_POSES[fighter.guard_dir] if fighter.guard_up else RELAXED_POSE
		return _lerp_pose(STRIKE_POSES[stance], back_to, smoothstep(0.0, 1.0, fighter.recovery_progress()))
	# Raise the sword for most of the windup, then swing hard into the hit.
	const RAISE_PART := 0.7
	var t := fighter.windup_progress()
	if t < RAISE_PART:
		return _lerp_pose(GUARD_POSES[stance], RAISED_POSES[stance], ease(t / RAISE_PART, 0.4))
	return _lerp_pose(RAISED_POSES[stance], STRIKE_POSES[stance], ease((t - RAISE_PART) / (1.0 - RAISE_PART), 2.5))


static func _lerp_pose(a: Array, b: Array, t: float) -> Array:
	return [(a[0] as Vector3).lerp(b[0], t), (a[1] as Vector3).lerp(b[1], t)]


func _pose_body(delta: float) -> void:
	var lean := 0.0  # Radians; positive leans back.
	var sink := 0.0
	match fighter.state:
		Fighter.State.HITSTUN:
			lean = 0.35 * (1.0 - fighter.timed_progress())
		Fighter.State.STAGGERED:
			lean = 0.45 + sin(fighter.state_tick * 0.4) * 0.08
		Fighter.State.BLOCKSTUN:
			lean = 0.1
		Fighter.State.KNOCKDOWN:
			var rising := clampf((fighter.timed_progress() - 0.75) / 0.25, 0.0, 1.0)
			lean = lerpf(1.4, 0.0, rising)
			sink = lerpf(0.35, 0.0, rising)
		Fighter.State.DEAD:
			lean = 1.45
			sink = 0.4
		Fighter.State.DODGE:
			sink = 0.25
		Fighter.State.GRABBED:
			lean = 0.2
		Fighter.State.ATTACK:
			if fighter.move.is_heavy and not fighter.move_impacted:
				lean = lerpf(0.12, -0.18, ease(fighter.windup_progress(), 3.0))
			elif not fighter.move_impacted:
				lean = -0.08 * fighter.windup_progress()
		Fighter.State.GUARD_BREAK:
			lean = -0.2
	var weight := 1.0 - exp(-16.0 * delta)
	_lean = lerpf(_lean, lean, weight)
	_sink = lerpf(_sink, sink, weight)
	_body.rotation.x = _lean
	_body.position.y = -_sink

	_flash = maxf(0.0, _flash - delta * 8.0)
	var exhausted_tint := 0.6 if fighter.is_exhausted() else 1.0
	_body_material.albedo_color = fighter.profile.body_color * exhausted_tint
	_body_material.emission_energy_multiplier = _flash * 3.0


func _update_guard_indicator() -> void:
	var alive := not fighter.is_dead()
	for side: Combat.Dir in _arrows:
		var arrow: MeshInstance3D = _arrows[side]
		arrow.visible = alive
		var color := COLOR_IDLE_SIDE
		var size := 1.0
		if side == fighter.guard_dir:
			color = COLOR_GUARD_UP if fighter.guard_up else COLOR_GUARD_DOWN
		if fighter.state == Fighter.State.PARRY and side == fighter.guard_dir:
			color = COLOR_PARRY
			size = 1.4
		if fighter.is_in_windup() and side == fighter.move_dir:
			color = COLOR_UNBLOCKABLE if fighter.move.unblockable else COLOR_ATTACK
			size = 1.2 + fighter.windup_progress() * 0.5
		(arrow.material_override as StandardMaterial3D).albedo_color = color
		arrow.scale = Vector3.ONE * size


# --- Building the placeholder model -----------------------------------------

func _build_body() -> void:
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	_body.scale = Vector3.ONE * fighter.profile.body_scale

	_body_material = StandardMaterial3D.new()
	_body_material.albedo_color = fighter.profile.body_color
	_body_material.metallic = 0.45
	_body_material.roughness = 0.45
	_body_material.emission_enabled = true
	_body_material.emission = Color.WHITE
	_body_material.emission_energy_multiplier = 0.0

	var team := StandardMaterial3D.new()
	team.albedo_color = PLAYER_COLORS[fighter.player_index % PLAYER_COLORS.size()]
	team.roughness = 0.8

	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.05, 0.06)

	for x in [-0.13, 0.13]:
		_add_capsule(_body, Vector3(x, 0.43, 0), 0.11, 0.86, _body_material)
	_add_box(_body, Vector3(0, 0.88, 0), Vector3(0.42, 0.25, 0.26), _body_material)
	_add_box(_body, Vector3(0, 1.22, 0), Vector3(0.5, 0.55, 0.3), _body_material)
	_add_box(_body, Vector3(0, 1.0, -0.16), Vector3(0.36, 0.75, 0.02), team)
	_add_sphere(_body, Vector3(0, 1.7, 0), 0.17, _body_material)
	_add_box(_body, Vector3(0, 1.72, -0.16), Vector3(0.22, 0.05, 0.04), dark)
	_add_sphere(_body, Vector3(0.3, 1.45, 0), 0.12, team)
	_add_sphere(_body, Vector3(-0.3, 1.45, 0), 0.12, team)
	_add_capsule(_body, Vector3(-0.33, 1.15, 0), 0.07, 0.6, _body_material)

	_arm = _add_capsule(_body, Vector3.ZERO, 0.07, 1.0, _body_material)

	_sword = Node3D.new()
	_sword.name = "Sword"
	_body.add_child(_sword)
	_blade_material = StandardMaterial3D.new()
	_blade_material.albedo_color = Color(0.85, 0.87, 0.9)
	_blade_material.metallic = 1.0
	_blade_material.roughness = 0.2
	_blade_material.emission_enabled = true
	_blade_material.emission = Color(1.0, 0.3, 0.15)
	_blade_material.emission_energy_multiplier = 0.0
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.75, 0.6, 0.25)
	gold.metallic = 0.8
	_add_box(_sword, Vector3(0, 0.65, 0), Vector3(0.06, 1.05, 0.015), _blade_material)
	_add_box(_sword, Vector3(0, 0.1, 0), Vector3(0.28, 0.04, 0.05), gold)
	_add_box(_sword, Vector3(0, -0.04, 0), Vector3(0.035, 0.22, 0.035), dark)


func _build_guard_indicator() -> void:
	var places := {
		Combat.Dir.LEFT: [Vector3(-0.75, 1.35, 0), PI / 2],
		Combat.Dir.TOP: [Vector3(0, 2.15, 0), 0.0],
		Combat.Dir.RIGHT: [Vector3(0.75, 1.35, 0), -PI / 2],
	}
	for side: Combat.Dir in places:
		var mesh := PrismMesh.new()
		mesh.size = Vector3(0.3, 0.22, 0.04)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.no_depth_test = true
		material.render_priority = 1
		var arrow := MeshInstance3D.new()
		arrow.name = "Guard" + Combat.dir_name(side).capitalize()
		arrow.mesh = mesh
		arrow.material_override = material
		arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arrow.position = places[side][0]
		arrow.rotation.z = places[side][1]
		add_child(arrow)
		_arrows[side] = arrow


static func _add_box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add_mesh(parent, at, mesh, material)


static func _add_sphere(parent: Node3D, at: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	return _add_mesh(parent, at, mesh, material)


static func _add_capsule(parent: Node3D, at: Vector3, radius: float, height: float, material: Material) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	return _add_mesh(parent, at, mesh, material)


static func _add_mesh(parent: Node3D, at: Vector3, mesh: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
	return instance
