class_name MatchConfig
extends RefCounted
## Everything needed to start a match: the mode, the arena and the fighters.
## Step 2 adds an online mode; step 3/4 fill these from the lobby screen.

enum Mode { LOCAL_DUEL, TRAINING }

const ARENA_COURTYARD := "res://src/arenas/castle_courtyard.tscn"
const ARENA_TRAINING := "res://src/arenas/training_yard.tscn"
const FIGHTER_KNIGHT := "res://data/fighters/knight.tres"
const FIGHTER_DUMMY := "res://data/fighters/training_dummy.tres"

var mode: Mode = Mode.LOCAL_DUEL
var arena_path := ARENA_COURTYARD
var fighter_profiles: Array[FighterProfile] = []
var rounds_to_win := 2


func is_training() -> bool:
	return mode == Mode.TRAINING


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
