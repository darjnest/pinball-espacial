@tool
class_name Bumper
extends StaticBody2D
## Bumper (hongo): cuando la bola lo toca, la patea hacia afuera y suma puntos.
##
## Por qué no basta con ponerle un material muy rebotón:
## en Godot el rebote máximo es 1 (la bola sale con la misma velocidad con que
## llegó, nunca más). Un bumper real tiene un solenoide que AGREGA energía: una
## bola lenta sale disparada igual. Por eso detectamos el contacto con un
## Area2D un poco más grande que el bumper y le damos a la bola una velocidad
## fija hacia afuera con `Ball.kick()`.
##
## El bumper no suma puntos ni vibra por su cuenta: emite la señal `hit` y la
## mesa decide. Así se puede reutilizar en otra mesa con otras reglas.

signal hit(points: int)

## Puntos por golpe.
@export var points: int = 100
## Velocidad (px/s) con que sale la bola hacia afuera.
@export var kick_speed: float = 1540.0
## Tiempo mínimo entre golpes, para no contar dos veces el mismo contacto.
@export var cooldown: float = 0.08
## Variación al azar de la dirección de la patada (grados, ±). Evita que la
## bola quede en un ciclo perfecto entre bumpers, como pasaría en una mesa
## real si el solenoide fuera 100 % exacto (nunca lo es).
@export_range(0.0, 30.0, 0.5) var angle_jitter_deg: float = 8.0

@export_group("Aspecto")
@export var color: Color = Color("00e5ff"):
	set(value):
		color = value
		queue_redraw()

# 1 justo al golpear, baja a 0: controla el destello.
var _flash: float = 0.0:
	set(value):
		_flash = value
		queue_redraw()
var _cooldown_left := 0.0
var _tween: Tween

@onready var _radius: float = ($CollisionShape2D.shape as CircleShape2D).radius
@onready var _kick_zone: Area2D = $KickZone


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_kick_zone.body_entered.connect(_on_kick_zone_body_entered)


func _physics_process(delta: float) -> void:
	if _cooldown_left > 0.0:
		_cooldown_left -= delta


func _on_kick_zone_body_entered(body: Node2D) -> void:
	var ball := body as Ball
	if ball == null or _cooldown_left > 0.0:
		return
	_cooldown_left = cooldown
	var away := (ball.global_position - global_position).normalized()
	var jitter := deg_to_rad(randf_range(-angle_jitter_deg, angle_jitter_deg))
	ball.kick(away.rotated(jitter), kick_speed)
	hit.emit(points)
	_play_flash()


func _play_flash() -> void:
	# Un Tween anima una propiedad en el tiempo sin escribir un _process.
	# Si llega otro golpe antes de terminar, matamos el anterior y empezamos de nuevo.
	if _tween:
		_tween.kill()
	_flash = 1.0
	_tween = create_tween()
	_tween.tween_property(self, "_flash", 0.0, 0.25).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	var r := _radius if is_node_ready() else 32.0
	# Al golpear: se agranda un poco y se aclara.
	var grow := 1.0 + 0.12 * _flash
	var lit := color.lerp(Color.WHITE, _flash * 0.7)
	if _flash > 0.0:
		Neon.glow_dot(self, Vector2.ZERO, r * grow, lit, 1.0 + 0.8 * _flash)
	draw_circle(Vector2.ZERO, r * grow, color.darkened(0.75).lerp(lit, _flash * 0.5))
	Neon.circle(self, Vector2.ZERO, r * grow, lit, 4.0)
	Neon.circle(self, Vector2.ZERO, r * 0.55, lit, 2.0)
	draw_circle(Vector2.ZERO, r * 0.2, lit.lerp(Color.WHITE, 0.4))
