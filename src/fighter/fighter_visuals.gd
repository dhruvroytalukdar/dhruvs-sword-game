class_name FighterVisuals
extends Node3D
## Draws a [Fighter]: its animated model ([FighterModel] posed by
## [FighterAnimator]), the guard arrows, and hit and exhaustion effects.
##
## This node only reads the simulation; it never changes it.

# Guard indicator colours.
const COLOR_IDLE_SIDE := Color(1, 1, 1, 0.1)
const COLOR_GUARD_DOWN := Color(1, 1, 1, 0.35)
const COLOR_GUARD_UP := Color(0.55, 0.8, 1.0, 0.95)
const COLOR_PARRY := Color(1.0, 0.85, 0.2, 1.0)
const COLOR_ATTACK := Color(1.0, 0.15, 0.1, 1.0)
const COLOR_UNBLOCKABLE := Color(0.8, 0.3, 1.0, 1.0)

var fighter: Fighter
var model: FighterModel
var animator: FighterAnimator

var _arrows := {}
var _flash := 0.0
var _last_state := -1
var _last_ticks_run := 0


func _ready() -> void:
	fighter = get_parent() as Fighter
	model = FighterModel.new()
	model.name = "Model"
	add_child(model)
	model.setup(fighter.profile, fighter.player_index)
	animator = FighterAnimator.new(fighter, model)
	_build_guard_indicator()
	animator.update(0.0)


# Runs at the simulation rate, after the fighters have been ticked.
func _physics_process(delta: float) -> void:
	if fighter == null:
		return
	# Poses freeze when the simulation does (hit stop, pause menu).
	var advanced := fighter.ticks_run != _last_ticks_run
	_last_ticks_run = fighter.ticks_run
	var sim_delta := delta if advanced else 0.0
	animator.update(sim_delta)
	_update_effects(sim_delta)
	_update_guard_indicator()


func _update_effects(delta: float) -> void:
	if fighter.state != _last_state:
		_last_state = fighter.state
		if fighter.state == Fighter.State.HITSTUN or fighter.state == Fighter.State.DEAD:
			_flash = 1.0
	_flash = maxf(0.0, _flash - delta * 7.0)
	model.set_flash(_flash)
	model.set_dim(1.0 if fighter.is_exhausted() else 0.0)
	# The blade glows as a strike is about to land.
	var glow := 0.0
	if fighter.is_in_windup():
		glow = clampf((fighter.windup_progress() - 0.6) / 0.4, 0.0, 1.0)
	model.set_blade_glow(glow)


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


func _build_guard_indicator() -> void:
	var places := {
		Combat.Dir.LEFT: [Vector3(-0.8, 1.45, 0), PI / 2],
		Combat.Dir.TOP: [Vector3(0, 2.25, 0), 0.0],
		Combat.Dir.RIGHT: [Vector3(0.8, 1.45, 0), -PI / 2],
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
