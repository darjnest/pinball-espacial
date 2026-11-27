@tool
extends Node2D
## Dibujos "impresos" sobre la mesa: un planeta con anillo y una órbita
## punteada alrededor de los bumpers. Son solo decoración, sin colisión.
##
## Va después del fondo y antes de las piezas, para quedar entre ambos.

@export_group("Planeta")
@export var planet_center: Vector2 = Vector2(330, 760):
	set(value):
		planet_center = value
		queue_redraw()
@export var planet_radius: float = 52.0:
	set(value):
		planet_radius = value
		queue_redraw()
@export var planet_color: Color = Color("6a3dff"):
	set(value):
		planet_color = value
		queue_redraw()
@export var ring_color: Color = Color("ffd23d"):
	set(value):
		ring_color = value
		queue_redraw()

@export_group("Órbita")
@export var orbit_center: Vector2 = Vector2(330, 470):
	set(value):
		orbit_center = value
		queue_redraw()
@export var orbit_radius: float = 165.0:
	set(value):
		orbit_radius = value
		queue_redraw()
@export var orbit_color: Color = Color(0, 0.9, 1, 0.35):
	set(value):
		orbit_color = value
		queue_redraw()

## Opacidad general: es decoración, no debe competir con las piezas que se juegan.
@export_range(0.0, 1.0) var opacity: float = 0.55:
	set(value):
		opacity = value
		modulate.a = value


func _ready() -> void:
	modulate.a = opacity


func _draw() -> void:
	_draw_orbit()
	_draw_planet()


func _draw_orbit() -> void:
	# Arcos cortos separados = línea punteada.
	const DASHES := 36
	for i in DASHES:
		var a0 := TAU * i / DASHES
		draw_arc(orbit_center, orbit_radius, a0, a0 + TAU / DASHES * 0.5, 6, orbit_color, 2.0, true)


func _draw_planet() -> void:
	var tilt := -0.35
	# El anillo es una circunferencia "aplastada": cambiamos la transformación
	# de dibujo (rotar + escalar en Y) y dibujamos un arco normal.
	# Mitad de atrás primero, luego el planeta, luego la mitad de adelante.
	draw_set_transform(planet_center, tilt, Vector2(1.0, 0.28))
	draw_arc(Vector2.ZERO, planet_radius * 1.75, PI, TAU, 40, Color(ring_color, 0.7), 6.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	Neon.glow_dot(self, planet_center, planet_radius, planet_color, 1.5)
	draw_circle(planet_center, planet_radius, planet_color.darkened(0.45))
	# Bandas de "atmósfera": círculos desplazados que imitan sombra y luz.
	draw_circle(planet_center + Vector2(10, 8), planet_radius * 0.85, planet_color.darkened(0.6))
	draw_circle(planet_center + Vector2(-14, -14), planet_radius * 0.45, Color(planet_color.lightened(0.3), 0.35))
	Neon.circle(self, planet_center, planet_radius, planet_color.lightened(0.2), 2.0)

	draw_set_transform(planet_center, tilt, Vector2(1.0, 0.28))
	draw_arc(Vector2.ZERO, planet_radius * 1.75, 0.0, PI, 40, ring_color, 6.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
