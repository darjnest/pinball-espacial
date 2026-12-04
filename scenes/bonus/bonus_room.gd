class_name BonusRoom
extends Node2D
## Dimensión Bonus: la pantalla a la que lleva el portal de la mesa principal.
##
## Reglas:
## - La bola entra por el portal dorado de arriba.
## - Tienes `duration` segundos. Los bumpers de aquí valen más.
## - Termina si: escapas por el portal (+`escape_bonus`), la bola cae por el
##   desagüe, o se acaba el tiempo. En ningún caso pierdes la bola: al volver,
##   sigue en juego en la mesa principal.
##
## No sabe nada de la mesa principal: solo emite `finished` y la escena Main
## decide qué hacer. El puntaje es global (GameState), así que se mantiene.

signal finished(escaped: bool)

@export var duration: float = 20.0
@export var escape_bonus: int = 2000
@export var kicker_vibration_ms: int = 25

var _time_left := 0.0
var _done := false

@onready var ball: Ball = $Ball
@onready var drain: Drain = $Drain
@onready var portal: Wormhole = $Portal
@onready var popups: Node2D = $Popups
@onready var timer_label: Label = $TimerLabel


func _ready() -> void:
	# Dificultad: 2 s menos por cada nivel, con un mínimo de 12 s.
	duration = maxf(12.0, duration - 2.0 * (GameState.level - 1))
	_time_left = duration
	for kicker in get_tree().get_nodes_in_group(&"kickers").filter(is_ancestor_of):
		kicker.hit.connect(_on_kicker_hit.bind(kicker))
	drain.ball_drained.connect(func(_b: Ball) -> void:
		Sfx.play(&"warp")  # no es una bola perdida: suena a "viaje de vuelta"
		_finish(false, "¡SE CAYÓ!"))
	portal.portal_entered.connect(_on_portal_entered)
	# La bola llega por el portal, disparada en diagonal hacia un lado al azar.
	# Si saliera recta hacia abajo, chocaría de frente con el bumper central,
	# volvería recta al portal y "escaparías" sin jugar (lo vimos en
	# simulación: 12 de 12 veces).
	var angle := randf_range(55.0, 70.0)
	portal.exit_angle_deg = angle if randf() < 0.5 else 180.0 - angle
	portal.receive(ball)
	ScorePopup.spawn(popups, Vector2(330, 300), "DIMENSIÓN BONUS", portal.color, 42)


func _process(delta: float) -> void:
	if _done:
		return
	_time_left = maxf(0.0, _time_left - delta)
	timer_label.text = "%d" % ceili(_time_left)
	# Últimos 5 segundos en rojo para meter presión.
	timer_label.modulate = Color(1, 0.35, 0.35) if _time_left <= 5.0 else Color.WHITE
	if _time_left <= 0.0:
		Sfx.play(&"warp")
		_finish(false, "¡TIEMPO!")


func _on_kicker_hit(points: int, kicker: Node2D) -> void:
	var awarded := GameState.add_score(points)
	ScorePopup.spawn(popups, ball.global_position + Vector2(0, -30), "+%d" % awarded, kicker.color)
	Sfx.play(&"bumper", 0.12)
	Missions.report(&"bumper")
	Settings.vibrate(kicker_vibration_ms)


func _on_portal_entered(_ball: Ball, _wormhole: Wormhole) -> void:
	var awarded := GameState.add_score(escape_bonus)
	Sfx.play(&"escape")
	Missions.report(&"escape")
	_finish(true, "¡ESCAPASTE! +%d" % awarded)


func _finish(escaped: bool, message: String) -> void:
	if _done:
		return
	_done = true
	ball.set_deferred("freeze", true)
	ball.visible = false
	ScorePopup.spawn(popups, Vector2(330, 420), message, portal.color, 40)
	Settings.vibrate(150)
	# Una pausa corta para leer el mensaje antes de volver.
	await get_tree().create_timer(0.9, false).timeout
	finished.emit(escaped)
