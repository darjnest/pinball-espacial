@tool
class_name Flipper
extends AnimatableBody2D
## Flipper (paleta) controlado por una acción de input.
##
## Por qué AnimatableBody2D y no RigidBody2D:
## - Un AnimatableBody2D es "cinemático": lo movemos nosotros por código, y la
##   física NO lo empuja (la bola no puede desviarlo ni hacerlo vibrar).
## - Aun así Godot calcula su velocidad a partir de cuánto rotó en cada paso, y
##   la usa en los choques. Por eso, al girar rápido, le transmite el golpe a la
##   bola como un flipper real.
## - Un RigidBody2D con articulación y motor sería más "realista", pero mucho
##   más difícil de afinar y propenso a temblar. Aquí queremos control exacto.
##
## La forma (círculo grande en el pivote + círculo chico en la punta) se genera
## por código a partir de los parámetros exportados, así puedes ajustar largo y
## grosor desde el Inspector y la colisión y el dibujo cambian juntos.
##
## El origen del nodo ES el pivote: coloca el flipper donde va su eje.

# Ojo: no se llama "Side" porque Godot ya tiene un enum global con ese nombre.
enum TableSide { LEFT, RIGHT }

## Lado de la mesa. El derecho es un espejo del izquierdo.
## (No usamos escala negativa: los cuerpos físicos de Godot no la soportan bien.)
@export var side: TableSide = TableSide.LEFT:
	set(value):
		side = value
		_rebuild()

## Nombre de la acción del InputMap que lo activa.
@export var action: StringName = &"flipper_left"

@export_group("Forma")
## Ojo: entre las PUNTAS de ambos flippers en reposo debe caber la bola
## (28 px) con holgura, o quedará atrapada en el centro.
@export_range(40.0, 200.0, 1.0) var length: float = 89.0:
	set(value):
		length = value
		_rebuild()
@export_range(4.0, 40.0, 0.5) var base_radius: float = 16.0:
	set(value):
		base_radius = value
		_rebuild()
@export_range(2.0, 30.0, 0.5) var tip_radius: float = 8.0:
	set(value):
		tip_radius = value
		_rebuild()

@export_group("Movimiento")
## Ángulo de reposo hacia abajo, en grados.
@export_range(0.0, 80.0, 0.5) var rest_angle_deg: float = 30.0:
	set(value):
		rest_angle_deg = value
		_rebuild()
## Ángulo levantado hacia arriba, en grados.
@export_range(0.0, 80.0, 0.5) var up_angle_deg: float = 30.0
## Velocidad al subir (grados/s). Esto define la fuerza del golpe.
@export var flip_speed_deg: float = 2100.0
## Velocidad al bajar (grados/s). Más lenta, como un flipper real con resorte.
@export var return_speed_deg: float = 1260.0

@export_group("Aspecto")
@export var color: Color = Color("ffd23d"):
	set(value):
		color = value
		queue_redraw()

var _polygon := PackedVector2Array()
var _was_pressed := false


func _ready() -> void:
	_rebuild()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var pressed := Input.is_action_pressed(action)
	if pressed and not _was_pressed:
		Sfx.play(&"flipper", 0.05)
	_was_pressed = pressed
	var target := _up_rotation() if pressed else _rest_rotation()
	var speed := deg_to_rad(flip_speed_deg if pressed else return_speed_deg)
	# Giramos un poco cada paso de física. Godot ve el cambio de rotación y
	# deduce la velocidad angular del flipper para los choques.
	rotation = move_toward(rotation, target, speed * delta)


func _draw() -> void:
	if _polygon.size() < 3:
		return
	draw_colored_polygon(_polygon, color.darkened(0.55))
	Neon.polyline(self, _polygon, color, 3.0, true)
	draw_circle(Vector2.ZERO, 4.0, color.lerp(Color.WHITE, 0.5))  # marca del pivote


## +1 para el izquierdo (apunta a la derecha), -1 para el derecho (apunta a la izquierda).
func _dir() -> float:
	return 1.0 if side == TableSide.LEFT else -1.0


# En Godot el eje Y apunta hacia abajo, así que una rotación positiva es
# en sentido horario: para el flipper izquierdo, +30° baja la punta.
func _rest_rotation() -> float:
	return deg_to_rad(rest_angle_deg) * _dir()


func _up_rotation() -> float:
	return -deg_to_rad(up_angle_deg) * _dir()


## Regenera la forma y la aplica a la colisión y al dibujo.
func _rebuild() -> void:
	# Los setters de @export se llaman al cargar la escena, antes de que existan
	# los hijos. Esperamos a que el nodo esté listo.
	if not is_node_ready():
		return
	_polygon = _build_polygon()
	$CollisionPolygon2D.polygon = _polygon
	rotation = _rest_rotation()  # en el editor lo ves en su pose de reposo
	queue_redraw()


## Contorno convexo de dos círculos: radio `base_radius` en el pivote y
## `tip_radius` en la punta, unidos por sus rectas tangentes.
func _build_polygon() -> PackedVector2Array:
	const SEGMENTS := 10
	var r_big := base_radius
	var r_small := minf(tip_radius, base_radius)
	# Ángulo en que las tangentes tocan los círculos (geometría de "correa").
	var alpha := asin(clampf((r_big - r_small) / length, -1.0, 1.0))
	var phi := PI / 2.0 - alpha

	var points := PackedVector2Array()
	# Arco trasero del círculo grande (pasa por detrás del pivote).
	for i in SEGMENTS + 1:
		var a := lerpf(phi, TAU - phi, float(i) / SEGMENTS)
		points.append(Vector2.from_angle(a) * r_big)
	# Arco delantero del círculo chico (la punta).
	for i in SEGMENTS + 1:
		var a := lerpf(-phi, phi, float(i) / SEGMENTS)
		points.append(Vector2(length, 0.0) + Vector2.from_angle(a) * r_small)

	if side == TableSide.RIGHT:
		# Espejo en X. Invertimos el orden para mantener el sentido de giro
		# del contorno (algunas operaciones de polígonos lo asumen).
		for i in points.size():
			points[i].x = -points[i].x
		points.reverse()
	return points
