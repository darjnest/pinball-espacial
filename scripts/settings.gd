extends Node
## Ajustes del jugador (autoload "Settings"): música, efectos y vibración.
##
## Se guardan en el mismo archivo que el récord (user://save.cfg), en otra
## sección, y se cargan al arrancar el juego.
##
## El sonido se apaga con BUSES de audio: cada AudioStreamPlayer manda su
## sonido a un bus ("Music" o "SFX", definidos en default_bus_layout.tres,
## visibles en la pestaña "Audio" de abajo en el editor), y aquí silenciamos
## el bus entero. Así nadie más tiene que preguntar si la música está activa.
##
## La vibración no pasa por el audio: todos vibran con `Settings.vibrate()`.

signal changed

const SAVE_PATH := "user://save.cfg"
const SECTION := "settings"

var music_enabled := true:
	set(value):
		music_enabled = value
		_apply_and_save()
var sfx_enabled := true:
	set(value):
		sfx_enabled = value
		_apply_and_save()
var vibration_enabled := true:
	set(value):
		vibration_enabled = value
		_apply_and_save()

var _loading := false


func _ready() -> void:
	_loading = true
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) == OK:
		music_enabled = config.get_value(SECTION, "music", true)
		sfx_enabled = config.get_value(SECTION, "sfx", true)
		vibration_enabled = config.get_value(SECTION, "vibration", true)
	_loading = false
	_apply()


## Vibra el teléfono si el jugador lo permite (en el PC no hace nada).
func vibrate(duration_ms: int) -> void:
	if vibration_enabled:
		Input.vibrate_handheld(duration_ms)


func _apply() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Music"), not music_enabled)
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"SFX"), not sfx_enabled)
	changed.emit()


func _apply_and_save() -> void:
	if _loading:
		return
	_apply()
	var config := ConfigFile.new()
	config.load(SAVE_PATH)  # conserva lo demás que haya (por ejemplo, el récord)
	config.set_value(SECTION, "music", music_enabled)
	config.set_value(SECTION, "sfx", sfx_enabled)
	config.set_value(SECTION, "vibration", vibration_enabled)
	config.save(SAVE_PATH)
