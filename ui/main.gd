extends Control
## 界面。只读 sim 的状态、调用 sim 的操作，不含经营规则。
const C = preload("res://ui/palette.gd")
const Sim = preload("res://sim/sim.gd")
const Sfx = preload("res://ui/sfx.gd")
const BuildingView = preload("res://ui/building_view.gd")
const MapView = preload("res://ui/map_view.gd")
const ForecastView = preload("res://ui/forecast_view.gd")
const LineView = preload("res://ui/line_view.gd")
const TABS := ["经营", "设施", "口碑", "账本", "银行"]
const MAINT_NAME := ["不保养", "普通", "好保养"]

var save_path := "user://save.dat"
var settings_path := "user://settings.cfg"
var sim = Sim.new()
var sfx
var tab := 0
var mode := ""  # "hotel" 时时间才走
var day_seconds := 20.0  # 游戏里一天 = 现实 20 秒
var live: Dictionary = {}
var view: Control
var side: VBoxContainer
var toasts: VBoxContainer
var bars: Array = []
var job_count := 0
var open_button: Button
var left_scroll: ScrollContainer
var event_card: PanelContainer
var event_slot: VBoxContainer
var event_key := ""
var since_labels := 0.0
var since_draw := 0.0
var event_bar: ProgressBar
var event_time: Label
var loan_amount := 50000
var picked := 0
var screen: MarginContainer
var overlay: Control
var bold: Font


func _ready() -> void:
	_make_theme()
	sfx = Sfx.new()
	add_child(sfx)
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) == OK:
		sfx.enabled = cfg.get_value("audio", "sfx", true)
	screen = MarginContainer.new()
	screen.set_anchors_preset(PRESET_FULL_RECT)
	add_child(screen)
	get_viewport().size_changed.connect(_fit_safe_area)
	_fit_safe_area()
	show_title()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if overlay != null:
			close_overlay()
		elif mode == "manage":
			show_hotel()
		elif mode == "hotel":
			_to_title()
	elif what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST] and mode in ["hotel", "manage"]:
		save_game()


func _fit_safe_area() -> void:
	var pad := [20.0, 14.0, 20.0, 14.0]
	if OS.has_feature("mobile"):
		var win := Vector2(DisplayServer.window_get_size())
		var safe := Rect2(DisplayServer.get_display_safe_area())
		var k := get_viewport_rect().size.x / maxf(1.0, win.x)
		pad[0] = maxf(pad[0], safe.position.x * k)
		pad[1] = maxf(pad[1], safe.position.y * k)
		pad[2] = maxf(pad[2], (win.x - safe.end.x) * k)
		pad[3] = maxf(pad[3], (win.y - safe.end.y) * k)
	for i in 4:
		screen.add_theme_constant_override(["margin_left", "margin_top", "margin_right", "margin_bottom"][i], int(pad[i]))


# ---------- 存档：只有一个，自动保存，不能回档 ----------

func save_game() -> void:
	var f := FileAccess.open(save_path + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_var({"s": sim.s})
	f.close()
	DirAccess.rename_absolute(save_path + ".tmp", save_path)


func load_game() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var f := FileAccess.open(save_path, FileAccess.READ)
	var data = f.get_var()
	if typeof(data) != TYPE_DICTIONARY or not data.has("s") or data.s.hotels.is_empty():
		return false
	sim.s = data.s
	sim.migrate()
	return true


func delete_save() -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)


# ---------- 控件小工具 ----------

func _box(color: Color, radius := 10, pad := 14, border := 0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	b.set_content_margin_all(pad)
	b.set_border_width_all(border)
	b.border_color = C.LINE
	return b


func _make_theme() -> void:
	var names := PackedStringArray(["PingFang SC", "Noto Sans CJK SC", "Noto Sans SC", "Source Han Sans SC", "Microsoft YaHei", "sans-serif"])
	var normal := SystemFont.new()
	normal.font_names = names
	var heavy := SystemFont.new()
	heavy.font_names = names
	heavy.font_weight = 700
	bold = heavy
	var t := Theme.new()
	t.default_font = normal
	t.default_font_size = 20
	t.set_color("font_color", "Label", C.TEXT)
	t.set_stylebox("normal", "Button", _box(C.RAISED, 10, 12))
	t.set_stylebox("hover", "Button", _box(C.RAISED.lightened(0.06), 10, 12))
	t.set_stylebox("pressed", "Button", _box(C.RAISED.darkened(0.2), 10, 12))
	t.set_stylebox("disabled", "Button", _box(Color("1f2940"), 10, 12))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", C.TEXT)
	t.set_color("font_disabled_color", "Button", Color("66718c"))
	t.set_stylebox("panel", "PanelContainer", _box(C.PANEL))
	t.set_stylebox("normal", "LineEdit", _box(C.RAISED, 10, 12))
	t.set_constant("separation", "HBoxContainer", 12)
	t.set_constant("separation", "VBoxContainer", 10)
	theme = t


func _label(parent: Node, text: String, font_size := 20, color := C.TEXT, heavy := false, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if heavy:
		l.add_theme_font_override("font", bold)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(l)
	return l


func _button(parent: Node, text: String, action: Callable, primary := false, sound := "click") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(56, 56)
	if primary:
		b.add_theme_stylebox_override("normal", _box(C.AMBER, 10, 12))
		b.add_theme_stylebox_override("hover", _box(C.AMBER.lightened(0.12), 10, 12))
		b.add_theme_stylebox_override("pressed", _box(C.AMBER.darkened(0.15), 10, 12))
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, Color("2a1c08"))
		b.add_theme_font_override("font", bold)
	b.pressed.connect(func():
		if sound != "":
			sfx.play(sound)
		action.call())
	parent.add_child(b)
	return b


func _row(parent: Node) -> HBoxContainer:
	var h := HBoxContainer.new()
	parent.add_child(h)
	return h


func _col(parent: Node, expand := false) -> VBoxContainer:
	var v := VBoxContainer.new()
	if expand:
		v.size_flags_horizontal = SIZE_EXPAND_FILL
		v.size_flags_vertical = SIZE_EXPAND_FILL
	parent.add_child(v)
	return v


func _gap(parent: Node) -> void:
	var g := Control.new()
	g.size_flags_horizontal = SIZE_EXPAND_FILL
	g.size_flags_vertical = SIZE_EXPAND_FILL
	g.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(g)


func _pair(parent: Node, left: String, right: String, color := C.TEXT, heavy := false) -> void:
	var r := _row(parent)
	_label(r, left, 19, C.TEXT if heavy else C.MUTED, heavy).size_flags_horizontal = SIZE_EXPAND_FILL
	_label(r, right, 19, color, heavy)


func _clear() -> void:
	close_overlay()
	mode = ""
	view = null
	toasts = null
	event_card = null
	event_slot = null
	open_button = null
	for c in screen.get_children():
		screen.remove_child(c)
		c.queue_free()


func _yuan(v: float) -> String:
	return ("-¥" if v <= -0.5 else "¥") + Sim.money(absf(v))


# ---------- 弹窗 ----------

func close_overlay() -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null


func _modal(width := 640) -> VBoxContainer:
	close_overlay()
	overlay = Control.new()
	overlay.set_anchors_preset(PRESET_FULL_RECT)
	add_child(overlay)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.05, 0.09, 0.78)
	shade.set_anchors_preset(PRESET_FULL_RECT)
	overlay.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(PRESET_FULL_RECT)
	overlay.add_child(center)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(C.PANEL, 16, 26, 2))
	p.custom_minimum_size = Vector2(width, 0)
	center.add_child(p)
	var v := _col(p)
	v.add_theme_constant_override("separation", 14)
	return v


func _confirm(title: String, text: String, yes: String, action: Callable) -> void:
	var v := _modal(560)
	_label(v, title, 28, C.TEXT, true)
	_label(v, text, 20, C.MUTED, false, true)
	var r := _row(v)
	_gap(r)
	_button(r, "取消", close_overlay)
	_button(r, yes, func():
		close_overlay()
		action.call(), true)


# ---------- 标题 ----------

func show_title() -> void:
	_clear()
	_hide_event()
	var h := _row(screen)
	h.add_theme_constant_override("separation", 40)
	var left := _col(h, true)
	_gap(left)
	_label(left, "Hotel Master", 64, C.AMBER, true)
	_label(left, "租一栋小楼，在真实的规则下活下来。", 24, C.TEXT)
	_label(left, "时间只在酒店画面里走。打开别的界面，酒店就停下来等你。", 20, C.MUTED)
	var space := Control.new()
	space.custom_minimum_size.y = 24
	left.add_child(space)
	if load_game() and sim.s.over == "":
		var go := _button(left, "继续：第 %d 周，现金 %s" % [sim.week_no(), _yuan(sim.live_cash())], show_hotel, true)
		go.size_flags_horizontal = SIZE_SHRINK_BEGIN
		go.custom_minimum_size = Vector2(420, 64)
	var fresh := _row(left)
	var seed_box := LineEdit.new()
	seed_box.placeholder_text = "城市种子（可不填）"
	seed_box.custom_minimum_size = Vector2(240, 56)
	seed_box.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	seed_box.max_length = 6
	var begin := func():
		var n := int(seed_box.text) if seed_box.text.is_valid_int() else randi_range(1, 999999)
		sim = Sim.new()
		sim.new_game(absi(n))
		show_city()
	var has_save := FileAccess.file_exists(save_path)
	_button(fresh, "新开一局", func():
		if has_save:
			_confirm("放弃现在这一局？", "只有一个存档。选好楼签约后，旧的一局会被覆盖。", "新开一局", begin)
		else:
			begin.call(), not has_save)
	fresh.add_child(seed_box)
	_label(left, "和朋友填同一个种子，城市和经济就完全一样，可以比成绩。", 17, C.MUTED)
	_gap(left)
	var snd := _button(left, "音效：开" if sfx.enabled else "音效：关", _toggle_sound)
	snd.size_flags_horizontal = SIZE_SHRINK_BEGIN
	var art := BuildingView.new()
	art.size_flags_horizontal = SIZE_EXPAND_FILL
	art.size_flags_vertical = SIZE_EXPAND_FILL
	art.clip_contents = true
	h.add_child(art)
	art.demo = true


func _toggle_sound() -> void:
	sfx.enabled = not sfx.enabled
	sfx.play("click")
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "sfx", sfx.enabled)
	cfg.save(settings_path)
	show_title()


# ---------- 选楼 ----------

func show_city() -> void:
	_clear()
	var h := _row(screen)
	var map := MapView.new()
	map.size_flags_horizontal = SIZE_EXPAND_FILL
	map.size_flags_vertical = SIZE_EXPAND_FILL
	map.size_flags_stretch_ratio = 1.7
	map.clip_contents = true
	h.add_child(map)
	for lot in Sim.LOTS:
		var b := _button(map, "%s\n¥%s/月" % [lot.area, Sim.money(lot.rent)], func():
			picked = lot.id
			show_city(), lot.id == picked)
		b.add_theme_font_size_override("font_size", 18)
		b.custom_minimum_size = Vector2(124, 66)
		b.anchor_left = lot.x
		b.anchor_right = lot.x
		b.anchor_top = lot.y
		b.anchor_bottom = lot.y
		b.offset_left = -62
		b.offset_right = 62
		b.offset_top = -33
		b.offset_bottom = 33
	var p := PanelContainer.new()
	p.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(p)
	var v := _col(p)
	var lot: Dictionary = Sim.LOTS[picked]
	var need := Sim.min_cleaners(lot)
	var upfront: int = sim.deposit(lot) + sim.opening_cost(lot) + int(lot.rent)
	_label(v, "选一栋楼租下来", 18, C.MUTED)
	_label(v, "%s · %s" % [lot.area, lot.name], 28, C.TEXT, true)
	_label(v, lot.note, 20, C.AMBER, false, true)
	_pair(v, "房间", "%d 间，%d 层，没有电梯" % [lot.rooms, lot.floors])
	_pair(v, "房间状态", "%d / 100" % lot.cond)
	_pair(v, "这一带的合理房价", "¥%d 左右" % int(Sim.fair_price_of(lot.level, lot.cond)))
	_pair(v, "这一带的房价上限", "¥%d" % lot.cap)
	_pair(v, "最少员工", "前台 1 人，客房 %d 人" % need)
	v.add_child(HSeparator.new())
	_pair(v, "启动资金", _yuan(Sim.START_CASH))
	_pair(v, "押金（2 个月）", _yuan(-sim.deposit(lot)))
	_pair(v, "第一个月租金", _yuan(-int(lot.rent)))
	_pair(v, "开业费", _yuan(-sim.opening_cost(lot)))
	_pair(v, "签约后剩余现金", _yuan(Sim.START_CASH - upfront), C.AMBER, true)
	_gap(v)
	var r := _row(v)
	_button(r, "返回", show_title)
	_button(r, "签下租约", func():
		sim.choose_lot(picked)
		save_game()
		show_hotel(), true, "good").size_flags_horizontal = SIZE_EXPAND_FILL


# ---------- 酒店画面：只有在这里时间才会走 ----------

func show_hotel() -> void:
	_clear()
	mode = "hotel"
	if float(sim.s.clock) >= 1.0 and sim.s.over == "":
		sim.begin_day()
	var root := _col(screen)
	var top := _row(root)
	live = {}
	live.date = _kpi(top, "", "")
	live.cash = _kpi(top, "现金", "")
	live.guests = _kpi(top, "在住客人", "")
	live.rating = _kpi(top, "评分", "")

	var mid := _row(root)
	mid.size_flags_vertical = SIZE_EXPAND_FILL
	var stage := Control.new()
	stage.size_flags_horizontal = SIZE_EXPAND_FILL
	stage.size_flags_vertical = SIZE_EXPAND_FILL
	stage.size_flags_stretch_ratio = 2.0
	stage.clip_contents = true
	mid.add_child(stage)
	view = BuildingView.new()
	view.set_anchors_preset(PRESET_FULL_RECT)
	view.sim = sim
	stage.add_child(view)
	toasts = VBoxContainer.new()
	toasts.set_anchors_preset(PRESET_TOP_WIDE)
	toasts.offset_left = 12
	toasts.offset_right = -12
	toasts.offset_top = 12
	toasts.mouse_filter = MOUSE_FILTER_IGNORE
	stage.add_child(toasts)

	event_slot = _col(mid, true)
	var panel := PanelContainer.new()
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	event_slot.add_child(panel)
	side = _scroll_col(panel)
	_fill_side()

	var foot := _row(root)
	_button(foot, "菜单", _to_title)
	for i in TABS.size():
		_button(foot, TABS[i], func(): show_manage(i)).size_flags_horizontal = SIZE_EXPAND_FILL
	open_button = null
	if not sim.player().open:
		open_button = _button(foot, "开业", _open, true, "open")
		open_button.custom_minimum_size.x = 150
	_update_live()
	_refresh_event()


func _to_title() -> void:
	save_game()
	show_title()


func _scroll_col(parent: Node) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 14)
	scroll.add_child(pad)
	return _col(pad)


func _kpi(parent: Node, title: String, value: String) -> Dictionary:
	var p := PanelContainer.new()
	p.size_flags_horizontal = SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", _box(C.PANEL, 10, 10))
	parent.add_child(p)
	var v := _col(p)
	v.add_theme_constant_override("separation", 0)
	var a := _label(v, title, 16, C.MUTED)
	var r := _row(v)
	var b := _label(r, value, 28, C.TEXT, true)
	var n := _label(r, "", 16, C.MUTED)
	n.size_flags_vertical = SIZE_SHRINK_END
	return {"title": a, "value": b, "note": n}


## 右侧：进行中的事、提醒、上周周报。每天早上和有操作时重画，进度条每帧更新。
func _fill_side() -> void:
	for c in side.get_children():
		side.remove_child(c)
		c.queue_free()
	bars = []
	var jobs: Array = sim.progress_list()
	job_count = jobs.size()
	if not jobs.is_empty():
		_label(side, "进行中", 20, C.AMBER, true)
		for j in jobs:
			_label(side, j.name, 18, C.TEXT, false, true)
			var r := _row(side)
			var bar := _bar(r, 0.0, C.AMBER)
			bar.size_flags_horizontal = SIZE_EXPAND_FILL
			bar.size_flags_vertical = SIZE_SHRINK_CENTER
			var l := _label(r, "", 16, C.MUTED)
			l.custom_minimum_size.x = 96
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			bars.append([bar, l])
	var notes: Array = sim.warnings()
	if not notes.is_empty():
		_label(side, "注意", 20, C.RED, true)
		for x in notes.slice(0, 3):
			_label(side, x, 17, Color("ffd2c8"), false, true)
	var rep: Dictionary = sim.s.last_report
	if rep.is_empty():
		_label(side, "上周周报", 20, C.AMBER, true)
		_label(side, "每周一早上更新。", 17, C.MUTED, false, true)
		return
	var rec: Dictionary = rep.rec
	_label(side, "上周周报（第 %d 周）" % rec.week, 20, C.AMBER, true)
	_pair(side, "收入", _yuan(rec.revenue))
	_pair(side, "利润", _yuan(rec.profit), C.GREEN if rec.profit >= 0 else C.RED, true)
	_pair(side, "入住率", "%d%%" % int(round(rec.occ * 100)))
	_pair(side, "平均房价", "¥%d" % int(rec.adr))
	for x in rep.reasons:
		_label(side, "· " + x, 17, C.TEXT, false, true)


func _update_live() -> void:
	var h: Dictionary = sim.player()
	var c := float(sim.s.clock)
	var day := maxi(0, int(sim.s.day) - 1)
	var minutes := int(c * 24.0 * 60.0)
	live.date.title.text = "%s · %s" % [Sim.LOTS[h.lot].area, "营业中" if h.open else "未营业"]
	live.date.title.add_theme_color_override("font_color", C.GREEN if h.open else C.RED)
	live.date.value.text = "%02d:%02d" % [mini(23, minutes / 60), minutes / 10 % 6 * 10]
	live.date.note.text = "第 %d 周 %s" % [day / 7 + 1, Sim.WEEKDAY[day % 7]]
	var cash: float = sim.live_cash()
	live.cash.value.text = _yuan(cash)
	live.cash.value.add_theme_color_override("font_color", C.RED if cash < 15000 else C.TEXT)
	var today := 0.0
	for f in h.flow:
		if float(f.t) <= c:
			today += float(f.cash)
	live.cash.note.text = "今天 %s%s" % ["+" if today >= 0.5 else "", _yuan(today)]
	var on := 0
	for b in h.board:
		if sim.room_state(b) == "on":
			on += 1
	live.guests.value.text = "%d / %d" % [on, int(h.rooms)]
	live.guests.note.text = "停售 %d 间" % (int(h.rooms) - Sim.sellable(h)) if Sim.sellable(h) < int(h.rooms) else ""
	live.rating.value.text = "%.1f" % sim.rating(h)
	live.rating.note.text = "近 90 天"
	var jobs: Array = sim.progress_list()
	if jobs.size() != job_count:
		_fill_side()
	for i in mini(bars.size(), jobs.size()):
		var j: Dictionary = jobs[i]
		if float(j.left) < 0.0:
			bars[i][1].text = "等待中"
			continue
		bars[i][0].value = 100.0 * (1.0 - float(j.left) / maxf(0.01, j.span))
		bars[i][1].text = "还剩 %d 天" % int(ceil(float(j.left) - 0.01)) if float(j.left) > 1.0 else "还剩 %d 小时" % int(ceil(float(j.left) * 24.0))
	if open_button != null:
		var ready := Sim.has_min_staff(h)
		open_button.disabled = not ready
		if h.open:
			open_button.queue_free()
			open_button = null


func _process(delta: float) -> void:
	if mode != "hotel" or view == null:
		return
	var before := float(sim.s.clock)
	sim.s.clock = minf(1.0, before + delta / day_seconds)
	var now := float(sim.s.clock)
	for f in sim.player().flow:
		if float(f.t) > before and float(f.t) <= now:
			if int(f.room) >= 0:
				sfx.play("coin")
			elif f.text != "" and absf(f.cash) >= 1.0:
				_toast("%s %s" % [f.text, _yuan(f.cash)], C.GREEN if f.cash > 0 else C.TEXT)
	sim.finish_jobs(sim.player())
	if not sim.s.news.is_empty():
		for n in sim.s.news:
			_toast(n, C.AMBER)
		sim.s.news = []
		sfx.play("good")
		_fill_side()
	var missed: String = sim.expire_event()
	if missed != "":
		_toast("“%s”没有处理，已按不处理执行" % missed, C.RED)
		sfx.play("bad")
	_refresh_event()
	if now >= 1.0:
		var res: String = sim.end_day()
		if res == "over":
			show_over()
			return
		if res == "week":
			var profit: float = sim.s.last_report.rec.profit
			_toast("新的一周。上周%s %s" % ["赚了" if profit >= 0 else "亏了", _yuan(absf(profit))], C.GREEN if profit >= 0 else C.RED)
			sfx.play("good" if profit >= 0 else "bad")
		sim.begin_day()
		save_game()
		_fill_side()
	# 数字每秒刷新 10 次、画面 30 次就够看，平板省电
	since_labels += delta
	since_draw += delta
	if since_labels >= 0.1:
		since_labels = 0.0
		_update_live()
	if since_draw >= 0.03:
		since_draw = 0.0
		view.queue_redraw()


func _toast(text: String, color: Color) -> void:
	if toasts == null or not is_instance_valid(toasts):
		return
	while toasts.get_child_count() >= 4:
		var old := toasts.get_child(0)
		toasts.remove_child(old)
		old.queue_free()
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(Color(0.07, 0.10, 0.17, 0.9), 8, 9))
	p.size_flags_horizontal = SIZE_SHRINK_BEGIN
	p.mouse_filter = MOUSE_FILTER_IGNORE
	toasts.add_child(p)
	_label(p, text, 18, color)
	var tw := p.create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)


# ---------- 突发事件卡片：放在右栏最上面，有期限，不挡住别的操作 ----------

func _hide_event() -> void:
	if event_card != null:
		event_card.queue_free()
		event_card = null
	event_key = ""


func _refresh_event() -> void:
	if not sim.event_visible():
		if event_card != null:
			event_card.queue_free()
			event_card = null
		event_key = ""
		return
	var e: Dictionary = sim.s.event
	var key := "%s%s" % [e.kind, e.day]
	if key != event_key or event_card == null:
		if event_card != null:
			event_card.queue_free()
		if key != event_key:
			sfx.play("event")
		event_key = key
		event_card = PanelContainer.new()
		event_card.add_theme_stylebox_override("panel", _box(Color("2c2238"), 14, 14, 2))
		event_slot.add_child(event_card)
		event_slot.move_child(event_card, 0)
		var v := _col(event_card)
		_label(v, e.title, 23, C.AMBER, true)
		_label(v, e.text, 18, C.TEXT, false, true)
		event_bar = _bar(v, 100.0, C.RED)
		event_time = _label(v, "", 16, C.MUTED)
		for i in e.options.size():
			var b := _button(v, e.options[i], func():
				sim.answer(i)
				event_key = ""
				save_game()
				if mode == "hotel":
					_fill_side()
				else:
					show_manage(tab)
				_refresh_event())
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var left: float = sim.event_left()
	event_bar.value = 100.0 * left / Sim.EVENT_DAYS
	event_time.text = "已暂停，慢慢想" if mode != "hotel" else "%d 小时内决定，否则按最后一项处理" % int(ceil(left * 24.0))


func _open() -> void:
	if sim.open_hotel():
		save_game()
		_toast("开业了，明天开始接待客人", C.GREEN)


# ---------- 管理界面：打开时酒店暂停 ----------

func show_manage(which: int) -> void:
	var keep := 0
	if mode == "manage" and tab == which and left_scroll != null and is_instance_valid(left_scroll):
		keep = left_scroll.scroll_vertical
	_clear()
	mode = "manage"
	tab = which
	var root := _col(screen)
	var head := _row(root)
	for i in TABS.size():
		_button(head, TABS[i], func(): show_manage(i), i == tab).size_flags_horizontal = SIZE_EXPAND_FILL
	var back := _button(head, "回到酒店", show_hotel, false, "open")
	back.custom_minimum_size.x = 170
	back.add_theme_stylebox_override("normal", _box(C.GREEN.darkened(0.45), 10, 12))
	var info := _row(root)
	_label(info, "酒店已暂停，慢慢想", 18, C.GREEN)
	_gap(info)
	_label(info, "现金 %s" % _yuan(sim.live_cash()), 22, C.TEXT, true)
	var mid := _row(root)
	mid.size_flags_vertical = SIZE_EXPAND_FILL
	var cols: Array = []
	for i in 2:
		var p := PanelContainer.new()
		p.size_flags_horizontal = SIZE_EXPAND_FILL
		p.size_flags_vertical = SIZE_EXPAND_FILL
		if i == 1:
			event_slot = _col(mid, true)
			event_slot.add_child(p)
		else:
			mid.add_child(p)
		cols.append(_scroll_col(p))
	left_scroll = cols[0].get_parent().get_parent()
	[_tab_rules, _tab_facility, _tab_reviews, _tab_ledger, _tab_bank][tab].call(cols[0], cols[1])
	if keep > 0:
		(func():
			if is_instance_valid(left_scroll):
				left_scroll.scroll_vertical = keep).call_deferred()
	_refresh_event()


## 做完一个操作：存档，重画当前管理界面
func _did() -> void:
	save_game()
	show_manage(tab)


func _step_row(parent: Node, title: String, hint: String, value: String, minus_on: bool, plus_on: bool, on_minus: Callable, on_plus: Callable) -> void:
	var r := _row(parent)
	var v := _col(r)
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.size_flags_vertical = SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", 0)
	_label(v, title, 20)
	_label(v, hint, 15, C.MUTED, false, true)
	_button(r, "−", on_minus).disabled = not minus_on
	var l := _label(r, value, 22, C.TEXT, true)
	l.custom_minimum_size.x = 92
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_vertical = SIZE_SHRINK_CENTER
	_button(r, "+", on_plus).disabled = not plus_on


func _stepper(parent: Node, key: String, title: String, hint: String, value: String, step: int, lo: int, hi: int) -> void:
	var now := int(sim.player().policy[key])
	var change := func(delta: int):
		var p: Dictionary = sim.player().policy.duplicate()
		p[key] = clampi(now + delta, lo, hi)
		sim.set_policy(p)
		_did()
	_step_row(parent, title, hint, value, now > lo, now < hi, func(): change.call(-step), func(): change.call(step))


func _staff_row(parent: Node, role: String, title: String, hint: String, most: int) -> void:
	var n: int = sim.staff(role)
	var coming: int = sim.hiring(role)
	if coming > 0:
		hint += "，%d 人在路上" % coming
	_step_row(parent, title, hint, "%d 人" % n, n > 0, n + coming < most and sim.live_cash() >= Sim.HIRE_COST,
		func():
			var h: Dictionary = sim.player()
			var least := {"desk": Sim.min_desk(h), "cleaners": Sim.min_cleaners(h), "tech": 0}
			if h.open and n - 1 < int(least[role]):
				_confirm("辞退后就要停业", "低于最少配置，酒店会马上停业，租金照付。遣散费 ¥%s。" % Sim.money(Sim.FIRE_COST), "辞退", func():
					sim.fire(role)
					_did())
			else:
				sim.fire(role)
				_did(),
		func():
			sim.hire(role)
			_did())


func _tab_rules(v: Node, w: Node) -> void:
	var h: Dictionary = sim.player()
	var p: Dictionary = h.policy
	_label(v, "房价和规则，明天起生效", 20, C.AMBER, true)
	_stepper(v, "weekday", "平日房价", "周日到周四。合理价约 ¥%d，上限 ¥%d" % [int(sim.fair_price(h)), Sim.LOTS[h.lot].cap], "¥%d" % p.weekday, 5, 80, 900)
	_stepper(v, "weekend", "周末房价", "周五和周六", "¥%d" % p.weekend, 5, 80, 900)
	_stepper(v, "surge", "快满房时涨价", "预测入住率超过 85% 时", "+%d%%" % p.surge, 5, 0, 50)
	_stepper(v, "discount", "冷清时降价", "预测入住率低于 50% 时", "−%d%%" % p.discount, 5, 0, 40)
	_stepper(v, "overbook", "超售", "多卖一些，抵消订了不来的客人", "%d%%" % p.overbook, 5, 0, 15)
	_label(v, "员工，招人 ¥%s，%d 天到岗；辞退 ¥%s" % [Sim.money(Sim.HIRE_COST), Sim.HIRE_DAYS, Sim.money(Sim.FIRE_COST)], 20, C.AMBER, true)
	_staff_row(v, "desk", "前台", "至少 %d 人，每人每周 ¥%s" % [Sim.min_desk(h), Sim.money(Sim.DESK_WEEK)], 3)
	_staff_row(v, "cleaners", "客房员工", "至少 %d 人，每人每周 ¥%s，疲劳 %d" % [Sim.min_cleaners(h), Sim.money(Sim.CLEANER_WEEK), int(h.fatigue)], 12)
	_staff_row(v, "tech", "维修工", "“好保养”需要 1 人，每周 ¥%s" % Sim.money(Sim.TECH_WEEK), 1)

	var was_open: bool = h.open
	h.open = true
	var rows: Array = []
	for i in 7:
		var d := int(sim.s.day) + i
		var f: Dictionary = sim.forecast(h, d)
		rows.append({"occ": f.occ, "low": f.low, "high": f.high, "price": sim.price_on(h, d), "label": Sim.WEEKDAY[d % 7], "hot": f.occ > 0.85, "cold": f.occ < 0.5})
	h.open = was_open
	_label(w, "未来 7 天入住预测" if h.open else "如果已经开业的入住预测", 20, C.AMBER, true)
	var chart := ForecastView.new()
	chart.custom_minimum_size.y = 250
	chart.rows = rows
	w.add_child(chart)
	_label(w, "黄色会自动涨价，红色会自动降价。竖线是误差范围。", 16, C.MUTED, false, true)
	_label(w, "城市活动", 20, C.AMBER, true)
	var ev: Array = sim.upcoming_events(28)
	if ev.is_empty():
		_label(w, "未来四周没有大事", 19, C.MUTED)
	for e in ev:
		var wait := int(e.start) - int(sim.s.day) + 1
		var who: String = "所有客人" if e.seg == "all" else Sim.SEG_NAME[e.seg]
		_pair(w, "%s（%s%s）" % [e.name, who, "变多" if e.mult > 1.0 else "变少"], "%d 天后，%s" % [wait, Sim.WEEKDAY[int(e.start) % 7]] if wait > 0 else "正在进行", C.GREEN if e.mult > 1.0 else C.RED)


func _bar(parent: Node, value: float, color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.step = 0.01
	b.value = value
	b.show_percentage = false
	b.custom_minimum_size.y = 14
	b.add_theme_stylebox_override("background", _box(C.RAISED, 7, 0))
	b.add_theme_stylebox_override("fill", _box(color, 7, 0))
	parent.add_child(b)
	return b


func _tab_facility(v: Node, w: Node) -> void:
	var h: Dictionary = sim.player()
	var cash: float = sim.live_cash()
	_pair(v, "房间状态", "%d / 100" % int(h.cond), C.TEXT, true)
	_bar(v, h.cond, C.GREEN if h.cond >= 65 else (C.AMBER if h.cond >= 50 else C.RED))
	var level := int(h.policy.maint)
	var hint := "每周 ¥%s 材料费。保养只能让房子旧得慢" % Sim.money(Sim.MAINT_COST[level] * int(h.rooms))
	if level == 2 and int(h.tech) == 0:
		hint = "还没有维修工，现在按“普通”算。去“经营”里招"
	_stepper(v, "maint", "日常保养", hint, MAINT_NAME[level], 1, 0, 2)
	var cost: int = sim.renovation_cost(h)
	var busy: bool = h.reno > 0 or h.lift_days > 0 or not h.build.is_empty()
	var rb := _button(v, "翻修全部房间（%s，两周）" % _yuan(cost), func():
		_confirm("开始翻修？", "花费 %s。工期两周，期间一半房间不能卖，住客会嫌吵。完工后房间状态变成 %d。" % [_yuan(cost), int(Sim.RENO_COND)], "开始翻修", func():
			sim.renovate()
			_did()))
	rb.disabled = busy or cash < cost
	_label(v, "施工中，完工后才能翻修。" if busy else "要变新只能翻修。", 16, C.MUTED, false, true)
	v.add_child(HSeparator.new())
	var seen: bool = int(h.known_wear) >= 0
	_pair(v, "热水设备老化", "%d / 100（第 %d 周检查）" % [h.known_wear, int(h.known_wear_day) / 7 + 1] if seen else "不知道，要请人检查", C.TEXT, true)
	if seen:
		_bar(v, h.known_wear, C.GREEN if h.known_wear < 45 else (C.AMBER if h.known_wear < 60 else C.RED))
	_label(v, "超过 60 就随时可能坏，急修要 ¥9,000。", 16, C.MUTED, false, true)
	var r := _row(v)
	var ib := _button(r, "检查（¥%s，%d 天）" % [Sim.money(Sim.INSPECT_COST), Sim.INSPECT_DAYS], func():
		sim.inspect()
		_did())
	ib.size_flags_horizontal = SIZE_EXPAND_FILL
	ib.disabled = cash < Sim.INSPECT_COST or sim.has_job("inspect")
	var sb := _button(r, "保养（¥%s，%d 天）" % [Sim.money(Sim.SERVICE_COST), Sim.SERVICE_DAYS], func():
		sim.service()
		_did())
	sb.size_flags_horizontal = SIZE_EXPAND_FILL
	sb.disabled = cash < Sim.SERVICE_COST or sim.has_job("service")

	_label(w, "楼", 20, C.AMBER, true)
	var lot: Dictionary = Sim.LOTS[h.lot]
	_pair(w, "产权", "自己的" if h.owned else "租的，每月 %s" % _yuan(h.rent))
	_pair(w, "现在", "%d 层，%d 间房%s" % [h.floors, h.rooms, "，有电梯" if h.lift else "，没有电梯"])
	_pair(w, "城市规划限高", "%d 层" % lot.max_floors)
	_pair(w, "地基能承受", "%d 层" % h.foundation)
	for j in sim.progress_list():
		_pair(w, j.name, "还剩 %d 天" % int(ceil(float(j.left) - 0.01)) if j.left > 0 else "等待中", C.AMBER)
	w.add_child(HSeparator.new())
	var why: String = sim.floor_blocker()
	var fc: int = sim.floor_cost(h)
	var fb := _button(w, "加盖第 %d 层（%s）" % [int(h.floors) + 1, _yuan(fc)], func():
		var extra := "\n地基要先加固，已经算在里面。" if int(h.floors) >= int(h.foundation) else ""
		if int(h.floors) + 1 >= Sim.LIFT_REQUIRED and not h.lift:
			extra += "\n%d 层楼必须有电梯，不然盖好了也不能用。" % (int(h.floors) + 1)
		_confirm("申请加盖？", "先付 ¥%s 审批费，等 1 到 3 周，可能被驳回。通过后付工程款，施工 4 到 6 周，期间四分之一房间停售，还可能延期超支。%s" % [Sim.money(Sim.PERMIT_FEE), extra], "提交申请", func():
			sim.start_floor()
			_did()))
	fb.disabled = why != "" or cash < fc
	_label(w, why if why != "" else "多 %d 间房。房间多了要招更多人。" % Sim.per_floor(h), 16, C.MUTED, false, true)
	var lw: String = sim.lift_blocker()
	var lb := _button(w, "装电梯（%s，三周）" % _yuan(Sim.LIFT_COST), func():
		_confirm("装电梯？", "花费 %s。每层要占掉一间房。以后每周 ¥%s 维保和电费，电梯会老化，也会坏。" % [_yuan(Sim.LIFT_COST), Sim.money(Sim.LIFT_WEEK)], "开始安装", func():
			sim.start_lift()
			_did()))
	lb.disabled = lw != "" or cash < Sim.LIFT_COST
	_label(w, lw if lw != "" else "3 层以上没有电梯，家庭客会不满，楼越高越严重。", 16, C.MUTED, false, true)


func _tab_reviews(v: Node, w: Node) -> void:
	var h: Dictionary = sim.player()
	_pair(v, "近 90 天评分", "%.2f" % sim.rating(h), C.AMBER, true)
	if h.quotes.is_empty():
		_label(v, "还没有客人写评价", 19, C.MUTED)
	for q in h.quotes:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _box(C.RAISED, 8, 12))
		v.add_child(p)
		var c := _col(p)
		c.add_theme_constant_override("separation", 2)
		_label(c, "%d 分 · %s · 第 %d 周%s" % [q.stars, Sim.SEG_NAME[q.seg], int(q.day) / 7 + 1, Sim.WEEKDAY[int(q.day) % 7]], 16, C.GREEN if q.stars >= 4 else (C.AMBER if q.stars == 3 else C.RED))
		_label(c, q.text, 19, C.TEXT, false, true)
	_label(w, "对手", 20, C.AMBER, true)
	var o: Dictionary = sim.rival()
	if o.is_empty():
		_label(w, "对手已经关门，暂时没有竞争", 19, C.MUTED)
		return
	_pair(w, o.name, "%s，%d 间房" % [Sim.LOTS[o.lot].area, o.rooms], C.TEXT, true)
	_pair(w, "风格", Sim.RIVAL_TYPES[o.type])
	_pair(w, "平日房价", "¥%d（你 ¥%d）" % [o.policy.weekday, h.policy.weekday])
	_pair(w, "周末房价", "¥%d（你 ¥%d）" % [o.policy.weekend, h.policy.weekend])
	_pair(w, "评分", "%.1f（你 %.1f）" % [sim.rating(o), sim.rating(h)])
	_label(w, "对手只看得到你的房价和评分，而且要过一两周才有反应。", 16, C.MUTED, false, true)


func _days_until(period: int) -> int:
	var age := int(sim.s.day) - int(sim.player().opened)
	return period - age % period


func _tab_ledger(v: Node, w: Node) -> void:
	var h: Dictionary = sim.player()
	_label(v, "接下来的付款", 20, C.AMBER, true)
	if not h.owned:
		_pair(v, "租金", "%d 天后付 %s" % [_days_until(30), _yuan(h.rent)])
	if not h.loans.is_empty():
		_pair(v, "还贷款", "%d 天后付 %s" % [_days_until(30), _yuan(sim.debt_service(h))])
	var days := _days_until(14)
	_pair(v, "工资", "%d 天后付约 %s" % [days, _yuan(float(h.wages_due) + Sim.wages_week(h) / 7.0 * days)])
	_pair(v, "还没到账的企业账款", _yuan(sim.receivable_total(h)))
	var low: Dictionary = sim.cash_low_point()
	_pair(v, "未来 35 天现金最低", "%s（%d 天后）" % [_yuan(low.cash), low.days], C.RED if low.cash < 0 else C.GREEN)
	var cash: Array = []
	for rec in sim.s.history:
		cash.append(float(rec.cash))
	if cash.size() >= 2:
		_label(v, "每周末的现金", 20, C.AMBER, true)
		var line := LineView.new()
		line.custom_minimum_size.y = 110
		line.values = cash
		v.add_child(line)
	v.add_child(HSeparator.new())
	_pair(v, "净资产", _yuan(sim.net_worth()), C.TEXT, true)
	_pair(v, "转让费（看过去 13 周利润）", _yuan(sim.goodwill()))
	_button(v, "转让酒店，结束这一局", func():
		_confirm("转让酒店？", "你会带着 %s 离开，这一局就此结束，不能反悔。" % _yuan(sim.sale_value()), "转让", func():
			sim.retire()
			show_over()))
	_label(w, "上周收支", 20, C.AMBER, true)
	if sim.s.last_report.is_empty():
		_label(w, "第一周结束后才有。", 19, C.MUTED)
	else:
		_profit_table(w, sim.s.last_report.week)


func _profit_table(v: Node, w: Dictionary) -> void:
	_pair(v, "房费收入", _yuan(w.revenue), C.GREEN)
	for x in [["平台佣金", w.commission], ["工资", w.wages], ["房产税和保险" if sim.player().owned else "租金", w.rent], ["布草和用品", w.supplies], ["水电", w.utilities], ["保养材料", w.maint], ["系统、保险、电梯", w.fixed], ["贷款利息", w.interest], ["一次性支出", w.other]]:
		if float(x[1]) >= 1.0:
			_pair(v, x[0], _yuan(-float(x[1])))
	var p: float = sim.week_profit(w)
	_pair(v, "利润", _yuan(p), C.GREEN if p >= 0 else C.RED, true)
	if float(w.capex) >= 1.0:
		_pair(v, "另外：加盖和电梯投资", _yuan(-float(w.capex)))


func _tab_bank(v: Node, w: Node) -> void:
	var h: Dictionary = sim.player()
	var cash: float = sim.live_cash()
	_label(v, "贷款", 20, C.AMBER, true)
	if h.loans.is_empty():
		_label(v, "现在没有贷款", 19, C.MUTED)
	for i in h.loans.size():
		var x: Dictionary = h.loans[i]
		_pair(v, "%s，%s %.1f%%" % [x.name, "固定" if x.fixed else "浮动", x.rate * 100.0], "还欠 %s" % _yuan(x.left))
		_pair(v, "每月还 %s" % _yuan(Sim.monthly_payment(x.left, x.rate, x.months)), "还剩 %d 个月" % x.months)
		_button(v, "提前还清", func():
			sim.repay(i)
			_did()).disabled = cash < float(x.left)
	if not h.loans.is_empty():
		_pair(v, "偿债能力（近 90 天）", "%.2f" % h.dscr if h.dscr != 0.0 else "还没考核", C.RED if h.dscr != 0.0 and h.dscr < Sim.DSCR_MIN else C.GREEN, true)
		_label(v, "每月考核一次。连续两个月低于 1.2，银行收回贷款，游戏结束。", 16, C.MUTED, false, true)
	v.add_child(HSeparator.new())
	var line: int = sim.credit_line()
	_pair(v, "还能借", _yuan(line), C.TEXT, true)
	if line <= 0:
		_label(v, "要先经营满 13 周，而且有稳定的利润，银行才肯借。" if sim.s.history.size() < 13 else "按现在的利润和负债，银行不肯再借。", 16, C.MUTED, false, true)
	else:
		loan_amount = clampi(loan_amount, 10000, line)
		_step_row(v, "借多少", "3 年还清，每月约还 %s" % _yuan(Sim.monthly_payment(loan_amount, sim.loan_rate(true), Sim.TERM_MONTHS)), "%d 万" % (loan_amount / 10000), loan_amount > 10000, loan_amount < line,
			func():
				loan_amount -= 10000
				show_manage(tab),
			func():
				loan_amount += 10000
				show_manage(tab))
		var r := _row(v)
		for fixed in [true, false]:
			_button(r, "%s %.1f%%" % ["固定利率" if fixed else "浮动利率", sim.loan_rate(fixed) * 100.0], func():
				sim.borrow(loan_amount, fixed)
				_did()).size_flags_horizontal = SIZE_EXPAND_FILL

	_label(w, "买下这栋楼", 20, C.AMBER, true)
	var price: float = sim.building_value(h)
	if h.owned:
		_pair(w, "现在的市价", _yuan(price))
	else:
		_pair(w, "楼价", _yuan(price))
		_pair(w, "首付三成，押金可抵", _yuan(sim.cash_to_buy(h)))
		_pair(w, "每月还款（15 年）", _yuan(Sim.monthly_payment(price * Sim.MORTGAGE_LTV, sim.loan_rate(true), Sim.MORTGAGE_MONTHS)))
		_pair(w, "现在的月租", _yuan(h.rent))
		var r2 := _row(w)
		for fixed in [true, false]:
			var b := _button(r2, "买，%s %.1f%%" % ["固定" if fixed else "浮动", sim.loan_rate(fixed) * 100.0], func():
				_confirm("买下整栋楼？", "首付 %s，其余贷款 15 年。以后不用交租，可以加盖和装电梯。" % _yuan(sim.cash_to_buy(h)), "买下", func():
					sim.buy_building(fixed)
					_did()))
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			b.disabled = not sim.can_buy() or cash < sim.cash_to_buy(h)
		var why := ""
		if sim.s.history.size() < 13:
			why = "要先经营满 13 周，银行才肯给买楼贷款。"
		elif cash < sim.cash_to_buy(h):
			why = "首付还差 %s。" % _yuan(sim.cash_to_buy(h) - cash)
		elif not sim.can_buy():
			why = "买楼后的偿债能力只有 %.2f，银行要求 1.35。" % sim.dscr_after_buying(h)
		if why != "":
			_label(w, why, 16, C.MUTED, false, true)
	w.add_child(HSeparator.new())
	_label(w, "经济信号", 20, C.AMBER, true)
	for x in sim.signals():
		var word := "很旺" if x.level > 0.5 else ("偏旺" if x.level > 0.15 else ("平稳" if x.level > -0.15 else ("偏冷" if x.level > -0.5 else "很冷")))
		var trend := "比两个月前好" if x.change > 0.2 else ("比两个月前差" if x.change < -0.2 else "变化不大")
		_pair(w, x.name, "%s，%s" % [word, trend], C.GREEN if x.level > 0.15 else (C.RED if x.level < -0.15 else C.TEXT))
	_pair(w, "银行基准利率", "%.1f%%" % (sim.base_rate(int(sim.s.day)) * 100.0))
	_label(w, "差旅预算大约提前两个月反映经济变化，但不一定准。经济变差时，客人变少，楼价也会跌。", 16, C.MUTED, false, true)


func show_over() -> void:
	delete_save()
	_clear()
	_hide_event()
	sfx.play("good" if sim.s.over == "retired" else "bad")
	var h := _row(screen)
	h.add_theme_constant_override("separation", 40)
	var a := _col(h, true)
	_gap(a)
	_label(a, {"retired": "转让离场", "bankrupt": "破产", "foreclosed": "银行收回"}[sim.s.over], 52, C.AMBER if sim.s.over == "retired" else C.RED, true)
	_label(a, sim.s.over_text, 22, C.TEXT, false, true)
	_pair(a, "经营了", "%d 周" % sim.s.history.size())
	_pair(a, "最终净资产", _yuan(sim.s.final_worth), C.AMBER, true)
	_pair(a, "城市种子", str(sim.s.seed))
	var cash: Array = []
	for rec in sim.s.history:
		cash.append(float(rec.cash))
	var line := LineView.new()
	line.custom_minimum_size.y = 150
	line.values = cash
	a.add_child(line)
	_label(a, "每周末的现金，红线是 0", 16, C.MUTED)
	_gap(a)
	_button(a, "回到标题", show_title, true)
	var p := PanelContainer.new()
	p.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(p)
	var pv := _col(p)
	_label(pv, "复盘：钱是怎么变少的" if sim.s.over != "retired" else "这一路", 26, C.TEXT, true)
	var worst: Array = sim.s.history.duplicate()
	worst.sort_custom(func(x, y): return x.profit < y.profit)
	_label(pv, "亏得最多的几周", 20, C.AMBER, true)
	for rec in worst.slice(0, 3):
		if rec.profit < 0:
			_pair(pv, "第 %d 周：入住 %d%%，均价 ¥%d" % [rec.week, int(rec.occ * 100), int(rec.adr)], _yuan(rec.profit), C.RED)
	_label(pv, "关键节点", 20, C.AMBER, true)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pv.add_child(scroll)
	var list := _col(scroll)
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	for n in sim.s.timeline.slice(-30):
		_label(list, "第 %d 周  %s" % [n.week, n.text], 18, C.TEXT, false, true)
