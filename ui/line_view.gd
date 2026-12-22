extends Control
## 现金走势
const C = preload("res://ui/palette.gd")
var values: Array = []


func _draw() -> void:
	if values.size() < 2:
		return
	var lo := 0.0
	var hi := 1.0
	for v in values:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	var zero := size.y - (0.0 - lo) / (hi - lo) * size.y
	draw_line(Vector2(0, zero), Vector2(size.x, zero), C.RED, 2)
	var pts := PackedVector2Array()
	for i in values.size():
		pts.append(Vector2(size.x * i / (values.size() - 1), size.y - (values[i] - lo) / (hi - lo) * size.y))
	draw_polyline(pts, C.AMBER, 3, true)
