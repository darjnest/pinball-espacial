class_name Ramp
extends Node2D
## Rampa: un tubo "elevado" sobre la mesa. Si la bola entra a su boca
## subiendo con fuerza, la recorre por encima de todo y sale por el costado,
## cayendo sobre la guía que lleva al flipper.
##
## En 2D no hay altura de verdad, así que la "elevación" es un truco:
## - Mientras recorre la rampa, la bola se CONGELA (la física no la mueve) y
##   la movemos nosotros a lo largo de una curva (Curve2D).
## - Le quitamos sus capas de colisión: así no choca con nada ni activa luces,
##   agujeros o el desagüe por los que pasa "por encima".
## - Se dibuja encima (z_index alto) del tubo, que a su vez está encima de la mesa.
## Al final la soltamos con la velocidad de la dirección de salida.
##
## La mesa la crea con `setup()` a partir de lo que decide el generador.

signal ridden(ball: Ball)

## Velocidad mínima (px/s) hacia arriba para entrar. Más lento, pasa de largo.
const MIN_ENTRY_SPEED := 900.0
## Velocidad del recorrido: depende de la de entrada, con límites.
const MIN_RIDE_SPEED := 900.0
const MAX_RIDE_SPEED := 1800.0
## Velocidad al salir (la bola cae suave sobre la guía del flipper).
const EXIT_SPEED := 700.0

var color := Color("00e5ff")
var _curve := Curve2D.new()
var _length := 0.0
var _ball: Ball = null
var _distance := 0.0
var _ride_speed := 0.0
var _saved_layer := 0
var _saved_mask := 0
var _saved_z := 0

@onready var _mouth: Area2D = $Mouth


## Arma la curva desde la boca (`entry`, mirando hacia arriba) hasta la
## salida (`exit`, cayendo hacia abajo). Ambos en coordenadas de la mesa.
func setup(entry: Vector2, exit: Vector2, ramp_color: Color) -> void:
	color = ramp_color
	_curve.clear_points()
	# Bezier cúbica: sale hacia arriba desde la boca y baja vertical a la salida.
	# En Curve2D, "in"/"out" son los puntos de control relativos a cada punto.
	_curve.add_point(entry, Vector2.ZERO, Vector2(0, -300))
	_curve.add_point(exit, Vector2(0, -500), Vector2.ZERO)
	_curve.bake_interval = 8.0
	_length = _curve.get_baked_length()
	_mouth.position = entry
	queue_redraw()


func _ready() -> void:
	_mouth.body_entered.connect(_on_mouth_body_entered)


func _on_mouth_body_entered(body: Node2D) -> void:
	var ball := body as Ball
	if ball == null or _ball != null:
		return
	# Solo entra si va hacia arriba y con fuerza.
	if ball.linear_velocity.y > -MIN_ENTRY_SPEED * 0.5 or ball.linear_velocity.length() < MIN_ENTRY_SPEED:
		return
	_ball = ball
	_distance = 0.0
	_ride_speed = clampf(ball.linear_velocity.length() * 0.8, MIN_RIDE_SPEED, MAX_RIDE_SPEED)
	_saved_layer = ball.collision_layer
	_saved_mask = ball.collision_mask
	_saved_z = ball.z_index
	# Esta señal llega en medio del paso de física: cambios físicos diferidos.
	ball.set_deferred("freeze", true)
	ball.set_deferred("collision_layer", 0)
	ball.set_deferred("collision_mask", 0)
	ball.z_index = 20
	Sfx.play(&"ramp")


func _physics_process(delta: float) -> void:
	if _ball == null:
		return
	_distance += _ride_speed * delta
	if _distance < _length:
		_ball.global_position = to_global(_curve.sample_baked(_distance))
		return
	# Llegó al final: la soltamos cayendo en la dirección de la curva.
	var end := _curve.sample_baked(_length)
	var before := _curve.sample_baked(maxf(_length - 12.0, 0.0))
	var dir := (end - before).normalized()
	var ball := _ball
	_release()
	ball.reset_to(to_global(end))
	ball.launch(dir * EXIT_SPEED)
	ridden.emit(ball)


## Devuelve la bola a la física normal.
func _release() -> void:
	if _ball == null:
		return
	_ball.freeze = false
	_ball.collision_layer = _saved_layer
	_ball.collision_mask = _saved_mask
	_ball.z_index = _saved_z
	_ball = null


func _exit_tree() -> void:
	# Si la mesa nos borra en medio de un recorrido (cambio de nivel), la bola
	# no puede quedar sin colisiones. Su posición la decide quien nos borró.
	if _ball != null:
		_ball.collision_layer = _saved_layer
		_ball.collision_mask = _saved_mask
		_ball.z_index = _saved_z
		_ball = null


func _draw() -> void:
	if _length <= 0.0:
		return
	var points := _curve.get_baked_points()
	# Tubo: relleno translúcido ancho + dos rieles neón a los costados.
	draw_polyline(points, Color(color, 0.12), 34.0, false)
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in points.size():
		var a := points[maxi(i - 1, 0)]
		var b := points[mini(i + 1, points.size() - 1)]
		var normal := (b - a).normalized().orthogonal()
		left.append(points[i] + normal * 16.0)
		right.append(points[i] - normal * 16.0)
	Neon.polyline(self, left, color, 2.5)
	Neon.polyline(self, right, color, 2.5)
	# Boca: un arco abierto hacia abajo (por donde entra la bola).
	var entry := points[0]
	draw_arc(entry, 22.0, PI * 1.1, PI * 1.9, 16, color.lerp(Color.WHITE, 0.4), 4.0, true)
	# Flechas que indican el sentido del recorrido.
	for t in [0.3, 0.6]:
		var at := _curve.sample_baked(_length * t)
		var ahead := _curve.sample_baked(_length * t + 10.0)
		var d := (ahead - at).normalized()
		var side := d.orthogonal() * 7.0
		draw_colored_polygon(PackedVector2Array([at + d * 9.0, at - d * 5.0 + side, at - d * 5.0 - side]),
				Color(color, 0.8))
