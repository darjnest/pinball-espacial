@tool
class_name Wormhole
extends Area2D
## Agujero de gusano: si la bola entra, sale disparada por su pareja.
##
## Se usan de a dos: a cada uno le asignas el otro en `partner` (Inspector).
## Cada agujero tiene su propia dirección de salida (`exit_angle_deg`): es por
## donde sale la bola cuando LLEGA a este agujero desde su pareja.
##
## Es un Area2D: la bola no choca con él, lo atraviesa y lo detectamos.
##
## Dos modos:
## - TELEPORT: la bola sale por `partner` y se emite `traveled`.
## - PORTAL: no mueve la bola; solo emite `portal_entered`. Quien escuche
##   decide qué pasa (por ejemplo, abrir otra pantalla). Un portal también
##   puede recibir bolas con `receive()` (sirve de salida).
## El agujero no suma puntos ni cambia de pantalla: solo avisa.

signal traveled(ball: Ball, from: Wormhole, to: Wormhole)
signal portal_entered(ball: Ball, wormhole: Wormhole)

enum Mode { TELEPORT, PORTAL }

@export var mode: Mode = Mode.TELEPORT

## El agujero por donde sale la bola (solo en modo TELEPORT).
@export var partner: Wormhole
## Dirección de salida al llegar aquí (0° = derecha, 90° = abajo).
@export_range(-180.0, 180.0, 1.0) var exit_angle_deg: float = 90.0:
	set(value):
		exit_angle_deg = value
		queue_redraw()
## Velocidad de salida (px/s).
@export var exit_speed: float = 2000.0
## Radio dibujado. La zona que detecta la bola (CollisionShape2D) es más
## chica a propósito: un Area2D avisa apenas los BORDES se tocan, y queremos
## que la bola caiga cuando su centro está sobre el agujero, no al rozarlo.
@export var visual_radius: float = 26.0:
	set(value):
		visual_radius = value
		if _swirl:
			_update_swirl()
		queue_redraw()
@export var color: Color = Color("b04dff"):
	set(value):
		color = value
		if _swirl:
			_update_swirl()
		queue_redraw()

## Segundos en que este agujero ignora la bola después de expulsarla, para
## que no la vuelva a tragar al instante.
const IGNORE_AFTER_EXIT := 0.6

var _ignore_left := 0.0
var _flash: float = 0.0
var _swirl: Swirl


## Los brazos de la espiral, dibujados UNA vez. Para animarlos giramos este
## nodo (cambiar `rotation` es casi gratis); redibujar cada cuadro no lo es.
class Swirl extends Node2D:
	var radius := 26.0
	var color := Color.WHITE

	func _draw() -> void:
		const ARMS := 3
		const POINTS := 14
		for arm in ARMS:
			var pts := PackedVector2Array()
			for i in POINTS:
				var t := float(i) / (POINTS - 1)
				var angle := t * TAU * 0.9 + arm * TAU / ARMS
				pts.append(Vector2.from_angle(angle) * radius * (1.0 - t * 0.9))
			draw_polyline(pts, color, 2.5, true)


func _ready() -> void:
	_swirl = Swirl.new()
	add_child(_swirl)
	_update_swirl()
	if Engine.is_editor_hint():
		return
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	# El remolino gira siempre (también en el editor, para verlo).
	_swirl.rotation -= delta * 2.5
	# Solo redibujamos mientras dura el destello.
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 2.0)
		_update_swirl()
		queue_redraw()


func _update_swirl() -> void:
	_swirl.radius = visual_radius
	_swirl.color = color.lerp(Color.WHITE, 0.25 + 0.5 * _flash)
	_swirl.queue_redraw()


func _physics_process(delta: float) -> void:
	if _ignore_left > 0.0:
		_ignore_left -= delta


func _on_body_entered(body: Node2D) -> void:
	var ball := body as Ball
	if ball == null or _ignore_left > 0.0:
		return
	if mode == Mode.PORTAL:
		_flash = 1.0
		portal_entered.emit(ball, self)
		return
	if partner == null:
		return
	_flash = 1.0
	partner.receive(ball)
	traveled.emit(ball, self, partner)


## Saca la bola por este agujero, disparada en su dirección de salida.
func receive(ball: Ball) -> void:
	_ignore_left = IGNORE_AFTER_EXIT
	_flash = 1.0
	var dir := Vector2.from_angle(deg_to_rad(exit_angle_deg))
	# La dejamos justo en el borde del agujero, ya apuntando hacia afuera.
	# reset_to + launch se aplican juntos en el siguiente paso de física.
	ball.reset_to(global_position + dir * (visual_radius * 0.6))
	ball.launch(dir * exit_speed)


func _draw() -> void:
	# Halo + centro negro + 3 brazos de espiral girando.
	# Halo + centro negro + borde. Los brazos de la espiral los dibuja `_swirl`
	# (nodo hijo, encima de esto).
	Neon.glow_dot(self, Vector2.ZERO, visual_radius, color, 1.6 + 0.6 * _flash)
	draw_circle(Vector2.ZERO, visual_radius, Color(0.01, 0.0, 0.03))
	Neon.circle(self, Vector2.ZERO, visual_radius, color.lerp(Color.WHITE, _flash * 0.6), 2.5)
	# En el editor mostramos hacia dónde sale la bola.
	if Engine.is_editor_hint():
		var dir := Vector2.from_angle(deg_to_rad(exit_angle_deg))
		draw_line(Vector2.ZERO, dir * visual_radius * 2.0, Color(1, 1, 1, 0.6), 2.0)
