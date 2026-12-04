extends Node
## Escena principal: contiene la mesa y cambia a la Dimensión Bonus y de vuelta.
##
## Por qué no usamos `get_tree().change_scene_to_file()`:
## eso BORRA la mesa y la vuelve a crear al regresar, perdiendo todo
## (rollovers encendidos, posición de los flippers, etc.). En cambio, aquí:
## - Desactivamos la mesa (`process_mode = DISABLED`): deja de procesar,
##   de recibir input, y sus cuerpos físicos salen de la simulación.
## - La ocultamos (`visible = false`).
## - Agregamos la Dimensión Bonus como hija. Al terminar, la borramos y
##   reactivamos la mesa tal como estaba.
## El puntaje vive en GameState (autoload), así que no se pierde nunca.
##
## También maneja el cambio de nivel (cuando el puntaje llega a la meta) y
## la pantalla de fin del juego. Para jugar de nuevo
## recargamos toda la escena: es la forma más simple de dejar todo como al
## principio (aquí sí queremos borrar el estado de la mesa).
##
## Y las pantallas de menú, con un "estado" simple:
##   TITLE (portada) → PLAYING ⇄ PAUSED → GAME_OVER → (recarga) …
## El gesto/botón "atrás" de Android hace algo distinto según el estado
## (ver `_go_back`). Para recibirlo hay que desactivar en la configuración del
## proyecto "Quit On Go Back" (si no, Android cierra la app sin preguntar).
##
## Sobre la pausa: un nodo pausado no procesa NI recibe entrada. Main tiene
## `process_mode = ALWAYS` (en la escena) para seguir escuchando "atrás" y
## Escape en pausa; por eso la mesa y la Dimensión Bonus se marcan PAUSABLE
## a mano (si no, heredarían ALWAYS de Main y nunca se pausarían).

const BONUS_SCENE := preload("res://scenes/bonus/bonus_room.tscn")

enum State { TITLE, PLAYING, PAUSED, GAME_OVER }
## Duración de cada mitad de la transición (oscurecer / aclarar), en segundos.
const FADE_TIME := 0.35

var _bonus: BonusRoom = null
var _busy := false  # evita abrir dos veces si llegan dos señales seguidas
## La meta se alcanzó en un momento en que no se podía cambiar de nivel (por
## ejemplo, dentro de la Dimensión Bonus): se cambia apenas se pueda.
var _level_up_pending := false
var _state := State.TITLE

@onready var table: Node2D = $Table
@onready var fade: ColorRect = $Transition/Fade
@onready var game_over_screen: CanvasLayer = $GameOver
@onready var title_screen: CanvasLayer = $TitleScreen
@onready var pause_menu: CanvasLayer = $PauseMenu
@onready var settings_panel: CanvasLayer = $SettingsPanel
@onready var hud: CanvasLayer = $Hud
@onready var pause_button: Button = $Hud/PauseButton


func _ready() -> void:
	table.bonus_requested.connect(_open_bonus)
	GameState.game_over.connect(_on_game_over)
	GameState.level_target_reached.connect(_on_level_target_reached)
	game_over_screen.restart_requested.connect(_restart)
	title_screen.play_pressed.connect(start_playing)
	title_screen.settings_pressed.connect(settings_panel.open)
	pause_button.pressed.connect(pause)
	pause_menu.resume_pressed.connect(resume)
	pause_menu.settings_pressed.connect(settings_panel.open)
	pause_menu.restart_pressed.connect(_restart)
	pause_menu.quit_pressed.connect(_quit_to_title)
	# El botón de pausa no debe mover el flipper derecho al tocarlo.
	pause_button.resized.connect(_update_touch_blocking)
	_update_touch_blocking()
	Missions.mission_started.connect(func(_m: Dictionary) -> void:
		_popup("MISIÓN: %s" % Missions.describe(), Color("ff3df2"), 28))
	Missions.mission_completed.connect(func(_m: Dictionary, reward: int) -> void:
		_popup("¡MISIÓN CUMPLIDA!  +%d" % reward, Color("ffd23d"), 34))
	Missions.mission_failed.connect(func(_m: Dictionary) -> void:
		_popup("MISIÓN FALLIDA", Color(1, 0.45, 0.45), 32))
	Missions.rank_changed.connect(func(rank: int, rank_name: String) -> void:
		if rank > 0:
			_popup("¡ASCENDIDO A %s!" % rank_name.to_upper(), Color("00e5ff"), 36, 80.0))
	Sfx.play_music()
	Sfx.set_music_speed(1.0)
	if GameState.skip_title_once:
		GameState.skip_title_once = false
		start_playing()
	else:
		_show_title()


# --- Menús y pausa -------------------------------------------------------------

func _show_title() -> void:
	_state = State.TITLE
	# La mesa queda de fondo, quieta, como vitrina.
	table.process_mode = Node.PROCESS_MODE_DISABLED
	hud.visible = false
	title_screen.show_title()


func start_playing() -> void:
	_state = State.PLAYING
	title_screen.hide_title()
	table.process_mode = Node.PROCESS_MODE_PAUSABLE
	hud.visible = true
	Missions.begin()


## Texto flotante grande en la pantalla actual (mesa o Dimensión Bonus).
func _popup(text: String, color: Color, size: int, offset_y: float = 0.0) -> void:
	var where: Node2D = _bonus.popups if _bonus else table.popups
	ScorePopup.spawn(where, Vector2(330, 580 + offset_y), text, color, size)


func pause() -> void:
	# No pausamos en medio de una transición (cambio de nivel, bonus):
	# sus animaciones esperan con `await` y es más simple no interrumpirlas.
	if _state != State.PLAYING or _busy:
		return
	_state = State.PAUSED
	get_tree().paused = true
	hud.visible = false
	pause_menu.visible = true


func resume() -> void:
	if _state != State.PAUSED:
		return
	settings_panel.close()
	pause_menu.visible = false
	hud.visible = true
	get_tree().paused = false
	_state = State.PLAYING


func _quit_to_title() -> void:
	get_tree().paused = false
	await _fade_to(1.0)
	get_tree().reload_current_scene()  # vuelve a la portada (skip_title_once = false)


func _update_touch_blocking() -> void:
	var touch: TouchControls = table.get_node("TouchControls")
	# Un margen extra alrededor del botón, por si el dedo cae un poco afuera.
	touch.blocked_rects = [pause_button.get_global_rect().grow(16.0)]


func _notification(what: int) -> void:
	match what:
		# Botón o gesto "atrás" de Android (y Escape en el PC, ver abajo).
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_go_back()
		# La app pasó a segundo plano (llamada, cambio de app): pausamos para
		# que al volver el jugador no encuentre la bola ya perdida.
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			pause()


## Qué hace "atrás" según dónde estés.
func _go_back() -> void:
	if settings_panel.is_open():
		settings_panel.close()
		return
	match _state:
		State.TITLE:
			get_tree().quit()  # en la portada, "atrás" sale del juego
		State.PLAYING:
			pause()
		State.PAUSED:
			resume()
		State.GAME_OVER:
			_quit_to_title()


func _input(event: InputEvent) -> void:
	# Escape en el PC = "atrás" en Android (para probar en el editor).
	# _input (y no _unhandled_input) para que funcione también en pausa:
	# Main sigue recibiendo eventos aunque no procese.
	if event.is_action_pressed(&"ui_cancel"):
		_go_back()
		get_viewport().set_input_as_handled()


# --- Niveles -------------------------------------------------------------------

func _on_level_target_reached() -> void:
	if _busy or _bonus != null:
		_level_up_pending = true
		return
	_level_up()


func _level_up() -> void:
	_busy = true
	_level_up_pending = false
	table.freeze_ball()
	Sfx.play(&"level_up")
	ScorePopup.spawn(table.popups, Vector2(330, 640), "¡NIVEL COMPLETADO!", Color("ffd23d"), 44)
	# Una pausa breve para celebrar antes de la transición.
	await get_tree().create_timer(0.9, false).timeout
	await _fade_to(1.0)
	_build_next_level()
	await _fade_to(0.0)
	_announce_level()
	_busy = false
	if _level_up_pending:
		_level_up()


## Pasa al siguiente nivel en GameState y construye la mesa nueva (la pantalla
## ya debe estar cubierta por el velo).
func _build_next_level() -> void:
	GameState.advance_level()
	table.load_level(GameState.level)
	table.serve_after_level_change()
	# La música se acelera un poco con cada nivel (hasta un 25 %).
	Sfx.set_music_speed(minf(1.0 + 0.04 * (GameState.level - 1), 1.25))


func _announce_level() -> void:
	ScorePopup.spawn(table.popups, Vector2(330, 600), "NIVEL %d" % GameState.level, Color("00e5ff"), 56)
	if GameState.last_level_ball_awarded:
		ScorePopup.spawn(table.popups, Vector2(330, 680), "+1 BOLA", Color("ff3df2"), 32)


# --- Fin del juego -------------------------------------------------------------


func _on_game_over(final_score: int, is_record: bool) -> void:
	Sfx.play(&"game_over")
	_state = State.GAME_OVER
	hud.visible = false
	# La mesa se detiene (y deja de recibir toques) mientras se ve el resultado.
	# set_deferred: esta señal llega desde el desagüe, en medio de un paso de
	# física, y Godot no permite sacar cuerpos de la simulación en ese momento.
	table.set_deferred("process_mode", Node.PROCESS_MODE_DISABLED)
	game_over_screen.show_result(final_score, is_record, GameState.high_score)


## Jugar de nuevo (desde el fin del juego o "Reiniciar partida" en la pausa):
## recarga la escena y salta la portada.
func _restart() -> void:
	get_tree().paused = false
	await _fade_to(1.0)
	GameState.skip_title_once = true
	get_tree().reload_current_scene()


func _unhandled_key_input(event: InputEvent) -> void:
	# Atajo de depuración: la tecla B mete la bola en el portal, para probar la
	# Dimensión Bonus sin tener que acertarle. No existe en la versión final.
	var key := event as InputEventKey
	if OS.is_debug_build() and key.pressed and not key.echo and key.keycode == KEY_B \
			and _bonus == null and not _busy and _state == State.PLAYING:
		table.debug_enter_portal()


func _open_bonus() -> void:
	if _busy or _bonus != null:
		return
	_busy = true
	await _fade_to(1.0)
	table.visible = false
	table.process_mode = Node.PROCESS_MODE_DISABLED
	_bonus = BONUS_SCENE.instantiate()
	_bonus.process_mode = Node.PROCESS_MODE_PAUSABLE
	_bonus.finished.connect(_close_bonus)
	add_child(_bonus)
	# Su propio TouchControls tampoco debe reaccionar al botón de pausa.
	_bonus.get_node("TouchControls").blocked_rects = table.get_node("TouchControls").blocked_rects
	await _fade_to(0.0)
	_busy = false


func _close_bonus(_escaped: bool) -> void:
	_busy = true
	await _fade_to(1.0)
	_bonus.queue_free()
	_bonus = null
	table.process_mode = Node.PROCESS_MODE_PAUSABLE
	table.visible = true
	if _level_up_pending:
		# Se llegó a la meta dentro del bonus: volvemos directo al nivel nuevo.
		_level_up_pending = false
		Sfx.play(&"level_up")
		_build_next_level()
		await _fade_to(0.0)
		_announce_level()
	else:
		table.resume_from_bonus()
		await _fade_to(0.0)
	_busy = false
	if _level_up_pending:
		_level_up()


## Anima la opacidad del velo que cubre la pantalla y espera a que termine.
## `await` pausa esta función (sin congelar el juego) hasta que el Tween acaba.
func _fade_to(alpha: float) -> void:
	var tween := create_tween()
	tween.tween_property(fade, "color:a", alpha, FADE_TIME)
	await tween.finished
