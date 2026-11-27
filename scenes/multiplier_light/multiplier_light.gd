@tool
class_name MultiplierLight
extends Area2D
## Luz "rollover" con un multiplicador (x2, x3…).
##
## Es un Area2D: la bola pasa por encima sin chocar (como los botones que la
## bola pisa en un pinball real). Al pasar, emite `selected(value)` y la mesa
## activa el multiplicador en GameState.
##
## Se enciende sola cuando el multiplicador actual es igual o mayor a su valor
## (escucha a GameState), así x2 queda encendida también si activaste x3.

signal selected(value: int)

@export var value: int = 2:
	set(v):
		value = v
		if is_node_ready():
			_label.text = "x%d" % value
		queue_redraw()
@export var color: Color = Color("ff3df2"):
	set(v):
		color = v
		queue_redraw()

var _lit := false:
	set(v):
		_lit = v
		queue_redraw()
var _pulse := 0.0  # animación de "respiración" mientras está apagada
var _radius := 22.0

@onready var _label: Label = $Label


func _ready() -> void:
	_label.text = "x%d" % value
	_radius = ($CollisionShape2D.shape as CircleShape2D).radius
	if Engine.is_editor_hint():
		return
	body_entered.connect(_on_body_entered)
	GameState.multiplier_changed.connect(_on_multiplier_changed)
	_on_multiplier_changed(GameState.multiplier)


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _lit:
		return
	# Apagada, "respira" suavemente para invitar a pasar por encima. Usamos la
	# transparencia del nodo (`modulate`): no hace falta redibujar.
	_pulse += delta
	modulate.a = 0.6 + 0.4 * sin(_pulse * 3.0)


func _on_body_entered(body: Node2D) -> void:
	if body is Ball:
		selected.emit(value)


func _on_multiplier_changed(multiplier: int) -> void:
	_lit = multiplier >= value
	if _lit:
		modulate.a = 1.0
	_label.modulate = Color.WHITE if _lit else Color(1, 1, 1, 0.45)


func _draw() -> void:
	if _lit:
		Neon.glow_dot(self, Vector2.ZERO, _radius, color, 1.9)
		draw_circle(Vector2.ZERO, _radius, color.darkened(0.3))
		Neon.circle(self, Vector2.ZERO, _radius, color.lerp(Color.WHITE, 0.3), 3.0)
	else:
		var breathe := 0.55
		draw_circle(Vector2.ZERO, _radius, Color(color.darkened(0.7), 0.8))
		Neon.circle(self, Vector2.ZERO, _radius, Color(color, breathe), 2.0)
