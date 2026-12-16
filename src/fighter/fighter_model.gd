class_name FighterModel
extends Node3D
## The animated character model of one fighter, built from its
## [FighterProfile]: the body, its skin and outfit, its sword, and two copies
## of every mesh.
##
## The solid copy has a bright outline in the player's colour and is what the
## opponent sees. The see-through ghost copy is what the player sees of their
## own fighter, so it never hides the opponent. Both copies share one skeleton,
## which [FighterAnimator] poses. See [ViewLayers] for how cameras pick a copy.
##
## Bodies, outfits and hair are Quaternius models that share one skeleton (the
## Unreal mannequin's bone names), so every part follows the same animations
## from [constant ANIMATIONS].

const TEAM_COLORS: Array[Color] = [Color(0.25, 0.55, 1.0), Color(1.0, 0.28, 0.18)]
## The body is about 1.82 m tall: a body_scale of 1.0 makes it about 1.9 m.
const MODEL_SCALE := 1.045
const GHOST_ALPHA := 0.25
const GHOST_WEAPON_ALPHA := 0.65
## Outline thickness in the body's own units (before it is scaled).
const OUTLINE_THICKNESS := 0.026
const OUTLINE_SHADER := preload("res://src/fighter/outline.gdshader")
## Every fighter is posed from this library. tools/build_fighter_animations.gd
## builds it.
const ANIMATIONS: AnimationLibrary = preload("res://assets/animations/fighter_animations.res")
## Outfit pieces have a blend shape that fits them to the muscular body.
const FIT_BLEND_SHAPE := &"Size"
## The body's meshes that are hair, coloured with the profile's hair colour.
const BODY_HAIR_MESHES: Array[String] = ["Eyebrows"]
## The sword is held in this hand.
const WEAPON_BONE := "hand_r"
## Where the hand closes around the sword, as a part of its length from the
## bottom of the pommel.
const GRIP_POINT := 0.1
## Share of a skin vertex's weight that must be on covered bones to hide it.
const COVERED_WEIGHT := 0.6

## Bodies with covered skin removed, by mesh and covered bones, so each is
## only built once.
static var _trimmed_bodies := {}

var skeleton: Skeleton3D
## Node path from the body scene's root to [member skeleton]. Animation
## tracks point at bones through it.
var skeleton_path := ""
## Holds the sword; follows [constant WEAPON_BONE].
var weapon_hand: BoneAttachment3D

## Our own copies of the materials, so colour effects can change them.
var _body_materials: Array[BaseMaterial3D] = []
var _ghost_materials: Array[BaseMaterial3D] = []
var _weapon_materials: Array[BaseMaterial3D] = []
## Each material's colour before the tint and dimming.
var _base_colors := {}
var _tint := Color.WHITE
var _flash := 0.0
var _dim := 0.0


## Builds the model for [param profile]; [param player] picks the outline
## colour and render layers.
func setup(profile: FighterProfile, player: int) -> void:
	_tint = profile.tint
	var body: Node3D = profile.body.instantiate()
	add_child(body)
	# Bodies face +Z; fighters face -Z.
	body.rotation.y = PI
	body.scale = Vector3.ONE * MODEL_SCALE * profile.body_scale
	skeleton = body.find_children("*", "Skeleton3D", true, false)[0]
	skeleton_path = String(body.get_path_to(skeleton))

	var colors := {}
	_dress(profile, colors)
	var weapons := _arm(profile)
	_build_copies(weapons, colors, player)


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
	for material in _body_materials + _weapon_materials:
		material.albedo_color = _shade(material)
	for material in _ghost_materials:
		material.albedo_color = Color(_shade(material), GHOST_ALPHA)


## Removes the coloured outline (for menus, where nobody is an opponent).
func hide_outline() -> void:
	for material in _body_materials + _weapon_materials:
		material.next_pass = null


## Makes the blade glow as a strike is about to land; [param amount] 0..1.
func set_blade_glow(amount: float) -> void:
	for material in _weapon_materials:
		material.emission_energy_multiplier = amount * 2.5


func _shade(material: BaseMaterial3D) -> Color:
	var base: Color = _base_colors.get(material, Color.WHITE)
	return (base * _tint).darkened(_dim * 0.45)


# --- Building ----------------------------------------------------------------

## Puts on the profile's skin, hair colour and outfit. Fills [param colors]
## with the colour each mesh is multiplied by.
func _dress(profile: FighterProfile, colors: Dictionary) -> void:
	var skin_mesh := _skin_mesh()
	if profile.skin != null:
		var material := skin_mesh.get_active_material(0).duplicate() as BaseMaterial3D
		material.albedo_texture = profile.skin
		skin_mesh.set_surface_override_material(0, material)
	if not profile.covered_bones.is_empty():
		skin_mesh.mesh = _trimmed(skin_mesh, profile.covered_bones)
	for mesh_name in BODY_HAIR_MESHES:
		var hair := skeleton.get_node_or_null(mesh_name)
		if hair != null:
			colors[hair] = profile.hair_color

	for part in profile.outfit:
		var scene: Node = part.scene.instantiate()
		for node in scene.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			if not part.meshes.is_empty() and not part.meshes.has(String(mesh.name)):
				continue
			mesh.get_parent().remove_child(mesh)
			mesh.owner = null
			skeleton.add_child(mesh)
			mesh.skeleton = NodePath("..")
			var fit := mesh.find_blend_shape_by_name(FIT_BLEND_SHAPE)
			if fit != -1:
				mesh.set_blend_shape_value(fit, 1.0)
			colors[mesh] = (profile.hair_color if part.is_hair else Color.WHITE) * part.color
		scene.free()


## The body's skin: its mesh with the most vertices.
func _skin_mesh() -> MeshInstance3D:
	var best: MeshInstance3D = null
	var most := -1
	for node in skeleton.find_children("*", "MeshInstance3D", false, false):
		var mesh := node as MeshInstance3D
		var count := 0
		for surface in mesh.mesh.get_surface_count():
			count += (mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		if count > most:
			most = count
			best = mesh
	return best


## [param skin]'s mesh without the triangles that move only with
## [param covered] bones (all three corners mostly weighted to them).
static func _trimmed(skin: MeshInstance3D, covered: PackedStringArray) -> ArrayMesh:
	var source := skin.mesh as ArrayMesh
	var key := "%d:%s" % [source.get_instance_id(), ",".join(covered)]
	if _trimmed_bodies.has(key):
		return _trimmed_bodies[key]
	var trimmed := ArrayMesh.new()
	trimmed.blend_shape_mode = source.blend_shape_mode
	for shape in source.get_blend_shape_count():
		trimmed.add_blend_shape(source.get_blend_shape_name(shape))
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertex_count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per_vertex := bones.size() / vertex_count
		var hidden := PackedByteArray()
		hidden.resize(vertex_count)
		for vertex in vertex_count:
			var covered_weight := 0.0
			for i in range(vertex * per_vertex, (vertex + 1) * per_vertex):
				if covered.has(String(skin.skin.get_bind_name(bones[i]))):
					covered_weight += weights[i]
			hidden[vertex] = 1 if covered_weight > COVERED_WEIGHT else 0
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for corner in range(0, indices.size(), 3):
			if hidden[indices[corner]] and hidden[indices[corner + 1]] and hidden[indices[corner + 2]]:
				continue
			kept.append(indices[corner])
			kept.append(indices[corner + 1])
			kept.append(indices[corner + 2])
		arrays[Mesh.ARRAY_INDEX] = kept
		var flags := source.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		trimmed.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays,
				source.surface_get_blend_shape_arrays(surface), {}, flags)
		trimmed.surface_set_material(surface, source.surface_get_material(surface))
	_trimmed_bodies[key] = trimmed
	return trimmed


## Puts the profile's sword in the right hand and returns its meshes. The
## blade leaves the fist on the thumb side, its edge facing the way the
## knuckles point.
func _arm(profile: FighterProfile) -> Array[MeshInstance3D]:
	weapon_hand = BoneAttachment3D.new()
	weapon_hand.name = "WeaponHand"
	weapon_hand.bone_name = WEAPON_BONE
	skeleton.add_child(weapon_hand)
	var weapons: Array[MeshInstance3D] = []
	if profile.weapon == null:
		return weapons
	var weapon: Node3D = profile.weapon.instantiate()
	weapon_hand.add_child(weapon)

	# Directions in the hand's own space, from the knuckles at rest.
	var hand := skeleton.get_bone_global_rest(skeleton.find_bone(WEAPON_BONE)).affine_inverse()
	var index := hand * _rest_origin("index_01_r")
	var pinky := hand * _rest_origin("pinky_01_r")
	var middle := hand * _rest_origin("middle_01_r")
	var blade := (index - pinky).normalized()
	var knuckles := (middle - blade * middle.dot(blade)).normalized()
	var basis := Basis(blade.cross(knuckles), blade, knuckles)

	var bounds := _bounds(weapon)
	var scale_factor := profile.weapon_length / maxf(bounds.size.y, 0.001)
	var grip := Vector3(0.0, bounds.position.y + bounds.size.y * GRIP_POINT, 0.0)
	weapon.transform = Transform3D(basis.scaled(Vector3.ONE * scale_factor),
			middle - basis * (grip * scale_factor))
	for mesh in weapon.find_children("*", "MeshInstance3D", true, false):
		weapons.append(mesh)
	return weapons


func _rest_origin(bone_name: String) -> Vector3:
	return skeleton.get_bone_global_rest(skeleton.find_bone(bone_name)).origin


## Bounding box of every mesh under [param root], in [param root]'s space.
static func _bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var to_root := Transform3D.IDENTITY
		var current: Node = mesh
		while current != root:
			to_root = (current as Node3D).transform * to_root
			current = current.get_parent()
		var part := to_root * mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


func _build_copies(weapons: Array[MeshInstance3D], colors: Dictionary, player: int) -> void:
	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	outline.set_shader_parameter(&"outline_color", TEAM_COLORS[player % TEAM_COLORS.size()])
	outline.set_shader_parameter(&"thickness", OUTLINE_THICKNESS)

	var meshes: Array[MeshInstance3D] = []
	for node in skeleton.find_children("*", "MeshInstance3D", true, false):
		meshes.append(node)

	for solid in meshes:
		var is_weapon := weapons.has(solid)
		var color: Color = colors.get(solid, Color.WHITE)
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
			_base_colors[body] = original.albedo_color * color
			body.albedo_color = _shade(body)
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
			_base_colors[see_through] = original.albedo_color * color
			see_through.albedo_color = Color(_shade(see_through), GHOST_WEAPON_ALPHA if is_weapon else GHOST_ALPHA)
			if not is_weapon:
				see_through.emission_enabled = true
				see_through.emission = Color.WHITE
				see_through.emission_energy_multiplier = 0.0
				_ghost_materials.append(see_through)
			ghost.set_surface_override_material(surface, see_through)
