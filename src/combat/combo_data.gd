class_name ComboData
extends Resource
## A combo: a sequence of actions that, when completed, swaps the last
## action for a stronger finisher move.
##
## Sequence tokens:
##   "L" / "H"        any light / heavy attack
##   "L@TOP", "H@LEFT" ... an attack from that side only
##   "PARRY"          a successful parry
##   "FEINT"          a cancelled heavy
##   "GB"             a guard break attempt
##   "THROW"          a landed guard break throw
##   "DODGE_F"        a forward dodge

@export var id: StringName
@export var display_name := ""
@export var sequence: PackedStringArray
## The move used for the last step of the sequence.
@export var finisher: MoveData
## When true the chain resets after the finisher. Set to false for combos that
## a longer combo builds on (Riposte Flurry's first hit).
@export var ends_chain := true


## True when the end of [param chain] matches this combo's sequence.
func matches(chain: PackedStringArray) -> bool:
	if chain.size() < sequence.size():
		return false
	var offset := chain.size() - sequence.size()
	for i in sequence.size():
		if not token_matches(sequence[i], chain[offset + i]):
			return false
	return true


static func token_matches(pattern: String, token: String) -> bool:
	return token == pattern or token.begins_with(pattern + "@")


const TOKEN_NAMES := {
	"L": "Light", "H": "Heavy", "H@TOP": "Top heavy", "PARRY": "Parry",
	"FEINT": "Feint", "GB": "Guard break", "THROW": "Throw", "DODGE_F": "Dodge forward",
}


## The inputs as words, e.g. "Light, Light, Heavy".
func describe_sequence() -> String:
	var words := PackedStringArray()
	for token in sequence:
		words.append(TOKEN_NAMES.get(token, token))
	return ", ".join(words)
