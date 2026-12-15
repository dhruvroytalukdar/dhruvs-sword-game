class_name ViewLayers
## Render layers that let each player's camera draw the fighters differently.
##
## Every fighter is drawn twice: a solid copy with a bright outline and a
## see-through "ghost" copy. A player's own camera shows their own ghost and
## the opponent's solid copy, so your own body never hides what the opponent
## is doing. Everything else (arena, guard arrows, effects) is on layer 1.

const ALL := 0xFFFFF
const _SOLID_FIRST := 11
const _GHOST_FIRST := 13


## Layer bit for the solid, outlined copy of [param player].
static func solid(player: int) -> int:
	return 1 << (_SOLID_FIRST - 1 + player)


## Layer bit for the see-through copy of [param player].
static func ghost(player: int) -> int:
	return 1 << (_GHOST_FIRST - 1 + player)


## Cull mask for the camera that follows [param player].
static func camera_mask(player: int) -> int:
	var opponent := 1 - player
	return ALL & ~solid(player) & ~ghost(opponent)


## Cull mask for a camera that belongs to nobody (menus, replays): every
## fighter solid.
static func spectator_mask() -> int:
	return ALL & ~ghost(0) & ~ghost(1)
