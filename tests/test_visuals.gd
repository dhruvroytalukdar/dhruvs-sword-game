extends TestCase
## Fighter models and animations: every fighter builds, and animations follow
## the simulation (the blade reaches the target on the impact tick).

const PROFILES: Array[String] = [
	"res://data/fighters/knight.tres",
	"res://data/fighters/ronin.tres",
	"res://data/fighters/warlord.tres",
	"res://data/fighters/training_dummy.tres",
]


static func _visuals(fighter: Fighter) -> FighterVisuals:
	return fighter.get_node("Visuals") as FighterVisuals


## Poses both fighters for the current tick, as the game does after a tick.
func _animate() -> void:
	_visuals(a).animator.update(DT)
	_visuals(b).animator.update(DT)


func _meshes_on_layer(fighter: Fighter, layer: int) -> int:
	var count := 0
	for node in _visuals(fighter).model.find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).layers == layer and (node as MeshInstance3D).is_visible_in_tree():
			count += 1
	return count


func test_every_fighter_has_a_solid_and_a_see_through_copy() -> void:
	for path in PROFILES:
		var fighter := respawn(1, path)
		var solid := _meshes_on_layer(fighter, ViewLayers.solid(1))
		var ghost := _meshes_on_layer(fighter, ViewLayers.ghost(1))
		check(solid >= 7, "%s: solid model has its meshes (%d)" % [path, solid])
		check_eq(ghost, solid, "%s: every mesh has a see-through copy" % path)


func test_every_fighter_holds_one_sword() -> void:
	for path in PROFILES:
		var fighter := respawn(1, path)
		var hand := _visuals(fighter).model.skeleton.get_node("handslot_r")
		var held := hand.find_children("*", "MeshInstance3D", true, false)
		# One solid and one see-through copy of the sword.
		check_eq(held.size(), 2, "%s: meshes in the right hand" % path)
		var off_hand := _visuals(fighter).model.skeleton.get_node("handslot_l")
		check_eq(off_hand.get_child_count(), 0, "%s: nothing in the left hand" % path)


func test_cameras_show_own_ghost_and_opponent_solid() -> void:
	var mask := ViewLayers.camera_mask(0)
	check(mask & ViewLayers.ghost(0) != 0, "player 1 sees their own see-through copy")
	check(mask & ViewLayers.solid(0) == 0, "player 1 does not see their own solid copy")
	check(mask & ViewLayers.solid(1) != 0, "player 1 sees the opponent solid")
	check(mask & ViewLayers.ghost(1) == 0, "player 1 does not see the opponent's see-through copy")
	check(mask & 1 != 0, "player 1 sees the arena")


func test_blade_reaches_target_on_impact_tick() -> void:
	place(2.0)
	for stance: Combat.Dir in [Combat.Dir.LEFT, Combat.Dir.TOP, Combat.Dir.RIGHT]:
		for button: StringName in [&"light", &"heavy"]:
			a.reset_state()
			b.reset_state()
			events.clear()
			step(1, press(button, stance))
			step_until(func() -> bool: return not strikes().is_empty())
			_animate()
			var swing := FighterAnimator.swing_for(a.move, stance)
			var label := "%s from %s" % [button, Combat.dir_name(stance)]
			check_eq(_visuals(a).animator.action_clip(), swing.clip, label + ": clip")
			check(is_equal_approx(_visuals(a).animator.action_time(), swing.contact), label + ": blade at the target on impact")


func test_knockdown_falls_and_gets_up() -> void:
	place(1.5)
	step(1, press(&"guard_break"))
	step_until(func() -> bool: return b.state == Fighter.State.KNOCKDOWN)
	step(3)
	_animate()
	check_eq(_visuals(b).animator.action_clip(), &"Lie_Down", "falls down when thrown")
	step_until(func() -> bool: return b.timed_progress() > 0.9)
	_animate()
	check_eq(_visuals(b).animator.action_clip(), &"Lie_StandUp", "gets back up before the knockdown ends")


func test_dodge_plays_in_its_direction() -> void:
	place(2.0)
	var back := press(&"dodge")
	step(1, back)
	_animate()
	check_eq(_visuals(a).animator.action_clip(), &"Dodge_Backward", "no direction dodges back")
	step_until(func() -> bool: return a.state == Fighter.State.IDLE)
	var left := press(&"dodge")
	left.move = Vector2(-1, 0)
	step(1, left)
	_animate()
	check_eq(_visuals(a).animator.action_clip(), &"Dodge_Left", "dodge left")
