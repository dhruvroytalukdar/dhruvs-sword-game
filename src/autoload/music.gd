extends Node
## Background music: an ominous theme in the menus and the training arena,
## and battle music in duels. Changing track cross-fades; asking for the
## track that is already playing changes nothing, so going from the main menu
## to the lobby keeps the music going.
##
##   Music.play_menu()
##   Music.play_fight()
##
## Tracks are OGG files in assets/music (authors and licences in LICENSE.txt
## there). They loop, and their volume follows Settings.music_volume.

const MENU := "res://assets/music/menu_lament_for_a_warrior.ogg"
## Duels pick the next of these each time, so with several tracks matches
## take turns.
const FIGHTS: Array[String] = [
	"res://assets/music/fight_darkness_march.ogg",
]
## Shown under the music slider in Settings ("Darkness March" is CC-BY, so
## its author must be credited wherever the game is shared).
const CREDITS := "Music: \"Lament for a Warrior's Soul\" by RandomMind (CC0);\n\"Darkness March\" by Alexandr Zhelanov (CC-BY 4.0)"
const FADE_SECONDS := 1.6
## Music sits under the sound effects.
const BASE_DB := -6.0

var _players: Array[AudioStreamPlayer] = []
## The player that is fading in (or playing).
var _current := 0
var _track := ""
var _next_fight := 0
var _fade := 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)
	Settings.changed.connect(_update_volumes)


func play_menu() -> void:
	play(MENU)


func play_fight() -> void:
	var track := FIGHTS[_next_fight % FIGHTS.size()]
	_next_fight += 1
	play(track)


## Cross-fades to [param path]; does nothing if it is already playing.
func play(path: String) -> void:
	if path == _track:
		return
	var stream := load(path) as AudioStreamOggVorbis
	if stream == null:
		push_warning("Missing music: " + path)
		return
	stream.loop = true
	_track = path
	_current = 1 - _current
	var player := _players[_current]
	player.stream = stream
	player.play()
	_fade = 0.0
	_update_volumes()


func stop() -> void:
	_track = ""
	_current = 1 - _current
	_players[_current].stop()
	_fade = 0.0


func _process(delta: float) -> void:
	if _fade >= 1.0:
		return
	_fade = minf(_fade + delta / FADE_SECONDS, 1.0)
	_update_volumes()
	if _fade >= 1.0:
		_players[1 - _current].stop()


func _update_volumes() -> void:
	var volume := Settings.music_volume
	# Equal-power cross-fade: the new track rises as the old one falls.
	var rising := sin(_fade * PI * 0.5)
	var falling := cos(_fade * PI * 0.5)
	_players[_current].volume_db = BASE_DB + linear_to_db(maxf(volume * rising, 0.0001))
	_players[1 - _current].volume_db = BASE_DB + linear_to_db(maxf(volume * falling, 0.0001))
