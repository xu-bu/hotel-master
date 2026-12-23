extends Node
const Sim = preload("res://sim/sim.gd")
## 酒店的实景照片。照片里没有字，酒店名由游戏写到空白招牌上：第一次要看时合成一次，以后当普通图片用。
const FONT := preload("res://assets/fonts/MaShanZheng-sign.ttf")
const INK := preload("res://ui/sign.gdshader")
const DIR := "res://assets/photos/"
## 照片按装修风格分，同一种风格的店共用，招牌上写各自的店名。
## 键："" 是破旧，风格名（Sim.STYLES 的键）是新装修，风格名加 _old 是老化以后。还没有照片的不写。
## corners 是招牌四角在外观照片里的像素位置，从左上开始顺时针。light 是深色招牌上浅色字的颜色。
const LOOKS := {
	"": {"exterior": "wutongli7/exterior_blank.png", "room": "wutongli7/room.png", "corners": [Vector2(418, 325), Vector2(507, 355), Vector2(485, 420), Vector2(397, 397)]},
	"clean": {"exterior": "clean/exterior.png", "room": "clean/room.png", "corners": [Vector2(292, 194), Vector2(735, 194), Vector2(735, 333), Vector2(292, 333)]},
	"clean_old": {"exterior": "clean/exterior_old.png", "room": "clean/room_old.png", "corners": [Vector2(292, 194), Vector2(734, 194), Vector2(734, 333), Vector2(292, 333)]},
	"nordic": {"exterior": "nordic/exterior.png", "room": "nordic/room.png", "corners": [Vector2(299, 243), Vector2(723, 243), Vector2(723, 389), Vector2(299, 389)]},
	"nordic_old": {"exterior": "nordic/exterior_old.png", "room": "nordic/room_old.png", "corners": [Vector2(299, 244), Vector2(723, 244), Vector2(723, 388), Vector2(299, 388)]},
	"loft": {"exterior": "loft/exterior.png", "room": "loft/room.png", "corners": [Vector2(336, 305), Vector2(683, 305), Vector2(683, 399), Vector2(336, 399)], "light": Color(0.88, 0.86, 0.8)},
	"loft_old": {"exterior": "loft/exterior_old.png", "room": "loft/room_old.png", "corners": [Vector2(336, 306), Vector2(683, 306), Vector2(683, 399), Vector2(336, 399)], "light": Color(0.88, 0.86, 0.8)},
	"designer": {"exterior": "designer/exterior.png", "room": "designer/room.png", "corners": [Vector2(329, 250), Vector2(684, 250), Vector2(684, 411), Vector2(328, 411)]},
	"designer_old": {"exterior": "designer/exterior_old.png", "room": "designer/room_old.png", "corners": [Vector2(328, 249), Vector2(683, 249), Vector2(683, 411), Vector2(328, 411)]},
	"hostel": {"exterior": "hostel/exterior.png", "room": "hostel/room.png", "corners": [Vector2(291, 146), Vector2(731, 146), Vector2(731, 285), Vector2(291, 285)]},
	"hostel_old": {"exterior": "hostel/exterior_old.png", "room": "hostel/room_old.png", "corners": [Vector2(291, 146), Vector2(731, 147), Vector2(731, 284), Vector2(291, 284)]},
	"business": {"exterior": "business/exterior.png", "room": "business/room.png", "corners": [Vector2(301, 221), Vector2(723, 221), Vector2(723, 369), Vector2(301, 369)]},
	"business_old": {"exterior": "business/exterior_old.png", "room": "business/room_old.png", "corners": [Vector2(301, 221), Vector2(723, 221), Vector2(723, 368), Vector2(301, 368)]},
	"wood": {"exterior": "wood/exterior.png", "room": "wood/room.png", "corners": [Vector2(349, 189), Vector2(671, 189), Vector2(671, 298), Vector2(349, 298)]},
	"wood_old": {"exterior": "wood/exterior_old.png", "room": "wood/room_old.png", "corners": [Vector2(350, 190), Vector2(672, 190), Vector2(670, 297), Vector2(350, 297)], "light": Color(0.95, 0.91, 0.8)},
	"luxe": {"exterior": "luxe/exterior.png", "room": "luxe/room.png", "corners": [Vector2(324, 313), Vector2(698, 313), Vector2(698, 399), Vector2(324, 399)], "light": Color(0.9, 0.8, 0.58)},
	"luxe_old": {"exterior": "luxe/exterior_old.png", "room": "luxe/room_old.png", "corners": [Vector2(325, 313), Vector2(697, 313), Vector2(697, 398), Vector2(325, 398)], "light": Color(0.9, 0.8, 0.58)},
	"chinese": {"exterior": "chinese/exterior.png", "room": "chinese/room.png", "corners": [Vector2(310, 175), Vector2(716, 175), Vector2(715, 301), Vector2(311, 301)], "light": Color(0.86, 0.74, 0.48)},
	"chinese_old": {"exterior": "chinese/exterior_old.png", "room": "chinese/room_old.png", "corners": [Vector2(310, 176), Vector2(716, 176), Vector2(714, 303), Vector2(312, 303)], "light": Color(0.86, 0.74, 0.48)},
	"grand": {"exterior": "grand/exterior.png", "room": "grand/room.png", "corners": [Vector2(360, 124), Vector2(664, 124), Vector2(664, 247), Vector2(359, 247)], "light": Color(0.93, 0.89, 0.78)},
	"grand_old": {"exterior": "grand/exterior_old.png", "room": "grand/room_old.png", "corners": [Vector2(360, 124), Vector2(665, 124), Vector2(665, 247), Vector2(360, 247)], "light": Color(0.93, 0.89, 0.78)},
	"heritage": {"exterior": "heritage/exterior.png", "room": "heritage/room.png", "corners": [Vector2(356, 139), Vector2(670, 139), Vector2(665, 246), Vector2(361, 246)], "light": Color(0.95, 0.8, 0.45)},
	"heritage_old": {"exterior": "heritage/exterior_old.png", "room": "heritage/room_old.png", "corners": [Vector2(356, 140), Vector2(671, 140), Vector2(667, 245), Vector2(360, 245)], "light": Color(0.95, 0.8, 0.45)},
	"lakeside": {"exterior": "lakeside/exterior.png", "room": "lakeside/room.png", "corners": [Vector2(347, 243), Vector2(676, 243), Vector2(676, 388), Vector2(347, 388)]},
	"lakeside_old": {"exterior": "lakeside/exterior_old.png", "room": "lakeside/room_old.png", "corners": [Vector2(347, 246), Vector2(676, 246), Vector2(676, 387), Vector2(347, 387)]},
	"garden": {"exterior": "garden/exterior.png", "room": "garden/room.png", "corners": [Vector2(350, 247), Vector2(673, 247), Vector2(673, 367), Vector2(349, 367)], "light": Color(0.86, 0.74, 0.48)},
	"garden_old": {"exterior": "garden/exterior_old.png", "room": "garden/room_old.png", "corners": [Vector2(350, 247), Vector2(673, 247), Vector2(673, 368), Vector2(349, 368)], "light": Color(0.86, 0.74, 0.48)},
}
## 照片里窗户和大门的位置（像素），夜里按这个亮灯，挂的牌子也按大门的位置放。新旧两张照片位置一样
const LIGHTS := {
	"": {"door": Rect2(392, 465, 58, 225), "windows": [Rect2(400, 190, 48, 100), Rect2(520, 240, 45, 90), Rect2(525, 455, 37, 115)]},
	"clean": {"door": Rect2(393, 405, 242, 275), "windows": [Rect2(133, 40, 112, 138), Rect2(458, 40, 112, 138), Rect2(785, 40, 110, 138), Rect2(130, 412, 115, 143), Rect2(782, 412, 113, 143)]},
	"nordic": {"door": Rect2(365, 435, 280, 265), "windows": [Rect2(122, 25, 126, 207), Rect2(420, 25, 185, 207), Rect2(777, 25, 128, 207), Rect2(117, 415, 131, 177), Rect2(777, 415, 128, 177)]},
	"loft": {"door": Rect2(388, 450, 244, 240), "windows": [Rect2(133, 0, 157, 55), Rect2(425, 0, 167, 52), Rect2(732, 0, 156, 52), Rect2(130, 172, 160, 148), Rect2(425, 172, 167, 123), Rect2(732, 172, 163, 148), Rect2(130, 448, 158, 167), Rect2(735, 448, 163, 167)]},
	"hostel": {"door": Rect2(393, 352, 239, 310), "windows": [Rect2(82, 0, 160, 122), Rect2(437, 0, 155, 122), Rect2(788, 0, 154, 122), Rect2(78, 352, 165, 203), Rect2(787, 352, 165, 203)]},
	"business": {"door": Rect2(365, 500, 295, 170), "windows": [Rect2(80, 0, 215, 112), Rect2(365, 0, 295, 112), Rect2(730, 0, 210, 112), Rect2(80, 210, 205, 140), Rect2(737, 210, 208, 140), Rect2(85, 452, 200, 203), Rect2(740, 452, 200, 203)]},
	"wood": {"door": Rect2(378, 395, 262, 270), "windows": [Rect2(165, 22, 200, 148), Rect2(653, 22, 195, 148), Rect2(160, 370, 180, 240), Rect2(690, 370, 190, 240)]},
	"chinese": {"door": Rect2(365, 385, 295, 240), "windows": [Rect2(0, 0, 250, 135), Rect2(355, 0, 315, 145), Rect2(775, 0, 249, 135), Rect2(0, 385, 250, 220), Rect2(780, 385, 244, 220)]},
	"designer": {"door": Rect2(410, 450, 190, 190), "windows": [Rect2(163, 0, 145, 95), Rect2(415, 0, 145, 85), Rect2(690, 0, 142, 87), Rect2(163, 192, 145, 128), Rect2(415, 197, 145, 53)]},
	"luxe": {"door": Rect2(378, 468, 267, 210), "windows": [Rect2(175, 0, 155, 100), Rect2(385, 0, 245, 100), Rect2(725, 0, 135, 100), Rect2(155, 205, 142, 145), Rect2(375, 205, 270, 92), Rect2(725, 205, 137, 145), Rect2(160, 455, 137, 205), Rect2(727, 455, 135, 205)]},
	"grand": {"door": Rect2(397, 390, 230, 250), "windows": [Rect2(10, 15, 68, 57), Rect2(142, 15, 70, 57), Rect2(273, 15, 72, 57), Rect2(677, 15, 71, 57), Rect2(812, 15, 70, 57), Rect2(945, 15, 70, 57), Rect2(10, 115, 68, 50), Rect2(142, 115, 70, 50), Rect2(273, 115, 72, 50), Rect2(677, 115, 71, 50), Rect2(812, 115, 70, 50), Rect2(945, 115, 70, 50), Rect2(415, 15, 25, 57), Rect2(460, 15, 102, 57), Rect2(582, 15, 25, 57), Rect2(5, 225, 73, 57), Rect2(138, 225, 74, 57), Rect2(270, 225, 75, 57), Rect2(677, 225, 73, 57), Rect2(812, 225, 70, 57), Rect2(945, 225, 75, 57), Rect2(135, 357, 157, 88), Rect2(732, 357, 158, 88)]},
	"heritage": {"door": Rect2(425, 435, 175, 205), "windows": [Rect2(30, 10, 112, 87), Rect2(232, 10, 110, 87), Rect2(455, 10, 117, 87), Rect2(690, 10, 110, 87), Rect2(885, 10, 110, 87), Rect2(15, 190, 85, 75), Rect2(225, 190, 75, 45), Rect2(725, 190, 80, 45), Rect2(915, 190, 90, 80)]},
	"lakeside": {"door": Rect2(385, 500, 255, 132), "windows": [Rect2(10, 22, 90, 61), Rect2(143, 22, 92, 61), Rect2(272, 22, 91, 61), Rect2(403, 22, 92, 61), Rect2(528, 22, 92, 61), Rect2(660, 22, 92, 61), Rect2(790, 22, 92, 61), Rect2(925, 22, 90, 61), Rect2(10, 127, 90, 60), Rect2(143, 127, 92, 60), Rect2(272, 127, 91, 60), Rect2(403, 127, 92, 60), Rect2(528, 127, 92, 60), Rect2(660, 127, 92, 60), Rect2(790, 127, 92, 60), Rect2(925, 127, 90, 60), Rect2(143, 240, 92, 60), Rect2(272, 240, 66, 60), Rect2(685, 240, 67, 60), Rect2(790, 240, 92, 60), Rect2(143, 347, 92, 63), Rect2(272, 347, 66, 63), Rect2(685, 347, 67, 63), Rect2(790, 347, 92, 63), Rect2(10, 240, 90, 60)]},
	"garden": {"door": Rect2(437, 478, 155, 157), "windows": [Rect2(0, 82, 80, 80), Rect2(147, 82, 128, 80), Rect2(343, 82, 130, 80), Rect2(537, 82, 130, 80), Rect2(732, 82, 128, 80), Rect2(925, 82, 99, 80), Rect2(0, 227, 77, 73), Rect2(150, 227, 85, 73), Rect2(775, 227, 87, 73), Rect2(930, 227, 94, 73)]},
}
const AGED := 70.0  # 房间状态低于这个数，换成老化的照片
const HIGH := 450.0  # 招牌摊平以后的画布高度，宽度按招牌的比例算
const TWO_LINES := [[0.375, 0.375], [0.31, 0.745]]  # 写两行时每行的字号、中心高度，都按画布高度的比例

var loaded := {}  # 不用写字的照片，键是路径；正在载入的是 null
var signed := {}  # 写好名字的外观，键是“地段/样子”；正在写的是 null


static func has(look: String) -> bool:
	return LOOKS.has(look)


## 这家店现在是什么样子
static func look_of(h: Dictionary) -> String:
	if h.style == "":
		return ""
	return h.style + ("_old" if is_old(h) else "")


## 看上去旧不旧：房间状态低，或者接手以后还没翻新过
static func is_old(h: Dictionary) -> bool:
	return float(h.cond) < AGED or not (h.built or h.renewed)


## 还没签约的楼现在的样子；空楼没有照片，返回 "空楼"
static func look_of_lot(lot: Dictionary) -> String:
	if lot.get("bare", false):
		return "空楼"
	return lot.style + "_old" if lot.has("style") else ""


## 设施的照片，按风格分，不分新旧。kind 是“设施_简装还是奢华”，比如 gym_luxe
static func fac_file(look: String, kind: String) -> String:
	return "%s/%s.png" % [look.trim_suffix("_old"), kind]


## 大堂的照片。破旧的店共用一张；有老化后的就换老化后的，没有就还用新的
static func lobby_file(look: String) -> String:
	if look == "":
		return "wutongli7/lobby.png"
	var old := look.trim_suffix("_old") + "/lobby_old.png"
	return old if look.ends_with("_old") and ResourceLoader.exists(DIR + old) else look.trim_suffix("_old") + "/lobby.png"


## 看照片时翻的顺序：外观、大堂、房间、修好的设施。破旧和廉价的店没有大堂，只有个前台；还没有照片的不列
static func pages(look: String, h: Dictionary) -> Array:
	var lobby := [["lobby", "前台" if look.trim_suffix("_old") in ["", "hostel"] else "大堂"]] if ResourceLoader.exists(DIR + lobby_file(look)) else []
	return [["exterior", "外观"]] + lobby + [["room", "房间"]] + fac_pages(h)


## 这家店已经修好的设施，有照片的：[[kind, 名字], …]
static func fac_pages(h: Dictionary) -> Array:
	var out := []
	if h.is_empty() or h.bare or h.style == "":
		return out
	for k in Sim.FACS:
		var level := Sim.fac_level(h, k)
		if level != "" and ResourceLoader.exists(DIR + fac_file(h.style, k + "_" + level)):
			out.append([k + "_" + level, Sim.FACS[k].name])
	return out


## 照片还没载入、招牌还没写好时返回 null，过几帧就有
func picture(look: String, kind: String, title: String) -> Texture2D:
	if kind != "exterior":
		return _fetch(DIR + (LOOKS[look].room if kind == "room" else lobby_file(look) if kind == "lobby" else fac_file(look, kind)))
	var key := look + "/" + title
	if not signed.has(key):
		signed[key] = null
		_write_sign(key, LOOKS[look], title, not (look == "" or look.ends_with("_old")))
	return signed[key]


## 在后台载入，翻照片时不卡
func _fetch(path: String) -> Texture2D:
	if not loaded.has(path):
		loaded[path] = null
		ResourceLoader.load_threaded_request(path)
	if loaded[path] == null and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
		loaded[path] = ResourceLoader.load_threaded_get(path)
	return loaded[path]


## 名字里招牌字体写不出来的第一个字；都能写就返回空
static func missing_char(title: String) -> String:
	for c in title:
		if c != " " and not FONT.has_char(c.unicode_at(0)):
			return c
	return ""


## 招牌在照片里占的范围，四周留一点边。裁剪时用来保证招牌完整
static func sign_area(look: String) -> Rect2:
	var c: Array = LOOKS[look].corners
	var r := Rect2(c[0], Vector2.ZERO)
	for p in c:
		r = r.expand(p)
	return r.grow(25.0)


## 门和窗的位置，看风格，不分新旧
static func lights(look: String) -> Dictionary:
	return LIGHTS[look.trim_suffix("_old")]


static func board_size(c: Array) -> Vector2:
	var wide: float = (c[0].distance_to(c[1]) + c[3].distance_to(c[2])) / 2.0
	var high: float = (c[0].distance_to(c[3]) + c[1].distance_to(c[2])) / 2.0
	return Vector2(HIGH * wide / high, HIGH)


## 宽招牌写一行；方的招牌写两行，有空格就在第一个空格断开
static func sign_lines(title: String, board: Vector2) -> Array:
	var flat := title.replace(" ", "")
	if board.x > board.y * 2.0 or flat.length() <= 3:
		return [flat]
	var at := title.find(" ") if " " in title else int(ceil(flat.length() / 2.0))
	return [flat.left(at), flat.substr(at)]


## 照片像素 → 招牌上的位置（0 到 1）的透视变换，用法：v = M * (x, y, 1)，再除以 v.z
static func to_board(c: Array) -> Basis:
	var a: Vector2 = c[1] - c[2]
	var b: Vector2 = c[3] - c[2]
	var d: Vector2 = c[0] - c[1] + c[2] - c[3]
	var g := d.cross(b) / a.cross(b)
	var h := a.cross(d) / a.cross(b)
	var x: Vector2 = c[1] - c[0] + g * c[1]
	var y: Vector2 = c[3] - c[0] + h * c[3]
	return Basis(Vector3(x.x, x.y, g), Vector3(y.x, y.y, h), Vector3(c[0].x, c[0].y, 1.0)).inverse()


func _write_sign(key: String, from: Dictionary, title: String, fresh: bool) -> void:
	var photo: Texture2D = load(DIR + from.exterior)
	if DisplayServer.get_name() == "headless":
		signed[key] = photo  # 没有画面可以合成
		return
	var words := Control.new()
	var board := board_size(from.corners)
	words.size = board
	words.draw.connect(_draw_words.bind(words, sign_lines(title, board)))
	var flat := _canvas(board, words)
	await RenderingServer.frame_post_draw
	var paint := ShaderMaterial.new()
	paint.shader = INK
	paint.set_shader_parameter("words", ImageTexture.create_from_image(flat.get_texture().get_image()))
	paint.set_shader_parameter("grain", _grain())
	paint.set_shader_parameter("to_board", to_board(from.corners))
	paint.set_shader_parameter("photo_size", photo.get_size())
	paint.set_shader_parameter("light", from.get("light", Color.TRANSPARENT))
	paint.set_shader_parameter("worn", 0.0 if fresh else 1.0)
	var rect := TextureRect.new()
	rect.texture = photo
	rect.material = paint
	var final := _canvas(photo.get_size(), rect)
	await RenderingServer.frame_post_draw
	var img := final.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.generate_mipmaps()  # 缩小显示时不闪不糊
	signed[key] = ImageTexture.create_from_image(img)
	flat.queue_free()
	final.queue_free()


## 只画一次的画布
func _canvas(area: Vector2, what: Node) -> SubViewport:
	var v := SubViewport.new()
	v.size = area
	v.disable_3d = true
	v.render_target_update_mode = SubViewport.UPDATE_ONCE
	v.add_child(what)
	add_child(v)
	return v


func _draw_words(on: Control, lines: Array) -> void:
	var board := on.size
	var places: Array = TWO_LINES if lines.size() == 2 else [[0.56, 0.5]]
	on.draw_rect(Rect2(Vector2.ZERO, board), Color.BLACK)
	for i in lines.size():
		var px := int(minf(places[i][0] * board.y, board.x * 0.86 / lines[i].length()))
		var font := FontVariation.new()
		font.base_font = FONT
		font.spacing_glyph = px / 12  # 字挨太近，缩小以后会糊成一个
		var wide := font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var at := Vector2((board.x - wide + px / 12.0) / 2.0, places[i][1] * board.y + (FONT.get_ascent(px) - FONT.get_descent(px)) / 2.0)
		on.draw_string_outline(font, at, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, 8, Color.WHITE)
		on.draw_string(font, at, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.WHITE)


## 掉漆用的杂点。种子固定，每次、每台设备都一样
func _grain() -> ImageTexture:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var data := PackedByteArray()
	data.resize(200 * 150)
	for i in data.size():
		data[i] = r.randi() & 255
	return ImageTexture.create_from_image(Image.create_from_data(200, 150, false, Image.FORMAT_L8, data))
