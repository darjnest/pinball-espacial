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

const BONUS_SCENE := preload("res://scenes/bonus/bonus_room.tscn")
## Duración de cada mitad de la transición (oscurecer / aclarar), en segundos.
const FADE_TIME := 0.35

var _bonus: BonusRoom = null
var _busy := false  # evita abrir dos veces si llegan dos señales seguidas
## La meta se alcanzó en un momento en que no se podía cambiar de nivel (por
## ejemplo, dentro de la Dimensión Bonus): se cambia apenas se pueda.
var _level_up_pending := false

@onready var table: Node2D = $Table
@onready var fade: ColorRect = $Transition/Fade
@onready var game_over_screen: CanvasLayer = $GameOver


func _ready() -> void:
	table.bonus_requested.connect(_open_bonus)
	GameState.game_over.connect(_on_game_over)
	GameState.level_target_reached.connect(_on_level_target_reached)
	game_over_screen.restart_requested.connect(_restart)
	Sfx.play_music()
	Sfx.set_music_speed(1.0)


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
	await get_tree().create_timer(0.9).timeout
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
	# La mesa se detiene (y deja de recibir toques) mientras se ve el resultado.
	# set_deferred: esta señal llega desde el desagüe, en medio de un paso de
	# física, y Godot no permite sacar cuerpos de la simulación en ese momento.
	table.set_deferred("process_mode", Node.PROCESS_MODE_DISABLED)
	game_over_screen.show_result(final_score, is_record, GameState.high_score)


func _restart() -> void:
	await _fade_to(1.0)
	get_tree().reload_current_scene()


func _unhandled_key_input(event: InputEvent) -> void:
	# Atajo de depuración: la tecla B mete la bola en el portal, para probar la
	# Dimensión Bonus sin tener que acertarle. No existe en la versión final.
	var key := event as InputEventKey
	if OS.is_debug_build() and key.pressed and not key.echo and key.keycode == KEY_B \
			and _bonus == null and not _busy:
		table.debug_enter_portal()


func _open_bonus() -> void:
	if _busy or _bonus != null:
		return
	_busy = true
	await _fade_to(1.0)
	table.visible = false
	table.process_mode = Node.PROCESS_MODE_DISABLED
	_bonus = BONUS_SCENE.instantiate()
	_bonus.finished.connect(_close_bonus)
	add_child(_bonus)
	await _fade_to(0.0)
	_busy = false


func _close_bonus(_escaped: bool) -> void:
	_busy = true
	await _fade_to(1.0)
	_bonus.queue_free()
	_bonus = null
	table.process_mode = Node.PROCESS_MODE_INHERIT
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
