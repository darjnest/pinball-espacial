extends Node
## Estado global de la partida: puntaje, nivel, multiplicador, bolas y récord.
##
## Es un "autoload" (Proyecto > Configuración del proyecto > Globales): Godot
## lo crea una sola vez al arrancar, antes que cualquier escena, y queda
## accesible desde cualquier script como `GameState`.
##
## Por qué un autoload y no una variable en la mesa:
## - El recuadro de puntaje lo puede leer sin conocer la ruta de la mesa.
## - Sobrevive al cambiar de pantalla (Dimensión Bonus) y al reiniciar.
## Ojo: no le ponemos `class_name`, porque chocaría con el nombre del autoload.

signal score_changed(score: int)
signal multiplier_changed(multiplier: int)
signal balls_changed(balls_left: int)
## Se acabaron las bolas. `is_record` = superaste el récord guardado.
signal game_over(final_score: int, is_record: bool)
## El puntaje alcanzó la meta del nivel. La escena Main decide cuándo cambiar
## de nivel (por ejemplo, espera a que termine la Dimensión Bonus).
signal level_target_reached
signal level_changed(level: int)
## Empezó una partida nueva (lo escuchan, por ejemplo, las misiones).
signal game_started

const BALLS_PER_GAME := 3
## Máximo de bolas acumulables (se gana +1 al pasar de nivel).
const MAX_BALLS := 5
## Cuánto dura un multiplicador x2/x3 (segundos). Antes duraba hasta perder la
## bola y casi toda la partida se jugaba en x3: no había balance.
const MULTIPLIER_DURATION := 20.0
## Meta del nivel 1; cada nivel pide más (ver `target_for`).
const BASE_LEVEL_TARGET := 12000
## `user://` es una carpeta privada del juego en cada dispositivo (en Android,
## dentro de los datos de la app; en el PC, en la carpeta de Godot del usuario).
## `res://` en cambio es de solo lectura una vez exportado el juego.
const SAVE_PATH := "user://save.cfg"

var score: int = 0:
	set(value):
		score = value
		score_changed.emit(score)

## Multiplica todos los puntos que se ganan. Vuelve a 1 al perder la bola.
var multiplier: int = 1:
	set(value):
		if value == multiplier:
			return
		multiplier = value
		multiplier_changed.emit(multiplier)

## Segundos que le quedan al multiplicador actual (0 si es x1).
var multiplier_time_left: float = 0.0

## Nivel actual (empieza en 1) y puntaje total necesario para el siguiente.
var level: int = 1
var next_level_score: int = BASE_LEVEL_TARGET
## Puntaje con que empezó el nivel (para la barra de progreso).
var level_start_score: int = 0
var _target_announced := false
## Si el último cambio de nivel dio una bola extra (no la da si ya tenías 5).
var last_level_ball_awarded := false

## Bolas que quedan, contando la que está en juego.
var balls_left: int = BALLS_PER_GAME:
	set(value):
		balls_left = value
		balls_changed.emit(balls_left)

## Mejor puntaje histórico (se guarda en el dispositivo).
var high_score: int = 0

## Al recargar la escena para "jugar de nuevo", saltar la portada una vez.
var skip_title_once := false


func _ready() -> void:
	_load_high_score()


func _process(delta: float) -> void:
	# El multiplicador se apaga solo al terminar su tiempo.
	if multiplier > 1:
		multiplier_time_left -= delta
		if multiplier_time_left <= 0.0:
			reset_multiplier()


func start_game() -> void:
	score = 0
	multiplier = 1
	multiplier_time_left = 0.0
	level = 1
	level_start_score = 0
	next_level_score = target_for(1)
	_target_announced = false
	balls_left = BALLS_PER_GAME
	level_changed.emit(level)
	game_started.emit()


## Puntaje TOTAL necesario para pasar el nivel `n`. Cada nivel pide un poco
## más que el anterior: 12 000, 36 000, 72 000, 120 000, 180 000…
static func target_for(n: int) -> int:
	return BASE_LEVEL_TARGET * n * (n + 1) / 2


## Pasa al siguiente nivel: nueva meta y +1 bola (hasta MAX_BALLS).
func advance_level() -> void:
	level += 1
	level_start_score = score
	next_level_score = maxi(target_for(level), score + BASE_LEVEL_TARGET)
	_target_announced = false
	last_level_ball_awarded = balls_left < MAX_BALLS
	balls_left = mini(balls_left + 1, MAX_BALLS)
	reset_multiplier()
	level_changed.emit(level)
	# Si un golpe enorme ya superó la meta nueva, se vuelve a avisar.
	_check_level_target()


## Progreso hacia la meta del nivel (0..1).
func level_progress() -> float:
	var span := float(next_level_score - level_start_score)
	return clampf((score - level_start_score) / span, 0.0, 1.0) if span > 0 else 1.0


## Suma `points` multiplicados y devuelve cuánto se sumó de verdad
## (para mostrarlo en pantalla, por ejemplo "+200").
func add_score(points: int) -> int:
	var awarded := points * multiplier
	score += awarded
	_check_level_target()
	return awarded


## Suma puntos SIN multiplicador (recompensas de misión y de rango: ya están
## calculadas y no deben crecer con un x3 activo).
func add_raw_score(points: int) -> void:
	score += points
	_check_level_target()


func _check_level_target() -> void:
	if not _target_announced and score >= next_level_score:
		_target_announced = true
		level_target_reached.emit()


## Activa un multiplicador por MULTIPLIER_DURATION segundos. Nunca baja: si
## ya tienes x3, pasar por x2 no te lo quita, pero pasar por el mismo valor
## reinicia su tiempo. Devuelve true si el multiplicador subió.
func select_multiplier(value: int) -> bool:
	if value < multiplier:
		return false
	multiplier_time_left = MULTIPLIER_DURATION
	if value == multiplier:
		return false
	multiplier = value
	return true


func reset_multiplier() -> void:
	multiplier = 1
	multiplier_time_left = 0.0


## Se perdió la bola en juego. Devuelve true si quedan bolas; si no, emite
## `game_over` (y guarda el récord si corresponde).
func lose_ball() -> bool:
	reset_multiplier()
	balls_left = maxi(0, balls_left - 1)
	if balls_left > 0:
		return true
	var is_record := score > high_score
	if is_record:
		high_score = score
		_save_high_score()
	game_over.emit(score, is_record)
	return false


## ConfigFile guarda pares clave/valor en un archivo de texto tipo .ini.
func _load_high_score() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) == OK:
		high_score = config.get_value("scores", "high_score", 0)


func _save_high_score() -> void:
	var config := ConfigFile.new()
	config.load(SAVE_PATH)  # si no existe todavía, no pasa nada
	config.set_value("scores", "high_score", high_score)
	config.save(SAVE_PATH)
