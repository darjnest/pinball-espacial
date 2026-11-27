class_name Ball
extends RigidBody2D
## La bola del pinball.
##
## Es un RigidBody2D: el motor de física la mueve (gravedad, choques, rebotes)
## y nosotros NO tocamos su `position` directamente. Si queremos teletransportarla
## (reinicio, lanzador), lo pedimos con `reset_to()` y el cambio se aplica dentro
## de `_integrate_forces()`, que es el único momento seguro para hacerlo.

## Color de relleno (placeholder neón hasta tener arte propio).
@export var color: Color = Color("ff3df2")
## Velocidad máxima en px/s. Evita que un golpe muy fuerte deje la bola
## incontrolable y reduce el riesgo de que atraviese algo delgado.
@export var max_speed: float = 4200.0

# Reinicio pendiente: se guarda aquí y se aplica en el siguiente paso de física.
var _reset_requested := false
var _reset_position := Vector2.ZERO
var _launch_requested := false
var _launch_velocity := Vector2.ZERO
var _kick_requested := false
var _kick_normal := Vector2.ZERO
var _kick_speed := 0.0

# Sobre la detección continua (CCD, en ball.tscn):
# usamos "Cast Ray" y no "Cast Shape". En Godot 4.7, con Cast Shape, después
# de un teletransporte el motor trata el salto como si la bola hubiera viajado
# en línea recta desde su posición anterior, choca con las paredes de ese
# trayecto imaginario y la deja pegada a una pared (lo vimos en simulación;
# apagar el CCD unos pasos no lo evita). Cast Ray no tiene ese problema y,
# con paredes de 20 px y bola de 28 px, basta para que no atraviese nada.

# El radio sale de la CollisionShape2D, así hay una sola fuente de verdad:
# si cambias el tamaño de la forma en el editor, el dibujo se ajusta solo.
@onready var _radius: float = ($CollisionShape2D.shape as CircleShape2D).radius


func _draw() -> void:
	# Dibujo provisional: halo + círculo relleno + anillo más claro.
	# Es simétrico, así que no se nota que la bola rota al rodar.
	Neon.glow_dot(self, Vector2.ZERO, _radius, color, 2.0)
	draw_circle(Vector2.ZERO, _radius, color)
	draw_arc(Vector2.ZERO, _radius - 1.5, 0.0, TAU, 32, color.lightened(0.6), 3.0, true)


## Teletransporta la bola a `global_pos` y la deja quieta.
func reset_to(global_pos: Vector2) -> void:
	_reset_position = global_pos
	_reset_requested = true


## Le da a la bola exactamente esta velocidad (la usa el lanzador).
## Igual que `reset_to`, se aplica en el siguiente paso de física.
func launch(velocity: Vector2) -> void:
	_launch_velocity = velocity
	_launch_requested = true


## Empuja la bola en la dirección `normal` (la usan los bumpers).
## Reemplaza la parte de la velocidad que va hacia/desde `normal` por
## `speed` y conserva la parte de costado, así la bola sale "rozando" si
## llegó de lado y sale de frente si llegó de frente.
func kick(normal: Vector2, speed: float) -> void:
	_kick_normal = normal.normalized()
	_kick_speed = speed
	_kick_requested = true


func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	# Godot llama a esto en cada paso de física (120 veces por segundo) con el
	# estado real del cuerpo. Aquí sí podemos sobrescribir posición y velocidad
	# sin pelear con el motor.
	if _reset_requested:
		_reset_requested = false
		state.transform = Transform2D(0.0, _reset_position)
		state.linear_velocity = Vector2.ZERO
		state.angular_velocity = 0.0

	if _launch_requested:
		_launch_requested = false
		state.linear_velocity = _launch_velocity

	if _kick_requested:
		_kick_requested = false
		var v := state.linear_velocity
		var sideways := v - _kick_normal * v.dot(_kick_normal)
		state.linear_velocity = sideways + _kick_normal * _kick_speed

	state.linear_velocity = state.linear_velocity.limit_length(max_speed)
