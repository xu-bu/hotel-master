extends Control
## 酒店剖面：亮灯=有客人，暗=空房，棕色=没打扫，斜线=翻修中。
const C = preload("res://ui/palette.gd")
const Sim = preload("res://sim/sim.gd")
var hotel: Dictionary = {}
var day := 0


func show_hotel(h: Dictionary, d: int) -> void:
	hotel = h
	day = d
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var hgt := size.y
	for i in 24:
		var k := i / 24.0
		draw_rect(Rect2(0, hgt * k, w, hgt / 24.0 + 1), Color("16203a").lerp(Color("41405f"), k))
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 40:
		draw_circle(Vector2(r.randf() * w, r.randf() * hgt * 0.45), 1.2, Color(1, 1, 1, r.randf_range(0.15, 0.5)))
	var ground := hgt - 46.0
	var x := -10.0
	while x < w:
		var bw := r.randf_range(50, 100)
		var bh := r.randf_range(0.2, 0.5) * hgt
		draw_rect(Rect2(x, ground - bh, bw, bh), Color("1d2742"))
		x += bw + r.randf_range(0, 14)
	draw_rect(Rect2(0, ground, w, 46), Color("0e1320"))
	draw_rect(Rect2(0, ground, w, 5), Color("56607c"))
	if hotel.is_empty():
		return

	var floors := int(hotel.floors)
	var rooms := int(hotel.rooms)
	var per := int(ceil(rooms / float(floors)))
	var bw := minf(w * 0.86, per * 96.0)
	var fh := minf(112.0, (ground - 90.0) / (floors + 1))
	var left := (w - bw) / 2.0
	var top := ground - fh * (floors + 1)
	draw_rect(Rect2(left, top, bw, ground - top), C.WALL)
	draw_rect(Rect2(left - 10, top - 14, bw + 20, 16), C.BRICK)

	# 每间房的状态，位置按天打散，看起来自然
	var states: Array = []
	var reno := rooms - Sim.sellable(hotel)
	var occupied := int(hotel.occupied) if hotel.open else 0
	var backlog := maxi(0, int(hotel.dirty) - int(hotel.occupied))
	for i in rooms - reno:
		states.append("on" if i < occupied else ("dirty" if i < occupied + backlog else "off"))
	r.seed = day * 31 + 7
	for i in range(states.size() - 1, 0, -1):
		var j := r.randi() % (i + 1)
		var t: String = states[i]
		states[i] = states[j]
		states[j] = t
	for i in reno:
		states.append("reno")

	var cell := bw / per
	for i in rooms:
		var f := i / per
		var y := top + f * fh
		var box := Rect2(left + (i % per) * cell + cell * 0.2, y + fh * 0.2, cell * 0.6, fh * 0.58)
		draw_rect(box.grow(4), Color("b9a684"))
		match states[i]:
			"on":
				draw_rect(box, C.AMBER)
				draw_circle(Vector2(box.get_center().x, box.end.y - box.size.y * 0.42), box.size.x * 0.13, Color("8a5a24"))
				draw_rect(Rect2(box.get_center().x - box.size.x * 0.2, box.end.y - box.size.y * 0.3, box.size.x * 0.4, box.size.y * 0.3), Color("8a5a24"))
			"dirty":
				draw_rect(box, Color("7a5a43"))
				for k in 3:
					draw_circle(box.position + box.size * Vector2(0.25 + 0.25 * k, 0.7), 4, Color("4b3527"))
			"reno":
				draw_rect(box, Color("59627c"))
				for k in 4:
					var dx := box.size.x * k / 4.0
					draw_line(box.position + Vector2(dx, box.size.y), box.position + Vector2(dx + box.size.x / 4.0, 0), C.AMBER, 4)
			_:
				draw_rect(box, C.NIGHT)
		draw_line(Vector2(box.get_center().x, box.position.y), Vector2(box.get_center().x, box.end.y), Color(0, 0, 0, 0.18), 2)
	for f in range(1, floors + 1):
		draw_rect(Rect2(left, top + f * fh - 3, bw, 5), Color("b9a684"))

	# 一楼大堂
	var ly := top + floors * fh
	var lit: bool = hotel.open
	draw_rect(Rect2(left + 14, ly + fh * 0.25, bw - 28, fh * 0.75), Color("e9cf96") if lit else Color("39445f"))
	var cx := left + bw / 2.0
	draw_rect(Rect2(cx - 30, ly + fh * 0.36, 60, fh * 0.64), Color("5b3a2c"))
	draw_line(Vector2(cx, ly + fh * 0.36), Vector2(cx, ground), Color("2d1c14"), 2)
	var sign_text := "营业中" if lit else "未营业"
	var font := get_theme_default_font()
	draw_rect(Rect2(cx - 62, ly - 6, 124, 34), C.BRICK if lit else Color("4a5168"))
	draw_string(font, Vector2(cx - 62, ly + 19), sign_text, HORIZONTAL_ALIGNMENT_CENTER, 124, 20, C.TEXT)
