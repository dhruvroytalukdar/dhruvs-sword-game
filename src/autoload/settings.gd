extends Node
## Player preferences and first-time flags, saved to user://settings.cfg.
## On Windows that file lives in %APPDATA%\Godot\app_userdata\<game name>.

signal changed

const PATH := "user://settings.cfg"

var master_volume := 0.8
var music_volume := 0.7
var fullscreen := false
## How far (in pixels) the mouse must flick to change guard direction.
var mouse_flick_pixels := 30.0
var launched_before := false
## Device kinds ("keyboard", "gamepad") the player has used at least once.
var used_devices: Array[String] = []


func _ready() -> void:
	load_settings()
	apply()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	master_volume = cfg.get_value("audio", "master_volume", master_volume)
	music_volume = cfg.get_value("audio", "music_volume", music_volume)
	fullscreen = cfg.get_value("video", "fullscreen", fullscreen)
	mouse_flick_pixels = cfg.get_value("controls", "mouse_flick_pixels", mouse_flick_pixels)
	launched_before = cfg.get_value("first_time", "launched_before", launched_before)
	used_devices.assign(cfg.get_value("first_time", "used_devices", []))


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("controls", "mouse_flick_pixels", mouse_flick_pixels)
	cfg.set_value("first_time", "launched_before", launched_before)
	cfg.set_value("first_time", "used_devices", used_devices)
	cfg.save(PATH)
	changed.emit()


## Pushes the current values to the engine.
func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))
	var mode := DisplayServer.window_get_mode()
	var is_fullscreen := mode == DisplayServer.WINDOW_MODE_FULLSCREEN
	if fullscreen != is_fullscreen:
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


func has_used_device(kind: StringName) -> bool:
	return String(kind) in used_devices


func mark_device_used(kind: StringName) -> void:
	if not has_used_device(kind):
		used_devices.append(String(kind))
		save()


func mark_launched() -> void:
	launched_before = true
	save()


## Makes the "try the training arena" prompts show again.
func reset_first_time_prompts() -> void:
	launched_before = false
	used_devices.clear()
	save()
