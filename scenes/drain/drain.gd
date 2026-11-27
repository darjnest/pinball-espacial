class_name Drain
extends Area2D
## Desagüe: zona invisible bajo los flippers. Si la bola entra, se perdió.
##
## Es un Area2D: detecta cuerpos que la atraviesan pero no choca con ellos.
## No decide qué pasa con la bola perdida, solo avisa con una señal. Así la
## mesa (y más adelante el sistema de vidas) decide, y el desagüe se puede
## reutilizar tal cual en otra mesa.

signal ball_drained(ball: Ball)


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if body is Ball:
		ball_drained.emit(body)
