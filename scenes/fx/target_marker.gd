class_name TargetMarker
extends Node2D
## Anillo punteado que gira alrededor de una pieza: "este es el objetivo de
## la misión actual". La mesa lo agrega como hijo de cada pieza objetivo y lo
## borra al terminar la misión.
##
## Se dibuja UNA vez; la animación es solo rotar el nodo y hacer "respirar"
## su transparencia, que es casi gratis (ver la nota de rendimiento en Neon).

var radius := 40.0
var color := Color("ff3df2")
var _time := 0.0


static func attach(target: Node2D, ring_radius: float, ring_color: Color) -> TargetMarker:
	var marker := TargetMarker.new()
	marker.radius = ring_radius
	marker.color = ring_color
	marker.name = "TargetMarker"
	target.add_child(marker)
	return marker


func _process(delta: float) -> void:
	_time += delta
	rotation += delta * 1.2
	modulate.a = 0.55 + 0.45 * sin(_time * 5.0)


func _draw() -> void:
	const DASHES := 10
	for i in DASHES:
		var a0 := TAU * i / DASHES
		draw_arc(Vector2.ZERO, radius, a0, a0 + TAU / DASHES * 0.55, 8, color, 3.0, true)
