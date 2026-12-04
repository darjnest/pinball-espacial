class_name LevelGenerator
extends RefCounted
## Genera al azar la disposición de una mesa (un "nivel").
##
## No crea nodos: devuelve un diccionario con posiciones y colores, y la mesa
## construye las piezas a partir de él. Separarlo así permite probar el
## generador solo (miles de mesas en segundos) sin cargar escenas.
##
## Lo fijo de la mesa (paredes, flippers, lanzador, slingshots, deflector,
## recuadro de puntaje) NO cambia. Lo que se genera:
##   - grupo de bumpers (forma, tamaño, posición y cantidad según el nivel)
##   - agujeros de gusano (portal arriba, teletransporte abajo)
##   - luces x2 / x3
##   - rollovers
##   - una rampa (lado izquierdo o derecho) y 1–2 spinners
##   - planeta decorativo y paleta de colores
##
## Reglas de espacio (para que la bola siempre pueda pasar):
##   - Entre dos piezas sólidas (bumpers) o entre un bumper y una pared queda
##     al menos un hueco de BALL_GAP (bola + margen).
##   - Las piezas que la bola atraviesa (áreas) no se tocan entre sí ni con
##     los bumpers, para que se vean limpias.
## Si con una semilla no logra ubicar algo tras muchos intentos, prueba otra
## forma o posición; en el peor caso devuelve la mesa por defecto.

const BUMPER_RADIUS := 32.0
const BALL_RADIUS := 14.0
## Hueco mínimo libre entre piezas sólidas: el diámetro de la bola + margen.
const BALL_GAP := BALL_RADIUS * 2.0 + 18.0

# Zona jugable (coordenadas de la mesa, 720x1280).
const LEFT_WALL := 20.0
const RIGHT_WALL := 640.0      # separador del carril del lanzador
const DOME_CENTER := Vector2(360, 360)
const DOME_RADIUS := 340.0
const LOWEST_Y := 840.0        # más abajo empiezan los slingshots y flippers
const SCORE_BOX := Rect2(185, 175, 320, 150)  # recuadro de puntaje y misión
const DEFLECTOR_A := Vector2(20, 280)
const DEFLECTOR_B := Vector2(172, 376)

const AREA_RADIUS := {"rollover": 16.0, "light": 22.0, "wormhole": 30.0, "ramp_mouth": 26.0}
## Un spinner ocupa de poste a poste ±48 px: lo tratamos como pieza sólida.
const SPINNER_RADIUS := 48.0
## Salidas de la rampa: sobre la guía izquierda o derecha, cayendo al flipper.
const RAMP_EXITS := {-1: Vector2(50, 880), 1: Vector2(610, 880)}
const ROLLOVER_COUNT := 5
const MAX_TRIES := 400


static func generate(level: int, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for attempt in 20:
		var spec := _try_generate(level, rng)
		if not spec.is_empty():
			spec["seed"] = seed_value
			return spec
	push_warning("LevelGenerator: no se pudo generar con la semilla %d; uso la mesa por defecto." % seed_value)
	return default_spec(level)


## Cantidad de bumpers según el nivel: 3, 4, 5, 6, 6, 6…
static func bumper_count(level: int) -> int:
	return clampi(2 + level, 3, 6)


static func _try_generate(level: int, rng: RandomNumberGenerator) -> Dictionary:
	var placed: Array[Dictionary] = []  # {pos, r, solid}
	var bumpers := _place_bumper_cluster(bumper_count(level), rng, placed)
	if bumpers.is_empty():
		return {}
	var cluster_center := Vector2.ZERO
	for b in bumpers:
		cluster_center += b
	cluster_center /= bumpers.size()

	# Rampa: la boca va cerca de un costado (así el tubo, que sube y baja por
	# ese costado, no tapa el recuadro de puntaje). Sale sobre la guía de ese lado.
	var side := -1 if rng.randf() < 0.5 else 1
	var mouth_region := Rect2(80, 540, 80, 180) if side < 0 else Rect2(525, 540, 75, 180)
	var ramp_mouth = _place_area(rng, placed, AREA_RADIUS.ramp_mouth, mouth_region)
	if ramp_mouth == null:
		return {}
	# Spinners: 1 en los primeros niveles, 2 desde el nivel 3.
	var spinners: Array[Vector2] = []
	for i in (1 if level < 3 else 2):
		var sp = _place_solid(rng, placed, SPINNER_RADIUS, Rect2(80, 340, 500, 480))
		if sp == null:
			return {}
		spinners.append(sp)

	# Portal (agujero de arriba): en la parte alta, a la izquierda o a la derecha.
	var portal = _place_area(rng, placed, AREA_RADIUS.wormhole, Rect2(60, 110, 520, 200))
	# Agujero de abajo: en la mitad inferior.
	var low = _place_area(rng, placed, AREA_RADIUS.wormhole, Rect2(60, 560, 540, 260))
	var x3 = _place_area(rng, placed, AREA_RADIUS.light, Rect2(60, 90, 520, 260))
	var x2 = _place_area(rng, placed, AREA_RADIUS.light, Rect2(50, 330, 560, 480))
	if [portal, low, x3, x2].has(null):
		return {}
	var rollovers: Array[Vector2] = []
	for i in ROLLOVER_COUNT:
		var r = _place_area(rng, placed, AREA_RADIUS.rollover, Rect2(50, 300, 560, 520))
		if r == null:
			return {}
		rollovers.append(r)

	# Ambos agujeros disparan la bola hacia el grupo de bumpers.
	var portal_exit: float = rad_to_deg((cluster_center - portal).angle())
	var low_exit: float = rad_to_deg((cluster_center - low).angle())

	var hue := rng.randf()
	return {
		"level": level,
		"bumpers": bumpers,
		"cluster_center": cluster_center,
		"portal": portal, "portal_exit_deg": portal_exit,
		"wormhole_low": low, "wormhole_low_exit_deg": low_exit,
		"x2": x2, "x3": x3,
		"rollovers": rollovers,
		"ramp": {"entry": ramp_mouth, "exit": RAMP_EXITS[side]},
		"spinners": spinners,
		"planet": _place_planet(rng, placed),
		"palette": make_palette(hue, rng),
	}


## Coloca los bumpers en un polígono regular (triángulo, cuadrado…), girado y
## de tamaño al azar, a veces con un bumper extra al centro.
static func _place_bumper_cluster(count: int, rng: RandomNumberGenerator,
		placed: Array[Dictionary]) -> Array[Vector2]:
	for t in MAX_TRIES:
		var with_center := count >= 5 and rng.randf() < 0.5
		var ring := count - 1 if with_center else count
		# Radio mínimo para que entre vecinos del anillo pase la bola.
		var min_ring := (2.0 * BUMPER_RADIUS + BALL_GAP) / (2.0 * sin(PI / ring))
		if with_center:
			min_ring = maxf(min_ring, 2.0 * BUMPER_RADIUS + BALL_GAP)
		var radius := rng.randf_range(min_ring, min_ring + 45.0)
		var center := Vector2(rng.randf_range(200, 460), rng.randf_range(400, 600))
		var rotation := rng.randf() * TAU
		var points: Array[Vector2] = []
		for i in ring:
			points.append(center + Vector2.from_angle(rotation + TAU * i / ring) * radius)
		if with_center:
			points.append(center)
		var ok := true
		var trial: Array[Dictionary] = placed.duplicate()
		for p in points:
			if not _valid(p, BUMPER_RADIUS, true, trial):
				ok = false
				break
			trial.append({"pos": p, "r": BUMPER_RADIUS, "solid": true})
		if ok:
			placed.assign(trial)
			return points
	return []


## Busca un lugar libre al azar dentro de `region` para un área de radio `r`.
## Devuelve la posición o null si no encontró.
static func _place_area(rng: RandomNumberGenerator, placed: Array[Dictionary],
		r: float, region: Rect2):
	for t in MAX_TRIES:
		var p := Vector2(rng.randf_range(region.position.x, region.end.x),
				rng.randf_range(region.position.y, region.end.y))
		if _valid(p, r, false, placed):
			placed.append({"pos": p, "r": r, "solid": false})
			return p
	return null


## Como _place_area, pero para piezas sólidas (con paso para la bola).
static func _place_solid(rng: RandomNumberGenerator, placed: Array[Dictionary],
		r: float, region: Rect2):
	for t in MAX_TRIES:
		var p := Vector2(rng.randf_range(region.position.x, region.end.x),
				rng.randf_range(region.position.y, region.end.y))
		if _valid(p, r, true, placed):
			placed.append({"pos": p, "r": r, "solid": true})
			return p
	return null


static func _place_planet(rng: RandomNumberGenerator, placed: Array[Dictionary]) -> Dictionary:
	# Decoración: buscamos un hueco; si no hay, el planeta queda chico y tenue.
	for t in MAX_TRIES:
		var p := Vector2(rng.randf_range(110, 550), rng.randf_range(640, 790))
		var ok := true
		for item in placed:
			if p.distance_to(item.pos) < item.r + 70.0:
				ok = false
				break
		if ok:
			return {"pos": p, "radius": rng.randf_range(38, 56), "hue": rng.randf()}
	return {"pos": Vector2(330, 760), "radius": 26.0, "hue": rng.randf()}


## ¿Cabe una pieza de radio `r` en `p`? `solid` = la bola choca con ella.
static func _valid(p: Vector2, r: float, solid: bool, placed: Array[Dictionary]) -> bool:
	# Las piezas sólidas dejan pasar la bola entre ellas y las paredes.
	var wall_margin := r + (BALL_GAP if solid else 10.0)
	if p.x - wall_margin < LEFT_WALL or p.x + wall_margin > RIGHT_WALL:
		return false
	if p.y + r > LOWEST_Y:
		return false
	# Cúpula superior: el centro debe quedar dentro del arco, con margen.
	if p.y < DOME_CENTER.y and p.distance_to(DOME_CENTER) + wall_margin > DOME_RADIUS:
		return false
	if p.y - wall_margin < 20.0:
		return false
	if _segment_distance(p, DEFLECTOR_A, DEFLECTOR_B) < wall_margin:
		return false
	# El recuadro de puntaje no es sólido, pero no queremos piezas encima.
	if SCORE_BOX.grow(r + 8.0).has_point(p):
		return false
	for item in placed:
		var need: float = r + item.r + (BALL_GAP if solid and item.solid else 12.0)
		if p.distance_to(item.pos) < need:
			return false
	return true


static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))


## Paleta de colores a partir de un tono base (0..1): paredes, relleno,
## nebulosas y colores de las piezas, todos armónicos entre sí.
static func make_palette(hue: float, rng: RandomNumberGenerator) -> Dictionary:
	var h := func(offset: float) -> float: return fposmod(hue + offset, 1.0)
	return {
		"wall": Color.from_hsv(h.call(0.0), 0.85, 1.0),
		"wall_fill": Color.from_hsv(h.call(0.0), 0.8, 0.2),
		"accents": [Color.from_hsv(h.call(0.33), 0.8, 1.0), Color.from_hsv(h.call(0.5), 0.85, 1.0),
				Color.from_hsv(h.call(0.66), 0.75, 1.0)],
		"nebula": PackedColorArray([Color.from_hsv(h.call(0.05), 0.85, 0.65),
				Color.from_hsv(h.call(0.4), 0.85, 0.55), Color.from_hsv(h.call(0.75), 0.85, 0.6)]),
		"star_seed": rng.randi(),
	}


## La mesa original, por si el generador fallara.
static func default_spec(level: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0
	return {
		"level": level, "seed": 0,
		"bumpers": [Vector2(270, 440), Vector2(420, 420), Vector2(350, 560)] as Array[Vector2],
		"cluster_center": Vector2(347, 473),
		"portal": Vector2(110, 200), "portal_exit_deg": 50.0,
		"wormhole_low": Vector2(540, 720), "wormhole_low_exit_deg": -130.0,
		"x2": Vector2(120, 470), "x3": Vector2(200, 130),
		"rollovers": [Vector2(80, 640), Vector2(190, 620), Vector2(330, 640),
				Vector2(470, 620), Vector2(590, 640)] as Array[Vector2],
		"ramp": {"entry": Vector2(560, 640), "exit": RAMP_EXITS[1]},
		"spinners": [Vector2(470, 560)] as Array[Vector2],
		"planet": {"pos": Vector2(330, 760), "radius": 52.0, "hue": 0.7},
		"palette": make_palette(0.52, rng),
	}
