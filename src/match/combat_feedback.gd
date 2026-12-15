class_name CombatFeedback
extends Node3D
## Turns combat events into sound, sparks, camera shake and screen flashes.
## Purely cosmetic: nothing here affects the simulation.

const SPARK_HIT := Color(1.0, 0.35, 0.25)
const SPARK_BLOCK := Color(1.0, 0.75, 0.35)
const SPARK_PARRY := Color(1.0, 0.95, 0.7)

## Height of the blades when they meet (the fighters' chest).
const CONTACT_HEIGHT := 1.05

var cameras: Array[FollowCamera] = []
var hud: Hud

var _fighters: Array[Fighter] = []
## Fighters whose current swing has whooshed already.
var _whooshed := {}


## Starts tracking [param fighter] for swing sounds. Its combat events are
## passed in by [DuelMatch] through [method show_event].
func watch(fighter: Fighter) -> void:
	_fighters.append(fighter)


# The whoosh plays when the blade starts its fast swing, not when the windup
# starts, so it lines up with the animation.
func _physics_process(_delta: float) -> void:
	for fighter in _fighters:
		if not fighter.is_in_windup():
			_whooshed.erase(fighter)
			continue
		if fighter.windup_progress() >= FighterAnimator.SNAP_START and not _whooshed.has(fighter):
			_whooshed[fighter] = true
			Sfx.play(&"whoosh_heavy" if fighter.move.is_heavy else &"whoosh", -4.0)


## Plays the sound and effects for one combat event.
func show_event(kind: StringName, data: Dictionary) -> void:
	var fighter: Fighter = data.fighter
	match kind:
		&"strike":
			_on_strike(data)
		&"feint":
			Sfx.play(&"feint", -2.0)
		&"dodge":
			Sfx.play(&"dodge", -3.0)
		&"guard_break_started":
			Sfx.play(&"dodge", -8.0, 0.15)
		&"guard_break_landed":
			Sfx.play(&"guard_break")
			_shake(0.25)
		&"guard_break_countered":
			Sfx.play(&"block", -2.0)
			_sparks(_between(fighter, data.attacker), SPARK_BLOCK, 14)
			_shake(0.2)
		&"thrown":
			Sfx.play(&"throw")
			_shake(0.45)
		&"exhausted":
			Sfx.play(&"exhausted", -2.0, 0.0)
		&"died":
			Sfx.play(&"hit_heavy", 2.0, 0.0)
			_shake(0.8)


func _on_strike(data: Dictionary) -> void:
	var attacker: Fighter = data.fighter
	var defender: Fighter = data.defender
	var move: MoveData = data.move
	var point := _contact_point(attacker, defender, data.side)
	match data.outcome:
		Combat.Outcome.HIT:
			Sfx.play(&"hit_heavy" if move.is_heavy else &"hit_light")
			_sparks(point, SPARK_HIT, 30 if move.is_heavy else 18)
			_shake(0.55 if move.is_heavy else 0.3)
		Combat.Outcome.BLOCKED:
			Sfx.play(&"block")
			_sparks(point, SPARK_BLOCK, 22)
			_shake(0.3 if move.is_heavy else 0.15)
		Combat.Outcome.PARRIED:
			Sfx.play(&"parry", 2.0, 0.02)
			_sparks(point, SPARK_PARRY, 45, 9.0)
			_shake(0.5)
			if hud != null:
				hud.flash(Color(1, 1, 0.9, 0.35), 0.18)


## Where the blades meet: between the fighters at chest height, on the side
## of the defender that was attacked.
func _contact_point(attacker: Fighter, defender: Fighter, side: Combat.Dir) -> Vector3:
	var point := _between(attacker, defender)
	if defender == null:
		return point
	var defender_right := defender.global_basis.x
	match side:
		Combat.Dir.LEFT:
			point -= defender_right * 0.35
		Combat.Dir.RIGHT:
			point += defender_right * 0.35
		Combat.Dir.TOP:
			point += Vector3.UP * 0.35
	return point


func _between(a: Fighter, b: Fighter) -> Vector3:
	if b == null:
		return a.global_position + Vector3.UP * CONTACT_HEIGHT
	return a.global_position.lerp(b.global_position, 0.6) + Vector3.UP * CONTACT_HEIGHT


func _shake(amount: float) -> void:
	for camera in cameras:
		camera.add_shake(amount)


func _sparks(at: Vector3, color: Color, amount: int, speed: float = 6.0) -> void:
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.emitting = false
	particles.amount = amount
	particles.lifetime = 0.35
	particles.explosiveness = 1.0
	particles.spread = 180.0
	particles.initial_velocity_min = speed * 0.4
	particles.initial_velocity_max = speed
	particles.gravity = Vector3(0, -12, 0)
	particles.scale_amount_min = 0.5
	particles.scale_amount_max = 1.0

	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.025, 0.09, 0.025)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 4.0
	mesh.material = material
	particles.mesh = mesh
	particles.particle_flag_align_y = true

	add_child(particles)
	particles.global_position = at
	particles.emitting = true
	get_tree().create_timer(particles.lifetime + 0.2).timeout.connect(particles.queue_free)
