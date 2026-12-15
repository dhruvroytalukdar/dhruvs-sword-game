extends Node
## Moves between screens and carries the settings for the next match.

const MAIN_MENU := "res://src/ui/main_menu.tscn"
const DUEL := "res://src/match/duel.tscn"

## Read by the duel scene when it starts.
var match_config: MatchConfig


func go_to_main_menu() -> void:
	_leave_match()
	get_tree().change_scene_to_file(MAIN_MENU)


func start_local_duel() -> void:
	match_config = MatchConfig.local_duel()
	get_tree().change_scene_to_file(DUEL)


func start_training() -> void:
	match_config = MatchConfig.training()
	get_tree().change_scene_to_file(DUEL)


## Plays the same match again.
func restart_match() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(DUEL)


func quit_game() -> void:
	get_tree().quit()


func _leave_match() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
