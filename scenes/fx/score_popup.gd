class_name ScorePopup
extends Label
## Texto flotante que aparece donde se ganan puntos ("+100", "x3!"),
## sube, se agranda un poco y se desvanece. Después se borra solo.
##
## Se crea por código con `ScorePopup.spawn(...)`; no necesita escena.

const RISE := 60.0       # px que sube
const DURATION := 0.8    # segundos en pantalla


static func spawn(parent: Node, at: Vector2, text: String, color: Color,
		font_size: int = 26) -> ScorePopup:
	var popup := ScorePopup.new()
	popup.text = text
	popup.add_theme_font_size_override("font_size", font_size)
	popup.add_theme_color_override("font_color", color.lerp(Color.WHITE, 0.35))
	popup.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.08))
	popup.add_theme_constant_override("outline_size", 6)
	popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	popup.size = Vector2(640, 60)
	popup.pivot_offset = popup.size / 2.0
	popup.position = at - popup.size / 2.0
	# Los Label filtran el mouse/toques por defecto; este no debe bloquear nada.
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(popup)
	popup._animate()
	return popup


func _animate() -> void:
	scale = Vector2(0.6, 0.6)
	var tween := create_tween()
	# set_parallel: las animaciones que siguen corren al mismo tiempo.
	tween.set_parallel(true)
	tween.tween_property(self, "scale", Vector2.ONE, 0.18) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "position:y", position.y - RISE, DURATION) \
			.set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate:a", 0.0, DURATION * 0.5).set_delay(DURATION * 0.5)
	# chain(): esto ocurre después de todo lo anterior.
	tween.chain().tween_callback(queue_free)
