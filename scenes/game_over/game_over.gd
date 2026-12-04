extends CanvasLayer
## Pantalla de fin del juego: puntaje final, récord y "toca para jugar de nuevo".
##
## Es un CanvasLayer para quedar encima de todo. Empieza oculta; la escena
## Main llama a `show_result()` cuando GameState avisa `game_over`.
## Al tocar (o con Espacio/Enter) emite `restart_requested`.

signal restart_requested

## Segundos antes de aceptar el toque: si estabas apretando un flipper justo
## cuando se perdió la última bola, no queremos reiniciar sin que lo veas.
const ACCEPT_INPUT_AFTER := 1.0

var _accepting := false
var _time := 0.0

@onready var _root: Control = $Root
@onready var _score_label: Label = $Root/Box/Score
@onready var _record_label: Label = $Root/Box/Record
@onready var _rank_label: Label = $Root/Box/Rank
@onready var _hint_label: Label = $Root/Box/Hint


func _ready() -> void:
	visible = false
	set_process(false)


func show_result(final_score: int, is_record: bool, high_score: int) -> void:
	_score_label.text = str(final_score)
	if is_record:
		_record_label.text = "¡NUEVO RÉCORD!"
		_record_label.add_theme_color_override("font_color", Color("ffd23d"))
	else:
		_record_label.text = "RÉCORD  %d" % high_score
	_rank_label.text = "RANGO  %s  ·  %d MISIONES" % [Missions.rank_name().to_upper(), Missions.completed_count]
	visible = true
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.5)
	_time = 0.0
	set_process(true)
	await get_tree().create_timer(ACCEPT_INPUT_AFTER, false).timeout
	_accepting = true


func _process(delta: float) -> void:
	# El texto "toca para jugar" parpadea suavemente.
	_time += delta
	_hint_label.modulate.a = 0.4 + 0.6 * absf(sin(_time * 2.5))


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not _accepting:
		return
	var tapped: bool = event is InputEventScreenTouch and event.pressed
	var key := event.is_action_pressed(&"launch") or event.is_action_pressed(&"ui_accept")
	if tapped or key:
		_accepting = false
		restart_requested.emit()
