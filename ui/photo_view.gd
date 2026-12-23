extends Control
## 显示一张酒店照片：铺满控件，多余的裁掉。名字已经写在照片里，怎么缩放都对得齐。
var photos
var title := ""  # 招牌上的店名
var look := ""
var kind := "exterior"
var keep := Rect2()  # 放不下整张时，以这里为中心裁，比如招牌；空的表示以照片中间为中心
var shown: Texture2D


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _process(_delta: float) -> void:
	if photos.picture(look, kind, title) != shown:  # 招牌刚写好
		queue_redraw()


func _draw() -> void:
	shown = photos.picture(look, kind, title)
	if shown == null:
		return
	draw_texture_rect_region(shown, Rect2(Vector2.ZERO, size), region(shown.get_size()))


## 照片里要显示的那一块：尽量多，放不下的裁掉
func region(full: Vector2) -> Rect2:
	var part := size * minf(full.x / size.x, full.y / size.y)
	var center := keep.get_center() if keep.has_area() else full / 2.0
	return Rect2((center - part / 2.0).clamp(Vector2.ZERO, full - part), part)
