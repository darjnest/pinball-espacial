extends CanvasLayer
## Portada: título, récord y botones "Jugar" y "Ajustes".
##
## Se ve encima de la mesa (que queda detenida y oscurecida detrás, como
## vitrina). No sabe cómo se empieza a jugar: solo emite señales y la escena
## Main decide.

signal play_pressed
signal settings_pressed

var _time := 0.0

@onready var _title: Label = %Title
@onready var _record: Label = %Record


func _ready() -> void:
	%Play.pressed.connect(func() -> void: play_pressed.emit())
	%Settings.pressed.connect(func() -> void: settings_pressed.emit())


func show_title() -> void:
	var lines: PackedStringArray = []
	if GameState.high_score > 0:
		lines.append("RÉCORD  %d" % GameState.high_score)
	if Missions.best_rank > 0:
		lines.append("MEJOR RANGO  %s" % Missions.rank_name(Missions.best_rank).to_upper())
	_record.text = "\n".join(lines)
	visible = true
	set_process(true)


func hide_title() -> void:
	visible = false
	set_process(false)


func _process(delta: float) -> void:
	# El título "late" suavemente, como un letrero de neón.
	_time += delta
	var glow := 0.8 + 0.2 * sin(_time * 3.0)
	_title.modulate = Color(glow, glow, glow)
	_title.scale = Vector2.ONE * (1.0 + 0.015 * sin(_time * 1.5))
