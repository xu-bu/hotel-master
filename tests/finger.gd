extends RefCounted
## 测试用的手指：发真正的触摸事件，不直接调用按钮的函数。按钮灰掉、被挡住、在屏幕外，都会点不动。
var tree: SceneTree
var ui


func _init(scene_tree: SceneTree, main_ui) -> void:
	tree = scene_tree
	ui = main_ui
	Input.emulate_touch_from_mouse = true  # 让滚动列表按触摸屏的方式工作


func wait(frames := 3) -> void:
	for i in frames:
		await tree.process_frame


func _touch(at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.position = tree.root.get_final_transform() * at
	e.pressed = down
	Input.parse_input_event(e)


## 按住、轻微抖一下、松开，和真手指一样
func tap(c: Control) -> void:
	var p: Node = c.get_parent()
	while p != null:
		if p is ScrollContainer:
			p.ensure_control_visible(c)
		p = p.get_parent()
	await wait(2)
	var seen := c.get_global_rect()  # 太高、露不全的，点露出来的那部分
	p = c.get_parent()
	while p != null:
		if p is ScrollContainer:
			seen = seen.intersection(p.get_global_rect())
		p = p.get_parent()
	var at := (seen if seen.has_area() else c.get_global_rect()).get_center()
	_touch(at, true)
	await wait(2)
	_drag(at + Vector2(2, 3), Vector2(2, 3))
	await wait(1)
	_touch(at + Vector2(2, 3), false)
	await wait()


func _drag(at: Vector2, by: Vector2) -> void:
	var k := tree.root.get_final_transform()
	var e := InputEventScreenDrag.new()
	e.position = k * at
	e.relative = k.basis_xform(by)
	Input.parse_input_event(e)


func swipe(from: Vector2, by: Vector2) -> void:
	_touch(from, true)
	await wait(1)
	for i in 10:
		_drag(from + by * (i + 1) / 10.0, by / 10.0)
		await wait(1)
	_touch(from + by, false)
	await wait()


## 现在能看到的所有按钮。有弹窗时只算弹窗里的。
func buttons() -> Array:
	var top: Node = ui.overlay if ui.overlay != null and is_instance_valid(ui.overlay) and not ui.overlay.is_queued_for_deletion() else ui
	return top.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not b.is_queued_for_deletion())


func find(text: String) -> Button:
	for b in buttons():
		if b.text.begins_with(text):
			return b
	return null


## 点开下拉框，选第 i 项。opened 在打开之后、选之前调用
func pick(b: OptionButton, i: int, opened := Callable()) -> void:
	await tap(b)
	if opened.is_valid():
		opened.call()
	var menu := b.get_popup()
	var at := Vector2(menu.position) + Vector2(menu.size.x / 2.0, menu.size.y * (i + 0.5) / b.item_count)
	_touch(at, true)
	await wait(2)
	_touch(at, false)
	await wait()


## 带 − 和 + 的行：[标题, 说明, 数字, −, +]
func rows() -> Array:
	var out: Array = []
	for b in buttons():
		if b.text == "+":
			var r: Node = b.get_parent()
			out.append([r.get_child(0).get_child(0), r.get_child(0).get_child(1), r.get_child(2), r.get_child(1), b])
	return out


## 员工那一行：[岗位, 说明, 人数, 名单, 招人]
func staff(title: String) -> Array:
	for b in buttons():
		if b.text == "招人" and b.get_parent().get_child_count() == 4 and b.get_parent().get_child(0).get_child(0).text == title:
			var r: Node = b.get_parent()
			return [r.get_child(0).get_child(0), r.get_child(0).get_child(1), r.get_child(1), r.get_child(2), b]
	return []


## 酒店设施那一行的“看看”
func fac(title: String) -> Button:
	for b in buttons():
		if b.text == "看看" and b.get_parent().get_child(0).get_child(0).text.begins_with(title):
			return b
	return null


func row(title: String) -> Array:
	for r in rows():
		if r[0].text == title:
			return r
	return []


## 屏幕上所有文字，用来判断点了以后有没有变化
func look() -> String:
	var out := PackedStringArray([ui.mode])
	for kind in ["Label", "Button"]:
		for x in ui.find_children("*", kind, true, false):
			if x.is_visible_in_tree() and not x.is_queued_for_deletion():
				var t: String = x.text
				if t.length() == 5 and t[2] == ":" and t.substr(0, 2).is_valid_int() and t.substr(3, 2).is_valid_int():
					continue  # 酒店时钟会自己走，不算界面变化
				out.append(t + ("灰" if x is Button and x.disabled else "") + ("展开" if x is OptionButton and x.get_popup().visible else ""))
	return "|".join(out)
