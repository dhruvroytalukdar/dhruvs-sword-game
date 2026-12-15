class_name MatchConfig
extends RefCounted
## Everything needed to start a match: the mode, the arena and the fighters.

enum Mode { LOCAL_DUEL, TRAINING, ONLINE }

const ARENA_COURTYARD := "res://src/arenas/castle_courtyard.tscn"
const ARENA_TRAINING := "res://src/arenas/training_yard.tscn"
const FIGHTER_KNIGHT := "res://data/fighters/knight.tres"
const FIGHTER_DUMMY := "res://data/fighters/training_dummy.tres"

## Arenas that can be picked for a duel: [display name, scene path].
const ARENAS := [
	["Castle courtyard", ARENA_COURTYARD],
	["Training yard", ARENA_TRAINING],
]
## Fighters that can be picked for a duel, by profile id.
const FIGHTERS := {
	&"knight": "res://data/fighters/knight.tres",
	&"ronin": "res://data/fighters/ronin.tres",
	&"warlord": "res://data/fighters/warlord.tres",
}

var mode: Mode = Mode.LOCAL_DUEL
var arena_path := ARENA_COURTYARD
var fighter_profiles: Array[FighterProfile] = []
var rounds_to_win := 2
## Online only: which fighter (0 or 1) this computer controls. The host is 0.
var local_player := 0


func is_training() -> bool:
	return mode == Mode.TRAINING


func is_online() -> bool:
	return mode == Mode.ONLINE


static func local_duel() -> MatchConfig:
	var config := MatchConfig.new()
	config.mode = Mode.LOCAL_DUEL
	config.arena_path = ARENA_COURTYARD
	config.fighter_profiles = [load(FIGHTER_KNIGHT), load(FIGHTER_KNIGHT)]
	return config


static func training() -> MatchConfig:
	var config := MatchConfig.new()
	config.mode = Mode.TRAINING
	config.arena_path = ARENA_TRAINING
	config.fighter_profiles = [load(FIGHTER_KNIGHT), load(FIGHTER_DUMMY)]
	return config


## An online match. [param fighter_ids] are profile ids for player 1 (the
## host) and player 2.
static func online(arena: String, fighter_ids: Array, local: int) -> MatchConfig:
	var config := MatchConfig.new()
	config.mode = Mode.ONLINE
	config.arena_path = arena
	for id in fighter_ids:
		config.fighter_profiles.append(load(FIGHTERS.get(StringName(id), FIGHTER_KNIGHT)))
	config.local_player = local
	return config
