extends SceneTree
## Builds assets/animations/fighter_animations.res: the one animation library
## every fighter is posed from (see FighterAnimator for which clip plays when).
##
## Run it again after changing the clip lists below:
##   godot --headless --path . --script res://tools/build_fighter_animations.gd
##
## Most clips come as they are from Quaternius' Universal Animation Library
## packs, made for the same body. Moves those packs lack (side dodges,
## strafing) are KayKit Adventurers clips retargeted onto the body.
## Every clip gets its hip drift removed, because the simulation moves the
## fighter: an attack that lunges a metre forward would otherwise swing the
## sword past where the hit is actually checked.

const Retarget := preload("res://tools/animation_retarget.gd")

const OUTPUT := "res://assets/animations/fighter_animations.res"
const BODY := "res://assets/characters/quaternius/Superhero_Male_FullBody.gltf"
## Where bone tracks point, relative to the body scene's root.
const TRACK_PREFIX := "Armature/Skeleton3D"

const UAL_CLIPS := {
	"res://assets/animations/source/UAL1_Standard.glb": [
		&"Sword_Idle", &"Jog_Fwd", &"Sword_Attack", &"Hit_Chest", &"Hit_Head", &"Death01",
	],
	"res://assets/animations/source/UAL2_Standard.glb": [
		&"Sword_Regular_A", &"Sword_Regular_B", &"Sword_Block", &"Melee_Hook", &"Sword_Dash_RM",
		&"Shield_OneShot", &"Idle_Shield_Break", &"Hit_Knockback", &"LayToIdle",
	],
}

const KAYKIT_SOURCE := "res://assets/models/kaykit/Knight.glb"
const KAYKIT_TRACK_PREFIX := "Rig/Skeleton3D"
const KAYKIT_CLIPS: Array[StringName] = [
	&"Dodge_Forward", &"Dodge_Backward", &"Dodge_Left", &"Dodge_Right",
	&"Running_Strafe_Left", &"Running_Strafe_Right",
]
## Retargeted clips hold the fingers as they are in this clip and time.
const GRIP_CLIP := &"Sword_Idle"
const GRIP_TIME := 0.5


func _initialize() -> void:
	var body: Node = (load(BODY) as PackedScene).instantiate()
	var skeleton: Skeleton3D = body.get_node(TRACK_PREFIX)
	var library := AnimationLibrary.new()

	for path: String in UAL_CLIPS:
		var pack: Node = (load(path) as PackedScene).instantiate()
		var player: AnimationPlayer = pack.find_children("*", "AnimationPlayer", true, false)[0]
		for clip_name: StringName in UAL_CLIPS[path]:
			if not player.has_animation(clip_name):
				_fail("%s has no clip %s" % [path, clip_name])
				return
			var clip := player.get_animation(clip_name).duplicate(true) as Animation
			_pin_hips(clip, skeleton)
			library.add_animation(clip_name, clip)
		pack.free()

	var grip := _finger_pose(library.get_animation(GRIP_CLIP), skeleton)
	var kaykit: Node = (load(KAYKIT_SOURCE) as PackedScene).instantiate()
	var kaykit_skeleton: Skeleton3D = kaykit.get_node(KAYKIT_TRACK_PREFIX)
	var kaykit_player: AnimationPlayer = kaykit.find_children("*", "AnimationPlayer", true, false)[0]
	for clip_name in KAYKIT_CLIPS:
		var clip := Retarget.bake(kaykit_player.get_animation(clip_name), kaykit_skeleton,
				KAYKIT_TRACK_PREFIX, skeleton, TRACK_PREFIX, grip)
		_pin_hips(clip, skeleton)
		library.add_animation(clip_name, clip)
	kaykit.free()
	body.free()

	var error := ResourceSaver.save(library, OUTPUT, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		_fail("could not save %s (error %d)" % [OUTPUT, error])
		return
	print("Saved %d clips to %s" % [library.get_animation_list().size(), OUTPUT])
	quit()


## Keeps the hips over the feet: removes their horizontal movement (in the
## skeleton's space) and keeps the vertical part (crouching, lying down).
func _pin_hips(clip: Animation, skeleton: Skeleton3D) -> void:
	var pelvis := skeleton.find_bone("pelvis")
	var track := clip.find_track(NodePath("%s:pelvis" % TRACK_PREFIX), Animation.TYPE_POSITION_3D)
	if track == -1:
		return
	var parent := skeleton.get_bone_global_rest(skeleton.get_bone_parent(pelvis))
	var rest := skeleton.get_bone_global_rest(pelvis).origin
	for key in clip.track_get_key_count(track):
		var position: Vector3 = parent * (clip.track_get_key_value(track, key) as Vector3)
		position.x = rest.x
		position.z = rest.z
		clip.track_set_key_value(track, key, parent.affine_inverse() * position)


## Local rotations of every finger bone in [param clip] at [constant GRIP_TIME].
func _finger_pose(clip: Animation, skeleton: Skeleton3D) -> Dictionary:
	var pose := {}
	for bone in skeleton.get_bone_count():
		var bone_name := skeleton.get_bone_name(bone)
		for finger in ["thumb", "index", "middle", "ring", "pinky"]:
			if bone_name.begins_with(finger):
				pose[bone_name] = Retarget.local_pose(clip, skeleton, TRACK_PREFIX, bone, GRIP_TIME) \
						.basis.get_rotation_quaternion()
	return pose


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
