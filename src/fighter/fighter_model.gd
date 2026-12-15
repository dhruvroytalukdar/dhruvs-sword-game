class_name FighterModel
extends Node3D
## The animated character model of one fighter, built from its
## [FighterProfile]: the model scene, its sword, and two copies of every mesh.
##
## The solid copy has a bright outline in the player's colour and is what the
## opponent sees. The see-through ghost copy is what the player sees of their
## own fighter, so it never hides the opponent. Both copies share one skeleton,
## which [FighterAnimator] poses. See [ViewLayers] for how cameras pick a copy.

const TEAM_COLORS: Array[Color] = [Color(0.25, 0.55, 1.0), Color(1.0, 0.28, 0.18)]
## Scales the KayKit models (about 2.5 units tall) to about 1.95 m.
const MODEL_SCALE := 0.78
const GHOST_ALPHA := 0.25
const GHOST_WEAPON_ALPHA := 0.65
const OUTLINE_THICKNESS := 0.035
const OUTLINE_SHADER := preload("res://src/fighter/outline.gdshader")
## Node path of the skeleton inside every KayKit model.
const SKELETON_PATH := "Rig/Skeleton3D"
const HAND_SLOTS: Array[String] = ["handslot_l", "handslot_r"]

var skeleton: Skeleton3D
## The model's own AnimationPlayer. It is switched off and only used as the
## library the animator reads clips from.
var animations: AnimationPlayer

## Our own copies of the materials, so colour effects can change them.
var _body_materials: Array[BaseMaterial3D] = []
var _ghost_materials: Array[BaseMaterial3D] = []
var _weapon_materials: Array[BaseMaterial3D] = []
var _tint := Color.WHITE
var _flash := 0.0
var _dim := 0.0


## Builds the model for [param profile]; [param player] picks the outline
## colour and render layers.
func setup(profile: FighterProfile, player: int) -> void:
	_tint = profile.tint
	var instance: Node3D = profile.model.instantiate()
	add_child(instance)
	# KayKit models face +Z; fighters face -Z.
	instance.rotation.y = PI
	instance.scale = Vector3.ONE * MODEL_SCALE * profile.body_scale

	skeleton = instance.get_node(SKELETON_PATH)
	animations = instance.get_node("AnimationPlayer")
	animations.active = false

	var weapons := _prepare_hands(profile)
	_build_copies(weapons, player)


## Briefly lights the fighter up when hit; [param amount] 0..1.
func set_flash(amount: float) -> void:
	if is_equal_approx(amount, _flash):
		return
	_flash = amount
	for material in _body_materials + _ghost_materials:
		material.emission_energy_multiplier = amount * 1.5


## Darkens the fighter (used while exhausted); [param amount] 0..1.
func set_dim(amount: float) -> void:
	if is_equal_approx(amount, _dim):
		return
	_dim = amount
	var color := _tint.darkened(amount * 0.45)
	for material in _body_materials + _weapon_materials:
		material.albedo_color = color
	for material in _ghost_materials:
		material.albedo_color = Color(color, GHOST_ALPHA)


## Makes the blade glow as a strike is about to land; [param amount] 0..1.
func set_blade_glow(amount: float) -> void:
	for material in _weapon_materials:
		material.emission_energy_multiplier = amount * 2.5


## Hides the model's extra hand-held parts and adds the profile's weapon.
## Returns the meshes that make up the weapon.
func _prepare_hands(profile: FighterProfile) -> Array[MeshInstance3D]:
	var weapons: Array[MeshInstance3D] = []
	for slot_name in HAND_SLOTS:
		var slot := skeleton.get_node_or_null(slot_name)
		if slot == null:
			continue
		for part in slot.get_children():
			if part is MeshInstance3D and profile.keep_hand_parts.has(String(part.name)):
				weapons.append(part)
			else:
				part.free()
	if profile.weapon != null:
		var weapon: Node3D = profile.weapon.instantiate()
		skeleton.get_node("handslot_r").add_child(weapon)
		for mesh in weapon.find_children("*", "MeshInstance3D", true, false):
			weapons.append(mesh)
	return weapons


func _build_copies(weapons: Array[MeshInstance3D], player: int) -> void:
	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	outline.set_shader_parameter(&"outline_color", TEAM_COLORS[player % TEAM_COLORS.size()])
	outline.set_shader_parameter(&"thickness", OUTLINE_THICKNESS)

	var meshes: Array[MeshInstance3D] = []
	for node in skeleton.find_children("*", "MeshInstance3D", true, false):
		meshes.append(node)

	for solid in meshes:
		var is_weapon := weapons.has(solid)
		var ghost := solid.duplicate() as MeshInstance3D
		ghost.name = String(solid.name) + "Ghost"
		solid.add_sibling(ghost)

		solid.layers = ViewLayers.solid(player)
		ghost.layers = ViewLayers.ghost(player)
		ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		for surface in solid.mesh.get_surface_count():
			var original := solid.get_active_material(surface) as BaseMaterial3D
			if original == null:
				continue
			var body := original.duplicate() as BaseMaterial3D
			body.albedo_color = _tint
			body.next_pass = outline
			body.emission_enabled = true
			body.emission_energy_multiplier = 0.0
			if is_weapon:
				body.emission = Color(1.0, 0.35, 0.15)
				_weapon_materials.append(body)
			else:
				body.emission = Color.WHITE
				_body_materials.append(body)
			solid.set_surface_override_material(surface, body)

			var see_through := original.duplicate() as BaseMaterial3D
			see_through.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			# Only the near side, or the face shows through the back of the head.
			see_through.cull_mode = BaseMaterial3D.CULL_BACK
			see_through.albedo_color = Color(_tint, GHOST_WEAPON_ALPHA if is_weapon else GHOST_ALPHA)
			if not is_weapon:
				see_through.emission_enabled = true
				see_through.emission = Color.WHITE
				see_through.emission_energy_multiplier = 0.0
				_ghost_materials.append(see_through)
			ghost.set_surface_override_material(surface, see_through)
