extends CanvasLayer
## Menú de pausa: Continuar, Ajustes, Reiniciar y Salir al inicio.
##
## La pausa en Godot es `get_tree().paused = true`: todo lo que tenga
## `process_mode` PAUSABLE (lo normal) se detiene: física, `_process`,
## Tweens y Timers pausables. Este menú tiene `process_mode = ALWAYS` (en la
## escena) para seguir respondiendo mientras todo lo demás está quieto.
##
## Como la portada, solo emite señales; Main hace la pausa en sí.

signal resume_pressed
signal settings_pressed
signal restart_pressed
signal quit_pressed


func _ready() -> void:
	visible = false
	%Resume.pressed.connect(func() -> void: resume_pressed.emit())
	%Settings.pressed.connect(func() -> void: settings_pressed.emit())
	%Restart.pressed.connect(func() -> void: restart_pressed.emit())
	%Quit.pressed.connect(func() -> void: quit_pressed.emit())
