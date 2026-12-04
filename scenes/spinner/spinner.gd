@tool
class_name Spinner
extends Node2D
## Spinner: paleta que gira cuando la bola pasa entre sus dos postes.
##
## - Los postes son sólidos (StaticBody2D): la bola rebota en ellos.
## - Entre los postes hay un Area2D: si la bola la cruza, la paleta recibe
##   un impulso proporcional a la velocidad de la bola, y se frena sola.
## - Cada media vuelta emite `spun(points)` (la mesa suma puntos y avisa a
##   las misiones) y suena un "clic".
##
## Vista desde arriba, una paleta que gira sobre un eje horizontal se ve
## como una barra que se "aplasta" y se "estira". Eso lo hacemos con
## `scale.y = cos(ángulo)` sobre un nodo dibujado una sola vez: animar la
## escala no obliga a redibujar.

signal spun(points: int)

## Puntos por cada media vuelta.
@export var points: int = 25
## Distancia del centro a cada poste (px).
@export var half_width: float = 40.0
@export var color: Color = Color("ffd23d"):
	set(value):
		color = value
		if _blade:
			_blade.color = value
			_blade.queue_redraw()
		queue_redraw()

## Cuánto impulso da la bola: vueltas por segundo por cada px/s de velocidad.
const SPIN_PER_SPEED := 0.006
## Frenado: el giro pierde esta fracción de su velocidad por segundo.
const FRICTION := 0.6
## Grosor aparente de la paleta en reposo (vista de canto).
const REST_SCALE := 0.2
const MAX_SPEED := 40.0  # radianes por segundo (~14 medias vueltas con un golpe fuerte)

var _angle := 0.0
var _speed := 0.0
var _half_turns_done := 0
var _blade: _Blade


## La paleta: se dibuja una vez; la "animación" es su escala vertical.
class _Blade extends Node2D:
	var length := 64.0
	var color := Color.WHITE

	func _draw() -> void:
		var rect := Rect2(-length / 2.0, -7.0, length, 14.0)
		draw_rect(rect, color.darkened(0.4))
		draw_rect(rect, color.lerp(Color.WHITE, 0.3), false, 2.0)


func _ready() -> void:
	_blade = _Blade.new()
	_blade.length = half_width * 2.0 - 14.0
	_blade.color = color
	# En reposo la paleta queda "de canto" (delgada): así se ve que la bola
	# puede pasar entre los postes, en vez de parecer una pared.
	_blade.scale.y = REST_SCALE
	add_child(_blade)
	if Engine.is_editor_hint():
		return
	$Zone.body_entered.connect(_on_zone_body_entered)


func _on_zone_body_entered(body: Node2D) -> void:
	var ball := body as Ball
	if ball == null:
		return
	# Solo cuenta la velocidad que atraviesa la paleta (la vertical).
	_speed = minf(_speed + absf(ball.linear_velocity.y) * SPIN_PER_SPEED * TAU, MAX_SPEED)


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _speed <= 0.05:
		return
	_angle += _speed * delta
	_speed *= pow(1.0 - FRICTION, delta)
	_blade.scale.y = cos(_angle)
	# Cada vez que el ángulo pasa una media vuelta completa, suma.
	var half_turns := int(_angle / PI)
	while _half_turns_done < half_turns:
		_half_turns_done += 1
		spun.emit(points)
	if _speed <= 0.05:
		# Se detuvo: vuelve a quedar de canto.
		_blade.scale.y = REST_SCALE


func _draw() -> void:
	# Postes (los mismos radios que sus colisiones en la escena).
	for x in [-half_width, half_width]:
		draw_circle(Vector2(x, 0), 8.0, color.darkened(0.5))
		Neon.circle(self, Vector2(x, 0), 8.0, color, 2.0)
	# Eje: línea tenue de poste a poste.
	draw_line(Vector2(-half_width, 0), Vector2(half_width, 0), Color(color, 0.35), 2.0)
