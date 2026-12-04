extends Node2D
## Luces de rango: 7 lámparas en arco, una por rango (Cadete … Leyenda
## Estelar). Encendidas las alcanzadas; la del rango actual titila. Son
## decoración "impresa" en la mesa: la bola pasa por encima.
##
## Escucha a Missions.rank_changed. Las lámparas apagadas y encendidas se
## dibujan una vez; el titileo de la actual es un nodo hijo que cambia su
## transparencia (no hace falta redibujar).

@export var arc_radius := 130.0
@export var lamp_radius := 8.0
@export var color := Color("ffd23d")

var _rank := 0
var _blink: _Lamp
var _time := 0.0


func _ready() -> void:
	_blink = _Lamp.new()
	add_child(_blink)
	if not Engine.is_editor_hint():
		Missions.rank_changed.connect(_on_rank_changed)
		_on_rank_changed(Missions.rank, "")


func _on_rank_changed(rank: int, _rank_name: String) -> void:
	_rank = rank
	_blink.position = _lamp_position(rank)
	_blink.radius = lamp_radius
	_blink.color = color
	_blink.queue_redraw()
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	_blink.modulate.a = 0.35 + 0.65 * absf(sin(_time * 3.0))


## Las lámparas forman un arco abierto hacia arriba, centrado en este nodo.
func _lamp_position(i: int) -> Vector2:
	var count := Missions.RANKS.size() if not Engine.is_editor_hint() else 7
	var t := float(i) / (count - 1)
	var angle := lerpf(deg_to_rad(205.0), deg_to_rad(335.0), t)
	return Vector2.from_angle(angle) * arc_radius + Vector2(0, arc_radius)


func _draw() -> void:
	var count := Missions.RANKS.size() if not Engine.is_editor_hint() else 7
	for i in count:
		var p := _lamp_position(i)
		if i < _rank:
			Neon.glow_dot(self, p, lamp_radius, color, 1.8)
			draw_circle(p, lamp_radius, color)
		elif i > _rank:
			draw_arc(p, lamp_radius, 0.0, TAU, 16, Color(color, 0.35), 2.0, true)


## La lámpara del rango actual (titila).
class _Lamp extends Node2D:
	var radius := 8.0
	var color := Color.WHITE

	func _draw() -> void:
		Neon.glow_dot(self, Vector2.ZERO, radius, color, 2.2)
		draw_circle(Vector2.ZERO, radius, color.lerp(Color.WHITE, 0.3))
