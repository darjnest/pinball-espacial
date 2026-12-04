extends CanvasLayer
## Contador de FPS para versiones de depuración (no aparece en la versión final).
##
## También escribe en el log cada 2 s (en Android: `adb logcat -s godot`):
## FPS, pasos de física reales por segundo, tiempo de CPU por cuadro
## (proceso y física, en ms) y llamadas de dibujo por cuadro.
##
## Por qué importa: la física corre a 240 pasos/s, pero Godot hace como
## máximo `max_physics_steps_per_frame` (24) pasos por cuadro dibujado. Si el
## juego dibuja menos de 10 FPS (240 / 24), la física no alcanza y todo se ve
## en cámara lenta.
##
## Teclas de diagnóstico (se pueden enviar desde el Mac con
## `adb shell input keyevent KEYCODE_1`):
##   1 = halo neón on/off   2 = antialias on/off   3 = fondo de estrellas on/off
##   4 = física 240/120 pasos/s   5 = decoración (planeta/órbita) on/off

var _label: Label
var _elapsed := 0.0
var _physics_frames_at_last_log := 0


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	layer = 100
	_label = Label.new()
	_label.position = Vector2(16, 8)  # arriba a la izquierda (a la derecha va la pausa)
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_color", Color(0.6, 1, 0.6, 0.8))
	add_child(_label)


func _process(delta: float) -> void:
	var fps := Engine.get_frames_per_second()
	_label.text = "%d FPS" % fps
	_elapsed += delta
	if _elapsed >= 2.0:
		# Pasos de física reales por segundo: si es menor que lo configurado,
		# el juego está corriendo en cámara lenta.
		var physics_frames := Engine.get_physics_frames()
		var physics_rate := (physics_frames - _physics_frames_at_last_log) / _elapsed
		_physics_frames_at_last_log = physics_frames
		_elapsed = 0.0
		print("FPS=%d fisica=%d pasos/s cpu_proceso=%.1fms cpu_fisica=%.1fms dibujos=%d" % [fps, physics_rate,
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	var scene := get_tree().current_scene
	match key.keycode:
		KEY_1:
			Neon.glow = not Neon.glow
			_redraw_all(scene)
			print("DIAG halo=", Neon.glow)
		KEY_2:
			Neon.antialias = not Neon.antialias
			_redraw_all(scene)
			print("DIAG antialias=", Neon.antialias)
		KEY_3:
			var stars := scene.get_node_or_null("Table/Starfield")
			if stars:
				stars.visible = not stars.visible
				print("DIAG estrellas=", stars.visible)
		KEY_4:
			Engine.physics_ticks_per_second = 120 if Engine.physics_ticks_per_second == 240 else 240
			print("DIAG fisica=", Engine.physics_ticks_per_second)
		KEY_5:
			var art := scene.get_node_or_null("Table/PlayfieldArt")
			if art:
				art.visible = not art.visible
				print("DIAG decoracion=", art.visible)


## Pide redibujar todo (los dibujos de _draw() quedan guardados hasta entonces).
func _redraw_all(node: Node) -> void:
	if node is CanvasItem:
		node.queue_redraw()
	for child in node.get_children():
		_redraw_all(child)
