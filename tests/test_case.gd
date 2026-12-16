class_name TestCase
extends RefCounted
## Base class for tests: builds two fighters facing each other, steps the
## simulation tick by tick, and records combat events and failures.

const FIGHTER_SCENE := preload("res://src/fighter/fighter.tscn")
const DT := 1.0 / 60.0

var failures: PackedStringArray = []
## Every combat event as [kind, data].
var events: Array = []
var a: Fighter
var b: Fighter
var _world: Node3D


func setup(root: Node) -> void:
	_world = Node3D.new()
	root.add_child(_world)
	a = _spawn(0, Vector3(0, 0, 1.0))
	b = _spawn(1, Vector3(0, 0, -1.0))
	a.opponent = b
	b.opponent = a


func teardown() -> void:
	_world.queue_free()


## Puts the fighters [param distance] metres apart.
func place(distance: float) -> void:
	a.global_position = Vector3(0, 0, distance / 2.0)
	b.global_position = Vector3(0, 0, -distance / 2.0)


## Advances both fighters. [param intent_a]/[param intent_b] are used on the
## first tick only (presses); later ticks repeat just their held guard.
func step(ticks: int = 1, intent_a: FighterIntent = null, intent_b: FighterIntent = null) -> void:
	for i in ticks:
		a.tick(_for_tick(intent_a, i), DT)
		b.tick(_for_tick(intent_b, i), DT)


## Steps until [param condition] is true or [param limit] ticks pass.
func step_until(condition: Callable, limit: int = 300, held_a: FighterIntent = null, held_b: FighterIntent = null) -> bool:
	for i in limit:
		if condition.call():
			return true
		step(1, held_a, held_b)
	return condition.call()


## An intent with one button pressed and optional guard.
static func press(button: StringName, guard_dir: int = -1, guard_held: bool = false) -> FighterIntent:
	var intent := FighterIntent.new()
	if button != &"":
		intent.set(button, true)
	intent.guard_dir = guard_dir
	intent.guard_held = guard_held
	return intent


static func guarding(side: Combat.Dir) -> FighterIntent:
	return press(&"", side, true)


func strikes() -> Array:
	return events.filter(func(e: Array) -> bool: return e[0] == &"strike")


func last_outcome() -> int:
	var all := strikes()
	return -1 if all.is_empty() else all.back()[1].outcome


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func check_eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		failures.append("%s: expected %s, got %s" % [message, expected, actual])


## Replaces fighter [param index] (0 is a, 1 is b) with one using
## [param profile_path], at the same place.
func respawn(index: int, profile_path: String) -> Fighter:
	var old := a if index == 0 else b
	var fighter := _spawn(index, old.global_position, profile_path)
	old.free()
	if index == 0:
		a = fighter
	else:
		b = fighter
	a.opponent = b
	b.opponent = a
	return fighter


func _spawn(index: int, at: Vector3, profile_path := "res://data/fighters/gladiator.tres") -> Fighter:
	var fighter: Fighter = FIGHTER_SCENE.instantiate()
	fighter.player_index = index
	fighter.profile = load(profile_path)
	_world.add_child(fighter)
	fighter.global_position = at
	fighter.combat_event.connect(func(kind: StringName, data: Dictionary) -> void: events.append([kind, data]))
	return fighter


static func _for_tick(intent: FighterIntent, i: int) -> FighterIntent:
	if intent == null:
		return FighterIntent.new()
	if i == 0:
		return intent
	var held := FighterIntent.new()
	held.guard_held = intent.guard_held
	held.move = intent.move
	return held
