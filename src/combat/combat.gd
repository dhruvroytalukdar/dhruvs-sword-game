class_name Combat
## Shared combat enums and helpers.
##
## The whole combat simulation runs on fixed physics ticks (60 per second) so
## that it is deterministic. That keeps it easy to test, and it is what the
## rollback netcode needs in step 2. Durations are written in milliseconds for
## readability and converted to ticks with [method ms_to_ticks].

## The side an attack comes from, and the side a guard covers.
enum Dir { LEFT, TOP, RIGHT }

## What happened when an attack reached its impact frame.
enum Outcome { WHIFF, HIT, BLOCKED, PARRIED, DODGED }

const TICKS_PER_SECOND := 60
const TICK_SECONDS := 1.0 / TICKS_PER_SECOND


static func ms_to_ticks(ms: float) -> int:
	return maxi(1, roundi(ms * TICKS_PER_SECOND / 1000.0))


static func dir_name(dir: Dir) -> String:
	return Dir.keys()[dir]


## The side of the defender that an attack from [param stance] hits:
## a swing from the attacker's left lands on the defender's right.
static func mirror(stance: Dir) -> Dir:
	match stance:
		Dir.LEFT:
			return Dir.RIGHT
		Dir.RIGHT:
			return Dir.LEFT
		_:
			return Dir.TOP


static func outcome_name(outcome: Outcome) -> String:
	return Outcome.keys()[outcome]


## Picks a guard direction from a 2D vector in screen space (y points down),
## e.g. a mouse flick or the right stick. Returns -1 when the vector is too
## small or points down.
static func dir_from_vector(v: Vector2, min_length: float) -> int:
	if v.length() < min_length or v.y > absf(v.x):
		return -1
	if -v.y > absf(v.x):
		return Dir.TOP
	return Dir.LEFT if v.x < 0.0 else Dir.RIGHT
