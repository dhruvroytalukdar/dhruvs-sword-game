extends RefCounted
## Bakes clips made for the KayKit Adventurers rig onto the fighters' body
## (the Quaternius / UE mannequin rig).
##
## Both rigs rest in a T-pose facing +Z, so each mapped bone copies how much
## its source bone turned away from the T-pose, measured in skeleton space.
## Bones with no source (neck, clavicles, middle spine) keep their rest pose
## relative to their parent. The hips move by the source's hip offset scaled
## to the taller body.

## KayKit bone -> body bone.
const BONE_MAP := {
	"hips": "pelvis", "spine": "spine_01", "chest": "spine_03", "head": "Head",
	"upperarm.l": "upperarm_l", "lowerarm.l": "lowerarm_l", "wrist.l": "hand_l",
	"upperarm.r": "upperarm_r", "lowerarm.r": "lowerarm_r", "wrist.r": "hand_r",
	"upperleg.l": "thigh_l", "lowerleg.l": "calf_l", "foot.l": "foot_l", "toes.l": "ball_l",
	"upperleg.r": "thigh_r", "lowerleg.r": "calf_r", "foot.r": "foot_r", "toes.r": "ball_r",
}
const SAMPLES_PER_SECOND := 30.0


## Returns [param source_clip] (for [param source], with tracks under
## [param source_prefix]) baked for [param target], with tracks under
## [param target_prefix]. [param held] maps target bone names to local
## rotations held for the whole clip (finger curls, which KayKit lacks).
static func bake(source_clip: Animation, source: Skeleton3D, source_prefix: String,
		target: Skeleton3D, target_prefix: String, held: Dictionary) -> Animation:
	var out := Animation.new()
	out.length = source_clip.length
	out.loop_mode = source_clip.loop_mode
	var source_rest := global_pose(null, source, "", 0.0)
	var target_rest := global_pose(null, target, "", 0.0)

	var source_of := {}
	var rotation_tracks := {}
	for source_name: String in BONE_MAP:
		var bone := target.find_bone(BONE_MAP[source_name])
		source_of[bone] = source.find_bone(source_name)
		rotation_tracks[bone] = _add_track(out, Animation.TYPE_ROTATION_3D, target_prefix, BONE_MAP[source_name])
	var hips := source.find_bone("hips")
	var pelvis := target.find_bone("pelvis")
	var hips_track := _add_track(out, Animation.TYPE_POSITION_3D, target_prefix, "pelvis")
	var height_ratio := target_rest[pelvis].origin.y / source_rest[hips].origin.y
	for bone_name: String in held:
		var track := _add_track(out, Animation.TYPE_ROTATION_3D, target_prefix, bone_name)
		out.rotation_track_insert_key(track, 0.0, held[bone_name])

	var samples := int(ceil(source_clip.length * SAMPLES_PER_SECOND))
	for sample in samples + 1:
		var time := minf(sample / SAMPLES_PER_SECOND, source_clip.length)
		var source_pose := global_pose(source_clip, source, source_prefix, time)
		var target_pose: Array[Transform3D] = []
		target_pose.resize(target.get_bone_count())
		for bone in target.get_bone_count():
			var parent := target.get_bone_parent(bone)
			var parent_pose := target_pose[parent] if parent != -1 else Transform3D.IDENTITY
			var local := target.get_bone_rest(bone)
			if source_of.has(bone):
				var from: int = source_of[bone]
				var turn := source_pose[from].basis.get_rotation_quaternion() \
						* source_rest[from].basis.get_rotation_quaternion().inverse()
				var rotation := turn * target_rest[bone].basis.get_rotation_quaternion()
				var origin := (parent_pose * local).origin
				if bone == pelvis:
					origin = target_rest[bone].origin + (source_pose[from].origin - source_rest[from].origin) * height_ratio
				local = parent_pose.affine_inverse() * Transform3D(Basis(rotation), origin)
				out.rotation_track_insert_key(rotation_tracks[bone], time, local.basis.get_rotation_quaternion())
				if bone == pelvis:
					out.position_track_insert_key(hips_track, time, local.origin)
			target_pose[bone] = parent_pose * local
	return out


## Every bone's skeleton-space transform in [param clip] at [param time], or
## the rest pose when [param clip] is null.
static func global_pose(clip: Animation, skeleton: Skeleton3D, prefix: String, time: float) -> Array[Transform3D]:
	var pose: Array[Transform3D] = []
	pose.resize(skeleton.get_bone_count())
	for bone in skeleton.get_bone_count():
		var local := local_pose(clip, skeleton, prefix, bone, time) if clip else skeleton.get_bone_rest(bone)
		var parent := skeleton.get_bone_parent(bone)
		pose[bone] = pose[parent] * local if parent != -1 else local
	return pose


## [param bone]'s transform relative to its parent in [param clip] at
## [param time]; the rest pose for anything the clip does not animate.
static func local_pose(clip: Animation, skeleton: Skeleton3D, prefix: String, bone: int, time: float) -> Transform3D:
	var rest := skeleton.get_bone_rest(bone)
	var path := NodePath("%s:%s" % [prefix, skeleton.get_bone_name(bone)])
	var rotation := rest.basis.get_rotation_quaternion()
	var origin := rest.origin
	var rotation_track := clip.find_track(path, Animation.TYPE_ROTATION_3D)
	if rotation_track != -1:
		rotation = clip.rotation_track_interpolate(rotation_track, time)
	var position_track := clip.find_track(path, Animation.TYPE_POSITION_3D)
	if position_track != -1:
		origin = clip.position_track_interpolate(position_track, time)
	return Transform3D(Basis(rotation), origin)


static func _add_track(clip: Animation, type: Animation.TrackType, prefix: String, bone_name: String) -> int:
	var track := clip.add_track(type)
	clip.track_set_path(track, NodePath("%s:%s" % [prefix, bone_name]))
	return track
