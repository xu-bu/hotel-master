extends Control
## 城市示意图（上北下南）。只画大概位置，不是精确地图。
## 杭州：西湖、钱塘江、京杭运河。深圳：珠江口、深圳湾、深圳河、大鹏湾，南边是香港。
const WATER := Color("2f5573")
const LAND := Color("1a2338")
const ROAD := Color("3f4c70")
const RIVER := [Vector2(0.02, 1.03), Vector2(0.13, 0.93), Vector2(0.27, 0.86), Vector2(0.42, 0.81), Vector2(0.56, 0.75), Vector2(0.68, 0.66), Vector2(0.77, 0.54), Vector2(0.86, 0.45), Vector2(1.03, 0.40)]
const CANAL := [Vector2(0.24, -0.02), Vector2(0.27, 0.10), Vector2(0.33, 0.17), Vector2(0.48, 0.19), Vector2(0.54, 0.30), Vector2(0.63, 0.38), Vector2(0.74, 0.50)]
## 深圳的海：从左上角沿海岸线往下，绕过蛇口半岛进深圳湾
const SEA_WEST := [Vector2(-0.02, 0.10), Vector2(0.02, 0.22), Vector2(0.035, 0.38), Vector2(0.03, 0.55), Vector2(0.08, 0.66), Vector2(0.11, 0.78), Vector2(0.17, 0.86), Vector2(0.27, 0.85), Vector2(0.30, 0.76), Vector2(0.29, 0.68), Vector2(0.36, 0.73), Vector2(0.42, 0.80), Vector2(0.41, 0.90), Vector2(0.34, 1.02), Vector2(-0.02, 1.02)]
const SEA_EAST := [Vector2(1.02, 0.74), Vector2(0.95, 0.72), Vector2(0.86, 0.71), Vector2(0.84, 0.60), Vector2(0.87, 0.52), Vector2(0.82, 0.48), Vector2(0.75, 0.52), Vector2(0.72, 0.68), Vector2(0.77, 0.80), Vector2(0.74, 0.92), Vector2(0.78, 1.02), Vector2(1.02, 1.02)]
const HK_RIVER := [Vector2(0.41, 0.85), Vector2(0.48, 0.885), Vector2(0.56, 0.84), Vector2(0.64, 0.75), Vector2(0.70, 0.69), Vector2(0.76, 0.66)]
const HK_LAND := [Vector2(0.41, 0.85), Vector2(0.48, 0.885), Vector2(0.56, 0.84), Vector2(0.64, 0.75), Vector2(0.72, 0.68), Vector2(0.77, 0.80), Vector2(0.74, 0.92), Vector2(0.78, 1.02), Vector2(0.34, 1.02), Vector2(0.41, 0.92)]
const LAKE := [Vector2(0.17, 0.39), Vector2(0.24, 0.37), Vector2(0.29, 0.42), Vector2(0.295, 0.51), Vector2(0.27, 0.59), Vector2(0.21, 0.61), Vector2(0.155, 0.57), Vector2(0.14, 0.48)]

var city := "hz"


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), LAND)
	var r := RandomNumberGenerator.new()
	r.seed = 11
	var cell := size / Vector2(16, 14)
	for ix in 16:
		for iy in 14:
			var tone := Color("222d47").lightened(r.randf() * 0.05)
			if _hill(ix, iy):
				tone = Color("20352f").lightened(r.randf() * 0.04)
			draw_rect(Rect2(Vector2(ix, iy) * cell + Vector2(4, 4), cell * Vector2(1, r.randf_range(0.75, 1.0)) - Vector2(8, 8)), tone)
	if city == "sz":
		_shenzhen()
	else:
		_hangzhou()


## 有山的格子。杭州在西边；深圳是中间的塘朗山、东边的梧桐山和大鹏的七娘山
func _hill(ix: int, iy: int) -> bool:
	if city == "sz":
		return ix in [4, 5, 6] and iy == 5 or ix in [10, 11, 12] and iy in [4, 5, 6] or ix >= 14 and iy in [5, 6, 7, 9]
	return ix < 4 and iy > 4 and iy < 12 or ix < 2


func _shenzhen() -> void:
	draw_colored_polygon(PackedVector2Array(HK_LAND.map(func(p): return p * size)), Color("2a2f3d"))
	for road in [[Vector2(0.03, 0.05), Vector2(0.14, 0.62)], [Vector2(0.14, 0.62), Vector2(0.40, 0.60)], [Vector2(0.40, 0.60), Vector2(0.74, 0.56)], [Vector2(0.10, 0.40), Vector2(0.50, 0.38)], [Vector2(0.50, 0.38), Vector2(0.97, 0.20)], [Vector2(0.40, 0.0), Vector2(0.45, 0.82)], [Vector2(0.60, 0.0), Vector2(0.62, 0.72)]]:
		draw_line(road[0] * size, road[1] * size, ROAD, 8, true)
	draw_colored_polygon(_curve(SEA_WEST, true), WATER)
	draw_colored_polygon(_curve(SEA_EAST, true), WATER)
	draw_polyline(_curve(HK_RIVER, false), WATER, 9, true)
	# 铁路和机场跑道
	draw_dashed_line(Vector2(0.33, 0.0) * size, Vector2(0.44, 0.60) * size, Color("8893ad"), 5, 14)
	draw_line(Vector2(0.045, 0.19) * size, Vector2(0.065, 0.36) * size, Color("8893ad"), 12)
	_name("珠江口", Vector2(0.06, 0.90), 22)
	_name("深圳湾", Vector2(0.35, 0.80), 19)
	_name("大鹏湾", Vector2(0.86, 0.86), 22)
	_name("香港", Vector2(0.58, 0.94), 22)
	_name("梧桐山", Vector2(0.665, 0.47), 17)


func _hangzhou() -> void:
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
