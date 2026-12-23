extends Control
## 全屏翻照片：几张照片横着排成一条，手指拖到哪就跟到哪，松手后顺着滑到最近的一张。
signal turned  # 换到了另一张
const PhotoView = preload("res://ui/photo_view.gd")
const GAP := 24.0  # 两张照片之间的空隙
const FLICK := 500.0  # 松手时每秒超过这么多像素，算轻轻一甩，翻一张
const SLIDE := 0.28  # 滑到位要几秒
const BLOCKED := 0.3  # 第一张往右、最后一张往左，只跟着手指走三成
var pages: Array[Control] = []
var index := 0
var at := 0.0  # 现在停在第几张，滑到一半是小数
var held := false
var pull := 0.0  # 从按下到现在拖了多远
var from := 0.0
var fast := 0.0  # 手指现在的速度，停住不动会很快降到 0
var moved := 0.0  # 这一帧拖了多远
var slide: Tween


## list 里每一项是照片的种类，见 photos.gd 的 picture
func fill(photos, look: String, list: Array, title: String) -> void:
	mouse_filter = MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(_place)
	for kind in list:
		var p := PhotoView.new()
		p.photos = photos
		p.look = look
		p.kind = kind
		p.title = title
		add_child(p)
		pages.append(p)
		photos.picture(look, kind, title)  # 先载入，翻到时不卡
	_place()


func _process(delta: float) -> void:
	if held:
		fast = lerpf(fast, moved / maxf(delta, 0.001), 0.4)
		moved = 0.0


func step(by: int) -> void:
	_go(index + by)


func _place() -> void:
	for i in pages.size():
		pages[i].size = size
		pages[i].position = Vector2(round((i - at) * (size.x + GAP)), 0.0)
		pages[i].visible = absf(i - at) < 1.0


func _move(to: float) -> void:
	at = to
	_place()


func _go(to: int) -> void:
	to = clampi(to, 0, pages.size() - 1)
	var changed := to != index
	index = to
	if slide != null:
		slide.kill()
	slide = create_tween()
	slide.tween_method(_move, at, float(index), SLIDE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if changed:
		turned.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:  # 手指碰屏幕，引擎也会发鼠标事件
		if event.pressed:
			held = true
			pull = 0.0
			fast = 0.0
			from = at
			moved = 0.0
			if slide != null:
				slide.kill()  # 滑到一半按住，就停在手指下面
		elif held:
			_let_go()
	elif event is InputEventMouseMotion and held:
		pull += event.relative.x
		moved += event.relative.x
		var to := from - pull / (size.x + GAP)
		var end := pages.size() - 1.0
		_move(to * BLOCKED if to < 0.0 else (end + (to - end) * BLOCKED if to > end else to))


func _let_go() -> void:
	held = false
	if absf(fast) > FLICK and absf(pull) > 20.0:
		_go(index - int(signf(fast)))
	else:
		_go(roundi(at))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and held:
		_let_go()
