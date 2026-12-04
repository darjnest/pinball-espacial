extends Node
## Efectos de sonido y música (autoload "Sfx"). Uso: `Sfx.play(&"bumper")`.
##
## Por qué un autoload: el sonido lo dispara casi cualquier pieza (flipper,
## lanzador, mesa, Dimensión Bonus) y no tiene sentido que cada escena cargue
## sus propios reproductores. Aquí se cargan una sola vez.
##
## Cada sonido tiene su AudioStreamPlayer con `max_polyphony`: puede sonar
## varias veces encimado (por ejemplo, dos bumpers seguidos) sin cortarse.
##
## Los .wav están en assets/sfx/ y salen de tools/make_sfx.py. Para cambiar
## uno, reemplaza el archivo (por ejemplo, con uno exportado desde jsfxr).

const SOUNDS := {
	&"flipper": preload("res://assets/sfx/flipper.wav"),
	&"bumper": preload("res://assets/sfx/bumper.wav"),
	&"slingshot": preload("res://assets/sfx/slingshot.wav"),
	&"launch": preload("res://assets/sfx/launch.wav"),
	&"rollover": preload("res://assets/sfx/rollover.wav"),
	&"multiplier": preload("res://assets/sfx/multiplier.wav"),
	&"bonus": preload("res://assets/sfx/bonus.wav"),
	&"warp": preload("res://assets/sfx/warp.wav"),
	&"portal": preload("res://assets/sfx/portal.wav"),
	&"escape": preload("res://assets/sfx/escape.wav"),
	&"drain": preload("res://assets/sfx/drain.wav"),
	&"game_over": preload("res://assets/sfx/game_over.wav"),
	&"level_up": preload("res://assets/sfx/level_up.wav"),
	&"mission_start": preload("res://assets/sfx/mission_start.wav"),
	&"mission_done": preload("res://assets/sfx/mission_done.wav"),
	&"rank_up": preload("res://assets/sfx/rank_up.wav"),
	&"spinner": preload("res://assets/sfx/spinner.wav"),
	&"ramp": preload("res://assets/sfx/ramp.wav"),
}
const MUSIC := preload("res://assets/sfx/music.wav")

## Volumen general de los efectos (dB). 0 = tal cual, -6 = la mitad.
@export var master_volume_db: float = -4.0
## Volumen de la música (más baja que los efectos para no taparlos).
@export var music_volume_db: float = -15.0

var _players: Dictionary[StringName, AudioStreamPlayer] = {}
var _music: AudioStreamPlayer


func _ready() -> void:
	# Que suene también en pausa (los menús usan efectos, y la música sigue).
	process_mode = Node.PROCESS_MODE_ALWAYS
	for sound_name: StringName in SOUNDS:
		var player := AudioStreamPlayer.new()
		player.stream = SOUNDS[sound_name]
		player.max_polyphony = 4
		player.bus = &"SFX"  # bus de efectos (se silencia desde Ajustes)
		add_child(player)
		_players[sound_name] = player
	_music = AudioStreamPlayer.new()
	# Copiamos el .wav y le activamos el loop por código: así no dependemos de
	# la configuración de importación. `loop_end` se mide en muestras.
	var stream: AudioStreamWAV = MUSIC.duplicate()
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	_music.stream = stream
	_music.volume_db = music_volume_db
	_music.bus = &"Music"  # bus de música (se silencia desde Ajustes)
	add_child(_music)


## Empieza la música (si ya está sonando, no la reinicia).
func play_music() -> void:
	if not _music.playing:
		_music.play()


## 1.0 = velocidad normal; 1.1 = 10 % más rápida (y un poco más aguda).
func set_music_speed(speed: float) -> void:
	_music.pitch_scale = speed


## Reproduce un sonido. `pitch_variation` (0..1) cambia el tono al azar un
## poco cada vez: así 20 golpes seguidos al bumper no suenan idénticos.
func play(sound_name: StringName, pitch_variation: float = 0.0, volume_db: float = 0.0) -> void:
	var player: AudioStreamPlayer = _players.get(sound_name)
	if player == null:
		push_warning("Sfx: no existe el sonido '%s'" % sound_name)
		return
	player.pitch_scale = 1.0 + randf_range(-pitch_variation, pitch_variation)
	player.volume_db = master_volume_db + volume_db
	player.play()
