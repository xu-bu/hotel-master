extends "res://ui/photo_view.gd"
## 主页的酒店画面：自己店的外观照片。天色随时间变，夜里按住了几间房亮灯，进账时跳出钱数，装修和停业时挂牌子。
const C = preload("res://ui/palette.gd")
const Sim = preload("res://sim/sim.gd")
const POP := 0.06  # 钱数飘多久（占一天的比例），加速时更久，不然看不清
const WARM := Color(1.0, 0.72, 0.36)
const NIGHT := Color(0.24, 0.29, 0.46)  # 夜里照片整体乘上这个颜色
const DUSK := Color(1.0, 0.84, 0.72)
## [时刻, 有多黑, 天边有多橙]
const SKY := [[0.0, 1.0, 0.0], [0.21, 0.95, 0.0], [0.27, 0.4, 1.0], [0.34, 0.0, 0.0], [0.68, 0.0, 0.0], [0.75, 0.3, 1.0], [0.82, 0.9, 0.3], [0.88, 1.0, 0.0], [1.0, 1.0, 0.0]]
var sim
var speed := 1
var demo := false  # 标题画面用的固定样子
var light := Vector2.ZERO  # 现在有多黑、天边有多橙
var lamps := Control.new()  # 灯光，叠加混色
var front := Control.new()  # 牌子和钱数，压在灯光上面
var glow := GradientTexture2D.new()


func _ready() -> void:
	super()
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color.TRANSPARENT)
	glow.gradient = g
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	lamps.material = add
	for x in [lamps, front]:
		x.mouse_filter = MOUSE_FILTER_IGNORE
		x.set_anchors_preset(PRESET_FULL_RECT)
		add_child(x)
	lamps.draw.connect(_draw_lamps)
	front.draw.connect(_draw_front)


func _process(delta: float) -> void:
	refresh()
	super(delta)


## 现在该看哪张照片
func refresh() -> void:
	if not demo:
		var h: Dictionary = sim.player()
		look = str(h.reno_kind) if h.bare else photos.look_of(h)  # 空楼装修时，看装好以后的样子
		title = h.sign
	var door: Rect2 = photos.lights(look).door
	keep = photos.sign_area(look).merge(door)


## 这个时刻有多黑、天边有多橙，都是 0 到 1
static func sky(clock: float) -> Vector2:
	for i in range(1, SKY.size()):
		if clock <= SKY[i][0]:
			var k: float = (clock - SKY[i - 1][0]) / (SKY[i][0] - SKY[i - 1][0])
			return Vector2(lerpf(SKY[i - 1][1], SKY[i][1], k), lerpf(SKY[i - 1][2], SKY[i][2], k))
	return Vector2(1.0, 0.0)


## 亮几扇窗：住了几成房，就亮几成
func lit_windows() -> int:
	var all: int = photos.lights(look).windows.size()
	if demo:
		return all * 2 / 3
	var h: Dictionary = sim.player()
	var on: int = h.board.filter(func(b): return sim.room_state(b) == "on").size()
	return int(ceil(all * on / float(h.rooms)))


## 门口挂的牌子，正常营业不挂
func notice() -> String:
	if demo:
		return ""
	var h: Dictionary = sim.player()
	if h.bare:
		return "装修中"
	if not h.open:
		return "暂停营业" if int(h.bond_day) >= 0 else "即将开业"  # 从来没开过业
	if int(h.reno) > 0:
		return "装修中，照常营业"
	if not h.build.is_empty() and h.build.stage == "lease":
		return "扩建中，照常营业"
	if not h.build.is_empty() and h.build.stage != "permit":
		return "加盖施工中"
	return ""


## 正在飘的钱：[钱数, 飘到几成]。同一小段时间里的加在一起，收入和支出分开
func pops() -> Array:
	if demo:
		return []
	var life := minf(0.3, POP * speed)
	var step := life / 3.0
	var clock := float(sim.s.clock)
	var sums := {}
	for f in sim.player().flow:
		var at := (floorf(float(f.t) / step) + 1.0) * step  # 这一小段过完才跳出来
		if at > clock or clock >= at + life or (int(f.room) < 0 and f.text == ""):
			continue
		var key := [at, int(f.room) >= 0]
		sums[key] = float(sums.get(key, 0.0)) + float(f.cash)
	var out: Array = []
	for k in sums:
		if absf(sums[k]) >= 1.0 and (sums[k] > 0.0 or not k[1]):  # 协议客户以后才付钱，今天只花了用品，不跳
			out.append([sums[k], (clock - k[0]) / life])
	return out


func _draw() -> void:
	refresh()
	light = sky(0.86 if demo else float(sim.s.clock))
	lamps.queue_redraw()
	front.queue_redraw()
	shown = photos.picture(look, kind, title)
	if shown == null:
		draw_rect(Rect2(Vector2.ZERO, size), C.PANEL)
		return
	draw_texture_rect_region(shown, Rect2(Vector2.ZERO, size), region(shown.get_size()), Color.WHITE.lerp(DUSK, light.y) * Color.WHITE.lerp(NIGHT, light.x))
	for spot in _lit():  # 亮灯的地方把照片原样画回来，稍微偏暖
		draw_texture_rect_region(shown, place(spot), spot, Color(1.0, 0.88, 0.68, light.x))
	if light.x > 0.0 and (demo or sim.player().open):  # 招牌有灯照着
		var corners := PackedVector2Array(photos.LOOKS[look].corners)
		var on := PackedVector2Array()
		var uv := PackedVector2Array()
		for c in corners:
			on.append(place(Rect2(c, Vector2.ZERO)).position)
			uv.append(c / shown.get_size())
		draw_colored_polygon(on, Color(1.0, 0.93, 0.8, 0.8 * light.x), uv, shown)
	if not demo and sim.player().bare:
		_scaffold()


## 照片里的位置 → 画面上的位置
func place(r: Rect2) -> Rect2:
	var part := region(shown.get_size())
	var zoom := size.x / part.size.x
	return Rect2((r.position - part.position) * zoom, r.size * zoom)


## 现在亮着灯的窗和门，白天是空的
func _lit() -> Array:
	if light.x <= 0.0 or not demo and sim.player().bare:
		return []
	var spots: Dictionary = photos.lights(look)
	var order: Array = spots.windows.duplicate()
	var r := RandomNumberGenerator.new()
	r.seed = 5 + (0 if demo else int(sim.player().id))
	for i in range(order.size() - 1, 0, -1):  # 每家店亮灯的先后固定，不会闪来闪去
		var j := r.randi() % (i + 1)
		var x: Rect2 = order[i]
		order[i] = order[j]
		order[j] = x
	return order.slice(0, lit_windows()) + ([spots.door] if demo or sim.player().open else [])


## 灯光和光晕，叠加在照片上
func _draw_lamps() -> void:
	if shown == null:
		return
	var lit := _lit()
	for spot in lit:
		var at := place(spot)
		lamps.draw_rect(at, Color(WARM, 0.2 * light.x))
		lamps.draw_texture_rect(glow, Rect2(at.get_center() - at.size * 1.2, at.size * 2.4), false, Color(WARM, 0.4 * light.x))
	if not lit.is_empty() and (demo or sim.player().open):  # 招牌灯
		var at := place(photos.sign_area(look))
		lamps.draw_texture_rect(glow, Rect2(at.get_center() - at.size * 0.9, at.size * 1.8), false, Color(1.0, 0.9, 0.7, 0.12 * light.x))


func _draw_front() -> void:
	if shown == null:
		return
	var door := place(photos.lights(look).door)
	var text := notice()
	if text != "":
		_hang(text, door)
	_money(door)


## 空楼装修：绿色防尘网和脚手架
func _scaffold() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.13, 0.42, 0.28, 0.4))
	var pole := Color("8d9399")
	for i in 7:
		var x := size.x * (i + 0.5) / 7.0
		draw_line(Vector2(x, 0), Vector2(x, size.y), pole, 5)
	for i in 4:
		var y := size.y * (i + 0.6) / 4.0
		draw_line(Vector2(0, y), Vector2(size.x, y), pole, 5)
		draw_rect(Rect2(0, y + 4, size.x, 9), Color("a98352"))


## 门上挂一块牌子
func _hang(text: String, door: Rect2) -> void:
	var font: Font = get_theme_default_font()
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x + 44.0
	var x := clampf(door.get_center().x - wide / 2.0, 8.0, maxf(8.0, size.x - wide - 8.0))
	var box := Rect2(x, clampf(door.position.y + 34.0, 60.0, size.y - 70.0), wide, 56)
	for k in [0.15, 0.85]:
		front.draw_line(Vector2(box.position.x + wide * k, box.position.y), Vector2(box.get_center().x, box.position.y - 34.0), Color("d8d2c4"), 3)
	front.draw_rect(box, Color("f3ead6"))
	front.draw_rect(box, C.BRICK, false, 4)
	front.draw_string(font, box.position + Vector2(0, 39), text, HORIZONTAL_ALIGNMENT_CENTER, wide, 30, C.BRICK)


## 进账和花钱：从门口往上飘，进账绿色在左，花钱红色在右
func _money(door: Rect2) -> void:
	var font: Font = get_theme_default_font()
	for p in pops():
		var gain: bool = p[0] > 0.0
		var text := ("+¥" if gain else "−¥") + Sim.money(absf(p[0]))
		var px := 44 if absf(p[0]) >= 1000.0 else 36
		var fade: float = 1.0 - p[1] * p[1]
		var pos := Vector2(door.get_center().x + (-250.0 if gain else 10.0), minf(door.get_center().y, size.y - 60.0) - 170.0 * p[1])
		front.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 240, px, 12, Color(0, 0, 0, 0.75 * fade))
		front.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 240, px, Color("9df0b4" if gain else "ff9d8c", fade))
