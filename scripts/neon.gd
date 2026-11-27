class_name Neon
extends RefCounted
## Funciones para dibujar líneas con aspecto de tubo de neón.
##
## Truco: dibujamos la misma línea dos veces: una ancha y transparente (el
## halo) y encima una más clara (el núcleo). Es mucho más
## barato que un efecto de post-procesado (glow) y se ve igual en todos los
## celulares, incluso en los modestos.
##
## Son funciones `static`: se usan sin crear un objeto, por ejemplo
## `Neon.polyline(self, puntos, color)` dentro de un `_draw()`.

## Ancho y opacidad del halo (relativos a la línea).
const HALO_WIDTH := 3.2
const HALO_ALPHA := 0.16
## Segmentos de los círculos: 32 se ve redondo y cuesta menos que 48.
const ARC_SEGMENTS := 32

## Ajustes de calidad (estáticos: valen para todo el juego).
## `glow` = dibujar el halo; `antialias` = bordes suavizados.
static var glow := true
static var antialias := true


static func polyline(canvas: CanvasItem, points: PackedVector2Array, color: Color,
		width: float = 3.0, closed: bool = false) -> void:
	if points.size() < 2:
		return
	var pts := points
	if closed:
		pts = points.duplicate()
		pts.append(points[0])
	# Rendimiento (medido en un Xiaomi con GPU Mali-G57): antes eran 4 pasadas
	# por línea y el juego no pasaba de ~38 FPS. Ahora son 2: halo y núcleo.
	# El halo es ancho y transparente: no necesita bordes suavizados.
	if glow:
		canvas.draw_polyline(pts, Color(color, color.a * HALO_ALPHA), width * HALO_WIDTH, false)
	# Núcleo aclarado: es lo que hace que "parezca encendido".
	canvas.draw_polyline(pts, color.lerp(Color.WHITE, 0.3), width, antialias)


static func circle(canvas: CanvasItem, center: Vector2, radius: float, color: Color,
		width: float = 3.0) -> void:
	if glow:
		canvas.draw_arc(center, radius, 0.0, TAU, ARC_SEGMENTS, Color(color, color.a * HALO_ALPHA),
				width * HALO_WIDTH, false)
	canvas.draw_arc(center, radius, 0.0, TAU, ARC_SEGMENTS, color.lerp(Color.WHITE, 0.3), width, antialias)


## Halo suave relleno (para la bola o luces): círculos concéntricos transparentes.
static func glow_dot(canvas: CanvasItem, center: Vector2, radius: float, color: Color,
		spread: float = 2.2) -> void:
	if not glow:
		return
	const STEPS := 3
	for i in STEPS:
		var t := float(i) / STEPS
		canvas.draw_circle(center, lerpf(radius * spread, radius, t), Color(color, 0.09 + 0.05 * t))
