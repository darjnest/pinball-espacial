extends Node2D
## Fondo espacial: nebulosas suaves + estrellas, algunas titilando.
##
## Todo se dibuja por código (arte propio, sin imágenes). Las posiciones salen
## de un generador aleatorio con semilla fija: el cielo es "al azar" pero
## siempre el mismo cada vez que abres el juego.
##
## Rendimiento (medido en el emulador: este fondo bajaba el juego de 26 a 12 FPS):
## - Las nebulosas se generan UNA vez en una imagen chica (45x80) que se
##   estira con suavizado. Como son difusas, no se nota la baja resolución, y
##   la tarjeta gráfica pinta una sola imagen en vez de 40 círculos gigantes
##   semitransparentes encima de toda la pantalla.
## - Las estrellas se dibujan UNA vez. Las que titilan están repartidas en
##   4 grupos (nodos hijos), y cada grupo cambia su transparencia (`modulate`)
##   con un ritmo distinto: animar `modulate` no obliga a redibujar.
##
## Debe ser el primer hijo de la mesa para dibujarse detrás de todo.

@export var size: Vector2 = Vector2(720, 1280)
@export var star_count: int = 160
@export var random_seed: int = 7
## Fracción de estrellas que titilan (las demás quedan fijas).
@export_range(0.0, 1.0) var twinkle_ratio: float = 0.25
## Colores de las nebulosas (se reparten entre las 5 manchas).
@export var nebula_colors: PackedColorArray = PackedColorArray([
		Color(0.45, 0.1, 0.7), Color(0.05, 0.35, 0.6), Color(0.6, 0.1, 0.4)])

## Resolución de la imagen de nebulosas (se estira a `size`).
const NEBULA_RES := Vector2i(45, 80)

var _nebula_texture: ImageTexture
var _static_stars: Array[Dictionary] = []


const TWINKLE_GROUPS := 4

## Un grupo de estrellas que titilan juntas. Es una "clase interna": vive
## dentro de este script.
class StarGroup extends Node2D:
	var stars: Array[Dictionary] = []
	var speed := 1.0
	var phase := 0.0

	func _draw() -> void:
		for s in stars:
			draw_circle(s.pos, s.r, Color(s.tint, s.alpha))


var _groups: Array[StarGroup] = []
var _time := 0.0


func _ready() -> void:
	for i in TWINKLE_GROUPS:
		var group := StarGroup.new()
		group.speed = 1.2 + i * 0.6
		group.phase = i * 1.7
		add_child(group)
		_groups.append(group)
	regenerate(nebula_colors, random_seed)


func _process(delta: float) -> void:
	_time += delta
	for group in _groups:
		group.modulate.a = 0.55 + 0.45 * sin(_time * group.speed + group.phase)


## Rehace el cielo con otros colores y otra semilla (se usa al cambiar de nivel).
func regenerate(colors: PackedColorArray, new_seed: int) -> void:
	nebula_colors = colors
	random_seed = new_seed
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	_nebula_texture = _make_nebula_texture(rng)
	_static_stars.clear()
	for group in _groups:
		group.stars.clear()

	var tints := [Color(1, 1, 1), Color(0.75, 0.85, 1), Color(1, 0.8, 0.95)]
	for i in star_count:
		var star := {
			"pos": Vector2(rng.randf() * size.x, rng.randf() * size.y),
			"r": rng.randf_range(0.6, 2.0),
			"alpha": rng.randf_range(0.25, 0.9),
			# Algunas estrellas levemente azules o rosadas, como en fotos reales.
			"tint": tints[rng.randi() % tints.size()],
		}
		if rng.randf() < twinkle_ratio:
			_groups[i % TWINKLE_GROUPS].stars.append(star)
		else:
			_static_stars.append(star)
	for group in _groups:
		group.queue_redraw()
	queue_redraw()


func _draw() -> void:
	draw_texture_rect(_nebula_texture, Rect2(Vector2.ZERO, size), false)
	for s in _static_stars:
		draw_circle(s.pos, s.r, Color(s.tint, s.alpha))


## Genera las nebulosas como manchas de color difusas (curva gaussiana).
func _make_nebula_texture(rng: RandomNumberGenerator) -> ImageTexture:
	var colors := nebula_colors
	var blobs: Array[Dictionary] = []
	var scale := Vector2(NEBULA_RES) / size  # de coordenadas de mesa a píxeles de la imagen
	for i in 5:
		blobs.append({
			"pos": Vector2(rng.randf() * size.x, rng.randf() * size.y) * scale,
			"r": rng.randf_range(160.0, 320.0) * scale.x,
			"color": colors[i % colors.size()],
		})

	var image := Image.create(NEBULA_RES.x, NEBULA_RES.y, false, Image.FORMAT_RGBA8)
	for y in NEBULA_RES.y:
		for x in NEBULA_RES.x:
			var rgb := Vector3.ZERO
			var alpha := 0.0
			for b in blobs:
				var d2: float = Vector2(x, y).distance_squared_to(b.pos)
				var w: float = exp(-d2 / (b.r * b.r * 0.35)) * 0.14
				rgb += Vector3(b.color.r, b.color.g, b.color.b) * w
				alpha += w
			if alpha > 0.0:
				rgb /= alpha
			image.set_pixel(x, y, Color(rgb.x, rgb.y, rgb.z, minf(alpha, 0.35)))
	return ImageTexture.create_from_image(image)
