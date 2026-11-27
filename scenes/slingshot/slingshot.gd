@tool
class_name Slingshot
extends StaticBody2D
## Slingshot: el triángulo pateador que está sobre cada flipper.
##
## Solo su lado largo (el que mira al centro de la mesa) patea: si la bola lo
## toca, sale disparada en perpendicular a ese lado. Los otros dos lados son
## pared normal. Igual que el bumper, emite `hit` y la mesa decide qué hacer.
##
## El triángulo se genera desde el Inspector (alto, ancho, caída), así que la
## colisión, la zona de patada y el dibujo siempre coinciden.
## El origen del nodo es el vértice superior.
##
## Para la mesa, bumpers y slingshots son "kickers" (grupo definido en la
## escena): todo lo que patea la bola y da puntos se conecta igual.

signal hit(points: int)

enum TableSide { LEFT, RIGHT }

@export var side: TableSide = TableSide.LEFT:
	set(value):
		side = value
		_rebuild()

@export_group("Forma")
## Largo del lado vertical (exterior).
@export var height: float = 130.0:
	set(value):
		height = value
		_rebuild()
## Distancia horizontal hasta el vértice inferior interior.
@export var width: float = 90.0:
	set(value):
		width = value
		_rebuild()
## Cuánto más abajo queda el vértice interior que el exterior.
@export var drop: float = 50.0:
	set(value):
		drop = value
		_rebuild()

@export_group("Juego")
@export var points: int = 10
@export var kick_speed: float = 980.0
@export var cooldown: float = 0.1
## Variación al azar de la dirección de la patada (grados, ±).
## Sin esto, en una mesa simétrica la bola puede rebotar entre los dos
## slingshots para siempre (lo vimos en simulación: 500 golpes seguidos).
@export_range(0.0, 30.0, 0.5) var angle_jitter_deg: float = 8.0

@export_group("Aspecto")
@export var color: Color = Color("ff3df2"):
	set(value):
		color = value
		queue_redraw()

var _flash: float = 0.0:
	set(value):
		_flash = value
		queue_redraw()
var _triangle := PackedVector2Array()
var _kick_edge := PackedVector2Array()
var _kick_normal := Vector2.UP
var _cooldown_left := 0.0
var _tween: Tween


func _ready() -> void:
	_rebuild()
	if not Engine.is_editor_hint():
		$KickZone.body_entered.connect(_on_kick_zone_body_entered)


func _physics_process(delta: float) -> void:
	if _cooldown_left > 0.0:
		_cooldown_left -= delta


func _rebuild() -> void:
	if not is_node_ready():
		return
	var dir := 1.0 if side == TableSide.LEFT else -1.0
	var a := Vector2.ZERO                          # arriba
	var b := Vector2(0.0, height)                  # abajo, lado exterior
	var c := Vector2(width * dir, height + drop)   # abajo, lado interior
	_triangle = _ensure_clockwise(PackedVector2Array([a, b, c]))
	_kick_edge = PackedVector2Array([a, c])

	# Normal del lado A→C que apunta hacia afuera (lejos de B).
	var edge := (c - a).normalized()
	var normal := Vector2(edge.y, -edge.x)
	if normal.dot(b - a) > 0.0:
		normal = -normal
	_kick_normal = normal

	# Zona de patada: franja delgada pegada al lado A→C, un poco hacia afuera,
	# y recortada en las puntas para que rozar un vértice no cuente.
	var a2 := a + edge * 12.0
	var c2 := c - edge * 12.0
	$KickZone/CollisionPolygon2D.polygon = _ensure_clockwise(PackedVector2Array([
		a2 - normal * 2.0, c2 - normal * 2.0, c2 + normal * 6.0, a2 + normal * 6.0]))
	$CollisionPolygon2D.polygon = _triangle
	queue_redraw()


# Al reflejar el triángulo (lado derecho) se invierte el sentido de giro de
# sus puntos. Lo normalizamos para que los polígonos siempre sean iguales.
func _ensure_clockwise(poly: PackedVector2Array) -> PackedVector2Array:
	if not Geometry2D.is_polygon_clockwise(poly):
		poly.reverse()
	return poly


func _on_kick_zone_body_entered(body: Node2D) -> void:
	var ball := body as Ball
	if ball == null or _cooldown_left > 0.0:
		return
	_cooldown_left = cooldown
	# La normal está en coordenadas locales; la llevamos al mundo por si
	# el slingshot está rotado.
	var jitter := deg_to_rad(randf_range(-angle_jitter_deg, angle_jitter_deg))
	ball.kick(global_transform.basis_xform(_kick_normal).rotated(jitter), kick_speed)
	hit.emit(points)
	if _tween:
		_tween.kill()
	_flash = 1.0
	_tween = create_tween()
	_tween.tween_property(self, "_flash", 0.0, 0.2)


func _draw() -> void:
	if _triangle.size() < 3:
		return
	var lit := color.lerp(Color.WHITE, _flash * 0.7)
	draw_colored_polygon(_triangle, color.darkened(0.8).lerp(lit, _flash * 0.4))
	Neon.polyline(self, _triangle, color.darkened(0.3), 2.0, true)
	# El lado que patea, más grueso y brillante.
	Neon.polyline(self, _kick_edge, lit, 4.0 + 2.0 * _flash)
