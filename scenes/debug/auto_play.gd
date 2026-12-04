extends Node
## Jugador automático, SOLO para versiones de depuración.
##
## Sirve para medir el rendimiento en un teléfono real con el juego en plena
## acción, sin que nadie juegue. Se activa si existe el archivo
## `user://autoplay` (en Android, desde el Mac:
##   adb shell run-as dev.pinballespacial.app touch files/autoplay
## y para apagarlo: ... rm files/autoplay).
##
## Lanza la bola, golpea con el flipper cuando la bola se acerca y reinicia
## la partida al terminar. Usa las mismas acciones que el jugador (InputMap).

const FLAG_FILE := "user://autoplay"

var _tick := 0
var _flip_left_until := 0
var _flip_right_until := 0
var _launch_release_at := -1


func _ready() -> void:
	if not OS.is_debug_build() or not FileAccess.file_exists(FLAG_FILE):
		# queue_free() borra el nodo recién al final del cuadro, y en ese cuadro
		# alcanzaría a correr un _physics_process (¡y empezaba a jugar solo!).
		set_physics_process(false)
		queue_free()
		return
	print("AUTOPLAY activo")


func _physics_process(_delta: float) -> void:
	_tick += 1
	var main := get_parent()
	if main.get("_state") == 0:  # portada (State.TITLE): empezar a jugar
		main.start_playing()
		return
	var game_over: CanvasLayer = main.get_node("GameOver")
	if game_over.visible:
		if game_over.get("_accepting"):
			game_over.restart_requested.emit()
		return
	var table: Node = main.get_node("Table")
	var bonus = main.get("_bonus")
	var ball: Ball = bonus.ball if bonus else table.get_node("Ball")
	var plunger: Plunger = table.get_node("Plunger")
	var p := ball.global_position
	var v := ball.linear_velocity
	var steps := Engine.physics_ticks_per_second

	# Lanzador: tirón al azar entre 55 % y 100 %, mantenido medio segundo.
	if bonus == null and plunger.has_ball() and _launch_release_at < 0 and v.length() < 5.0:
		Input.action_press(&"launch", randf_range(0.55, 1.0))
		_launch_release_at = _tick + steps / 2
	if _tick == _launch_release_at:
		Input.action_release(&"launch")
		_launch_release_at = -1

	# Flippers: golpe corto cuando la bola baja cerca de cada uno.
	if p.y > 1060.0 and p.y < 1190.0 and v.y > -50.0:
		if p.x > 200.0 and p.x < 330.0 and _tick > _flip_left_until + steps / 6:
			_flip_left_until = _tick + steps / 7
		if p.x > 330.0 and p.x < 460.0 and _tick > _flip_right_until + steps / 6:
			_flip_right_until = _tick + steps / 7
	_set_action(&"flipper_left", _tick < _flip_left_until)
	_set_action(&"flipper_right", _tick < _flip_right_until)


func _set_action(action: StringName, pressed: bool) -> void:
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)
