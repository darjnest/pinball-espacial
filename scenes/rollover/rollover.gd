@tool
class_name Rollover
extends Area2D
## Círculo "rollover": la bola pasa por encima (sin chocar), suma puntos y lo
## enciende. La mesa lleva la cuenta: cuando todos están encendidos da un
## bonus y los apaga (`turn_off()`) para empezar de nuevo.

signal rolled(rollover: Rollover)

@export var points: int = 50
## Radio dibujado. La zona de detección es más chica (ver Wormhole): cuenta
## cuando la bola pasa realmente por encima, no cuando lo roza.
@export var visual_radius: float = 16.0:
	set(value):
		visual_radius = value
		queue_redraw()
@export var color: Color = Color("39ff88"):
	set(value):
		color = value
		queue_redraw()

var lit := false:
	set(value):
		lit = value
		queue_redraw()
var _flash: float = 0.0:
	set(value):
		_flash = value
		queue_redraw()


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if not body is Ball:
		return
	lit = true
	_flash = 1.0
	create_tween().tween_property(self, "_flash", 0.0, 0.3)
	rolled.emit(self)


func turn_off() -> void:
	lit = false


func _draw() -> void:
	var c := color.lerp(Color.WHITE, _flash * 0.6)
	if lit:
		Neon.glow_dot(self, Vector2.ZERO, visual_radius, c, 1.7)
		draw_circle(Vector2.ZERO, visual_radius, c.darkened(0.35))
	else:
		draw_circle(Vector2.ZERO, visual_radius, Color(color.darkened(0.75), 0.85))
	Neon.circle(self, Vector2.ZERO, visual_radius, Color(c, 1.0 if lit else 0.45), 2.0)
	# Estrellita de 4 puntas al centro (tema espacial).
	var s := visual_radius * 0.45
	var star := PackedVector2Array([Vector2(0, -s), Vector2(s * 0.25, -s * 0.25), Vector2(s, 0),
			Vector2(s * 0.25, s * 0.25), Vector2(0, s), Vector2(-s * 0.25, s * 0.25),
			Vector2(-s, 0), Vector2(-s * 0.25, -s * 0.25)])
	draw_colored_polygon(star, Color(1, 1, 1, 0.9 if lit else 0.3))
