extends Control
## 酒店实时画面。天色随时间变，客人走进走出，房间亮灯、打扫、施工都照当天的时刻表播放。
const C = preload("res://ui/palette.gd")
const Sim = preload("res://sim/sim.gd")
const WALK := 0.045  # 走进门要多久（占一天的比例）
var sim
var demo := false  # 标题画面用的静态样子


func _sky(c: float) -> Array:
	# [时刻, 上方颜色, 下方颜色]
	var keys := [
		[0.0, Color("0f1730"), Color("2a2c4d")], [0.21, Color("1c2747"), Color("5a4a66")],
		[0.29, Color("5b86b5"), Color("e8b98a")], [0.40, Color("6ea6d4"), Color("bcd9e6")],
		[0.68, Color("6a9fce"), Color("c9dce0")], [0.77, Color("4a5d94"), Color("e59a68")],
		[0.85, Color("1b2545"), Color("554a6b")], [1.0, Color("0f1730"), Color("2a2c4d")],
	]
	for i in range(1, keys.size()):
		if c <= keys[i][0]:
			var k: float = (c - keys[i - 1][0]) / (keys[i][0] - keys[i - 1][0])
			return [keys[i - 1][1].lerp(keys[i][1], k), keys[i - 1][2].lerp(keys[i][2], k)]
	return [keys[-1][1], keys[-1][2]]


func _person(at: Vector2, color: Color, step: float, bag := true) -> void:
	var swing := sin(step * 40.0) * 5.0
	draw_line(at + Vector2(0, -18), at + Vector2(swing, 0), color.darkened(0.35), 4)
	draw_line(at + Vector2(0, -18), at + Vector2(-swing, 0), color.darkened(0.35), 4)
	draw_rect(Rect2(at + Vector2(-6, -38), Vector2(12, 22)), color)
	draw_circle(at + Vector2(0, -45), 7, Color("e8c4a0"))
	if bag:
		draw_rect(Rect2(at + Vector2(-20, -16), Vector2(11, 14)), Color("6b4a3a"))


func _draw() -> void:
	var w := size.x
	var hgt := size.y
	var clock := 0.9 if demo else float(sim.s.clock)
	var h: Dictionary = {"rooms": 12, "floors": 3, "open": true, "lift": false, "build": {}, "board": []} if demo else sim.player()
	var sky := _sky(clock)
	for i in 24:
		draw_rect(Rect2(0, hgt * i / 24.0, w, hgt / 24.0 + 1), sky[0].lerp(sky[1], i / 24.0))
	var night := clampf(1.0 - (sky[0].get_luminance() - 0.02) * 5.0, 0.0, 1.0)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 40:
		draw_circle(Vector2(r.randf() * w, r.randf() * hgt * 0.45), 1.3, Color(1, 1, 1, r.randf_range(0.2, 0.6) * night))
	# 太阳
	if clock > 0.24 and clock < 0.8:
		var k := (clock - 0.24) / 0.56
		draw_circle(Vector2(w * k, hgt * (0.55 - 0.42 * sin(k * PI))), 22, Color(1.0, 0.93, 0.7, 0.9))
	var ground := hgt - 54.0
	var x := -10.0
	var far: Color = Color("1d2742").lerp(Color("7f98b4"), 1.0 - night)
	while x < w:
		var fw := r.randf_range(50, 100)
		var fhh := r.randf_range(0.2, 0.5) * hgt
		draw_rect(Rect2(x, ground - fhh, fw, fhh), far)
		x += fw + r.randf_range(0, 14)
	draw_rect(Rect2(0, ground, w, 54), Color("141a29").lerp(Color("5c6675"), (1.0 - night) * 0.6))
	draw_rect(Rect2(0, ground, w, 5), Color("7b859c"))

	var floors := int(h.floors)
	var rooms := int(h.rooms)
	var building: bool = not h.build.is_empty() and h.build.stage != "permit"
	var per := int(ceil(rooms / float(floors)))
	var shown := floors + (1 if building else 0)
	var shaft := 46.0 if h.lift or (not demo and int(h.lift_days) > 0) else 0.0
	var bw := minf(w * 0.86 - shaft, per * 96.0)
	var fh := minf(112.0, (ground - 40.0) / (shown + 1))
	var left := (w - bw - shaft) / 2.0
	var top := ground - fh * (floors + 1)
	var wall: Color = C.WALL.darkened(night * 0.25)
	draw_rect(Rect2(left, top, bw + shaft, ground - top), wall)
	if building:
		var y0 := top - fh
		draw_rect(Rect2(left, y0, bw, fh), Color(0.55, 0.55, 0.58, 0.55))
		for i in per + 1:
			draw_line(Vector2(left + bw * i / per, y0 - 8), Vector2(left + bw * i / per, top), C.AMBER, 4)
		draw_line(Vector2(left, y0 + fh * 0.5), Vector2(left + bw, y0 + fh * 0.5), C.AMBER, 3)
		draw_line(Vector2(left, y0), Vector2(left + bw, y0), C.AMBER, 3)
	else:
		draw_rect(Rect2(left - 10, top - 14, bw + shaft + 20, 16), C.BRICK)
	var font := get_theme_default_font()
	var cell := bw / per
	var pops: Array = []
	for i in rooms:
		var f := i / per
		var y := top + f * fh
		var box := Rect2(left + (i % per) * cell + cell * 0.2, y + fh * 0.2, cell * 0.6, fh * 0.58)
		draw_rect(box.grow(4), wall.darkened(0.15))
		var state := "on" if (i * 7) % 12 < 7 else "off"
		var b: Dictionary = {}
		if not demo:
			b = h.board[i] if i < h.board.size() else {}
			state = "off" if b.is_empty() else sim.room_state(b)
		match state:
			"on":
				draw_rect(box, C.AMBER.lerp(Color("f3dca6"), (1.0 - night) * 0.6))
				draw_circle(Vector2(box.get_center().x, box.end.y - box.size.y * 0.42), box.size.x * 0.13, Color("8a5a24"))
				draw_rect(Rect2(box.get_center().x - box.size.x * 0.2, box.end.y - box.size.y * 0.3, box.size.x * 0.4, box.size.y * 0.3), Color("8a5a24"))
			"dirty":
				draw_rect(box, Color("8a6a50"))
				for k in 3:
					draw_circle(box.position + box.size * Vector2(0.25 + 0.25 * k, 0.75), 4, Color("4b3527"))
				# 快打扫完时能看到员工
				if float(b.clean) >= 0.0 and clock > float(b.clean) - 0.03:
					_person(Vector2(box.get_center().x + sin(clock * 300.0) * 8.0, box.end.y), Color("6fb3a8"), clock, false)
			"shut":
				draw_rect(box, Color("59627c"))
				for k in 4:
					var dx := box.size.x * k / 4.0
					draw_line(box.position + Vector2(dx, box.size.y), box.position + Vector2(dx + box.size.x / 4.0, 0), C.AMBER, 4)
			_:
				draw_rect(box, C.NIGHT.lerp(Color("8fb0c9"), (1.0 - night) * 0.8))
		draw_line(Vector2(box.get_center().x, box.position.y), Vector2(box.get_center().x, box.end.y), Color(0, 0, 0, 0.18), 2)
		if not b.is_empty() and float(b["in"]) >= 0.0 and clock >= float(b["in"]) and clock < float(b["in"]) + 0.09:
			pops.append([i, box, (clock - float(b["in"])) / 0.09])
	for f in range(1, floors + 1):
		draw_rect(Rect2(left, top + f * fh - 3, bw + shaft, 5), wall.darkened(0.15))

	# 电梯井
	if shaft > 0.0:
		var sx := left + bw
		draw_rect(Rect2(sx + 6, top + 8, shaft - 14, ground - top - 8), Color("2b3247"))
		var at := 0.5 + 0.5 * sin(clock * 60.0)
		var stuck: bool = not demo and (int(h.lift_broken) > 0 or not h.lift)
		if stuck:
			at = 0.3
		var cy := lerpf(top + 12, ground - fh * 0.6, at)
		draw_rect(Rect2(sx + 9, cy, shaft - 20, fh * 0.55), C.RED if stuck else Color("c9d3e6"))

	# 一楼大堂
	var ly := top + floors * fh
	var lit: bool = h.open
	draw_rect(Rect2(left + 14, ly + fh * 0.25, bw - 28, fh * 0.75), Color("e9cf96") if lit else Color("39445f"))
	var cx := left + bw / 2.0
	draw_rect(Rect2(cx - 30, ly + fh * 0.36, 60, fh * 0.64), Color("5b3a2c"))
	draw_line(Vector2(cx, ly + fh * 0.36), Vector2(cx, ground), Color("2d1c14"), 2)
	draw_rect(Rect2(cx - 62, ly - 6, 124, 34), C.BRICK if lit else Color("4a5168"))
	draw_string(font, Vector2(cx - 62, ly + 19), "营业中" if lit else "未营业", HORIZONTAL_ALIGNMENT_CENTER, 124, 20, C.TEXT)
	if demo:
		return

	# 客人：到店从左边走来，房没好就在门口等；退房往右边走
	var street := ground + 30.0
	var waiting := 0
	for i in h.board.size():
		var b: Dictionary = h.board[i]
		if float(b.arrive) >= 0.0:
			var tint := Color("5f7fc4") if b.seg == "business" else Color("d98a5b")
			var a := float(b.arrive)
			if clock >= a - WALK and clock < a:
				_person(Vector2(lerpf(-20.0, cx - 20, (clock - a + WALK) / WALK), street), tint, clock * 6.0)
			elif clock >= a and clock < float(b["in"]):
				var px := cx - 60 - waiting * 34
				_person(Vector2(px, street), tint, 0.0)
				draw_string(font, Vector2(px - 30, street - 58), "等房", HORIZONTAL_ALIGNMENT_CENTER, 60, 15, C.RED)
				waiting += 1
		if b.s == "on" and clock >= float(b.out) and clock < float(b.out) + WALK:
			_person(Vector2(lerpf(cx + 20, w + 20, (clock - float(b.out)) / WALK), street), Color("8c93a8"), clock * 6.0)
	# 入住时飘出收入
	for p in pops:
		for f in h.flow:
			if int(f.room) == p[0]:
				var pos: Vector2 = p[1].position + Vector2(-20, -4 - 26.0 * p[2])
				draw_string_outline(font, pos, "+¥%d" % int(f.cash), HORIZONTAL_ALIGNMENT_CENTER, p[1].size.x + 40, 20, 6, Color(0, 0, 0, 0.6 * (1.0 - p[2])))
				draw_string(font, pos, "+¥%d" % int(f.cash), HORIZONTAL_ALIGNMENT_CENTER, p[1].size.x + 40, 20, Color(0.75, 1.0, 0.8, 1.0 - p[2] * p[2]))
