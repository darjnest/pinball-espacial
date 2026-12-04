extends Node
## Misiones y rangos (autoload "Missions").
##
## Cómo funciona:
## - Siempre hay (como mucho) UNA misión activa, elegida al azar entre las
##   disponibles para tu rango. Al cumplirla das puntos, avanzas hacia el
##   siguiente rango y, tras una pausa corta, llega otra misión.
## - Las piezas del juego no saben nada de misiones: solo avisan lo que pasó
##   con `Missions.report(&"bumper")`, `report(&"portal")`, etc. Aquí se decide
##   si eso cuenta para la misión actual. Así agregar una misión nueva es
##   agregar una entrada a MISSIONS, sin tocar las piezas.
## - El juego muestra todo escuchando las señales (recuadro de puntaje, luces
##   de rango, marcadores en la mesa, textos flotantes).

signal mission_started(mission: Dictionary)
signal mission_progress(progress: int, goal: int)
signal mission_completed(mission: Dictionary, reward: int)
signal mission_failed(mission: Dictionary)
signal rank_changed(rank: int, rank_name: String)

const RANKS := ["Cadete", "Piloto", "Teniente", "Capitán", "Comandante", "Almirante", "Leyenda Estelar"]
## Misiones cumplidas (acumuladas en la partida) necesarias para cada rango.
const RANK_THRESHOLDS := [0, 1, 3, 5, 8, 11, 15]
## Segundos entre una misión cumplida y la siguiente.
const BREAK_BETWEEN_MISSIONS := 3.0

## Catálogo de misiones (es `var` y no `const` porque contiene funciones).
## `event` es lo que hay que hacer; `target` dice qué
## piezas marcar en la mesa; `goal` y `time` son funciones del rango (r = 0..6)
## para que las misiones se pongan más difíciles al ascender.
## `{n}` en el texto se reemplaza por la meta.
var catalog := [
	{"id": &"bumpers", "event": &"bumper", "target": &"bumper", "min_rank": 0,
		"text": "Golpea {n} bumpers", "goal": func(r: int) -> int: return 12 + 4 * r},
	{"id": &"bumpers_fast", "event": &"bumper", "target": &"bumper", "min_rank": 1,
		"text": "Golpea {n} bumpers en 20 s", "time": 20.0, "goal": func(r: int) -> int: return 7 + 2 * r},
	{"id": &"slingshots", "event": &"slingshot", "target": &"slingshot", "min_rank": 0,
		"text": "Golpea {n} slingshots", "goal": func(r: int) -> int: return 5 + 2 * r},
	{"id": &"rollovers", "event": &"rollover_set", "target": &"rollover", "min_rank": 0,
		"text": "Completa los rollovers", "goal": func(r: int) -> int: return 1 + r / 3},
	{"id": &"wormhole", "event": &"wormhole", "target": &"wormhole", "min_rank": 0,
		"text": "Viaja {n} vez por el agujero de gusano", "goal": func(r: int) -> int: return 1 + r / 2},
	{"id": &"portal", "event": &"portal", "target": &"portal", "min_rank": 0,
		"text": "Entra a la Dimensión Bonus", "goal": func(r: int) -> int: return 1 + r / 4},
	{"id": &"escape", "event": &"escape", "target": &"portal", "min_rank": 2,
		"text": "Escapa de la Dimensión Bonus", "goal": func(_r: int) -> int: return 1},
	{"id": &"x3", "event": &"x3", "target": &"x3", "min_rank": 0,
		"text": "Activa el multiplicador x3", "goal": func(_r: int) -> int: return 1},
	{"id": &"spinner", "event": &"spin", "target": &"spinner", "min_rank": 0,
		"text": "Haz girar el spinner {n} veces", "goal": func(r: int) -> int: return 30 + 10 * r},
	{"id": &"ramp", "event": &"ramp", "target": &"ramp", "min_rank": 0,
		"text": "Sube {n} vez por la rampa", "goal": func(r: int) -> int: return 1 + r / 2},
	{"id": &"rush", "event": &"points", "target": &"", "min_rank": 1,
		"text": "Suma {n} puntos en 30 s", "time": 30.0, "goal": func(r: int) -> int: return 6000 + 3000 * r},
]

## Rango actual (índice en RANKS) y misiones cumplidas en la partida.
var rank := 0
var completed_count := 0
## Mejor rango histórico (se guarda en el dispositivo).
var best_rank := 0

## Misión activa (vacía si no hay) y su avance.
var current: Dictionary = {}
var progress := 0
var goal := 0
var time_left := 0.0

var _active := false  # false en la portada / fin del juego
var _break_left := 0.0
var _last_id: StringName = &""
var _last_score := 0
var _rewarding := false  # true mientras sumamos una recompensa

const SAVE_PATH := "user://save.cfg"


func _ready() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) == OK:
		best_rank = config.get_value("missions", "best_rank", 0)
	GameState.game_started.connect(_reset)
	GameState.score_changed.connect(_on_score_changed)
	GameState.game_over.connect(func(_s: int, _r: bool) -> void: _active = false)


func rank_name(r: int = rank) -> String:
	return RANKS[clampi(r, 0, RANKS.size() - 1)]


## La escena Main lo llama cuando el jugador empieza a jugar de verdad
## (no en la portada): la primera misión llega tras una pausa corta.
func begin() -> void:
	_active = true
	_break_left = 1.5


func _reset() -> void:
	rank = 0
	completed_count = 0
	current = {}
	progress = 0
	_active = false
	_last_score = GameState.score
	rank_changed.emit(rank, rank_name())


func _process(delta: float) -> void:
	if not _active:
		return
	if current.is_empty():
		_break_left -= delta
		if _break_left <= 0.0:
			_start_random_mission()
		return
	if current.has("time"):
		time_left -= delta
		if time_left <= 0.0:
			_fail()


## Avisar que pasó algo en el juego. `amount` sirve para eventos con cantidad
## (por ejemplo, puntos).
func report(event: StringName, amount: int = 1) -> void:
	if current.is_empty() or current.event != event:
		return
	progress = mini(progress + amount, goal)
	mission_progress.emit(progress, goal)
	if progress >= goal:
		_complete()


## La bola se perdió: las misiones con tiempo fallan; las demás siguen.
func on_ball_lost() -> void:
	if not current.is_empty() and current.has("time"):
		_fail()


func _on_score_changed(score: int) -> void:
	# La misión "suma N puntos" cuenta lo que sube el puntaje (excepto las
	# recompensas de misión, que se suman con _rewarding = true).
	var delta := score - _last_score
	_last_score = score
	if delta > 0 and not _rewarding:
		report(&"points", delta)


func _start_random_mission() -> void:
	var options := catalog.filter(func(m: Dictionary) -> bool:
		return m.min_rank <= rank and m.id != _last_id)
	var mission: Dictionary = options.pick_random()
	current = mission
	_last_id = mission.id
	goal = mission.goal.call(rank)
	progress = 0
	time_left = mission.get("time", 0.0)
	Sfx.play(&"mission_start")
	mission_started.emit(current)
	mission_progress.emit(progress, goal)


## Texto de la misión con la meta puesta, por ejemplo "Golpea 16 bumpers".
func describe(mission: Dictionary = current) -> String:
	if mission.is_empty():
		return ""
	var text: String = mission.text.replace("{n}", str(goal))
	# Plural simple para "vez/veces".
	if goal > 1:
		text = text.replace(" vez ", " veces ")
	return text


func _complete() -> void:
	var done := current
	current = {}
	completed_count += 1
	var reward := 1000 + 500 * rank
	_rewarding = true
	GameState.add_raw_score(reward)
	_rewarding = false
	Sfx.play(&"mission_done")
	mission_completed.emit(done, reward)
	_break_left = BREAK_BETWEEN_MISSIONS
	_check_rank_up()


func _fail() -> void:
	var failed := current
	current = {}
	mission_failed.emit(failed)
	_break_left = BREAK_BETWEEN_MISSIONS


func _check_rank_up() -> void:
	var new_rank := rank
	while new_rank + 1 < RANK_THRESHOLDS.size() and completed_count >= RANK_THRESHOLDS[new_rank + 1]:
		new_rank += 1
	if new_rank == rank:
		return
	rank = new_rank
	# Ascender también da puntos, más cuanto más alto el rango.
	_rewarding = true
	GameState.add_raw_score(5000 * rank)
	_rewarding = false
	Sfx.play(&"rank_up")
	Settings.vibrate(200)
	rank_changed.emit(rank, rank_name())
	if rank > best_rank:
		best_rank = rank
		var config := ConfigFile.new()
		config.load(SAVE_PATH)
		config.set_value("missions", "best_rank", best_rank)
		config.save(SAVE_PATH)
