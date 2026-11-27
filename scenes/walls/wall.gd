@tool
class_name Wall
extends StaticBody2D
## Pared estática que se dibuja sola a partir de sus CollisionPolygon2D hijos.
##
## Flujo de trabajo: agrega uno o más CollisionPolygon2D como hijos y edita sus
## puntos en el editor. Este script rellena y contornea cada polígono, así que
## lo que ves es exactamente lo que choca (sin duplicar formas a mano).
##
## `@tool` hace que el script también corra dentro del editor, para que el
## dibujo se actualice mientras mueves los puntos.

@export var fill_color: Color = Color("140a33"):
	set(value):
		fill_color = value
		queue_redraw()

@export var line_color: Color = Color("00e5ff"):
	set(value):
		line_color = value
		queue_redraw()

@export_range(0.0, 12.0, 0.5) var line_width: float = 3.0:
	set(value):
		line_width = value
		queue_redraw()


func _ready() -> void:
	# En el editor redibujamos cada frame porque CollisionPolygon2D no avisa
	# cuando cambias sus puntos. En el juego basta con dibujar una vez.
	set_process(Engine.is_editor_hint())


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	for child in get_children():
		var poly := child as CollisionPolygon2D
		if poly == null or poly.polygon.size() < 3:
			continue
		# Los puntos están en el espacio del hijo; los pasamos al de este nodo.
		var points: PackedVector2Array = poly.transform * poly.polygon
		draw_colored_polygon(points, fill_color)
		Neon.polyline(self, points, line_color, line_width, true)
