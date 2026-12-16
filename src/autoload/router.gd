extends Node
## Moves between screens and carries the settings for the next match.

const MAIN_MENU := "res://src/ui/main_menu.tscn"
const ONLINE_LOBBY := "res://src/ui/online_lobby.tscn"
const DUEL := "res://src/match/duel.tscn"

## Read by the duel scene when it starts.
var match_config: MatchConfig


func _ready() -> void:
	# Every screen's fonts, buttons and fields (see UiStyle). Merged into the
	# engine's default theme so it also reaches UI on canvas layers (HUD,
	# pause menu, results), which a window's theme does not.
	ThemeDB.get_default_theme().merge_with(UiStyle.make_theme())


func go_to_main_menu() -> void:
	_leave_match()
	get_tree().change_scene_to_file(MAIN_MENU)


func start_local_duel() -> void:
	match_config = MatchConfig.local_duel()
	get_tree().change_scene_to_file(DUEL)


func start_training() -> void:
	match_config = MatchConfig.training()
	get_tree().change_scene_to_file(DUEL)


## The online screen: connect to your friend, pick fighters and the arena.
## Keeps the connection if there is one.
func go_to_online_lobby() -> void:
	_leave_match()
	Online.end_match()
	get_tree().change_scene_to_file(ONLINE_LOBBY)


## Called by the Online autoload on both computers when the host starts.
func start_online_match(config: MatchConfig) -> void:
	_leave_match()
	match_config = config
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
