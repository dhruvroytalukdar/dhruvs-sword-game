class_name InputSource
extends RefCounted
## Base class for anything that drives a fighter: keyboard and mouse,
## gamepad, the training dummy, and in step 2 the network.
##
## Call [method sample] every physics tick, even during hit stop, so short
## taps are never lost. Call [method take_intent] on the ticks the fighter
## actually simulates.

var _pending := FighterIntent.new()
var _previous := {}


func sample() -> void:
	var now := FighterIntent.new()
	_read(now)
	_pending.merge(now)


## Returns everything sampled since the last call.
func take_intent() -> FighterIntent:
	var intent := _pending
	_pending = FighterIntent.new()
	_pending.move = intent.move
	_pending.guard_held = intent.guard_held
	return intent


## Subclasses fill [param intent] from their device. Called once per sample.
func _read(_intent: FighterIntent) -> void:
	pass


## True only on the sample where [param held] turns from false to true.
func _edge(id: StringName, held: bool) -> bool:
	var was: bool = _previous.get(id, false)
	_previous[id] = held
	return held and not was
