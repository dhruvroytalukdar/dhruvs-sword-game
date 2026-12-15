class_name PoseSampler
extends RefCounted
## Reads bone poses straight from [Animation] clips and mixes them into one
## pose for a [Skeleton3D].
##
## [FighterAnimator] uses this instead of an AnimationPlayer for two reasons:
## clips can be layered per body part (legs walking while the arms hold a
## guard), and every clip can be set to an exact time computed from the combat
## simulation, so a sword visibly lands on the tick the hit is resolved, even
## when a clip is played backwards or the simulation is rolled back online.
##
## Usage each frame: [method begin], then [method mix] once per layer from the
## bottom up, then [method apply].

var skeleton: Skeleton3D

## Bones that change how the model looks (skinned or carrying an attachment,
## plus their parents). Only these are sampled and written.
var _bones := PackedInt32Array()
var _root_bone := -1
var _clips := {}
var _rest_positions := PackedVector3Array()
var _rest_rotations: Array[Quaternion] = []
var _positions := PackedVector3Array()
var _rotations: Array[Quaternion] = []


class Clip:
	var animation: Animation
	var length := 0.0
	var looped := false
	## Track index per entry of PoseSampler._bones, or -1.
	var position_tracks := PackedInt32Array()
	var rotation_tracks := PackedInt32Array()


## [param animations] is where clips are looked up by name (the model's own
## AnimationPlayer). [param track_prefix] is the node path that bone tracks
## use, e.g. "Rig/Skeleton3D".
func _init(target: Skeleton3D, animations: AnimationMixer, track_prefix: String) -> void:
	skeleton = target
	_find_visible_bones()
	_root_bone = skeleton.find_bone("root")
	for bone in _bones:
		_rest_positions.append(skeleton.get_bone_rest(bone).origin)
		_rest_rotations.append(skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())
	_positions = _rest_positions.duplicate()
	_rotations = _rest_rotations.duplicate()
	for clip_name in animations.get_animation_list():
		_clips[StringName(clip_name)] = _index_clip(animations.get_animation(clip_name), track_prefix)


func has_clip(clip: StringName) -> bool:
	return _clips.has(clip)


func clip_length(clip: StringName) -> float:
	return (_clips[clip] as Clip).length


## Starts a new pose from the skeleton's rest pose.
func begin() -> void:
	for i in _bones.size():
		_positions[i] = _rest_positions[i]
		_rotations[i] = _rest_rotations[i]


## Blends [param clip] at [param time] seconds over the pose built so far.
## [param weight] 1 replaces it. [param mask], if given, scales the weight per
## bone (indexed by skeleton bone index) to affect only part of the body.
func mix(clip: StringName, time: float, weight: float, mask := PackedFloat32Array()) -> void:
	if weight <= 0.001:
		return
	var data: Clip = _clips.get(clip)
	if data == null:
		push_warning("Missing animation clip: %s" % clip)
		return
	if data.looped:
		time = fposmod(time, data.length)
	else:
		time = clampf(time, 0.0, data.length)
	var animation := data.animation
	for i in _bones.size():
		var w := weight
		if not mask.is_empty():
			w *= mask[_bones[i]]
			if w <= 0.001:
				continue
		var rotation_track := data.rotation_tracks[i]
		if rotation_track != -1:
			var rotation := animation.rotation_track_interpolate(rotation_track, time)
			_rotations[i] = rotation if w >= 0.999 else _rotations[i].slerp(rotation, w)
		var position_track := data.position_tracks[i]
		if position_track != -1:
			var position := animation.position_track_interpolate(position_track, time)
			_positions[i] = position if w >= 0.999 else _positions[i].lerp(position, w)


## Writes the mixed pose to the skeleton.
func apply() -> void:
	for i in _bones.size():
		skeleton.set_bone_pose_position(_bones[i], _positions[i])
		skeleton.set_bone_pose_rotation(_bones[i], _rotations[i])


## A per-bone weight array that is 1 for [param bone_names] and everything
## below them, for use as a [method mix] mask.
func make_mask(bone_names: Dictionary) -> PackedFloat32Array:
	var mask := PackedFloat32Array()
	mask.resize(skeleton.get_bone_count())
	for bone in skeleton.get_bone_count():
		var current := bone
		while current != -1:
			var bone_name := skeleton.get_bone_name(current)
			if bone_names.has(bone_name):
				mask[bone] = bone_names[bone_name]
				break
			current = skeleton.get_bone_parent(current)
	return mask


func _find_visible_bones() -> void:
	var needed := {}
	for child in skeleton.find_children("*", "MeshInstance3D", true, false):
		var skin := (child as MeshInstance3D).skin
		if skin == null:
			continue
		for bind in skin.get_bind_count():
			var bone := skin.get_bind_bone(bind)
			if bone == -1:
				bone = skeleton.find_bone(skin.get_bind_name(bind))
			needed[bone] = true
	for child in skeleton.find_children("*", "BoneAttachment3D", true, false):
		needed[skeleton.find_bone((child as BoneAttachment3D).bone_name)] = true
	# Parents move their children, so they are needed too.
	for bone in needed.keys():
		var parent := skeleton.get_bone_parent(bone)
		while parent != -1:
			needed[parent] = true
			parent = skeleton.get_bone_parent(parent)
	needed.erase(-1)
	var sorted := needed.keys()
	sorted.sort()
	_bones = PackedInt32Array(sorted)


func _index_clip(animation: Animation, track_prefix: String) -> Clip:
	var data := Clip.new()
	data.animation = animation
	data.length = animation.length
	data.looped = animation.loop_mode != Animation.LOOP_NONE
	for bone in _bones:
		var path := NodePath("%s:%s" % [track_prefix, skeleton.get_bone_name(bone)])
		var rotation_track := animation.find_track(path, Animation.TYPE_ROTATION_3D)
		var position_track := animation.find_track(path, Animation.TYPE_POSITION_3D)
		# The root bone's movement is ignored: the simulation moves the body.
		if bone == _root_bone:
			position_track = -1
		data.rotation_tracks.append(rotation_track)
		data.position_tracks.append(position_track)
	return data
