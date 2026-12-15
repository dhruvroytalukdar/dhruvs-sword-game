class_name FollowCamera
extends Camera3D
## Over-the-shoulder camera behind one fighter, framing the opponent.
## Each local player gets one (split screen); online play will use one too.
##
## Screen directions match guard directions: flick left to guard your left,
## and an opponent's attack shown on the right of your screen must be
## blocked to the right.

@export var distance := 4.0
@export var height := 2.9
## Sideways offset, so your own fighter sits to the left of the opponent.
@export var shoulder_offset := 1.45
@export var smoothing := 9.0

var target: Fighter

var _trauma := 0.0
var _look_point := Vector3.ZERO
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	fov = 62.0


## Shakes the camera; [param amount] 0..1 adds up and fades out.
func add_shake(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


## Jumps straight to the resting position (use after teleporting fighters).
func snap() -> void:
	if target == null:
		return
	global_position = _desired_position()
	_look_point = _desired_look_point()
	look_at(_look_point, Vector3.UP)


func _process(delta: float) -> void:
	if target == null:
		return
	var weight := 1.0 - exp(-smoothing * delta)
	global_position = global_position.lerp(_desired_position(), weight)
	_look_point = _look_point.lerp(_desired_look_point(), weight)
	look_at(_look_point, Vector3.UP)
	_apply_shake(delta)


func _desired_position() -> Vector3:
	var forward := target.direction_to_opponent()
	var right := forward.cross(Vector3.UP)
	return target.global_position - forward * distance + Vector3.UP * height + right * shoulder_offset


func _desired_look_point() -> Vector3:
	var look := target.global_position + Vector3.UP * 1.2
	if target.opponent != null:
		look = look.lerp(target.opponent.global_position + Vector3.UP * 1.0, 0.75)
	return look


func _apply_shake(delta: float) -> void:
	_trauma = maxf(0.0, _trauma - delta * 1.8)
	var strength := _trauma * _trauma
	h_offset = _rng.randf_range(-1.0, 1.0) * 0.12 * strength
	v_offset = _rng.randf_range(-1.0, 1.0) * 0.12 * strength
	if strength > 0.0:
		rotate_object_local(Vector3.FORWARD, _rng.randf_range(-1.0, 1.0) * 0.03 * strength)
