extends Node2D
## Mesa principal: conecta las piezas entre sí mediante señales y construye
## cada nivel a partir de LevelGenerator.
##
## Lo fijo (paredes, flippers, lanzador, slingshots, desagüe) está en la
## escena. Lo que cambia en cada nivel (bumpers, agujeros, luces x2/x3,
## rollovers, colores) se crea por código en `load_level()`.
##
## Controles:
## - Celular: con la bola en el lanzador, arrastra hacia abajo en cualquier
##   parte y suelta. En juego, toque en mitad izquierda / derecha = flippers.
## - Editor: Espacio o ↓ para el lanzador (mantener para cargar),
##   ← → o Z / M para los flippers. El mouse también cuenta como toque.
##
## Portal a la Dimensión Bonus: al entrar, la mesa congela la bola y emite
## `bonus_requested`; la escena Main abre la otra pantalla y al volver llama a
## `resume_from_bonus()`. Si nadie escucha (escena ejecutada sola con F6), el
## portal funciona como salida normal y la bola sigue en juego.

## La bola entró al portal: alguien debe abrir la Dimensión Bonus.
signal bonus_requested

const BUMPER_SCENE := preload("res://scenes/bumper/bumper.tscn")
const ROLLOVER_SCENE := preload("res://scenes/rollover/rollover.tscn")
const LIGHT_SCENE := preload("res://scenes/multiplier_light/multiplier_light.tscn")
const WORMHOLE_SCENE := preload("res://scenes/wormhole/wormhole.tscn")
const SPINNER_SCENE := preload("res://scenes/spinner/spinner.tscn")
const RAMP_SCENE := preload("res://scenes/ramp/ramp.tscn")

## Duración de la vibración al golpear un bumper o slingshot (ms).
@export var kicker_vibration_ms: int = 25
## Puntos por viajar por un agujero de gusano.
@export var wormhole_points: int = 500
## Bonus por encender todos los rollovers.
@export var rollover_bonus: int = 1000
## Puntos por recorrer la rampa completa.
@export var ramp_points: int = 750

## Gravedad extra por nivel (0.06 = +6 % por nivel) y tope.
const GRAVITY_STEP_PER_LEVEL := 0.06
const GRAVITY_MAX_FACTOR := 1.3

## El portal del nivel actual (se crea en `load_level`).
var portal: Wormhole
## Lo que generó LevelGenerator para el nivel actual.
var current_spec: Dictionary

@onready var ball: Ball = $Ball
@onready var lane_spawn: Marker2D = $LaneSpawn
@onready var plunger: Plunger = $Plunger
@onready var drain: Drain = $Drain
@onready var touch_controls: TouchControls = $TouchControls
## Contenedor de los puntos flotantes; está después de la bola en el árbol
## para que se dibujen encima de ella.
@onready var popups: Node2D = $Popups
@onready var walls: Wall = $Walls
@onready var lane_gate: Wall = $LaneGate
@onready var starfield: Node2D = $Starfield
@onready var art: Node2D = $PlayfieldArt
@onready var score_display: Node2D = $ScoreDisplay
@onready var bumpers_root: Node2D = $Bumpers
@onready var rollovers_root: Node2D = $Rollovers
@onready var lights_root: Node2D = $MultiplierLights
@onready var wormholes_root: Node2D = $Wormholes
@onready var spinners_root: Node2D = $Spinners
@onready var ramps_root: Node2D = $Ramps


func _ready() -> void:
	GameState.start_game()
	drain.ball_drained.connect(_on_ball_drained)
	plunger.ball_ready_changed.connect(_on_plunger_ball_ready_changed)
	# Las piezas fijas que dan puntos (los slingshots) se conectan una vez.
	# `bind(kicker)` agrega el kicker como argumento extra: así sabemos cuál
	# fue (para el color de los puntos flotantes y el sonido).
	for kicker in _own(&"kickers"):
		kicker.hit.connect(_on_kicker_hit.bind(kicker))
	load_level(GameState.level)
	# Marcadores de objetivo: se actualizan con cada misión nueva o terminada.
	Missions.mission_started.connect(func(_m: Dictionary) -> void: _refresh_markers())
	Missions.mission_completed.connect(func(_m: Dictionary, _r: int) -> void: _refresh_markers())
	Missions.mission_failed.connect(func(_m: Dictionary) -> void: _refresh_markers())
	_serve_ball()


## Nodos del grupo que están dentro de esta mesa. Los grupos son de todo el
## árbol, y la Dimensión Bonus tiene sus propios bumpers.
func _own(group: StringName) -> Array[Node]:
	return get_tree().get_nodes_in_group(group).filter(is_ancestor_of)


# --- Construcción de niveles -------------------------------------------------

## Genera y construye el nivel. Cada llamada sin `seed_value` da una mesa nueva.
func load_level(level: int, seed_value: int = randi()) -> void:
	current_spec = LevelGenerator.generate(level, seed_value)
	var spec := current_spec
	var palette: Dictionary = spec.palette
	var accents: Array = palette.accents
	_clear_layout()

	for i in spec.bumpers.size():
		var bumper: Bumper = BUMPER_SCENE.instantiate()
		bumper.position = spec.bumpers[i]
		bumper.color = accents[i % accents.size()]
		bumpers_root.add_child(bumper)
		bumper.hit.connect(_on_kicker_hit.bind(bumper))

	for pos in spec.rollovers:
		var rollover: Rollover = ROLLOVER_SCENE.instantiate()
		rollover.position = pos
		rollover.color = accents[0]
		rollovers_root.add_child(rollover)
		rollover.rolled.connect(_on_rollover_rolled)

	for value in [2, 3]:
		var light: MultiplierLight = LIGHT_SCENE.instantiate()
		light.position = spec["x%d" % value]
		light.value = value
		light.color = accents[value - 1]
		lights_root.add_child(light)
		light.selected.connect(_on_multiplier_selected.bind(light))

	# Portal (arriba): lleva a la Dimensión Bonus y es la salida al volver.
	portal = WORMHOLE_SCENE.instantiate()
	portal.position = spec.portal
	portal.mode = Wormhole.Mode.PORTAL
	portal.exit_angle_deg = spec.portal_exit_deg
	portal.color = accents[1]
	wormholes_root.add_child(portal)
	portal.portal_entered.connect(_on_portal_entered)
	# Agujero de abajo: teletransporta al portal (sale disparada hacia los bumpers).
	var low: Wormhole = WORMHOLE_SCENE.instantiate()
	low.position = spec.wormhole_low
	low.partner = portal
	low.color = accents[2]
	wormholes_root.add_child(low)
	low.traveled.connect(_on_wormhole_traveled)

	for pos in spec.spinners:
		var spinner: Spinner = SPINNER_SCENE.instantiate()
		spinner.position = pos
		spinner.color = accents[0]
		spinners_root.add_child(spinner)
		spinner.spun.connect(_on_spinner_spun.bind(spinner))

	var ramp: Ramp = RAMP_SCENE.instantiate()
	ramps_root.add_child(ramp)  # primero al árbol: setup() usa su nodo Mouth
	ramp.setup(spec.ramp.entry, spec.ramp.exit, palette.wall.lerp(Color.WHITE, 0.2))
	ramp.ridden.connect(_on_ramp_ridden)

	_apply_palette(palette, spec)
	_apply_difficulty(level)
	_refresh_markers()


## Borra las piezas del nivel anterior.
func _clear_layout() -> void:
	for container in [bumpers_root, rollovers_root, lights_root, wormholes_root, spinners_root, ramps_root]:
		for child in container.get_children():
			# remove_child primero: así deja de estar en los grupos al instante
			# (queue_free recién lo borra al final del cuadro).
			container.remove_child(child)
			child.queue_free()


func _apply_palette(palette: Dictionary, spec: Dictionary) -> void:
	walls.line_color = palette.wall
	walls.fill_color = palette.wall_fill
	lane_gate.line_color = palette.accents[1]
	score_display.color = palette.wall
	for sling in _own(&"kickers"):
		if sling is Slingshot:
			sling.color = palette.accents[1]
	starfield.regenerate(palette.nebula, palette.star_seed)
	# Decoración: planeta y órbita alrededor del grupo de bumpers.
	var planet: Dictionary = spec.planet
	art.planet_center = planet.pos
	art.planet_radius = planet.radius
	art.planet_color = Color.from_hsv(planet.hue, 0.7, 0.9)
	art.ring_color = Color.from_hsv(fposmod(planet.hue + 0.15, 1.0), 0.7, 1.0)
	var orbit := 0.0
	for b in spec.bumpers:
		orbit = maxf(orbit, b.distance_to(spec.cluster_center))
	art.orbit_center = spec.cluster_center
	art.orbit_radius = orbit + 70.0
	art.orbit_color = Color(palette.wall, 0.35)


## Pone un anillo giratorio sobre las piezas que pide la misión actual
## (y quita los de la misión anterior).
func _refresh_markers() -> void:
	for marker in find_children("*TargetMarker*", "", true, false):
		# Sacarlo del árbol ya: si solo usáramos queue_free(), el nuevo marcador
		# que agregamos en este mismo cuadro chocaría de nombre con el viejo.
		marker.get_parent().remove_child(marker)
		marker.queue_free()
	var target: StringName = Missions.current.get("target", &"")
	var ring := Color("ff3df2")
	match target:
		&"bumper":
			for b in bumpers_root.get_children():
				TargetMarker.attach(b, 48.0, ring)
		&"rollover":
			for r in rollovers_root.get_children():
				TargetMarker.attach(r, 26.0, ring)
		&"x3":
			for light: MultiplierLight in lights_root.get_children():
				if light.value == 3:
					TargetMarker.attach(light, 34.0, ring)
		&"portal":
			TargetMarker.attach(portal, 42.0, ring)
		&"wormhole":
			for w: Wormhole in wormholes_root.get_children():
				if w != portal:
					TargetMarker.attach(w, 42.0, ring)
		&"spinner":
			for sp in spinners_root.get_children():
				TargetMarker.attach(sp, 56.0, ring)
		&"ramp":
			for r: Ramp in ramps_root.get_children():
				TargetMarker.attach(r, 30.0, ring).position = r.get_node("Mouth").position
		&"slingshot":
			for sling in _own(&"kickers"):
				if sling is Slingshot:
					# El origen del slingshot es su vértice de arriba: centramos el
					# anillo en el triángulo.
					var dir := 1.0 if sling.side == Slingshot.TableSide.LEFT else -1.0
					TargetMarker.attach(sling, 70.0, ring).position = Vector2(30.0 * dir, 103.0)


## Más nivel = un poco más de gravedad (la bola cae más rápido).
func _apply_difficulty(level: int) -> void:
	var factor := minf(1.0 + GRAVITY_STEP_PER_LEVEL * (level - 1), GRAVITY_MAX_FACTOR)
	var base: float = ProjectSettings.get_setting("physics/2d/default_gravity")
	# La gravedad es una propiedad del "espacio" físico del mundo 2D.
	PhysicsServer2D.area_set_param(get_world_2d().space, PhysicsServer2D.AREA_PARAM_GRAVITY,
			base * factor)


# --- Bola ----------------------------------------------------------------------

## Pone la bola sobre el lanzador.
func _serve_ball() -> void:
	ball.reset_to(lane_spawn.global_position)


## Detiene la bola en su lugar (para el cambio de nivel).
func freeze_ball() -> void:
	ball.set_deferred("freeze", true)
	ball.visible = false


## Después de cambiar de nivel: la bola vuelve al lanzador, sin perderla.
func serve_after_level_change() -> void:
	ball.visible = true
	ball.freeze = false
	_serve_ball()


## Solo para depuración: hace como si la bola hubiera entrado al portal.
func debug_enter_portal() -> void:
	_on_portal_entered(ball, portal)


## Vuelve de la Dimensión Bonus: la bola sale disparada por el portal.
func resume_from_bonus() -> void:
	ball.visible = true
	ball.freeze = false
	portal.receive(ball)


func _on_ball_drained(_ball: Ball) -> void:
	Sfx.play(&"drain")
	Missions.on_ball_lost()
	# GameState descuenta la bola y apaga el multiplicador. Si era la última,
	# emite `game_over` y la escena Main muestra la pantalla final.
	if GameState.lose_ball():
		ScorePopup.spawn(popups, Vector2(330, 690), "QUEDAN %d" % GameState.balls_left, Color("00e5ff"), 40)
		_serve_ball()
	elif GameState.game_over.get_connections().is_empty():
		# Escena ejecutada sola (sin Main): empezamos otra partida directamente.
		GameState.start_game()
		_serve_ball()
	else:
		ball.visible = false
		# Borramos los textos flotantes: al desactivarse la mesa sus animaciones
		# se pausan y quedarían congelados detrás de la pantalla final.
		for popup in popups.get_children():
			popup.queue_free()


# --- Puntaje -------------------------------------------------------------------

func _on_kicker_hit(points: int, kicker: Node2D) -> void:
	var awarded := GameState.add_score(points)
	# Puntos flotantes sobre la bola, del color del kicker que golpeó.
	ScorePopup.spawn(popups, ball.global_position + Vector2(0, -30), "+%d" % awarded, kicker.color)
	Sfx.play(&"bumper" if kicker is Bumper else &"slingshot", 0.08)
	Missions.report(&"bumper" if kicker is Bumper else &"slingshot")
	# Vibra solo si el jugador lo permite (Ajustes). En el PC no hace nada.
	# Necesita el permiso VIBRATE, activado en el preset de exportación.
	Settings.vibrate(kicker_vibration_ms)


func _on_multiplier_selected(value: int, light: MultiplierLight) -> void:
	if value == 3:
		Missions.report(&"x3")
	if GameState.select_multiplier(value):
		ScorePopup.spawn(popups, light.global_position + Vector2(0, -36), "x%d!" % value, light.color, 34)
		Sfx.play(&"multiplier")
		Settings.vibrate(60)  # más larga que un bumper: es un logro


func _on_wormhole_traveled(_ball: Ball, _from: Wormhole, to: Wormhole) -> void:
	var awarded := GameState.add_score(wormhole_points)
	ScorePopup.spawn(popups, to.global_position + Vector2(0, -44), "+%d" % awarded, to.color, 30)
	Sfx.play(&"warp")
	Settings.vibrate(80)
	Missions.report(&"wormhole")


func _on_portal_entered(_ball: Ball, _wormhole: Wormhole) -> void:
	var awarded := GameState.add_score(wormhole_points)
	ScorePopup.spawn(popups, portal.global_position + Vector2(0, -44), "+%d" % awarded, portal.color, 30)
	Settings.vibrate(150)
	Sfx.play(&"portal")
	Missions.report(&"portal")
	if bonus_requested.get_connections().is_empty():
		# Nadie abre la otra pantalla (escena ejecutada sola): seguimos jugando.
		portal.receive(ball)
		return
	# "Congelar" detiene la física de la bola. Usamos set_deferred porque esta
	# señal llega en medio del paso de física, cuando no se deben cambiar
	# propiedades físicas directamente.
	freeze_ball()
	bonus_requested.emit()


func _on_rollover_rolled(rollover: Rollover) -> void:
	var awarded := GameState.add_score(rollover.points)
	ScorePopup.spawn(popups, rollover.global_position + Vector2(0, -30), "+%d" % awarded, rollover.color, 20)
	Sfx.play(&"rollover", 0.05)
	var all := _own(&"rollovers")
	if all.all(func(r: Rollover) -> bool: return r.lit):
		var bonus := GameState.add_score(rollover_bonus)
		ScorePopup.spawn(popups, Vector2(330, 690), "¡BONUS +%d!" % bonus, rollover.color, 36)
		Settings.vibrate(120)
		Sfx.play(&"bonus")
		Missions.report(&"rollover_set")
		# Los apagamos un momento después, para que se vean todos encendidos.
		get_tree().create_timer(0.6, false).timeout.connect(func() -> void:
			for r: Rollover in all:
				if is_instance_valid(r):
					r.turn_off())


func _on_spinner_spun(points: int, _spinner: Spinner) -> void:
	GameState.add_score(points)
	Sfx.play(&"spinner", 0.1, -6.0)
	Missions.report(&"spin")


func _on_ramp_ridden(_ball: Ball) -> void:
	var awarded := GameState.add_score(ramp_points)
	ScorePopup.spawn(popups, ball.global_position + Vector2(0, -60), "¡RAMPA!  +%d" % awarded, Color("00e5ff"), 30)
	Settings.vibrate(60)
	Missions.report(&"ramp")


func _on_plunger_ball_ready_changed(has_ball: bool) -> void:
	# Con la bola en el carril, los toques controlan el lanzador.
	touch_controls.launch_mode = has_ball
