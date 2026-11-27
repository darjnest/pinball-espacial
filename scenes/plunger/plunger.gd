class_name Plunger
extends AnimatableBody2D
## Lanzador (plunger) del carril derecho.
##
## Cómo funciona:
## 1. Mientras la acción `launch` está presionada, el émbolo baja. Cuánto baja
##    depende de la "fuerza" de la acción (0..1): con teclado es 1 (se carga
##    con el tiempo) y con el dedo depende de cuánto arrastraste hacia abajo.
## 2. Al soltar, si hay una bola encima, le damos directamente una velocidad
##    proporcional a cuánto estaba tirado.
##
## Por qué no dejamos que el émbolo "golpee" físicamente la bola:
## en la fase 2 vimos que un cuerpo cinemático muy rápido puede atravesar la
## bola. Asignar la velocidad directamente es exacto, repetible (importante
## para futuros "skill shots") y no puede fallar. El émbolo vuelve despacio,
## más lento que la bola, así que no la alcanza ni le suma un empujón.

## Se emite cuando una bola llega a descansar sobre el lanzador o se va.
signal ball_ready_changed(has_ball: bool)

@export var action: StringName = &"launch"

@export_group("Recorrido")
## Cuántos px baja el émbolo con el tirón máximo.
@export var max_pull: float = 60.0
## Fracción del recorrido por segundo al tirar (2.0 = medio segundo a fondo).
@export var pull_speed: float = 2.0
## Velocidad de regreso en px/s. Debe ser menor que `min_launch_speed`.
@export var return_speed: float = 840.0

@export_group("Disparo")
@export var min_launch_speed: float = 1260.0
@export var max_launch_speed: float = 3640.0
## Por debajo de este tirón (0..1) soltar no dispara nada.
@export_range(0.0, 1.0, 0.01) var min_pull_to_fire: float = 0.05

@export_group("Aspecto")
@export var color: Color = Color("39ff88")
## Largo del resorte dibujado bajo el émbolo, en reposo.
@export var spring_length: float = 74.0

var _pull := 0.0  # 0 = en reposo, 1 = tirado a fondo
var _drawn_pull := -1.0
var _was_pressing := false
var _rest_position := Vector2.ZERO
var _ball: Ball = null

@onready var _detector: Area2D = $BallDetector


func _ready() -> void:
	_rest_position = position
	# Las señales de Area2D avisan cuando un cuerpo entra o sale de su forma.
	_detector.body_entered.connect(_on_detector_body_entered)
	_detector.body_exited.connect(_on_detector_body_exited)


func has_ball() -> bool:
	return _ball != null


func _physics_process(delta: float) -> void:
	var pressing := Input.is_action_pressed(action)
	if pressing:
		var target := Input.get_action_strength(action)
		_pull = move_toward(_pull, target, pull_speed * delta)
	else:
		if _was_pressing:
			_fire()
		_pull = move_toward(_pull, 0.0, return_speed / max_pull * delta)
	_was_pressing = pressing

	# Mover el AnimatableBody2D en _physics_process: la bola que está encima
	# baja con él por gravedad (lo hacemos lento a propósito).
	position = _rest_position + Vector2(0.0, _pull * max_pull)
	# Solo redibujamos (el resorte) si el tirón cambió.
	if _pull != _drawn_pull:
		_drawn_pull = _pull
		queue_redraw()


func _fire() -> void:
	if _ball == null or _pull < min_pull_to_fire:
		return
	var speed := lerpf(min_launch_speed, max_launch_speed, _pull)
	_ball.launch(Vector2.UP * speed)
	# Más tirón = sonido un poco más agudo y fuerte.
	Sfx.play(&"launch", 0.0, lerpf(-8.0, 0.0, _pull))


func _on_detector_body_entered(body: Node2D) -> void:
	if body is Ball:
		_ball = body
		ball_ready_changed.emit(true)


func _on_detector_body_exited(body: Node2D) -> void:
	if body == _ball:
		_ball = null
		ball_ready_changed.emit(false)


func _draw() -> void:
	# Émbolo: rectángulo de 40x16 centrado en el origen (igual que su colisión).
	var head := Rect2(-20.0, -8.0, 40.0, 16.0)
	draw_rect(head, color.darkened(0.5))
	var corners := PackedVector2Array([head.position, Vector2(head.end.x, head.position.y),
			head.end, Vector2(head.position.x, head.end.y)])
	Neon.polyline(self, corners, color, 2.0, true)
	# Resorte en zigzag: su extremo inferior queda fijo en la mesa, así que
	# se comprime visualmente cuando tiras del émbolo.
	var top := 8.0
	var bottom := top + spring_length - _pull * max_pull
	var points := PackedVector2Array([Vector2(0.0, top)])
	const COILS := 8
	for i in range(1, COILS * 2):
		var y := lerpf(top, bottom, float(i) / (COILS * 2))
		points.append(Vector2(-12.0 if i % 2 == 1 else 12.0, y))
	points.append(Vector2(0.0, bottom))
	draw_polyline(points, color, 2.0, true)
