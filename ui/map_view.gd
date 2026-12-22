extends Control
## 城市地图底图：河、湖、路网和街区。
func _draw() -> void:
	var s := size
	draw_rect(Rect2(Vector2.ZERO, s), Color("1a2338"))
	var r := RandomNumberGenerator.new()
	r.seed = 11
	for ix in 14:
		for iy in 10:
			var p := Vector2(ix * s.x / 14.0, iy * s.y / 10.0)
			draw_rect(Rect2(p + Vector2(5, 5), Vector2(s.x / 14.0 - 10, s.y / 10.0 - 10) * Vector2(1, r.randf_range(0.7, 1.0))), Color("222d47").lightened(r.randf() * 0.05))
	var river := PackedVector2Array()
	for i in 21:
		var k := i / 20.0
		river.append(Vector2(s.x * (0.36 + 0.10 * sin(k * 5.0)), s.y * k))
	draw_polyline(river, Color("2f5573"), 34, true)
	draw_set_transform(Vector2(s.x * 0.13, s.y * 0.82), 0, Vector2(1.5, 1))
	draw_circle(Vector2.ZERO, s.y * 0.13, Color("2f5573"))
	draw_set_transform(Vector2.ZERO)
	for k in [0.36, 0.62]:
		draw_line(Vector2(0, s.y * k), Vector2(s.x, s.y * (k + 0.06)), Color("46557c"), 10)
	for k in [0.18, 0.60, 0.80]:
		draw_line(Vector2(s.x * k, 0), Vector2(s.x * (k - 0.04), s.y), Color("46557c"), 10)
	draw_dashed_line(Vector2(s.x * 0.42, s.y), Vector2(s.x * 0.66, s.y * 0.78), Color("8893ad"), 5, 14)
	draw_line(Vector2(s.x * 0.86, s.y * 0.86), Vector2(s.x * 0.98, s.y * 0.72), Color("8893ad"), 14)
