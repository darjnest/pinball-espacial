class_name TouchControls
extends Node
## Convierte toques en pantalla en acciones del InputMap.
##
## Modo normal: mitad izquierda → `left_action`, mitad derecha → `right_action`.
## Modo lanzador (`launch_mode = true`, mientras la bola espera en el carril):
## tocar en cualquier parte y arrastrar hacia abajo tira del lanzador; al
## soltar, dispara. Toda la pantalla sirve, así no hay que apuntar a un botón
## chico y no se mueven los flippers por accidente al lanzar.
##
## Por qué traducir a acciones en vez de que el flipper o el lanzador lean los
## toques: ellos solo preguntan al InputMap, sin saber si viene de un dedo o de
## una tecla. Así se prueba con teclado en el editor y con toques en el celular.
##
## Multitouch: cada dedo tiene un `index` propio. Recordamos qué acción mantiene
## cada dedo, para que soltar uno no suelte la acción si otro dedo la sigue
## manteniendo, y para que un dedo que empezó como flipper siga siéndolo aunque
## cambie el modo mientras está apoyado.

@export var left_action: StringName = &"flipper_left"
@export var right_action: StringName = &"flipper_right"
@export var launch_action: StringName = &"launch"
## Cuántos px (de la resolución base) hay que arrastrar para el tirón máximo.
@export var launch_drag_distance: float = 300.0

## La mesa lo activa cuando la bola está sobre el lanzador.
var launch_mode := false
## Zonas de la pantalla que NO controlan flippers ni lanzador (por ejemplo,
## el botón de pausa). Sin esto, tocar "II" también movería el flipper
## derecho. Main las llena con el rectángulo del botón.
var blocked_rects: Array[Rect2] = []

# index del dedo -> acción que está manteniendo
var _active_touches: Dictionary[int, StringName] = {}
# index del dedo -> Y donde empezó el arrastre del lanzador
var _launch_start_y: Dictionary[int, float] = {}


func _unhandled_input(event: InputEvent) -> void:
	# Las posiciones vienen en el espacio de la resolución base (720 de ancho)
	# aunque la pantalla real sea más grande: Godot ya aplicó el escalado.
	if event is InputEventScreenTouch:
		if event.pressed:
			_on_finger_down(event)
		else:
			_on_finger_up(event)
	elif event is InputEventScreenDrag:
		_on_finger_drag(event)


func _on_finger_down(touch: InputEventScreenTouch) -> void:
	for rect in blocked_rects:
		if rect.has_point(touch.position):
			return
	var action: StringName
	if launch_mode:
		action = launch_action
		_launch_start_y[touch.index] = touch.position.y
		# Fuerza 0: "presionado" pero sin tirar todavía. El arrastre la sube.
		Input.action_press(action, 0.0)
	else:
		var half := get_viewport().get_visible_rect().size.x / 2.0
		action = left_action if touch.position.x < half else right_action
		Input.action_press(action)
	_active_touches[touch.index] = action


func _on_finger_drag(drag: InputEventScreenDrag) -> void:
	if _active_touches.get(drag.index) != launch_action:
		return
	var pulled := drag.position.y - _launch_start_y[drag.index]
	var strength := clampf(pulled / launch_drag_distance, 0.0, 1.0)
	# action_press con fuerza analógica (0..1), como un gatillo de control.
	Input.action_press(launch_action, strength)


func _on_finger_up(touch: InputEventScreenTouch) -> void:
	if not _active_touches.has(touch.index):
		return
	var action := _active_touches[touch.index]
	_active_touches.erase(touch.index)
	_launch_start_y.erase(touch.index)
	# Solo soltamos si ningún otro dedo mantiene la misma acción.
	if not _active_touches.values().has(action):
		Input.action_release(action)


func _notification(what: int) -> void:
	# Casos en que podemos no recibir nunca el "dedo levantado" y algo
	# quedaría presionado (por ejemplo, un flipper pegado arriba):
	# - la app pierde el foco (llamada, notificación, cambio de app);
	# - este nodo se desactiva o sale del árbol (cambio de pantalla);
	# - el juego se pone en pausa.
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, \
		NOTIFICATION_DISABLED, NOTIFICATION_EXIT_TREE, NOTIFICATION_PAUSED:
			release_all()


## Suelta todo lo que los dedos estén manteniendo.
func release_all() -> void:
	for action in _active_touches.values():
		Input.action_release(action)
	_active_touches.clear()
	_launch_start_y.clear()
