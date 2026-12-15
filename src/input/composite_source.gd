class_name CompositeSource
extends InputSource
## Lets one player use several devices at once, e.g. keyboard and a gamepad
## in the training arena.

var sources: Array[InputSource] = []


func _init(list: Array[InputSource]) -> void:
	sources = list


func _read(intent: FighterIntent) -> void:
	for source in sources:
		var part := FighterIntent.new()
		source._read(part)
		intent.combine(part)
