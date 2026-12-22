extends Control
## 未来 7 天入住预测。柱子是预计值，竖线是误差范围。
const C = preload("res://ui/palette.gd")
var rows: Array = []


func _draw() -> void:
	if rows.is_empty():
		return
	var font := get_theme_default_font()
	var cw := size.x / rows.size()
	var base := size.y - 58.0
	var full := base - 34.0
	draw_dashed_line(Vector2(0, base - full), Vector2(size.x, base - full), C.LINE, 2, 6)
	draw_line(Vector2(0, base), Vector2(size.x, base), C.LINE, 2)
	for i in rows.size():
		var d: Dictionary = rows[i]
		var x := i * cw
		var h := full * minf(1.0, d.occ)
		draw_rect(Rect2(x + cw * 0.2, base - h, cw * 0.6, h), C.AMBER if d.hot else (C.RED if d.cold else Color("6f83b5")))
		draw_line(Vector2(x + cw / 2, base - full * d.low), Vector2(x + cw / 2, base - full * d.high), C.TEXT, 3)
		draw_string(font, Vector2(x, base - full * maxf(minf(1.0, d.occ), d.high) - 7), "%d%%" % int(minf(1.0, d.occ) * 100), HORIZONTAL_ALIGNMENT_CENTER, cw, 17, C.TEXT)
		draw_string(font, Vector2(x, base + 24), d.label, HORIZONTAL_ALIGNMENT_CENTER, cw, 18, C.TEXT)
		draw_string(font, Vector2(x, base + 48), "¥%d" % d.price, HORIZONTAL_ALIGNMENT_CENTER, cw, 17, C.MUTED)
