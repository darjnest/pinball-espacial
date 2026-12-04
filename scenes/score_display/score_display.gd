@tool
extends Node2D
## Recuadro de puntaje "impreso" en la mesa, sobre los bumpers.
## Muestra también:
## - el nivel ("NIVEL 2") en lugar del título,
## - el multiplicador activo (x2, x3) arriba a la derecha, que parpadea en sus
##   últimos 5 segundos,
## - las bolas que quedan como puntos arriba a la izquierda,
## - una barra abajo con el progreso hacia la meta del nivel (cian),
## - el rango ("NIVEL 2 · TENIENTE") y la misión actual con su avance y su
##   tiempo, con una barra magenta (escucha al autoload Missions).
##
## Es un Node2D (no un CanvasLayer) a propósito: es parte de la mesa, así que
## si más adelante agregamos una cámara que siga a la bola, el recuadro se
## mueve con la mesa como si fuera una pantalla real del pinball.
## No tiene colisión: la bola pasa por encima.
##
## Solo escucha a GameState y Missions; no sabe nada de bumpers ni de la mesa.

## Tamaño del recuadro; su centro es la posición del nodo.
@export var box_size: Vector2 = Vector2(320, 150):
	set(value):
		box_size = value
		_layout()
		queue_redraw()
@export var color: Color = Color("00e5ff"):
	set(value):
		color = value
		queue_redraw()
@export var text_color: Color = Color("ffd23d")

# 1 al sumar puntos, baja a 0: destello del borde.
var _flash: float = 0.0:
	set(value):
		_flash = value
		queue_redraw()
var _tween: Tween
var _balls_left := 3  # se actualiza desde GameState al empezar el juego
var _progress := 0.0
var _mission_progress := 0.0
var _shown_seconds := -1

@onready var _caption: Label = $Caption
@onready var _score: Label = $Score
@onready var _multiplier: Label = $Multiplier
@onready var _mission: Label = $Mission


func _ready() -> void:
	_layout()
	if Engine.is_editor_hint():
		return
	GameState.score_changed.connect(_on_score_changed)
	GameState.multiplier_changed.connect(_on_multiplier_changed)
	GameState.balls_changed.connect(_on_balls_changed)
	GameState.level_changed.connect(_on_level_changed)
	_balls_left = GameState.balls_left
	_score.text = str(GameState.score)
	_on_multiplier_changed(GameState.multiplier)
	_on_level_changed(GameState.level)
	Missions.mission_started.connect(func(_m: Dictionary) -> void: _update_mission())
	Missions.mission_progress.connect(func(_p: int, _g: int) -> void: _update_mission())
	Missions.mission_completed.connect(func(_m: Dictionary, _r: int) -> void: _update_mission())
	Missions.mission_failed.connect(func(_m: Dictionary) -> void: _update_mission())
	Missions.rank_changed.connect(func(_r: int, _n: String) -> void: _on_level_changed(GameState.level))
	_update_mission()


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	# Misión con tiempo: actualizamos el texto solo cuando cambia el segundo
	# (cambiar el texto de un Label cada cuadro obliga a re-maquetarlo).
	if Missions.current.has("time") and ceili(Missions.time_left) != _shown_seconds:
		_update_mission()
	if not _multiplier.visible:
		return
	# Últimos 5 s del multiplicador: parpadea, cada vez más rápido.
	var left := GameState.multiplier_time_left
	if left < 5.0:
		_multiplier.modulate.a = 0.35 + 0.65 * absf(sin(Time.get_ticks_msec() / 1000.0 * (14.0 - left * 2.0)))
	else:
		_multiplier.modulate.a = 1.0


## Ubica los textos dentro del recuadro según su tamaño.
func _layout() -> void:
	if not is_node_ready():
		return
	var top_left := -box_size / 2.0
	_caption.position = top_left + Vector2(0, 6)
	_caption.size = Vector2(box_size.x, 20)
	_score.position = top_left + Vector2(0, 24)
	_score.size = Vector2(box_size.x, 52)
	_multiplier.position = top_left + Vector2(box_size.x - 62, 4)
	_multiplier.size = Vector2(56, 28)
	_mission.position = top_left + Vector2(12, 80)
	_mission.size = Vector2(box_size.x - 24, 46)


func _on_score_changed(score: int) -> void:
	_score.text = str(score)
	_progress = GameState.level_progress()
	queue_redraw()
	if score == 0:
		return
	if _tween:
		_tween.kill()
	_flash = 1.0
	_tween = create_tween()
	_tween.tween_property(self, "_flash", 0.0, 0.3)


func _on_multiplier_changed(multiplier: int) -> void:
	# Con x1 no mostramos nada; con x2/x3 aparece arriba a la derecha.
	_multiplier.visible = multiplier > 1
	_multiplier.text = "x%d" % multiplier
	if multiplier > 1:
		# Pequeño "salto" de escala para que se note el cambio.
		_multiplier.pivot_offset = _multiplier.size / 2.0
		_multiplier.scale = Vector2(1.6, 1.6)
		create_tween().tween_property(_multiplier, "scale", Vector2.ONE, 0.3) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_level_changed(level: int) -> void:
	if Engine.is_editor_hint():
		return
	_caption.text = "NIVEL %d  ·  %s" % [level, Missions.rank_name().to_upper()]
	_progress = GameState.level_progress()
	queue_redraw()


func _update_mission() -> void:
	var m := Missions.current
	if m.is_empty():
		_mission.text = "Próxima misión…" if Missions.completed_count > 0 else ""
		_mission.modulate.a = 0.5
		_mission_progress = 0.0
	else:
		var line := "%d / %d" % [Missions.progress, Missions.goal]
		if m.has("time"):
			_shown_seconds = ceili(Missions.time_left)
			line += "   ·   %d s" % _shown_seconds
		_mission.text = "%s\n%s" % [Missions.describe(), line]
		_mission.modulate.a = 1.0
		_mission_progress = float(Missions.progress) / maxi(1, Missions.goal)
	queue_redraw()


func _on_balls_changed(balls_left: int) -> void:
	_balls_left = balls_left
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(-box_size / 2.0, box_size)
	draw_rect(rect, Color(0.03, 0.02, 0.1, 0.75))
	var corners := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
			rect.end, Vector2(rect.position.x, rect.end.y)])
	Neon.polyline(self, corners, color.lerp(Color.WHITE, _flash * 0.6), 3.0 + 2.0 * _flash, true)
	# Bolas: llenas las que quedan, solo el contorno las perdidas (mínimo 3).
	for i in maxi(3, _balls_left):
		var center := rect.position + Vector2(14.0 + i * 13.0, 15.0)
		if i < _balls_left:
			draw_circle(center, 4.5, Color("ff3df2"))
		else:
			draw_arc(center, 4.5, 0.0, TAU, 16, Color(1, 0.24, 0.95, 0.4), 1.5, true)
	# Barra de la misión (magenta) y barra hacia la meta del nivel (cian).
	var mission_bar := Rect2(rect.position + Vector2(10, rect.size.y - 17), Vector2(rect.size.x - 20, 4))
	draw_rect(mission_bar, Color(1, 0.24, 0.95, 0.15))
	draw_rect(Rect2(mission_bar.position, Vector2(mission_bar.size.x * _mission_progress, mission_bar.size.y)),
			Color(1, 0.5, 0.97))
	var bar := Rect2(rect.position + Vector2(10, rect.size.y - 9), Vector2(rect.size.x - 20, 4))
	draw_rect(bar, Color(color, 0.18))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * _progress, bar.size.y)),
			color.lerp(Color.WHITE, 0.3))
