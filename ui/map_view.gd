extends Control
## 杭州示意图（上北下南）：西湖、钱塘江、京杭运河、主要道路。只画大概位置，不是精确地图。
const WATER := Color("2f5573")
const LAND := Color("1a2338")
const ROAD := Color("3f4c70")
const RIVER := [Vector2(0.02, 1.03), Vector2(0.13, 0.93), Vector2(0.27, 0.86), Vector2(0.42, 0.81), Vector2(0.56, 0.75), Vector2(0.68, 0.66), Vector2(0.77, 0.54), Vector2(0.86, 0.45), Vector2(1.03, 0.40)]
const CANAL := [Vector2(0.24, -0.02), Vector2(0.27, 0.10), Vector2(0.33, 0.17), Vector2(0.48, 0.19), Vector2(0.54, 0.30), Vector2(0.63, 0.38), Vector2(0.74, 0.50)]
const LAKE := [Vector2(0.17, 0.39), Vector2(0.24, 0.37), Vector2(0.29, 0.42), Vector2(0.295, 0.51), Vector2(0.27, 0.59), Vector2(0.21, 0.61), Vector2(0.155, 0.57), Vector2(0.14, 0.48)]


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), LAND)
	var r := RandomNumberGenerator.new()
	r.seed = 11
	var cell := size / Vector2(16, 14)
	for ix in 16:
		for iy in 14:
			var tone := Color("222d47").lightened(r.randf() * 0.05)
			if ix < 4 and iy > 4 and iy < 12 or ix < 2:
				tone = Color("20352f").lightened(r.randf() * 0.04)  # 西边的山
			draw_rect(Rect2(Vector2(ix, iy) * cell + Vector2(4, 4), cell * Vector2(1, r.randf_range(0.75, 1.0)) - Vector2(8, 8)), tone)
	for road in [[Vector2(0.0, 0.30), Vector2(1.0, 0.33)], [Vector2(0.33, 0.0), Vector2(0.34, 0.80)], [Vector2(0.50, 0.0), Vector2(0.52, 0.76)], [Vector2(0.30, 0.48), Vector2(0.75, 0.47)], [Vector2(0.55, 0.72), Vector2(0.92, 1.0)]]:
		draw_line(road[0] * size, road[1] * size, ROAD, 8, true)
	draw_polyline(_curve(RIVER, false), WATER, size.y * 0.075, true)
	draw_polyline(_curve(CANAL, false), WATER, 9, true)
	draw_colored_polygon(_curve(LAKE, true), WATER)
	# 苏堤和白堤
	draw_line(Vector2(0.178, 0.41) * size, Vector2(0.185, 0.595) * size, LAND.lightened(0.12), 4, true)
	draw_line(Vector2(0.205, 0.405) * size, Vector2(0.272, 0.425) * size, LAND.lightened(0.12), 4, true)
	# 铁路和机场跑道
	draw_dashed_line(Vector2(0.60, 0.0) * size, Vector2(0.80, 0.40) * size, Color("8893ad"), 5, 14)
	draw_line(Vector2(0.76, 0.93) * size, Vector2(0.95, 0.88) * size, Color("8893ad"), 12)
	_name("西湖", Vector2(0.235, 0.52), 24)
	_name("钱塘江", Vector2(0.33, 0.855), 22)
	_name("京杭运河", Vector2(0.415, 0.165), 17)


func _name(text: String, at: Vector2, font_size: int) -> void:
	var font := get_theme_default_font()
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, at * size - Vector2(w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("a9c7de"))


func _curve(points: Array, closed: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := points.size()
	for i in n if closed else n - 1:
		var a: Vector2 = points[posmod(i - 1, n)] if closed else points[maxi(i - 1, 0)]
		var d: Vector2 = points[(i + 2) % n] if closed else points[mini(i + 2, n - 1)]
		for k in 8:
			out.append(points[i].cubic_interpolate(points[(i + 1) % n], a, d, k / 8.0) * size)
	if not closed:
		out.append(points[-1] * size)
	return out
