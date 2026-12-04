extends CanvasLayer
## Panel de ajustes: música, efectos y vibración. Se abre desde la portada y
## desde la pausa (es la misma escena instanciada en Main).
##
## `process_mode = ALWAYS` (en la escena): sigue funcionando aunque el juego
## esté en pausa (`get_tree().paused = true`), que es justo cuando se usa.
##
## No guarda nada él mismo: cambia las propiedades de Settings (autoload), que
## aplica y guarda.

signal closed

@onready var _music: CheckButton = %Music
@onready var _sfx: CheckButton = %Sfx
@onready var _vibration: CheckButton = %Vibration


func _ready() -> void:
	visible = false
	_music.toggled.connect(func(on: bool) -> void:
		Settings.music_enabled = on
		_refresh())
	_sfx.toggled.connect(func(on: bool) -> void:
		Settings.sfx_enabled = on
		_refresh()
		if on:
			Sfx.play(&"rollover"))  # así se escucha que volvió
	_vibration.toggled.connect(func(on: bool) -> void:
		Settings.vibration_enabled = on
		_refresh()
		Settings.vibrate(40))  # y se siente que volvió
	%Back.pressed.connect(close)


func open() -> void:
	# set_pressed_no_signal: muestra el valor actual sin "cambiarlo" (no queremos
	# que abrir el panel dispare los efectos de arriba).
	_music.set_pressed_no_signal(Settings.music_enabled)
	_sfx.set_pressed_no_signal(Settings.sfx_enabled)
	_vibration.set_pressed_no_signal(Settings.vibration_enabled)
	_refresh()
	visible = true


## El interruptor de Godot es chico: además mostramos el estado en el texto
## y atenuamos las opciones apagadas, para que se lea de un vistazo.
func _refresh() -> void:
	for pair in [[_music, "Música"], [_sfx, "Efectos"], [_vibration, "Vibración"]]:
		var button: CheckButton = pair[0]
		button.text = "%s:  %s" % [pair[1], "SÍ" if button.button_pressed else "NO"]
		button.modulate = Color.WHITE if button.button_pressed else Color(1, 1, 1, 0.5)


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible
