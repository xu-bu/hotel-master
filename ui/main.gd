extends Control
## 界面。只读 sim 的状态、调用 sim 的操作，不含经营规则。
const C = preload("res://ui/palette.gd")
const Sim = preload("res://sim/sim.gd")
const Sfx = preload("res://ui/sfx.gd")
const HotelView = preload("res://ui/hotel_view.gd")
const MapView = preload("res://ui/map_view.gd")
const ForecastView = preload("res://ui/forecast_view.gd")
const LineView = preload("res://ui/line_view.gd")
const UpdateCheck = preload("res://ui/update_check.gd")
const Photos = preload("res://ui/photos.gd")
const PhotoView = preload("res://ui/photo_view.gd")
const Gallery = preload("res://ui/gallery.gd")
const TABS := ["经营", "渠道", "设施", "口碑", "账本", "银行", "公司"]
const MAINT_NAME := ["不保养", "普通", "好保养"]

var save_path := "user://save.dat"
var settings_path := "user://settings.cfg"
var sim = Sim.new()
var sfx
var tab := 0
var mode := ""  # "hotel" 时时间才走
var day_seconds := 20.0  # 游戏里一天 = 现实 20 秒
const SPEEDS := [1, 5, 10]
var speed := 1  # 现在加速到几倍
var paused := false  # 玩家按了暂停
var skipping := -1  # 正在跳到哪家店装修完成，-1 是没在跳
var skip_known: Array = []  # 开始跳的时候已经有的危险，不为这些停
var live: Dictionary = {}
var view: Control
var side: VBoxContainer
var toasts: VBoxContainer
var bars: Array = []
var job_count := 0
var open_button: Button
var chips: HBoxContainer  # 几家店之间切换
var chip_key := ""
var left_scroll: ScrollContainer
var event_card: PanelContainer
var event_slot: VBoxContainer
var event_key := ""
var since_labels := 0.0
var since_draw := 0.0
var event_bar: ProgressBar
var event_buttons: Array = []
var event_time: Label
var loan_amount := 50000
var loan_months: int = Sim.TERM_MONTHS
var book_open := -1  # 账本里展开的是哪个月：-1 是最新的一个月，-2 是都收起
var picked := 0
var want_bare := false  # 选楼时看的是空楼，不是转让的店
var style_tier := 2  # 装修窗口里正在看的档次
var star_pick := 3  # 口碑页里正在看的星级
var expanding := false  # 正在选第二家、第三家店
var room_pick := {}  # 选房间装设备：{"gear": 哪种, "rooms": 选中的}
var crew := {}  # 签约前选的员工。空的表示还在选楼
var build := {}  # 签约前必填店名；空楼还要亲手选风格：sign, style, tier, bare
var screen: MarginContainer
var overlay: Control
var gallery: Gallery
var gallery_names := []
var gallery_title := ""
var gallery_info: Label
var gallery_back: Button
var gallery_next: Button
var bold: Font
var updater := UpdateCheck.new()
var photos := Photos.new()
var check_updates := not OS.has_feature("editor")  # 开发时不查


func _ready() -> void:
	get_tree().node_added.connect(_let_drag)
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
	add_child(photos)
	add_child(updater)
	updater.finished.connect(show_title)
	if check_updates:
		check_update()
	else:
		show_title()


## 列表里的按钮、卡片、图默认会吃掉触摸，手指按在上面就滑不动列表。让它们把触摸也传给列表；
## 开始滑动后按钮会自己取消按下，不会误点
func _let_drag(n: Node) -> void:
	if not n is Control or n.mouse_filter != MOUSE_FILTER_STOP or n is ScrollContainer or n is ScrollBar or n.get_window() != get_window():
		return
	var p := n.get_parent()
	while p is Control:
		if p is ScrollContainer:
			n.mouse_filter = MOUSE_FILTER_PASS
			return
		p = p.get_parent()


func check_update() -> void:
	updater.settings_path = settings_path
	updater.start()
	show_title()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if overlay != null:
			close_overlay()
		elif mode == "manage":
			show_hotel()
		elif mode == "city":
			_leave_city()
		elif mode == "hotel":
			_to_title()
	elif what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST] and mode in ["hotel", "manage", "city"]:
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
	for k in ["normal", "hover", "pressed", "focus"]:
		t.set_stylebox(k, "OptionButton", t.get_stylebox(k, "Button"))
	t.set_color("font_color", "OptionButton", C.TEXT)
	t.set_stylebox("panel", "PopupMenu", _box(C.RAISED, 10, 12, 2))
	t.set_stylebox("hover", "PopupMenu", _box(C.RAISED.lightened(0.12), 8, 4))
	t.set_color("font_color", "PopupMenu", C.TEXT)
	t.set_constant("v_separation", "PopupMenu", 30)  # 每一项够高，手指好点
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
		sfx.play_ui(sound if sound != "" else "click")
		action.call())
	b.gui_input.connect(_gray_tap.bind(b))
	if parent is HBoxContainer:  # 旁边的字有好几行时，按钮不跟着拉高
		b.size_flags_vertical = SIZE_SHRINK_CENTER
	parent.add_child(b)
	return b


## 点了马上有结果的按钮是绿色：招人、签约、付钱、确认。只是打开界面、切换选项、返回的不用这个
func _act_button(parent: Node, text: String, action: Callable, sound := "click") -> Button:
	var b := _button(parent, text, action, false, sound)
	b.add_theme_stylebox_override("normal", _box(C.ACT, 10, 12))
	b.add_theme_stylebox_override("hover", _box(C.ACT.lightened(0.1), 10, 12))
	b.add_theme_stylebox_override("pressed", _box(C.ACT.darkened(0.2), 10, 12))
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(k, Color.WHITE)
	b.add_theme_font_override("font", bold)
	b.set_meta("act", true)
	return b


## 灰的按钮点了没用，也响一声，让人知道点到了。滑动列表时不响
func _gray_tap(event: InputEvent, b: Button) -> void:
	if not b.disabled or not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		b.set_meta("down", event.global_position)
	elif event.global_position.distance_to(b.get_meta("down", Vector2.INF)) < 12.0:
		sfx.play_ui("no")


## 一个人一张卡片：左边是说明，按钮加到返回的这一行里
func _card_row(parent: Node) -> HBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(C.BG, 10, 12))
	parent.add_child(p)
	return _row(p)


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
	skipping = -1
	view = null
	toasts = null
	event_card = null
	event_slot = null
	open_button = null
	chips = null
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
	gallery = null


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
	_act_button(r, yes, func():
		close_overlay()
		action.call())


func _message(title: String, text: String) -> void:
	var v := _modal(560)
	_label(v, title, 28, C.TEXT, true)
	_label(v, text, 20, C.MUTED, false, true)
	_button(v, "知道了", close_overlay, true)


# ---------- 标题 ----------

func show_title() -> void:
	_clear()
	paused = false
	_hide_event()
	var h := _row(screen)
	h.add_theme_constant_override("separation", 40)
	var left := _col(h, true)
	_gap(left)
	_label(left, "Hotel Master", 64, C.AMBER, true)
	_label(left, "版本 %s" % ProjectSettings.get_setting("application/config/version"), 18, C.MUTED)  # 发布时由 GitHub Actions 写入
	_label(left, "租一栋小楼，在真实的规则下活下来。", 24, C.TEXT)
	_label(left, "时间只在酒店画面里走。打开别的界面，酒店就停下来等你。", 20, C.MUTED)
	var space := Control.new()
	space.custom_minimum_size.y = 24
	left.add_child(space)
	if updater.state in ["checking", "old"]:
		_update_gate(left)
		_title_art(h)
		return
	if load_game() and sim.s.over == "":
		var go := _button(left, "继续：第 %d 周，现金 %s" % [sim.week_no(), _yuan(sim.live_cash({}))], show_hotel, true)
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
		crew = {}
		build = {}
		expanding = false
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
	_title_art(h)


## 正在查更新，或者不是最新版：不给任何进入游戏的按钮
func _update_gate(left: Node) -> void:
	if updater.state == "checking":
		_label(left, "正在检查更新…", 24, C.AMBER, true)
		_label(left, "最多等 %d 秒。" % int(UpdateCheck.WAIT_SECONDS), 18, C.MUTED)
		_gap(left)
		return
	_label(left, "有新版本 %s，更新后才能继续玩" % updater.latest.name, 28, C.AMBER, true)
	_label(left, "现在是 %s。下载后直接覆盖安装，不要先卸载，存档会保留。" % ProjectSettings.get_setting("application/config/version"), 20, C.TEXT, false, true)
	var r := _row(left)
	_button(r, "下载新版本", func():
		if OS.shell_open(UpdateCheck.apk_url(updater.latest)) != OK:
			_message("打不开浏览器", "请手动打开 %s/releases" % UpdateCheck.REPO), true).custom_minimum_size = Vector2(260, 64)
	_button(r, "重新检查", check_update)
	_gap(left)


func _title_art(h: Node) -> void:
	var art := HotelView.new()
	art.photos = photos
	art.look = "chinese"
	art.title = "云栖小筑"
	art.demo = true
	art.size_flags_horizontal = SIZE_EXPAND_FILL
	art.size_flags_vertical = SIZE_EXPAND_FILL
	art.clip_contents = true
	h.add_child(art)


func _toggle_sound() -> void:
	sfx.enabled = not sfx.enabled
	sfx.play_ui("click")
	var cfg := ConfigFile.new()
	cfg.load(settings_path)  # 保留里面的其他设置
	cfg.set_value("audio", "sfx", sfx.enabled)
	cfg.save(settings_path)
	show_title()


# ---------- 选楼 ----------

func show_city() -> void:
	_clear()
	if expanding:
		mode = "city"
	var h := _row(screen)
	var city: String = Sim.city_id(Sim.LOTS[picked])
	var map := MapView.new()
	map.city = city
	map.size_flags_horizontal = SIZE_EXPAND_FILL
	map.size_flags_vertical = SIZE_EXPAND_FILL
	map.size_flags_stretch_ratio = 1.7
	map.clip_contents = true
	h.add_child(map)
	for lot in Sim.city_lots(city):
		var n: int = sim.mine().filter(func(o): return int(o.lot) == int(lot.id)).size() if expanding else 0
		var line: String = "你有 %d 家" % n if n > 0 else ("空楼 " if sim.takeover_blocker(lot.id) != "" else "") + "¥%s/月" % Sim.money(lot.rent)
		var b := _button(map, "%s\n%s" % [lot.area, line], func():
			_pick_lot(lot.id)
			show_city(), lot.id == picked)
		b.set_meta("current", lot.id == picked)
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
	var lot: Dictionary = Sim.site(picked, want_bare)
	if not build.is_empty() and (lot.get("bare", false) or crew.is_empty()):
		_build_panel(v, lot)
		return
	if not crew.is_empty():
		_crew_panel(v, lot)
		return
	var bare: bool = lot.get("bare", false)
	var panel := v
	v = _scroll_col(panel)  # 内容长，剩余现金和按钮固定在下面
	var need := Sim.min_cleaners(lot)
	if not expanding:  # 第一家店开在哪座城市，整局就在哪座城市
		var ids: Array = Sim.CITIES.keys()
		_choices(v, ids.map(func(k): return Sim.CITIES[k].name), ids.find(city), func(i: int):
			_pick_lot(Sim.city_lots(ids[i])[0].id)
			show_city())
	_label(v, "再租一栋楼，开第 %d 家店" % (sim.mine().size() + 1) if expanding else "在%s选一栋楼租下来，以后的分店也开在这里" % Sim.CITIES[city].name, 18, C.MUTED)
	_label(v, "%s · %s" % [lot.area, "空楼" if bare else lot.name], 28, C.TEXT, true)
	if Photos.has(Photos.look_of_lot(lot)):
		_photo_button(v, Photos.look_of_lot(lot), "%s · %s" % [lot.area, lot.name], lot.name)
	_label(v, lot.note, 18, C.AMBER, false, true)
	if sim.takeover_blocker(picked) == "":
		_choices(v, ["接手转让的店", "租一栋空楼"], int(want_bare), func(i: int):
			want_bare = i == 1
			show_city())
	elif not Sim.LOTS[picked].get("bare", false):
		_label(v, sim.takeover_blocker(picked) + "，还可以租空楼。", 17, C.MUTED, false, true)
	_label(v, ("开廉价档，%s会直接上门，不用请店长。装成更好的档次，他们就不来了，要靠自己吸引客人。" % lot.need if lot.has("need") else "空楼，必须自己起名并亲手选装修风格。设备全新，没有客人评价。") if bare else ("原老板已经停业一阵子，近 90 天没有评价。签约前必须起个新名字，招够人就能开。" if lot.get("closed", false) else "原老板不干了，整店转让。签约前必须起个新名字，旧评价会保留，招够人就能开。"), 18, C.GREEN, false, true)
	_location_part(v, lot, bare)
	_pair(v, "房间", "%d 间，%d 层，%s电梯" % [lot.rooms, lot.floors, "有" if lot.get("lift", false) else "没有"])
	_pair(v, "建筑风格", lot.look + ("，能改度假村" if lot.get("resort", false) else ""))
	if not bare:
		_pair(v, "现在的装修", Sim.TIERS[0].name if not lot.has("style") else "%s，%s" % [Sim.TIERS[Sim.STYLES[lot.style].tier].name, Sim.STYLES[lot.style].name])
		_pair(v, "房间状态", "%d / 100" % lot.cond)
		_pair(v, "旧评价", "停业过，近 90 天没有评价" if lot.get("closed", false) else "%d 条，平均 %.1f 分" % [sim.old_reviews(lot).size(), sim.old_review_avg(lot)])
		_scout_row(v, lot)
		_pair(v, "合理房价", "¥%d 左右" % int(Sim.fair_price_of(lot, lot.level, lot.cond)))
	_pair(v, "标准员工", "前台 %d 人，客房 %d 人%s" % [Sim.need_staff("desk", lot), Sim.need_staff("cleaners", lot), "，维修 %d 人" % Sim.need_staff("tech", lot) if Sim.need_staff("tech", lot) > 0 else ""])
	_label(v, "装自助入住机（¥%s）的话，前台 1 人就够。" % Sim.money(Sim.KIOSK_COST) if Sim.full_desk({"rooms": lot.rooms, "kiosk": true}) == 1 else "装自助入住机（¥%s）可以少雇 2 名前台。" % Sim.money(Sim.KIOSK_COST), 16, C.MUTED, false, true)
	v.add_child(HSeparator.new())
	_pair(v, "公司现金" if expanding else "启动资金", _yuan(sim.live_cash({}) if expanding else float(Sim.town(lot).cash)))
	_pair(v, "押金（2 个月）", _yuan(-sim.deposit(lot)))
	_pair(v, "第一个月租金", _yuan(-sim.first_rent(lot)) if sim.first_rent(lot) > 0 else ("装修免租 4 个月" if bare else "大楼免一个月"))
	if bare:
		_pair(v, "装修费", _yuan(-_least_fit_out(lot)) + " 起")
	else:
		_pair(v, "转让费", _yuan(-Sim.takeover_fee(lot)) if Sim.takeover_fee(lot) > 0 else "不要转让费")
	_pair(v, "开业费", _yuan(-sim.opening_cost(lot, {"style": "hostel"} if bare and lot.has("need") else {})))
	_label(v, OPENING_NOTE if bare else TAKEOVER_NOTE, 15, C.MUTED, false, true)
	var base := {} if bare else Sim.fit_crew(lot, false)
	if not bare:
		_pair(v, "招这些员工", _yuan(-Sim._people(base) * Sim.HIRE_COST))
	var after: int = sim.cash_after_signing(lot, base, {"style": "hostel"} if bare and lot.has("need") else {}) - (_least_fit_out(lot) if bare and not lot.has("need") else 0)
	_pair(panel, "签约后剩余现金", _yuan(after), C.AMBER if after >= 0 else C.RED, true)
	var r := _row(panel)
	_button(r, "返回", _leave_city)
	var why: String = sim.lot_blocker(lot)
	if why == "" and after < 0:
		why = "现金还差 %s" % _yuan(-after)
	var next := _button(r, ("下一步：起名和选风格" if bare else "下一步：起名") if why == "" else why, func():
		build = {"sign": "", "style": "", "bare": bare, "tier": -1}
		show_city(), why == "")
	next.disabled = why != ""
	next.size_flags_horizontal = SIZE_EXPAND_FILL


## 照片缩略图，点开看大图。look 是样子，title 是大图的标题，sign 是招牌上的店名
func _photo_button(parent: Node, look: String, title: String, sign: String, h := {}) -> void:
	var b := _button(parent, "看照片", func(): _show_photos(look, title, sign, h))
	_clear_button(b).custom_minimum_size.y = 250 if h.is_empty() else 200
	var pic := _photo(b, look, "exterior", sign)
	pic.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	pic.show_behind_parent = true  # 按钮的字压在照片上
	pic.keep = Photos.sign_area(look)


## 盖在照片上的透明按钮，右边写一行带描边的字
func _clear_button(b: Button) -> Button:
	b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_constant_override("outline_size", 8)
	b.add_theme_color_override("font_outline_color", C.PANEL)
	for k in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(k, _box(Color.TRANSPARENT, 0, 10))
	return b


func _photo(parent: Node, look: String, kind: String, sign: String) -> Control:
	var pic := PhotoView.new()
	pic.photos = photos
	pic.look = look
	pic.kind = kind
	pic.title = sign
	parent.add_child(pic)
	return pic


## 全屏看照片，左右滑着翻。h 是自己的店；还没签约时是空的
func _show_photos(look: String, title: String, sign: String, h: Dictionary) -> void:
	close_overlay()
	overlay = Control.new()
	overlay.set_anchors_preset(PRESET_FULL_RECT)
	overlay.mouse_filter = MOUSE_FILTER_STOP
	add_child(overlay)
	gallery_title = title
	var list := Photos.pages(look, h)
	gallery_names = list.map(func(x): return x[1])
	gallery = Gallery.new()
	gallery.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	overlay.add_child(gallery)
	gallery.fill(photos, look, list.map(func(x): return x[0]), sign)
	gallery.turned.connect(_gallery_show)

	var top := ColorRect.new()
	top.color = Color(0.03, 0.05, 0.09, 0.72)
	top.set_anchors_preset(PRESET_TOP_WIDE)
	top.offset_bottom = 88
	top.mouse_filter = MOUSE_FILTER_IGNORE
	overlay.add_child(top)
	var bar := _row(top)
	bar.set_anchors_preset(PRESET_TOP_WIDE)
	bar.offset_left = 16
	bar.offset_right = -16
	bar.offset_top = 16
	bar.offset_bottom = -16
	gallery_info = _label(bar, "", 24, C.TEXT, true)
	gallery_info.size_flags_horizontal = SIZE_EXPAND_FILL
	_button(bar, "关闭", close_overlay, true)

	var bottom := ColorRect.new()
	bottom.color = Color(0.03, 0.05, 0.09, 0.72)
	bottom.set_anchors_preset(PRESET_BOTTOM_WIDE)
	bottom.offset_top = -112
	bottom.mouse_filter = MOUSE_FILTER_IGNORE
	overlay.add_child(bottom)
	var foot := _col(bottom)
	foot.set_anchors_preset(PRESET_BOTTOM_WIDE)
	foot.offset_left = 16
	foot.offset_right = -16
	foot.offset_top = -96
	foot.offset_bottom = -12
	var r := _row(foot)
	gallery_back = _button(r, "‹ 上一张", func(): gallery.step(-1))
	var note := "正在装修，这是装好以后的样子。" if h.get("bare", false) else "用旧了。翻修后会换成新照片。" if (not h.is_empty() and look != "" and Photos.is_old(h)) else ("刚装修不久。房间状态低于 %d 后，照片会变旧。" % int(Photos.AGED) if not h.is_empty() and look != "" else "左右滑动翻看")
	var l := _label(r, note, 17, C.MUTED, false, true)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gallery_next = _button(r, "下一张 ›", func(): gallery.step(1))
	_gallery_show()


## 换了一张：改标题，到头的那个按钮变灰
func _gallery_show() -> void:
	gallery_info.text = "%s　%s（%d/%d）" % [gallery_title, gallery_names[gallery.index], gallery.index + 1, gallery.pages.size()]
	gallery_back.disabled = gallery.index == 0
	gallery_next.disabled = gallery.index == gallery.pages.size() - 1


func _least_fit_out(lot: Dictionary) -> int:
	return Sim.STYLES.keys().filter(func(k): return Sim.style_blocker({"lot": lot.id}, k) == "").map(func(k): return sim.fit_out_cost(lot, k)).min()


func _pick_lot(id: int) -> void:
	picked = id
	want_bare = sim.takeover_blocker(id) != ""
	crew = {}
	build = {}


## 能在这个区域选的档次，不能比现在的 now 低。度假村一直列出来，让人知道有
func _tiers_for(lot_id: int, now := 0) -> Array:
	return range(maxi(now, 1 if Sim.LOTS[lot_id].has("need") else 2), Sim.TIERS.size())


## 签约前可以花钱请人查热水设备
func _scout_row(v: Node, lot: Dictionary) -> void:
	if sim.scouted(lot):
		var wear := int(round(sim.old_wear(lot)))
		_pair(v, "热水设备老化", "%d / 100%s" % [wear, "，随时会坏" if wear > 60 else ""], C.RED if wear > 60 else (C.AMBER if wear > 45 else C.GREEN))
		return
	var b := _act_button(v, "热水设备不知道好坏，请人查（¥%d）" % Sim.INSPECT_COST, func():
		sim.scout(lot)
		show_city())
	b.add_theme_font_size_override("font_size", 17)
	b.disabled = expanding and sim.live_cash({}) < Sim.INSPECT_COST


## 所有店签约前都必须起名；空楼还要亲手选档次和风格，不能靠默认值跳过。
func _build_panel(v: Node, lot: Dictionary) -> void:
	var bare: bool = lot.get("bare", false)
	_label(v, "%s · %s，%d 间房" % [lot.area, "空楼" if bare else "接手转让", lot.rooms], 18, C.MUTED)
	_label(v, "先给酒店起个名字" if not bare else "起名，再选装修风格", 28, C.TEXT, true)
	var box := _name_box(v, build.sign)
	var tiers := _tiers_for(picked)
	var tier := int(build.get("tier", -1))
	if bare:
		_label(v, "装修档次（必选）", 18)
		_choices(v, tiers.map(func(i): return Sim.TIERS[i].name), tiers.find(tier), func(i: int):
			build.tier = tiers[i]
			build.style = ""
			show_city())
		var keys: Array = [] if tier < 0 else Sim.STYLES.keys().filter(func(k): return int(Sim.STYLES[k].tier) == tier)
		if not keys.is_empty():
			_label(v, "具体风格（必须亲手选择，同一档价钱和效果都一样）", 18)
			_choices(v, keys.map(func(k): return Sim.STYLES[k].name), keys.find(build.style), func(i: int):
				build.style = keys[i]
				show_city())
	var body := _scroll_col(v)
	var as_hotel := {"rooms": lot.rooms, "lot": lot.id}
	var left: int = sim.cash_after_signing(lot, {}, build)
	if not bare:
		_pair(body, "原店名", lot.name)
		_label(body, "新名字会写到招牌上。旧评价仍然保留，下一步再选开业员工。", 18, C.AMBER, false, true)
	elif build.style == "":
		if tier < 0:
			_label(body, "请先选择装修档次，再点选一种具体风格。未选择前不能签约。", 19, C.RED, false, true)
		else:
			_label(body, "档次已选，请再亲手点选一种具体风格。未选择前不能签约。", 19, C.RED, false, true)
	else:
		tier = int(Sim.STYLES[build.style].tier)
		if Photos.has(build.style):
			_photo_button(body, build.style, Sim.STYLES[build.style].name, build.sign)
		_label(body, "%s。%s。" % [Sim.STYLES[build.style].note, Sim.TIERS[tier].has], 18, C.AMBER, false, true)
		if Sim.TIERS[tier].supply < 0:
			_label(body, "用品和洗涤每间夜少花 ¥%d。牙刷拖鞋让客人自带，开业后可以在“经营”里改成送。" % -Sim.TIERS[tier].supply, 18, C.GREEN, false, true)
		_pair(body, "客房装修（每间 ¥%s）" % Sim.money(Sim.rooms_cost(as_hotel, build.style) / float(lot.rooms)), _yuan(-Sim.rooms_cost(as_hotel, build.style)))
		_pair(body, "大堂和公共区域（%d 平方米）" % int(Sim.lobby_area(as_hotel, build.style)), _yuan(-Sim.lobby_cost(as_hotel, build.style)))
		_pair(body, "押金和开业费", _yuan(-sim.deposit(lot) - sim.opening_cost(lot, build)))
		_label(body, "开业费是" + OPENING_NOTE, 15, C.MUTED, false, true)
		_pair(body, "工期", "%d 周，前 4 个月免租" % int(ceil(Sim.TIERS[tier].days / 7.0)))
		_pair(body, "装好后合理房价", "¥%d 左右" % int(Sim.fair_price_of(lot, lot.level, Sim.TIERS[tier].cond) * Sim.tier_price(lot, tier)))
		_label(body, "装修期间就能先招人。他们开业当天到岗，那天才开始发工资。", 17, C.MUTED, false, true)
	if bare and build.style != "":
		_pair(v, "签约后剩余现金", _yuan(left), C.AMBER if left >= 0 else C.RED, true)
	var r := _row(v)
	_button(r, "返回", func():
		build = {}
		crew = {}
		show_city())
	var press := func():
		if not bare:
			crew = Sim.fit_crew(lot, false)
			show_city()
			return
		if expanding:
			sim.expand(picked, {}, build)
		else:
			sim.choose_lot(picked, {}, build)
		expanding = false
		build = {}
		save_game()
		show_hotel()
	var sign := _act_button(r, "", press, "good") if bare else _button(r, "", press, true)
	sign.size_flags_horizontal = SIZE_EXPAND_FILL
	var check := func():
		var why := ""
		if build.sign == "":
			why = _name_blocker("")
		elif bare and int(build.get("tier", -1)) < 0:
			why = "先选装修档次"
		elif bare and build.style == "":
			why = "先亲手选装修风格"
		elif bare:
			why = Sim.style_blocker(as_hotel, build.style)
		if why == "" and bare and left < 0:
			why = "现金还差 %s" % _yuan(-left)
		if why == "":
			why = _name_blocker(build.sign)
		sign.text = ("签约，开始装修" if bare else "下一步：选员工") if why == "" else why
		sign.disabled = why != ""
	box.text_changed.connect(func(text: String):
		build.sign = text.strip_edges()
		check.call())
	check.call()


func _leave_city() -> void:
	crew = {}
	build = {}
	if expanding:
		expanding = false
		show_manage(TABS.find("公司"))
	else:
		show_title()


## 开新店：地图上先选中现在这家店的区域
func _start_expand() -> void:
	expanding = true
	_pick_lot(sim.player().lot)
	show_city()


const OPENING_NOTE := "消防检测、旅客登记设备、第一批床单毛巾和大扫除，只付一次。"
const TAKEOVER_NOTE := "消防检测、补一套床单毛巾和大扫除，只付一次。登记设备用原来的。"
const OVERTIME_WARN := "只有 %d 名前台，要强制加班才能 24 小时有人。员工心情会大幅下降，容易辞职、怠慢客人。"


## 前台三班的说明
func _desk_hint(h: Dictionary) -> String:
	var need := Sim.need_staff("desk", h)
	var more := "，%d 间房该有 %d 人" % [h.rooms, need] if need > Sim.full_desk(h) else ""
	if h.kiosk:
		return "有自助机，至少 %d 人" % Sim.min_desk(h) + more
	return "三班要 %d 人，最少 %d 人加班也能开" % [Sim.full_desk(h), Sim.min_desk(h)] + more


func _cleaner_hint(h: Dictionary) -> String:
	return "至少 %d 人，%d 间房该有 %d 人" % [Sim.min_cleaners(h), h.rooms, Sim.need_staff("cleaners", h)]


func _tech_hint(h: Dictionary) -> String:
	var need := Sim.need_staff("tech", h)
	return "兼职，%d 间房该有 %d 人" % [h.rooms, need] if need > 0 else "兼职，“好保养”才需要 1 人"


## 地段水平和大概收益：同样的装修，在不同地段能卖的价和来的客人不同
func _location_part(v: Node, lot: Dictionary, bare: bool) -> void:
	var rank := Sim.lot_rank(lot)
	_pair(v, "地段", rank, C.GREEN if rank in ["一流", "好"] else (C.TEXT if rank == "普通" else C.AMBER), true)
	_pair(v, "客源", "商务客%s，家庭客%s" % [_many(lot.business), _many(lot.family)])
	_pair(v, "房价上限（简装）", "¥%d" % int(lot.cap))
	var now := "hostel" if lot.has("need") else ("clean" if bare else "")
	_outlook_row(v, "开廉价店" if now == "hostel" else ("装成简装" if bare else "接手后"), sim.outlook(lot, now))
	if now != "clean":
		_outlook_row(v, "装成简装后", sim.outlook(Sim.site(lot.id, true), "clean"))
	_label(v, "每月利润的粗略估算，已扣房租和人工，按自助机加够用的人手算，不含装修和翻修。", 15, C.MUTED, false, true)


func _many(pull: float) -> String:
	return "多" if pull >= 0.3 else ("一般" if pull >= -0.1 else "少")


func _outlook_row(v: Node, title: String, o: Dictionary) -> void:
	_pair(v, title, "每月约 %s 到 %s" % [_yuan(snappedf(o.low, 1000.0)), _yuan(snappedf(o.high, 1000.0))], C.GREEN if o.profit > 0.0 else C.RED)


## 签约前选员工，默认前台三班都有人
func _crew_panel(panel: Node, lot: Dictionary) -> void:
	var v := _scroll_col(panel)  # 内容长，剩余现金和按钮固定在下面
	_label(v, "%s · %s，%d 间房" % [lot.area, lot.name, lot.rooms], 18, C.MUTED)
	if build.get("sign", "") != "":
		_label(v, "新店名：%s" % build.sign, 20, C.GREEN, true)
	_label(v, "带几个人开业？", 28, C.TEXT, true)
	var left: int = sim.cash_after_signing(lot, crew)
	var least := {"desk": Sim.min_desk({"rooms": lot.rooms, "kiosk": crew.kiosk}), "cleaners": Sim.min_cleaners(lot), "tech": 0}
	var full_desk := Sim.full_desk({"rooms": lot.rooms, "kiosk": crew.kiosk})
	var kb := _button(v, "%s自助入住机（¥%s）" % ["✓ " if crew.kiosk else "加一台", Sim.money(Sim.KIOSK_COST)], func():
		crew.kiosk = not crew.kiosk
		crew.desk = Sim.fit_crew(lot, crew.kiosk).desk
		show_city(), crew.kiosk)
	kb.add_theme_font_size_override("font_size", 18)
	var job := {"desk": _desk_hint({"rooms": lot.rooms, "kiosk": crew.kiosk}), "cleaners": _cleaner_hint(lot), "tech": _tech_hint(lot)}
	for role in ["desk", "cleaners", "tech"]:
		var n := int(crew[role])
		var full := n >= int(Sim.STAFF_MAX[role])
		_step_row(v, Sim.ROLE_NAME[role], "%s。每人每月 ¥%s" % ["最多 %d 人" % n if full else job[role], Sim.money(Sim.town(lot).wage[role])], "%d 人" % n, n > 0, not full and left >= Sim.HIRE_COST,
			func():
				crew[role] = n - 1
				show_city(),
			func():
				crew[role] = n + 1
				show_city())
	if expanding:
		_crew_manager(v, left)
	v.add_child(HSeparator.new())
	var wages: int = Sim.wages_month(lot, crew.desk, crew.cleaners, crew.tech) + int(crew.get("mgr", {}).get("wage", 0))
	_pair(v, "每月工资（含社保）", _yuan(wages))
	_pair(v, "每月租金", _yuan(lot.rent))
	_pair(v, "招聘费（每人 ¥%s）" % Sim.money(Sim.HIRE_COST), _yuan(-Sim.HIRE_COST * Sim._people(crew)))
	_label(v, "每人：%s。" % Sim.HIRE_USE, 15, C.MUTED, false, true)
	if crew.kiosk:
		_pair(v, "自助入住机", _yuan(-Sim.KIOSK_COST))
	_pair(panel, "签约后剩余现金", _yuan(left), C.AMBER if left >= 0 else C.RED, true)
	if not expanding:
		_label(v, "一个客人都没有的话，大约能撑 %.1f 个月。" % (left / float(wages + int(lot.rent))), 17, C.MUTED, false, true)
	if int(crew.desk) < least.desk or int(crew.cleaners) < least.cleaners:
		_label(v, "低于最少配置，签约后还不能开业。", 17, C.RED, false, true)
	elif int(crew.desk) < full_desk:
		_label(v, OVERTIME_WARN % int(crew.desk), 17, C.RED, false, true)
	for x in Sim.short_text({"rooms": lot.rooms, "kiosk": crew.kiosk, "player": true, "policy": crew, "tech": crew.tech}):
		_label(v, x, 17, C.RED, false, true)
	var r := _row(panel)
	_button(r, "返回", func():
		crew = {}
		show_city())
	var sign := _act_button(r, "签下租约", func():
		if expanding:
			sim.expand(picked, crew, build)
		else:
			sim.choose_lot(picked, crew, build)
		expanding = false
		crew = {}
		build = {}
		save_game()
		show_hotel(), "good")
	sign.size_flags_horizontal = SIZE_EXPAND_FILL
	sign.disabled = left < 0


## 开分店时一起选店长，三选一，也可以先不请
func _crew_manager(v: Node, left: int) -> void:
	_label(v, "店长（可以先不请）", 20)
	var people := sim.total_staff(crew)
	var need := Sim.managers_needed(people)
	var have := sim.managers_hired(not crew.get("mgr", {}).is_empty())
	var mess: String = sim.chaos_text(crew, not crew.get("mgr", {}).is_empty())
	if mess != "":
		_label(v, "签约后会" + mess, 17, C.RED, false, true)
	elif need > have:
		_label(v, "全公司 %d 名员工，按规模该有 %d 位店长，现有 %d 位。超出不多，暂时没影响。" % [people, need, have], 16, C.AMBER, false, true)
	else:
		_label(v, "全公司 %d 名员工，%s，可以先不请。" % [people, "这个规模不用店长" if need == 0 else "现有 %d 位店长，够用" % have], 16, C.MUTED, false, true)
	var now: Dictionary = crew.get("mgr", {})
	for who in sim.candidates():
		var on: bool = now.get("name", "") == who.name
		_mgr_row(v, who, "✓ 已选" if on else "选", func():
			crew.mgr = {} if on else who
			show_city(), not on and now.is_empty() and left < Sim.HIRE_COST, on)


## 一位来应聘的店长：工资、水平、性格
func _mgr_row(parent: Node, who: Dictionary, text: String, action: Callable, off: bool, on := false, act := false) -> void:
	var r := _card_row(parent)
	var c := _col(r)
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	c.add_theme_constant_override("separation", 0)
	_label(c, "%s，每月 %s" % [who.name, _yuan(who.wage)], 19)
	_label(c, "定价 %s  管人 %s" % [_stars(who.price), _stars(who.care)], 16, C.MUTED)
	for x in Sim.mgr_lines(who):
		_label(c, x, 16, C.MUTED, false, true)
	(_act_button(r, text, action, "hire") if act else _button(r, text, action, on)).disabled = off


func _stars(v: float) -> String:
	var n := clampi(int(round(v * 5.0)), 1, 5)
	return "★".repeat(n) + "☆".repeat(5 - n)


# ---------- 几家店之间切换 ----------

func _chip_row(parent: Node) -> void:
	var scroll := ScrollContainer.new()  # 店多了可以左右滑
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	parent.add_child(scroll)
	chips = _row(scroll)
	chips.size_flags_horizontal = SIZE_EXPAND_FILL
	chips.add_theme_constant_override("separation", 8)
	_fill_chips()


func _fill_chips() -> void:
	chip_key = _chip_state()
	for c in chips.get_children():
		chips.remove_child(c)
		c.queue_free()
	var list: Array = sim.mine()
	chips.visible = list.size() > 1
	chips.get_parent().visible = chips.visible
	if not chips.visible:
		return
	for h in list:
		var on: bool = int(h.id) == int(sim.s.sel)
		var b := _button(chips, ("! " if _needs_you(h) else "") + sim.place(h), func():
			sim.s.sel = int(h.id)
			save_game()
			_redraw(), on)
		b.set_meta("current", on)
		b.add_theme_font_size_override("font_size", 17)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 150
		if _needs_you(h) and not on:
			b.add_theme_color_override("font_color", C.RED)


## 停业、要搬走、业主快没钱：标签上加感叹号
func _needs_you(h: Dictionary) -> bool:
	return not h.open or int(h.leave) >= 0 or (h.managed and int(h.cash) < 20000)


func _chip_state() -> String:
	var out := str(sim.s.sel)
	for h in sim.mine():
		out += "|%d%s" % [h.id, "!" if _needs_you(h) else ""]
	return out


func _redraw() -> void:
	if mode == "manage":
		show_manage(tab)
	else:
		show_hotel()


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
	live.staff = _kpi(top, "员工", "")
	var team := _button(live.staff.box, "", _show_team)  # 整格都能点，打开员工名单
	team.set_meta("team", true)
	for k in ["normal", "hover", "pressed"]:
		team.add_theme_stylebox_override(k, _box(Color.TRANSPARENT))
	var fast := OptionButton.new()  # 下拉框，点开选几倍速
	fast.custom_minimum_size = Vector2(130, 56)
	fast.size_flags_vertical = SIZE_FILL
	fast.focus_mode = FOCUS_NONE
	for n in SPEEDS:
		fast.add_item("速度 %dx" % n)
	fast.select(SPEEDS.find(speed))
	fast.pressed.connect(func(): sfx.play_ui("click"))
	fast.get_popup().index_pressed.connect(func(_i): sfx.play_ui("click"))  # 选回原来那项也响
	fast.item_selected.connect(func(i: int):
		speed = SPEEDS[i]
		view.speed = speed
		_refresh_event())
	var stop := _button(top, "继续" if paused else "暂停", func():
		paused = not paused
		show_hotel(), paused)
	stop.custom_minimum_size.x = 84
	stop.size_flags_vertical = SIZE_FILL
	top.add_child(fast)
	_chip_row(root)

	var mid := _row(root)
	mid.size_flags_vertical = SIZE_EXPAND_FILL
	var stage := Control.new()
	stage.size_flags_horizontal = SIZE_EXPAND_FILL
	stage.size_flags_vertical = SIZE_EXPAND_FILL
	stage.size_flags_stretch_ratio = 2.0
	stage.clip_contents = true
	mid.add_child(stage)
	view = HotelView.new()
	view.set_anchors_preset(PRESET_FULL_RECT)
	view.photos = photos
	view.sim = sim
	view.speed = speed
	stage.add_child(view)
	var h: Dictionary = sim.player()
	var open_photos := func():
		_show_photos(str(h.reno_kind) if h.bare else Photos.look_of(h), "%s · %s" % [Sim.LOTS[h.lot].area, h.sign], h.sign, h)
	var all := _clear_button(_button(stage, "", open_photos))
	all.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	all.set_meta("photos", true)
	var tip := _label(all, "看照片 ›", 17)
	tip.add_theme_constant_override("outline_size", 8)
	tip.add_theme_color_override("font_outline_color", C.PANEL)
	tip.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT, PRESET_MODE_MINSIZE, 12)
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
	_button(foot, "重开", _restart)
	for i in TABS.size():
		_button(foot, TABS[i], func(): show_manage(i)).size_flags_horizontal = SIZE_EXPAND_FILL
	open_button = _act_button(foot, "开业", _open, "open")
	open_button.custom_minimum_size.x = 150
	_update_live()
	_refresh_event()


## 加速、跳到装修完成时碰到要决定的事，先停下来等；正常速度时照样往前走
func _waiting() -> bool:
	return (speed > 1 or skipping >= 0) and sim.event_visible()


func _to_title() -> void:
	save_game()
	show_title()


func _restart() -> void:
	_confirm("重开一局？", "只有一个存档。重开会清空现在的进度，不能反悔。", "重开一局", func():
		delete_save()
		picked = 0
		sim = Sim.new()
		sim.new_game(randi_range(1, 999999))
		show_city())


func _scroll_col(parent: Node) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.scroll_deadzone = 12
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
	return {"title": a, "value": b, "note": n, "box": p}


## 右侧：进行中的事、提醒、月报。每天早上和有操作时重画，进度条每帧更新。
func _job_left(left: float) -> String:
	if left < 0.0:
		return "等待中"
	return "还剩 %d 天" % int(ceil(left - 0.01)) if left > 1.0 else "还剩 %d 小时" % int(ceil(left * 24.0))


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
			var left: float = float(j.left)
			var bar := _bar(r, 100.0 * (1.0 - left / maxf(0.01, float(j.span))) if left >= 0.0 else 0.0, C.AMBER)
			bar.size_flags_horizontal = SIZE_EXPAND_FILL
			bar.size_flags_vertical = SIZE_SHRINK_CENTER
			var l := _label(r, _job_left(left), 16, C.MUTED)
			l.custom_minimum_size.x = 96
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			bars.append([bar, l])
	if int(sim.player().reno) > 0:
		var skip := func():
			skipping = -1 if skipping >= 0 else int(sim.s.sel)
			if paused and skipping >= 0:  # 要快进就不再暂停
				var go := skipping
				paused = false
				show_hotel()
				skipping = go
			skip_known = sim.dangers()
			_fill_side()
		if skipping >= 0:
			_button(side, "停止快进", skip)
		else:
			_act_button(side, "跳到装修完成", skip)
	if not sim.player().open:
		_open_part(side)
	var notes: Array = sim.warnings()
	if not notes.is_empty():
		_label(side, "注意", 20, C.RED, true)
		for x in notes.slice(0, 3):
			_label(side, x, 17, Color("ffd2c8"), false, true)
	var h: Dictionary = sim.player()
	var many: bool = sim.mine().size() > 1
	var tag: String = sim.place(h) if many else ""
	var now: Dictionary = sim.month_now(h)
	var profit: float = sim.week_profit(now)
	_label(side, tag + "这个月到今天", 20, C.AMBER, true)
	_pair(side, "收入", _yuan(now.revenue))
	_pair(side, "利润", _yuan(profit), C.GREEN if profit >= 0 else C.RED, true)
	if h.books.is_empty():
		_label(side, "月底出第一份月报。", 16, C.MUTED, false, true)
	else:
		var book: Dictionary = h.books[-1]
		var rec: Dictionary = book.rec
		_label(side, "%s月报（%d 月）" % [tag, book.month], 20, C.AMBER, true)
		_pair(side, "收入", _yuan(rec.revenue))
		_pair(side, "利润", _yuan(rec.profit), C.GREEN if rec.profit >= 0 else C.RED, true)
		_pair(side, "入住率", "%d%%" % int(round(rec.occ * 100)))
		_pair(side, "平均房价", "¥%d" % int(rec.adr))
		for x in book.reasons:
			_label(side, "· " + x, 17, C.TEXT, false, true)
		if many and not sim.s.co.books.is_empty():
			var all: float = sim.s.co.books[-1].rec.profit
			_pair(side, "公司合计利润", _yuan(all), C.GREEN if all >= 0 else C.RED, true)
	if not sim.s.co.books.is_empty():
		_button(side, "看以前每个月的利润", func():
			book_open = -1
			show_manage(TABS.find("账本")))


## 新招的人什么时候到岗
func _arrive(h: Dictionary) -> String:
	return "%d 天到岗" % Sim.HIRE_DAYS if Sim.began(h) else "开业当天到岗"


## 还没营业时，把开业要求一次列全，做到的打勾
func _open_part(v: Node) -> void:
	var h: Dictionary = sim.player()
	_label(v, "开业要求", 20, C.AMBER, true)
	for c in sim.open_checks(h):
		_pair(v, ("✓ " if c.ok else "✗ ") + c.text, c.now, C.GREEN if c.ok else C.RED)
	if sim.open_checks(h).any(func(c): return not c.ok and "至少" in c.text):
		_label(v, "在“经营”里招人，%s，到岗就开始发工资。" % _arrive(h) + ("" if h.kiosk else "装了自助入住机，前台可以少 1 人。"), 16, C.MUTED, false, true)


func _update_live() -> void:
	var h: Dictionary = sim.player()
	var c := float(sim.s.clock)
	var day := maxi(0, int(sim.s.day) - 1)
	var minutes := int(c * 24.0 * 60.0)
	live.date.title.text = "%s%s · %s" % [sim.place(h), "★".repeat(int(h.star)) + (" 网红" if h.viral else ""), "营业中" if h.open else "未营业"]
	live.date.title.add_theme_color_override("font_color", C.GREEN if h.open else C.RED)
	live.date.value.text = "%02d:%02d" % [mini(23, minutes / 60), minutes / 10 % 6 * 10]
	live.date.note.text = "%d 月，第 %d 周 %s" % [Sim.month_of(day), day / 7 + 1, Sim.WEEKDAY[day % 7]]
	var cash: float = sim.live_cash()
	live.cash.title.text = "业主的钱" if h.managed else "现金"
	live.cash.value.text = _yuan(cash)
	live.cash.value.add_theme_color_override("font_color", C.RED if cash < 15000 else C.TEXT)
	var today := 0.0
	for list in sim.flows(h):
		for f in list:
			if float(f.t) <= c:
				today += float(f.cash)
	live.cash.note.text = "今天 %s%s" % ["+" if today >= 0.5 else "", _yuan(today)]
	var on := 0
	for b in h.board:
		if sim.room_state(b) == "on":
			on += 1
	live.guests.value.text = "%d / %d" % [on, int(h.rooms)]
	live.guests.note.text = "停售 %d 间" % (int(h.rooms) - Sim.sellable(h)) if Sim.sellable(h) < int(h.rooms) and not h.bare else ""
	live.rating.value.text = "暂无" if h.reviews.is_empty() else "%.1f" % sim.rating(h)
	live.rating.note.text = "还没有评价" if h.reviews.is_empty() else "近 90 天"
	var people: int = sim.people_of(h).size()
	var waiting: int = 0 if Sim.began(h) else Sim.ROLE_NAME.keys().reduce(func(n, k): return n + sim.hiring(k, h), 0)
	live.staff.title.text = "员工 ›"
	live.staff.value.text = "%d 人" % people
	live.staff.note.text = "平均心情 %d" % int(h.mood) if people > 0 else "%d 人等开业" % waiting if waiting > 0 else "还没招人"
	live.staff.note.add_theme_color_override("font_color", _mood_color(h.mood) if people > 0 else C.MUTED)
	var jobs: Array = sim.progress_list()
	if jobs.size() != job_count:
		_fill_side()
	for i in mini(bars.size(), jobs.size()):
		var j: Dictionary = jobs[i]
		var left: float = float(j.left)
		bars[i][1].text = _job_left(left)
		if left >= 0.0:
			bars[i][0].value = 100.0 * (1.0 - left / maxf(0.01, j.span))
	open_button.visible = not h.open
	open_button.disabled = sim.open_blocker(h) != ""
	if _chip_state() != chip_key:
		_fill_chips()
		_fill_side()


func _process(delta: float) -> void:
	if mode != "hotel" or view == null or overlay != null:
		return
	if _waiting():
		_refresh_event()
		return
	if skipping >= 0:
		_skip_days()
		return
	if paused:
		return
	var before := float(sim.s.clock)
	sim.s.clock = minf(1.0, before + delta * speed / day_seconds)
	var now := float(sim.s.clock)
	for h in [{}] + sim.mine():  # 空的是公司自己的账
		var here: bool = h.is_empty() or int(h.id) == int(sim.s.sel)
		for f in sim.s.co.flow if h.is_empty() else h.flow:
			if float(f.t) <= before or float(f.t) > now:
				continue
			if int(f.room) >= 0:
				if here and speed == 1:  # 加速时钱进得太密，不响
					sfx.play("coin")
			elif f.text != "" and absf(f.cash) >= (1.0 if here else 5000.0):  # 别的店只提大笔的
				_toast("%s%s %s" % ["" if here else sim.place(h) + "：", f.text, _yuan(f.cash)], C.GREEN if f.cash > 0 else C.TEXT)
	sim.finish_all_jobs()
	_show_news()
	var missed: String = sim.expire_event()
	if missed != "":
		_toast("“%s”没有处理，已经自动处理" % missed, C.RED)
		sfx.play("bad")
	_refresh_event()
	if now >= 1.0 and _next_day():
		return
	# 数字每秒刷新 10 次、画面 30 次就够看，平板省电
	since_labels += delta
	since_draw += delta
	if since_labels >= 0.1:
		since_labels = 0.0
		_update_live()
	if since_draw >= 0.03:
		since_draw = 0.0
		view.queue_redraw()


## 一天播完，开始下一天。破产了返回 true
func _next_day() -> bool:
	var books: int = sim.s.co.books.size()
	var res: String = sim.end_day()
	if res == "over":
		show_over()
		return true
	if sim.s.co.books.size() > books and skipping < 0:
		var book: Dictionary = sim.s.co.books[-1]
		_toast("%d 月%s %s，月报出来了" % [book.month, "赚了" if book.rec.profit >= 0 else "亏了", _yuan(absf(book.rec.profit))], C.GREEN if book.rec.profit >= 0 else C.RED)
		sfx.play("good" if book.rec.profit >= 0 else "bad")
	sim.begin_day()
	save_game()
	_fill_side()
	return false


## 跳到装修完成：每帧过两天，不播放，账照常算。碰到要决定的事停在那一刻，选完接着跳；出现新的危险就停下
func _skip_days() -> void:
	for i in 2:
		var e: Dictionary = sim.s.event
		var at: float = 1.0 if e.is_empty() else int(e.day) + float(e.t) - int(sim.s.day) + 1.0  # 事情在今天几点发生
		if at < 1.0:
			sim.s.clock = maxf(float(sim.s.clock), at)
			sim.finish_all_jobs()
			_refresh_event()
			break
		sim.s.clock = 1.0
		sim.finish_all_jobs()
		if _next_day():
			return
		if int(sim.hotel(skipping).get("reno", 0)) <= 0:
			skipping = -1
			_show_news()
			_fill_side()
			break
		var fresh: Array = sim.dangers().filter(func(x): return not x in skip_known)
		if not fresh.is_empty():
			skipping = -1
			_show_news()
			for x in fresh:
				_toast("先停下来：" + x, C.RED)
			sfx.play("bad")
			_fill_side()
			break
	_update_live()
	view.queue_redraw()


func _show_news() -> void:
	if sim.s.news.is_empty():
		return
	for n in sim.s.news:
		_toast(n, C.AMBER)
	sim.s.news = []
	sfx.play("good")
	_fill_side()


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
	var key := "%s%s,%s" % [e.kind, e.day, e.get("hotel", -1)]
	if key != event_key or event_card == null:
		if event_card != null:
			event_card.queue_free()
		if key != event_key:
			sfx.play("event")
		event_key = key
		event_buttons = []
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
			var b := _act_button(v, e.options[i], func():
				sim.answer(i)
				event_key = ""
				save_game()
				if mode == "hotel":
					_fill_side()
				else:
					show_manage(tab)
				_refresh_event())
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.set_meta("need", int(e.need[i]) if e.has("need") else 0)
			event_buttons.append(b)
	var purse: float = sim.live_cash(sim.hotel(int(e.get("hotel", -1))))
	for b in event_buttons:
		b.disabled = int(b.get_meta("need")) > maxf(0.0, purse)
	var left: float = sim.event_left()
	event_bar.value = 100.0 * left / Sim.EVENT_DAYS
	event_time.text = "已暂停，慢慢想" if mode != "hotel" or paused or _waiting() else "%d 小时内决定，否则按“%s”处理" % [int(ceil(left * 24.0)), e.options[Sim.default_choice(e)].get_slice("（", 0).get_slice("，", 0)]


func _open() -> void:
	var h: Dictionary = sim.player()
	var desk: int = sim.staff("desk") + (0 if Sim.began(h) else sim.hiring("desk"))  # 开业前招的人今天到岗
	if desk < Sim.full_desk(h) and sim.open_blocker(h) == "":
		_confirm("强制加班开业？", OVERTIME_WARN % desk, "开业", _open_now)
	else:
		_open_now()


func _open_now() -> void:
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
		var b := _button(head, TABS[i], func(): show_manage(i), i == tab)
		b.set_meta("current", i == tab)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
	var back := _button(head, "回到酒店", show_hotel, false, "open")
	back.custom_minimum_size.x = 170
	var info := _row(root)
	_label(info, "酒店已暂停，慢慢想", 18, C.GREEN)
	_gap(info)
	if sim.player().managed:
		_label(info, "业主的钱 %s" % _yuan(sim.live_cash()), 20, C.AMBER)
	_label(info, "现金 %s" % _yuan(sim.live_cash({})), 22, C.TEXT, true)
	_button(info, "重开", _restart)
	if not TABS[tab] in ["账本", "公司"]:  # 这两页看的是全公司
		_chip_row(root)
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
	[_tab_rules, _tab_channels, _tab_facility, _tab_reviews, _tab_ledger, _tab_bank, _tab_company][tab].call(cols[0], cols[1])
	if keep > 0:
		(func():
			if is_instance_valid(left_scroll):
				left_scroll.scroll_vertical = keep).call_deferred()
	_refresh_event()


## 做完一个操作：存档，重画当前管理界面
func _did() -> void:
	save_game()
	_redraw()


func _step_row(parent: Node, title: String, hint: String, value: String, minus_on: bool, plus_on: bool, on_minus: Callable, on_plus: Callable, value_color := C.TEXT, plus_sound := "click") -> void:
	var r := _row(parent)
	var v := _col(r)
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.size_flags_vertical = SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", 0)
	_label(v, title, 20)
	_label(v, hint, 15, C.MUTED, false, true)
	_button(r, "−", on_minus).disabled = not minus_on
	var l := _label(r, value, 22, value_color, true)
	l.custom_minimum_size.x = 92
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_vertical = SIZE_SHRINK_CENTER
	_button(r, "+", on_plus, false, plus_sound).disabled = not plus_on


func _stepper(parent: Node, key: String, title: String, hint: String, value: String, step: int, lo: int, hi: int, on := true) -> void:
	var now := int(sim.player().policy[key])
	var change := func(delta: int):
		var p: Dictionary = sim.player().policy.duplicate()
		p[key] = clampi(now + delta, lo, hi)
		sim.set_policy(p)
		_did()
	_step_row(parent, title, hint, value, on and now > lo, on and now < hi, func(): change.call(-step), func(): change.call(step))


## 辞退名单上的第 i 个，-1 是最晚来的
func _fire(role: String, i := -1) -> void:
	var h: Dictionary = sim.player()
	_lose_one(role, "辞退", "遣散费 ¥%s。" % Sim.money(Sim.FIRE_COST), func():
		sim.fire(role, h, i)
		_did())


## 店里要少一个人。会停业或要加班时先问一句
func _lose_one(role: String, act: String, cost: String, go: Callable) -> void:
	var h: Dictionary = sim.player()
	var n: int = sim.staff(role) - 1
	if h.open and n < Sim.least(role, h):
		_confirm("%s后就要停业" % act, "低于最少配置，酒店会马上停业，租金照付。" + cost, act, go)
	elif h.open and role == "desk" and n < Sim.full_desk(h):
		_confirm("只留 %d 名前台？" % n, OVERTIME_WARN % n + cost, "裁员，强制加班" if act == "辞退" else "调走，强制加班", go)
	else:
		go.call()


## 员工名单：每个人的性格和影响，挑着辞退或调店
func _show_team(role := "desk") -> void:
	var h: Dictionary = sim.player()
	var v := _modal(900)
	_label(v, "员工名单", 28, C.TEXT, true)
	var roles: Array = Sim.ROLE_NAME.keys()
	_choices(v, roles.map(func(k): return Sim.ROLE_NAME[k]), roles.find(role), func(i: int): _show_team(roles[i]))
	var body := _scroll_col(v)
	var box: Node = body
	while not box is ScrollContainer:
		box = box.get_parent()
	box.custom_minimum_size.y = 480
	var list: Array = h.team[role]
	if list.is_empty():
		var coming: int = sim.hiring(role, h)
		_label(body, "已招 %d 名%s，%s。" % [coming, Sim.ROLE_NAME[role], _arrive(h)] if coming > 0 else "现在没有%s，点下面的“招人”。" % Sim.ROLE_NAME[role], 18, C.MUTED)
	for i in list.size():
		var p: Dictionary = list[i]
		var row := _person_row(body, p, "心情 %d（%s），来了 %d 周" % [int(p.mood), Sim.mood_tier(p.mood).name, maxi(0, (int(sim.s.day) - int(p.day)) / 7)], true, "辞退", func():
			close_overlay()
			_fire(role, i))
		if not sim.transfer_targets(role, h).is_empty():
			_button(row, "调店", func(): _show_transfer(role, p)).custom_minimum_size.x = 84
	var foot := _row(v)
	_button(foot, "招人", func(): _show_hire(role)).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(foot, "关闭", close_overlay, true).size_flags_horizontal = SIZE_EXPAND_FILL


## 招人：列出这周来应聘的每个人和性格，看中谁就招谁。还没到岗的可以取消
func _show_hire(role := "desk") -> void:
	var h: Dictionary = sim.player()
	var v := _modal(900)
	_label(v, "招人：这周来应聘的", 28, C.TEXT, true)
	var roles: Array = Sim.ROLE_NAME.keys()
	_choices(v, roles.map(func(k): return Sim.ROLE_NAME[k]), roles.find(role), func(i: int): _show_hire(roles[i]))
	_label(v, "招一个人 ¥%s：%s。%s，到岗才开始发工资，工资都一样。" % [Sim.money(Sim.HIRE_COST), Sim.HIRE_USE, _arrive(h)], 16, C.MUTED, false, true)
	var n: int = sim.staff(role) + sim.hiring(role)
	var full := n >= int(Sim.STAFF_MAX[role])
	var poor: bool = sim.live_cash() < Sim.HIRE_COST
	if full or poor:
		_label(v, "最多 %d 人，已经招满" % n if full else "现金不够付招聘费", 18, C.RED)
	var body := _scroll_col(v)
	var box: Node = body
	while not box is ScrollContainer:
		box = box.get_parent()
	box.custom_minimum_size.y = 420
	for i in h.jobs.size():
		var j: Dictionary = h.jobs[i]
		if j.kind == "hire" and j.role == role:
			var r := _card_row(body)
			var who: Dictionary = j.get("who", {})
			var l := _label(r, "%s，已招，%s" % [who.name if not who.is_empty() else "一名" + Sim.ROLE_NAME[role], "还没到岗" if Sim.began(h) else "开业当天到岗"], 19, C.AMBER, false, true)
			l.size_flags_horizontal = SIZE_EXPAND_FILL
			_button(r, "取消", func():
				sim.cancel_hire(role, h, i)
				_did()
				_show_hire(role))
	var list: Array = sim.applicants(role)
	for p in list:
		_person_row(body, p, "应聘%s" % Sim.ROLE_NAME[role], false, "招", func():
			sim.hire(role, h, p)
			_did()
			_show_hire(role), full or poor, true)
	if list.is_empty():
		_label(body, "这周来应聘的都招完了，下周一再来一批。", 18, C.MUTED)
	var foot := _row(v)
	_button(foot, "员工名单", func(): _show_team(role)).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(foot, "关闭", close_overlay, true).size_flags_horizontal = SIZE_EXPAND_FILL


## 把一个人调去自己的另一家店
func _show_transfer(role: String, p: Dictionary) -> void:
	var v := _modal(700)
	_label(v, "把%s调去哪家店？" % p.name, 26, C.TEXT, true)
	_label(v, "当天生效，不花钱，工资照旧。", 17, C.MUTED)
	for o in sim.transfer_targets(role):
		_act_button(v, "%s店（%s地段，%s），现有 %d 名%s" % [sim.place(o), sim.lot_rank(Sim.LOTS[o.lot]), Sim.TIERS[o.grade].name, sim.staff(role, o), Sim.ROLE_NAME[role]], func():
			close_overlay()
			_lose_one(role, "调走", "", func():
				sim.move_staff(int(p.id), o)
				_did()))
	_button(v, "取消", func(): _show_team(role))


func _mood_color(mood: float) -> Color:
	return C.GREEN if mood >= 60.0 else (C.AMBER if mood >= Sim.MOOD_BAD else C.RED)


func _person_row(parent: Node, p: Dictionary, note: String, here: bool, text: String, action: Callable, off := false, act := false) -> HBoxContainer:
	var r := _card_row(parent)
	var c := _col(r)
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	c.add_theme_constant_override("separation", 0)
	_label(c, "%s（%s），%s" % [p.name, p.sex, note], 19)
	if here:
		_label(c, Sim.mood_tier(p.mood)[sim.find_person(int(p.id)).role], 16, _mood_color(p.mood), false, true)
		var why: Dictionary = sim.mood_why(sim.player(), p)
		if not why.good.is_empty():
			_label(c, "心情好，因为：" + "，".join(why.good), 16, C.GREEN, false, true)
		if not why.bad.is_empty():
			_label(c, "心情不好，因为：" + "，".join(why.bad), 16, C.RED, false, true)
		_label(c, why.trend if not (why.good + why.bad).is_empty() else "没有特别高兴或不高兴的事。" + why.trend, 16, C.TEXT, false, true)
	for x in sim.trait_lines(p, here):
		_label(c, "性格 · " + x, 16, C.MUTED, false, true)
	var b := _act_button(r, text, action, "hire") if act else _button(r, text, action)
	b.disabled = off
	b.custom_minimum_size.x = 84
	return r


## 员工一行：招人后数字马上变成“1→2 人”，点“招人”看应聘的人，点“名单”看现在的人
func _staff_row(parent: Node, role: String, hint: String) -> void:
	var n: int = sim.staff(role)
	var coming: int = sim.hiring(role)
	var r := _row(parent)
	var v := _col(r)
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.size_flags_vertical = SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", 0)
	_label(v, Sim.ROLE_NAME[role], 20)
	_label(v, hint, 15, C.MUTED, false, true)
	var l := _label(r, "%d→%d 人" % [n, n + coming] if coming > 0 else "%d 人" % n, 22, C.AMBER if coming > 0 else C.TEXT, true)
	l.custom_minimum_size.x = 92
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_vertical = SIZE_SHRINK_CENTER
	_button(r, "名单", func(): _show_team(role)).custom_minimum_size.x = 76
	_button(r, "招人", func(): _show_hire(role)).custom_minimum_size.x = 76


func _tab_rules(v: Node, w: Node) -> void:
	var h: Dictionary = sim.player()
	var p: Dictionary = h.policy
	_label(v, "房价和规则，明天起生效", 20, C.AMBER, true)
	var mine: bool = h.mgr.is_empty() or not p.auto
	var step: int = 5 if sim.fair_price(h) < 450.0 else 20  # 贵的店一次多调一点
	var most := maxi(900, int(ceil(sim.cap_of(h) * 1.6 / 20.0)) * 20)
	_stepper(v, "weekday", "平日房价", "周日到周四。合理价约 ¥%d，上限 ¥%d" % [int(sim.fair_price(h)), int(sim.cap_of(h))], "¥%d" % p.weekday, step, 80, most, mine)
	_stepper(v, "weekend", "周末房价", "周五和周六" if mine else "店长每周一调整房价", "¥%d" % p.weekend, step, 80, most, mine)
	_stepper(v, "surge", "快满房时涨价", "预测入住率超过 85% 时", "+%d%%" % p.surge, 5, 0, 50)
	_stepper(v, "discount", "冷清时降价", "预测入住率低于 50% 时", "−%d%%" % p.discount, 5, 0, 40)
	_stepper(v, "overbook", "超售", "满房后还多接几个预订，抵消订了不来的客人", "%d 间" % p.overbook, 1, 0, int(p.overbook) + 1)  # 没有上限
	if Sim.can_skip_kit(h):
		_label(v, "一次性用品（牙刷、拖鞋、梳子）", 20)
		_choices(v, ["送", "让客人自带"], int(not Sim.gives_kit(h)), func(i: int):
			sim.set_kit(i == 0)
			_did())
		_label(v, ("现在每间夜花 ¥%d 送。改成让客人自带能省下来，但每条评价低 %.1f 分。" if Sim.gives_kit(h) else "现在每间夜省 ¥%d。改成送要花这笔钱，但每条评价高 %.1f 分。") % [Sim.KIT_COST, Sim.KIT_SCORE] + "只有破旧和廉价的店能选。", 15, C.MUTED, false, true)
	_label(v, "员工，招人 ¥%s，%s，辞退 ¥%s" % [Sim.money(Sim.HIRE_COST), _arrive(h), Sim.money(Sim.FIRE_COST)], 20, C.AMBER, true, true)
	_staff_row(v, "desk", "%s，每人每月 ¥%s" % [_desk_hint(h), Sim.money(Sim.wage_of(h, "desk"))])
	_staff_row(v, "cleaners", "%s，每人每月 ¥%s，疲劳 %d" % [_cleaner_hint(h), Sim.money(Sim.wage_of(h, "cleaners")), int(h.fatigue)])
	_staff_row(v, "tech", "%s，每人每月 ¥%s" % [_tech_hint(h), Sim.money(Sim.wage_of(h, "tech"))])
	_label(v, "工资含社保，每两周发一次。橙色人数含还没到岗的。", 15, C.MUTED, false, true)
	if Sim.overtime(h):
		_label(v, OVERTIME_WARN % int(h.policy.desk), 17, C.RED, false, true)
	for x in Sim.short_text(h):
		_label(v, x, 17, C.RED, false, true)
	if h.kiosk:
		var wear := int(h.kiosk_wear)
		_label(v, "自助入住机坏了，夜里的客人都要前台办入住。" if h.kiosk_broken else "自助入住机：夜里客人自己办入住。" + ("" if h.managed else "老化 %d%%，越旧越容易坏。" % wear), 17, C.RED if h.kiosk_broken else C.GREEN, false, true)
		if h.kiosk_broken and wear < 100:
			_act_button(v, "修好（¥%s）" % Sim.money(Sim.KIOSK_FIX), func():
				sim.fix_kiosk()
				_did()).disabled = sim.live_cash() < Sim.KIOSK_FIX
		if not h.managed and (wear >= 40 or h.kiosk_broken):
			_act_button(v, "正在换新机器" if sim.has_job("kiosk") else "换一台新的（¥%s）" % Sim.money(Sim.KIOSK_COST), func():
				sim.buy_kiosk()
				_did()).disabled = sim.has_job("kiosk") or sim.live_cash() < Sim.KIOSK_COST
	elif not h.managed:
		var kb := _act_button(v, "正在装自助入住机" if sim.has_job("kiosk") else "装自助入住机（¥%s，前台少雇 2 人）" % Sim.money(Sim.KIOSK_COST), func():
			sim.buy_kiosk()
			_did())
		kb.disabled = sim.has_job("kiosk") or sim.live_cash() < Sim.KIOSK_COST
	_mood_part(v, h)

	# 右边：预测最常看，放最上面；店长不常动，放最下面
	var was_open: bool = h.open
	h.open = true
	var rows: Array = []
	for i in 7:
		var d := int(sim.s.day) + i
		var base: float = sim.forecast(h, d).occ  # 涨降价看定好的房价，画出来的是调价以后的
		var price: int = sim.price_on(h, d)
		var f: Dictionary = sim.forecast(h, d, price)
		rows.append({"occ": f.occ, "low": f.low, "high": f.high, "price": price, "label": Sim.WEEKDAY[d % 7], "hot": base > 0.85, "cold": base < 0.5})
	h.open = was_open
	_label(w, "未来 7 天入住预测" if h.open else "如果已经开业的入住预测", 20, C.AMBER, true)
	var chart := ForecastView.new()
	chart.custom_minimum_size.y = 250
	chart.rows = rows
	w.add_child(chart)
	_label(w, "黄色会自动涨价，红色会自动降价，入住率按调价后的房价算。竖线是误差范围，碰到顶就可能订满。", 16, C.MUTED, false, true)
	_rate_part(w, h)
	_label(w, "城市活动", 20, C.AMBER, true)
	var ev: Array = sim.upcoming_events(28)
	if ev.is_empty():
		_label(w, "未来四周没有大事", 19, C.MUTED)
	for e in ev:
		var wait := int(e.start) - int(sim.s.day) + 1
		var who: String = "所有客人" if e.seg == "all" else Sim.SEG_NAME[e.seg]
		_pair(w, "%s（%s%s）" % [e.name, who, "变多" if e.mult > 1.0 else "变少"], "%d 天后，%s" % [wait, Sim.WEEKDAY[int(e.start) % 7]] if wait > 0 else "正在进行", C.GREEN if e.mult > 1.0 else C.RED)
	_manager_part(w, h)


## 照现在这样经营，每月大概赚还是亏
func _rate_part(w: Node, h: Dictionary) -> void:
	_label(w, "照现在这样经营", 20, C.AMBER, true)
	var o: Dictionary = sim.run_rate(h)
	if o.is_empty():
		_label(w, "营业满一周后，这里会估算每月赚还是亏。", 16, C.MUTED, false, true)
		return
	_pair(w, "每月大概%s" % ("赚" if o.profit >= 0.0 else "亏"), _yuan(absf(o.profit)), C.GREEN if o.profit >= 0.0 else C.RED, true)
	_label(w, "收入 ¥%s，房租 ¥%s，人工 ¥%s，其他 ¥%s。按最近 4 周的生意和现在的人手算，不含贷款和翻修。" % [Sim.money(o.revenue), Sim.money(o.rent), Sim.money(o.wages), Sim.money(o.variable + o.other)], 15, C.MUTED, false, true)


## 员工心情：工资水平和福利，点了马上生效，心情要慢慢变
func _mood_part(v: Node, h: Dictionary) -> void:
	var goal: int = int(sim.mood_average_goal(h))
	var now := int(h.mood)
	_pair(v, "员工心情：%s" % Sim.mood_tier(h.mood).name, "%d%s" % [now, "" if goal == now else " → %d" % goal], _mood_color(h.mood), true)
	_bar(v, h.mood, _mood_color(h.mood))
	_label(v, Sim.mood_tier(h.mood).text, 17, _mood_color(h.mood), false, true)
	_label(v, "太累、工资低会变差，加工资、给福利会变好。到 %d 有额外好处，低于 %d 会出事。这里是全店平均，好处和坏处都按每个人自己的心情算，看上面的员工名单。" % [int(Sim.MOOD_GREAT), int(Sim.MOOD_BAD)], 15, C.MUTED, false, true)
	_label(v, "工资水平", 18)
	_choices(v, Sim.PAY_NAME, int(h.policy.pay), func(i: int):
		sim.set_pay(i)
		_did())
	_label(v, "福利，每人每月", 18)
	for keys in [["meal", "dorm"], ["leave", "party"]]:
		var r := _row(v)
		for k in keys:
			var on: bool = k in h.perks
			var b := _button(r, "%s%s ¥%d" % ["✓ " if on else "", Sim.PERKS[k].name, Sim.PERKS[k].cost], func():
				sim.toggle_perk(k)
				_did(), on)
			b.set_meta("current", on)
			b.add_theme_font_size_override("font_size", 18)
			b.size_flags_horizontal = SIZE_EXPAND_FILL
	_label(v, "这家店的人工一共每月约 ¥%s。" % Sim.money(Sim.per_month(Sim.wages_week(h))) + ("" if Sim.began(h) else "开业那天开始算。"), 15, C.MUTED)
	if not h.managed:
		_pair(v, "本期已计提工资", _yuan(h.wages_due), C.RED if h.withhold_pay else C.TEXT)
		if h.withhold_pay:
			_label(v, "已决定拖欠本期工资：发薪日不扣款，心情约 −%d，%s。" % [int(Sim.WITHHOLD_MOOD), _sue_text(h)], 16, C.RED, false, true)
			_act_button(v, "撤销拖欠，本期照常发放", func():
				sim.set_wage_delay(false)
				_did(), "good")
		else:
			_button(v, "拖欠本期工资", func():
				_confirm("拖欠本期工资？", "发薪日不支付已计提的 ¥%s，欠款仍然保留。员工心情立即掉约 %d，%s；仲裁后仍须补发，%s赔偿。" % [Sim.money(h.wages_due), int(Sim.WITHHOLD_MOOD), _sue_text(h), "可能还要" if sim.arbitration_chance(h) < 1.0 else "还一定要"], "确认拖欠", func():
					sim.set_wage_delay(true)
					_did())).disabled = float(h.wages_due) <= 0.0


func _sue_text(h: Dictionary) -> String:
	if sim.arbitration_chance(h) >= 1.0:
		return "已经拖欠过 %d 次，这次员工一定会申请劳动仲裁" % int(h.wage_delays)
	return "看员工性格，大约 %d%% 概率被申请劳动仲裁，第 %d 次拖欠一定会" % [int(round(sim.arbitration_chance(h, true) * 100)), Sim.SUE_SURE]


## 店长：没有就从本周的三位里挑，有就显示水平和分工
func _manager_part(w: Node, h: Dictionary) -> void:
	_label(w, "店长", 20, C.AMBER, true)
	if not h.mgr.is_empty():
		_pair(w, h.mgr.name, "每月 %s" % _yuan(h.mgr.wage), C.TEXT, true)
		_pair(w, "定价 %s" % _stars(h.mgr.price), "管人 %s" % _stars(h.mgr.care))
		for x in Sim.mgr_lines(h.mgr):
			_label(w, x, 17, C.TEXT, false, true)
		_label(w, "会自己招人、安排设备保养、处理突发事件。水平越低越容易判断错。", 16, C.MUTED, false, true)
		var r := _row(w)
		_button(r, "房价：店长定" if h.policy.auto else "房价：自己定", func():
			h.policy.auto = not h.policy.auto
			_did()).size_flags_horizontal = SIZE_EXPAND_FILL
		_button(r, "辞退（¥%s）" % Sim.money(Sim.FIRE_COST), func():
			_confirm("辞退%s？" % h.mgr.name, "以后这家店要你亲自管。员工太多、店长不够时，这家店会变乱：员工心情差、打扫慢、差评多。", "辞退", func():
				sim.fire_manager()
				_did())).size_flags_horizontal = SIZE_EXPAND_FILL
		return
	if sim.has_job("mgr"):
		_label(w, "新店长%s。" % _arrive(h), 18, C.TEXT)
		return
	if not Sim.needs_manager(h):
		_label(w, "廉价小店事情少，前台自己就能看店，不用店长，也不影响你开别的店。房价和保养要你自己定；想省事也可以请一位。", 16, C.MUTED, false, true)
	else:
		_shortage_note(w)
		_label(w, "人选每周一换。", 16, C.MUTED, false, true)
	for who in sim.candidates():
		_mgr_row(w, who, "请（¥%s）" % Sim.money(Sim.HIRE_COST), func():
			sim.hire_manager(who)
			_did(), sim.live_cash() < Sim.HIRE_COST, false, true)


## 全公司员工总数决定需要几位店长
func _shortage_note(parent: Node) -> void:
	var people := sim.total_staff()
	var need := Sim.managers_needed(people)
	var have := sim.managers_hired()
	if need == 0:
		_label(parent, "全公司 %d 名员工，这个规模不用请店长，你一个人管得过来。" % people, 16, C.MUTED, false, true)
	elif need <= have:
		_label(parent, "全公司 %d 名员工，需要 %d 位店长，现有 %d 位，够用。" % [people, need, have], 16, C.MUTED, false, true)
	elif sim.chaos_text() != "":
		_label(parent, sim.chaos_text(), 17, C.RED, false, true)
	else:
		_label(parent, "全公司 %d 名员工，按规模该有 %d 位店长，现有 %d 位。超出不多，暂时没影响。" % [people, need, have], 16, C.AMBER, false, true)


## 几个选项选一个，当前的是黄色
func _choices(parent: Node, names: Array, now: int, action: Callable) -> void:
	var r := _row(parent)
	for i in names.size():
		var b := _button(r, names[i], func(): action.call(i), i == now)
		b.set_meta("current", i == now)
		b.add_theme_font_size_override("font_size", 18)
		b.size_flags_horizontal = SIZE_EXPAND_FILL


func _set_policy(key: String, value: int) -> void:
	sim.player().policy[key] = value
	_did()


func _tab_channels(v: Node, w: Node) -> void:
	var h: Dictionary = sim.player()
	var p: Dictionary = h.policy
	_label(v, "订房网站", 20, C.AMBER, true)
	_choices(v, Sim.OTA_NAME, p.ota, func(i): _set_policy("ota", i))
	_label(v, "佣金 %d%%。%s" % [int(round(Sim.OTA_FEE[p.ota] * 100)), ["排在后面，客人少一些", "正常排名", "排在前面，客人多一些"][p.ota]], 17, C.TEXT, false, true)
	_label(v, "只有从网站来的客人要付佣金。快满房时可以少曝光，冷清时再多曝光。", 16, C.MUTED, false, true)
	v.add_child(HSeparator.new())
	_label(v, "会员和直接订房", 20, C.AMBER, true)
	_choices(v, Sim.MEMBER_NAME, p.member, func(i): _set_policy("member", i))
	if int(p.member) > 0:
		_label(v, "每月花 %s。会员打 %d 折，不付佣金。" % [_yuan(Sim.per_month(Sim.MEMBER_WEEK[p.member] * int(h.rooms))), int(round((1.0 - Sim.MEMBER_OFF[p.member]) * 100))], 17, C.TEXT, false, true)
	_pair(v, "现在直接订房的客人", "%d%%" % int(round(h.direct * 100)), C.TEXT, true)
	_bar(v, h.direct * 100.0, C.GREEN)
	_label(v, "最多能到 %d%%，要慢慢积累几个月。停下来会慢慢掉回去。" % int(Sim.MEMBER_SHARE[2] * 100), 16, C.MUTED, false, true)

	_promotion(w, h)
	w.add_child(HSeparator.new())
	_label(w, "企业协议", 20, C.AMBER, true)
	if h.corp.is_empty():
		_label(w, "现在没有。开业一个月以后，评分 3.6 左右（廉价店 3.4，破旧店不看评分），会有公司来谈，弹出卡片让你决定。", 17, C.MUTED, false, true)
	for c in h.corp:
		_pair(w, c.name, "还剩 %d 周" % int(ceil((int(c.until) - int(sim.s.day)) / 7.0)), C.TEXT, true)
		_pair(w, "周一到周四，每晚 %d 间" % c.rooms, "每间 ¥%d" % c.price)
	w.add_child(HSeparator.new())
	_label(w, "上个月的客人从哪来", 20, C.AMBER, true)
	if h.books.is_empty():
		_label(w, "第一个月结束后才有。", 17, C.MUTED)
		return
	var k: Dictionary = h.books[-1].sum
	var total := maxf(1.0, k.nights)
	var site := maxf(0.0, float(k.nights) - k.corp - k.direct)
	for x in [["订房网站", site], ["直接订房", k.direct], ["企业协议", float(k.corp)]]:
		_pair(w, x[0], "%d 晚，%d%%" % [int(round(x[1])), int(round(100.0 * x[1] / total))])
		_bar(w, 100.0 * x[1] / total, C.AMBER)
	_pair(w, "付给网站的佣金", _yuan(-float(k.commission)), C.RED)


## 推广：花钱涨人气，够格就变成网红店
func _promotion(w: Node, h: Dictionary) -> void:
	_label(w, "推广和人气", 20, C.AMBER, true)
	_pair(w, "网红店" if h.viral else "人气", "%d / 100" % int(h.fame), C.GREEN if h.viral else C.TEXT, true)
	_bar(w, h.fame, C.GREEN if h.viral else C.AMBER)
	for k in Sim.ADS:
		var why: String = sim.ad_blocker(h, k)
		var gain: float = Sim.ad_gain(h, k)
		var r := _row(w)
		var c := _col(r)
		c.size_flags_horizontal = SIZE_EXPAND_FILL
		_label(c, Sim.ADS[k].name, 18)
		_label(c, "%d 天，人气约 +%s" % [Sim.ADS[k].days, "%.1f" % gain if gain < 1.0 else "%d" % int(round(gain))] if why in ["", "正在做"] else why, 15, C.MUTED)
		_act_button(r, "正在做" if why == "正在做" else _yuan(Sim.ADS[k].cost), func():
			sim.advertise(k)
			_did()).disabled = why != ""
	_label(w, "装修档次越高越好拍照，涨得越多。" + ("这家低于简装，照片要修过才好看：客人会变多，但多出来的客人多半觉得上当，会直接留一星。" if Sim.below_simple(h) else "") + "不推广，人气每周掉约 8%。", 16, C.MUTED, false, true)
	if h.viral:
		_label(w, "客人变多，房价上限高 30%，现在是 " + "¥%d。但差评更多，房间旧得更快。人气跌破 %d 就过气。" % [int(sim.cap_of(h)), int(Sim.VIRAL_OUT)], 17, C.GREEN, false, true)
		if Sim.famous_place(h):
			_label(w, "客人专门冲着你的店来，现在房价和客源按“好”地段算。过气就会跌回原来的地段。", 17, C.AMBER, false, true)
		return
	_label(w, "同时做到下面三条，保持 %d 周，就是网红店，房价上限高 30%%%s：" % [Sim.VIRAL_WEEKS, "，还能摆脱地段的拖累" if Sim.lot_rank(Sim.LOTS[h.lot]) in ["差", "普通"] else ""], 17, C.TEXT, false, true)
	for x in sim.viral_checks(h):
		_pair(w, ("✓ " if x[2] else "✗ ") + x[0], "现在 " + x[1], C.GREEN if x[2] else C.MUTED)
	if int(h.fame_weeks) > 0:
		_label(w, "已经保持 %d 周" % int(h.fame_weeks), 17, C.GREEN)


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
	var hint := "材料费每月约 ¥%s。保养只能让房子旧得慢" % Sim.money(Sim.per_month(Sim.MAINT_COST[level] * int(h.rooms)))
	if level == 2 and Sim.upkeep(h) < 2:
		hint = "维修工不够，现在按“普通”算。去“经营”里招"
	_stepper(v, "maint", "日常保养", hint, MAINT_NAME[level], 1, 0, 2)
	if h.managed:
		_label(v, "楼是业主的，翻修、加装和加盖都由业主决定。", 16, C.MUTED, false, true)
	else:
		_renovation_part(v, h, cash)
	v.add_child(HSeparator.new())
	_boiler_part(v, h, cash)
	if Photos.has(Photos.look_of(h)):
		_photo_button(w, Photos.look_of(h), "%s · %s" % [Sim.LOTS[h.lot].area, h.sign], h.sign, h)
	_building_part(w, h, cash)
	if not h.managed:
		w.add_child(HSeparator.new())
		_fac_part(w, h)
		w.add_child(HSeparator.new())
		_gear_part(w, h)


func _renovation_part(v: Node, h: Dictionary, cash: float) -> void:
	var cost: int = sim.renovation_cost(h)
	var busy: bool = h.reno > 0 or h.lift_days > 0 or not h.build.is_empty()
	var rb := _button(v, "翻修全部房间（%s，两周）" % _yuan(cost), func():
		_confirm("开始翻修？", "花费 %s。工期两周，期间一半房间不能卖，住客会嫌吵。完工后房间状态变成 %d。" % [_yuan(cost), int(Sim.RENO_COND)], "开始翻修", func():
			sim.renovate()
			_did()))
	rb.disabled = busy or cash < cost
	_label(v, "施工中，完工后才能翻修。" if busy else "要变新只能翻修。", 16, C.MUTED, false, true)
	_label(v, "重新装修，换档次和风格", 20, C.AMBER, true)
	if int(h.grade) > 0:
		_label(v, "现在是%s，%s" % [Sim.TIERS[h.grade].name, Sim.STYLES[h.style].name], 18, C.GREEN)
	var least: int = Sim.STYLES.keys().filter(func(k): return Sim.style_blocker(h, k) == "").map(func(k): return sim.renovation_cost(h, k)).min()
	_button(v, "选档次和风格（%s 起）" % _yuan(least), func():
		style_tier = _tiers_for(h.lot, int(h.grade))[0]
		_show_styles()).disabled = busy
	_label(v, "客房和大堂一起重做。档次越高，房价能定得越高。", 16, C.MUTED, false, true)


func _style_name(h: Dictionary) -> String:
	return Sim.TIERS[0].name if int(h.grade) == 0 else "%s，%s" % [Sim.TIERS[h.grade].name, Sim.STYLES[h.style].name]


## 装修选风格：上面选档次，写明客房和大堂各多少钱；下面选风格，同一档的价钱和效果都一样
func _show_styles() -> void:
	var h: Dictionary = sim.player()
	var cash: float = sim.live_cash()
	var tier: Dictionary = Sim.TIERS[style_tier]
	var v := _modal(1080)
	_label(v, "装修成什么样？", 28, C.TEXT, true)
	_label(v, "现在：%s。装修期间一半房间不能卖。" % (Sim.TIERS[h.grade].name + "，" + Sim.STYLES[h.style].name if int(h.grade) > 0 else Sim.LOTS[h.lot].look), 18, C.MUTED, false, true)
	var tiers := _tiers_for(h.lot, int(h.grade))
	_choices(v, tiers.map(func(i): return Sim.TIERS[i].name), tiers.find(style_tier), func(i: int):
		style_tier = tiers[i]
		_show_styles())
	_label(v, "%s。工期 %d 周。" % [tier.has, int(ceil(tier.days / 7.0))], 20, C.TEXT, false, true)
	var fair: float = Sim.fair_price_of(h, Sim.place_of(h, "level"), float(tier.cond)) * Sim.tier_price(h, style_tier)
	_label(v, "装好后合理房价约 ¥%d（现在 ¥%d）。每间夜的服务和用品%s ¥%d。" % [int(fair), int(sim.fair_price(h)), "省" if tier.supply < 0 else "多花", absi(tier.supply)], 18, C.AMBER, false, true)
	var keys: Array = Sim.STYLES.keys().filter(func(k): return int(Sim.STYLES[k].tier) == style_tier)
	var cost: int = sim.renovation_cost(h, keys[0])
	var parts := "客房 ¥%s（每间 ¥%s） + 大堂和公共区域 %d 平方米 ¥%s" % [Sim.money(Sim.rooms_cost(h, keys[0])), Sim.money(Sim.rooms_cost(h, keys[0]) / float(h.rooms)), int(Sim.lobby_area(h, keys[0])), Sim.money(Sim.lobby_cost(h, keys[0]))]
	_pair(v, "装修费", _yuan(cost), C.AMBER, true)
	_label(v, parts, 16, C.MUTED, false, true)
	if keys.size() > 1:
		_label(v, "选一种风格。价钱和效果都一样，只是样子不同。", 18, C.TEXT, false, true)
	for k in keys:
		var x: Dictionary = Sim.STYLES[k]
		var r := _row(v)
		var c := _col(r)
		c.size_flags_horizontal = SIZE_EXPAND_FILL
		c.add_theme_constant_override("separation", 0)
		_label(c, x.name, 21, C.TEXT, true)
		_label(c, x.note, 16, C.MUTED, false, true)
		var b := _button(r, "选" + x.name, func():
			_ask_reopen(h, k, "%s。%s。一共 %s，工期 %d 周，期间一半房间不能卖，住客会嫌吵。" % [tier.name, parts, _yuan(cost), int(ceil(tier.days / 7.0))]))
		b.custom_minimum_size.x = 170
		b.disabled = cash < cost or Sim.style_blocker(h, k) != ""
	var why := Sim.style_blocker(h, keys[0])
	if why != "" or cash < cost:
		_label(v, why if why != "" else "现金还不够。", 16, C.RED)
	_button(v, "取消", close_overlay)


## 开工前问要不要重新开店：沿用旧店就留着店名和评价，重新开店可以改名，评价清空
func _ask_reopen(h: Dictionary, style: String, text: String) -> void:
	var v := _modal(760)
	_label(v, "装修成%s？" % Sim.STYLES[style].name, 28, C.TEXT, true)
	_label(v, text, 18, C.MUTED, false, true)
	_label(v, "要重新开店吗？", 22, C.AMBER, true)
	_label(v, "现在的“%s”：%s。" % [h.sign, "近 90 天没有评价" if h.reviews.is_empty() else "评分 %.1f" % sim.rating(h)], 18)
	_label(v, "沿用旧店：店名和评价都留着。\n重新开店：可以改名。完工那天换招牌，好评差评一起清空。人气和星级都留着。", 18, C.MUTED, false, true)
	_act_button(v, "沿用旧店，开始装修", func():
		close_overlay()
		sim.renovate(h, style)
		_did())
	_button(v, "重新开店", func(): _name_reopen(h, style, text))
	_button(v, "取消", close_overlay)


func _name_reopen(h: Dictionary, style: String, text: String) -> void:
	var v := _modal(760)
	_label(v, "重新开店，叫什么名字？", 28, C.TEXT, true)
	var box := _name_box(v, h.sign)
	_label(v, "不改也行。完工那天换招牌，评价从零开始。", 18, C.MUTED, false, true)
	var r := _row(v)
	_button(r, "返回", func(): _ask_reopen(h, style, text))
	var go := _act_button(r, "", func():
		var title := box.text.strip_edges()
		close_overlay()
		sim.renovate(h, style, title)
		_did())
	go.size_flags_horizontal = SIZE_EXPAND_FILL
	var check := func():
		var why := _name_blocker(box.text.strip_edges())
		go.text = "重新开店，开始装修" if why == "" else why
		go.disabled = why != ""
	box.text_changed.connect(func(_t: String): check.call())
	check.call()


## 填店名的框
func _name_box(parent: Node, text: String) -> LineEdit:
	var box := LineEdit.new()
	box.placeholder_text = "必填：酒店名，最多 8 个字"
	box.max_length = 8
	box.text = text
	box.custom_minimum_size.y = 56
	parent.add_child(box)
	return box


## 店名为什么不能用，能用就是空的
func _name_blocker(title: String) -> String:
	if title == "":
		return "先起个名字"
	var bad := Photos.missing_char(title)
	return "招牌写不出“%s”，换个字" % bad if bad != "" else ""


func _boiler_part(v: Node, h: Dictionary, cash: float) -> void:
	var seen: bool = int(h.known_wear) >= 0
	_pair(v, "热水设备老化", "%d / 100（第 %d 周检查）" % [h.known_wear, int(h.known_wear_day) / 7 + 1] if seen else "不知道，要请人检查", C.TEXT, true)
	if seen:
		_bar(v, h.known_wear, C.GREEN if h.known_wear < 45 else (C.AMBER if h.known_wear < 60 else C.RED))
	_label(v, "超过 60 就随时可能坏，急修要 ¥9,000。", 16, C.MUTED, false, true)
	var r := _row(v)
	var ib := _act_button(r, "检查（¥%s，%d 天）" % [Sim.money(Sim.INSPECT_COST), Sim.INSPECT_DAYS], func():
		sim.inspect()
		_did())
	ib.size_flags_horizontal = SIZE_EXPAND_FILL
	ib.disabled = cash < Sim.INSPECT_COST or sim.has_job("inspect")
	var sb := _act_button(r, "保养（¥%s，%d 天）" % [Sim.money(Sim.SERVICE_COST), Sim.SERVICE_DAYS], func():
		sim.service()
		_did())
	sb.size_flags_horizontal = SIZE_EXPAND_FILL
	sb.disabled = cash < Sim.SERVICE_COST or sim.has_job("service")


## 房间加装：每种设备一行，点“选房间”挑哪些房间装
## 五种酒店设施，点开看简装和奢华各要多少钱、有什么用
func _fac_part(w: Node, h: Dictionary) -> void:
	_label(w, "酒店设施", 20, C.AMBER, true)
	if Sim.below_simple(h):
		_label(w, "简装以上的店才能加健身房、泳池这些设施。", 16, C.MUTED, false, true)
		return
	for k in Sim.FACS:
		var now := Sim.fac_level(h, k)
		var r := _row(w)
		var c := _col(r)
		c.size_flags_horizontal = SIZE_EXPAND_FILL
		c.add_theme_constant_override("separation", 0)
		_label(c, "%s  %s" % [Sim.FACS[k].name, Sim.FAC_LEVELS.get(now, "没有")], 20, C.GREEN if now != "" else C.TEXT)
		var job: Array = h.jobs.filter(func(j): return j.kind == "fac" and j.role.begins_with(k))
		var note: String = "装修自带" if now != "" and now == Sim.fac_own(h, k) else ("每周开销 %s，还能用 %.1f 年" % [_yuan(sim.fac_keep(h, k, now)), Sim.FACS[k].life * (1.0 - sim.fac_age(h, k)) / 364.0] if now != "" else Sim.FACS[k].note)
		_label(c, "正在修，还要 %d 天" % int(ceil(float(job[0].end) - sim.now())) if not job.is_empty() else note, 15, C.MUTED, false, true)
		_button(r, "看看", func(): _show_fac(k))


func _show_fac(k: String) -> void:
	var h: Dictionary = sim.player()
	var f: Dictionary = Sim.FACS[k]
	var v := _modal(1000)
	_label(v, f.name, 28, C.TEXT, true)
	_label(v, "%s。修的时候照常营业。" % f.note, 18, C.MUTED, false, true)
	var both := _row(v)
	for level in Sim.fac_levels(h):
		var x: Dictionary = f[level]
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _box(C.RAISED, 8, 14))
		p.size_flags_horizontal = SIZE_EXPAND_FILL
		both.add_child(p)
		var c := _col(p)
		_label(c, Sim.FAC_LEVELS[level], 24, C.AMBER, true)
		_label(c, x.has + "。", 18, C.TEXT, false, true)
		_pair(c, "造价", _yuan(Sim.fac_cost(h, k, level)))
		_pair(c, "工期", "%d 天" % x.days)
		var closed: String = "（6 到 9 月）" if x.get("summer", false) else ""
		_pair(c, "人工、水电、场地", "%s/周%s" % [_yuan(sim.fac_keep(h, k, level)), closed])
		var own := Sim.fac_own(h, k)
		var had: Dictionary = f[own] if own != "" and own != level else {}  # 装修自带的，只写多出来的部分
		if x.has("night"):
			_pair(c, "每间夜的餐食", ("多花 " if not had.is_empty() else "") + _yuan(x.night - had.get("night", 0)))
		_pair(c, "合理房价", "%s高 %d%%" % ["再" if not had.is_empty() else "", int(round((x.price - had.get("price", 0.0)) * 100))])
		var likes: Array = [["商务客", x.business], ["家庭客", x.family], ["评价", x.score]].filter(func(y): return y[1] > 0.0).map(func(y): return y[0])
		_pair(c, "还会提高", "、".join(likes))
		var why: String = sim.fac_blocker(h, k, level)
		_act_button(c, "修%s的" % Sim.FAC_LEVELS[level] if why == "" else why, func():
			sim.build_fac(k, level)
			close_overlay()
			_did()).disabled = why != ""
	if h.fac.has(k):
		_button(v, "关掉现在的%s，以后不再花钱" % f.name, func():
			_confirm("关掉%s？" % f.name, "造价不退。以后想用要重新修。", "关掉", func():
				sim.close_fac(k)
				_did()))
	_button(v, "取消", close_overlay)


func _gear_part(w: Node, h: Dictionary) -> void:
	_label(w, "房间加装", 20, C.AMBER, true)
	var busy: bool = sim.has_job("gear")
	for k in Sim.GEAR:
		var g: Dictionary = Sim.GEAR[k]
		var n: int = sim.gear_rooms(h, k).size()
		var r := _row(w)
		var c := _col(r)
		c.size_flags_horizontal = SIZE_EXPAND_FILL
		c.add_theme_constant_override("separation", 0)
		_label(c, "%s  %d / %d 间" % [g.name, n, h.rooms], 20, C.GREEN if n > 0 else C.TEXT)
		var life := ""
		if n > 0:
			life = "，还能用 %.1f 年" % (g.life * (1.0 - sim.gear_age(h, k)) / 364.0)
		_label(c, "每间 ¥%s，%s%s" % [Sim.money(g.cost), g.note, life], 15, C.MUTED, false, true)
		var b := _button(r, "选房间" if n < int(h.rooms) else "装满了", func():
			room_pick = {"gear": k, "rooms": []}
			_show_rooms())
		b.disabled = busy or n >= int(h.rooms)
	_label(w, "正在装，装完才能装下一种。" if busy else "只装一部分房间，效果也按比例算。不影响营业。", 16, C.MUTED, false, true)


## 选哪些房间装：点一下选中，再点取消
func _show_rooms() -> void:
	var h: Dictionary = sim.player()
	var k: String = room_pick.gear
	var g: Dictionary = Sim.GEAR[k]
	var chosen: Array = room_pick.rooms
	var had: Array = sim.gear_rooms(h, k)
	var v := _modal(820)
	_label(v, "哪些房间装%s？" % g.name, 28, C.TEXT, true)
	_label(v, "%s。全部装好后合理价约高 %d%%。" % [g.note, int(round(g.price * 100))], 18, C.MUTED, false, true)
	var grid := GridContainer.new()
	var wide := int(ceil(int(h.rooms) / float(h.floors)))
	grid.columns = wide  # 一行就是一层
	v.add_child(grid)
	var free: Array = []
	for i in int(h.rooms):
		var done := had.has(i)
		if not done:
			free.append(i)
		var on := chosen.has(i)
		var b := _button(grid, "%d%02d%s" % [i / wide + 1, i % wide + 1, "\n已装" if done else ""], func():
			if on:
				chosen.erase(i)
			else:
				chosen.append(i)
			_show_rooms(), on)
		b.disabled = done
		b.add_theme_font_size_override("font_size", 17)
		b.custom_minimum_size = Vector2(70, 60)
	var cost := Sim.gear_cost(k, chosen.size())
	var cash: float = sim.live_cash()
	var r := _row(v)
	var every := chosen.size() == free.size()
	_button(r, "全不选" if every else "全选（%d 间）" % free.size(), func():
		room_pick.rooms = [] if every else free
		_show_rooms())
	_gap(r)
	_button(r, "取消", close_overlay)
	var go := _act_button(r, "先选房间" if chosen.is_empty() else ("装 %d 间，%s" % [chosen.size(), _yuan(cost)] if cash >= cost else "现金还差 %s" % _yuan(cost - cash)), func():
		sim.install(k, chosen)
		close_overlay()
		_did())
	go.disabled = chosen.is_empty() or cash < cost


func _building_part(w: Node, h: Dictionary, cash: float) -> void:
	_label(w, "楼和扩建", 20, C.AMBER, true)
	var lot: Dictionary = Sim.LOTS[h.lot]
	_pair(w, "产权", "业主的" if h.managed else ("自己的" if h.owned else "租的，每月 %s%s" % [_yuan(h.rent), "，已预付 %d 个月" % h.prepaid if int(h.prepaid) > 0 else ""]))
	_pair(w, "建筑风格", lot.look)
	_pair(w, "现在", "%d 层，%d 间房%s" % [h.floors, h.rooms, "，有电梯" if h.lift else "，没有电梯"])
	if h.owned:
		_pair(w, "城市规划限高", "%d 层" % lot.max_floors)
		_pair(w, "地基能承受", "%d 层" % h.foundation)
	elif not h.managed:
		_pair(w, "最多能租到", "第 %d 层" % lot.max_floors)
	for j in sim.progress_list():
		_pair(w, j.name, "还剩 %d 天" % int(ceil(float(j.left) - 0.01)) if j.left > 0 else "等待中", C.AMBER)
	if h.managed:
		return
	w.add_child(HSeparator.new())
	if h.owned:
		_floor_part(w, h, cash)
	else:
		_lease_part(w, h)
	var lw: String = sim.lift_blocker()
	var lb := _button(w, "装电梯（%s，三周）" % _yuan(Sim.LIFT_COST), func():
		_confirm("装电梯？", "花费 %s。每层要占掉一间房。以后每月约 ¥%s 维保和电费，电梯会老化，也会坏。%s" % [_yuan(Sim.LIFT_COST), Sim.money(Sim.per_month(Sim.LIFT_WEEK)), "" if h.owned else "\n这是租来的楼，搬走时电梯带不走，也不退钱。"], "开始安装", func():
			sim.start_lift()
			_did()))
	lb.disabled = lw != "" or cash < Sim.LIFT_COST
	_label(w, lw if lw != "" else "3 层以上没有电梯，家庭客会不满，楼越高越严重。", 16, C.MUTED, false, true)


## 在租来的楼里多租房间：先同一层，再往上
func _lease_part(w: Node, h: Dictionary) -> void:
	var x: Dictionary = sim.next_lease(h)
	var why: String = sim.lease_blocker(h)
	if x.is_empty() or not h.build.is_empty():
		_label(w, why, 16, C.MUTED, false, true)
		return
	_label(w, "多租%s（多 %d 间房）" % [Sim.lease_place(x), x.rooms], 18, C.TEXT, true)
	_pair(w, "月租", "%s → %s" % [_yuan(h.rent), _yuan(int(h.rent) + int(x.rent))])
	_pair(w, "押金（两个月，搬走时退）", _yuan(x.deposit))
	_pair(w, "装修（和现在同一档）" if int(h.grade) > 0 else "装修（按廉价档的造价）", _yuan(x.fit))
	_pair(w, "床单毛巾", _yuan(x.linen))
	_pair(w, "工期", "%d 天，前 %d 天免租" % [x.days, x.free] if x.free < x.days else "%d 天，装修期间免租" % x.days)
	var go := _button(w, "租下来（%s）" % _yuan(x.cost), func():
		var after := h.duplicate()
		after.rooms = int(h.rooms) + int(x.rooms)
		_confirm("多租%s？" % Sim.lease_place(x), "现在付 %s，其中押金 %s 搬走时退。装修 %d 天，原来的房间照常营业。以后每月多付 %s 租金。\n%s%s" % [_yuan(x.cost), _yuan(x.deposit), x.days, _yuan(x.rent), Sim.staff_for(after), "人不够，装好了也不能开放。" if not Sim.has_min_staff(after) else ""], "签约", func():
			sim.lease_more()
			_did()))
	go.disabled = why != ""
	_label(w, why if why != "" else ("每层都租满了，现在可以往上租。" if x.up else "先租同一层，每层都租满了再往上租。") + "不用买楼。", 16, C.MUTED, false, true)


## 自己的楼：加盖一层
func _floor_part(w: Node, h: Dictionary, cash: float) -> void:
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


func _tab_reviews(v: Node, w: Node) -> void:
	var h: Dictionary = sim.player()
	_pair(v, "近 90 天评分", "暂无" if h.reviews.is_empty() else "%.2f" % sim.rating(h), C.AMBER, true)
	_label(v, "不是每位客人都写评价。" + ("破旧的店，客人很少写。" if int(h.grade) == 0 else "不满意的和特别满意的更爱写。"), 15, C.MUTED, false, true)
	if h.quotes.is_empty():
		_label(v, "上一任已停业，近 90 天没有旧评价；开业后才会慢慢有客人评价。" if (Sim.LOTS[int(h.lot)].get("closed", false) and int(sim.s.day) - int(h.opened) < 90) else "还没有客人写评价", 19, C.MUTED, false, true)
	for q in h.quotes:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _box(C.RAISED, 8, 12))
		v.add_child(p)
		var c := _col(p)
		c.add_theme_constant_override("separation", 2)
		var when: String = "上一任" if q.get("old", false) else "第 %d 周%s" % [int(q.day) / 7 + 1, Sim.WEEKDAY[int(q.day) % 7]]
		_label(c, "%d 分 · %s · %s" % [q.stars, Sim.SEG_NAME[q.seg], when], 16, C.GREEN if q.stars >= 4 else (C.AMBER if q.stars == 3 else C.RED))
		_label(c, q.text, 19, C.TEXT, false, true)
	_star_part(w, h)
	w.add_child(HSeparator.new())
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


## 评星：选一个星级，看每条要求做到没有，都做到了就能申请
func _star_part(w: Node, h: Dictionary) -> void:
	_pair(w, "酒店星级", "★".repeat(int(h.star)) if int(h.star) > 0 else "还没有星级", C.AMBER, true)
	if int(h.star) > 0:
		_label(w, "每年复核，还有 %d 周到期。" % int(ceil((int(h.star_day) + Sim.STAR_VALID - int(sim.s.day)) / 7.0)), 16, C.MUTED)
	_choices(w, ["三星", "四星", "五星"], star_pick - 3, func(i: int):
		star_pick = i + 3
		_did())
	for c in sim.star_checks(h, star_pick):
		_pair(w, ("✓ " if c.ok else "✗ ") + c.text, c.now, C.GREEN if c.ok else C.RED)
	var x: Dictionary = Sim.STARS[star_pick]
	var why: String = sim.star_blocker(h, star_pick)
	_button(w, "申请 %d 星（¥%s，约一个月）" % [star_pick, Sim.money(x.fee)] if why == "" else why, func():
		_confirm("申请 %d 星？" % star_pick, "花费 ¥%s，%d 天后来检查。检查当天有一条没达标就不通过，钱不退。" % [Sim.money(x.fee), Sim.STAR_DAYS], "申请", func():
			sim.apply_star(star_pick)
			_did())).disabled = why != ""
	_label(w, "评上后，合理房价高 %d%%。涨到合理价，选你的客人还能多约 %d%%；不涨价，客人更多。来签协议的公司也更多。" % [int(round(x.price * 100)), int(round((exp(x.pull) - 1.0) * 100))], 16, C.GREEN, false, true)


func _days_until(period: int, start: int) -> int:
	var age := int(sim.s.day) - start
	return period - age % period


func _tab_ledger(v: Node, w: Node) -> void:
	_label(v, "公司接下来的付款", 20, C.AMBER, true)
	var due: Array = []
	var many: bool = sim.mine().size() > 1
	var waiting: float = sim.receivable_total(sim.s.co)
	for o in sim.own():
		var tag: String = sim.place(o) if many else ""
		waiting += sim.receivable_total(o)
		if not o.owned:
			due.append([maxi(int(o.free_days) - int(sim.s.day) + int(o.opened), _days_until(30, int(o.opened)) + 30 * int(o.prepaid)), tag + "租金", float(o.rent)])
		var days := _days_until(14, int(o.opened))
		if Sim.began(o):
			due.append([days, tag + "工资", float(o.wages_due) + Sim.wages_week(o) / 7.0 * days])
	if not sim.s.co.loans.is_empty():
		due.append([_days_until(30, int(sim.s.co.founded)), "还贷款", sim.loans_due()])
	due.sort_custom(func(a, b): return a[0] < b[0])
	for x in due.slice(0, 8):
		_pair(v, x[1], "%d 天后付约 %s" % [x[0], _yuan(x[2])])
	_pair(v, "还没到账的企业账款", _yuan(waiting))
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
	_button(v, "全部转让，结束这一局", func():
		_confirm("全部转让？", "你会带着 %s 离开，这一局就此结束，不能反悔。" % _yuan(sim.sale_value()), "转让", func():
			sim.retire()
			show_over()))
	var books: Array = sim.s.co.books
	var now: float = sim.company_month()
	_label(w, "每个月的利润", 20, C.AMBER, true)
	_pair(w, "%d 月到今天" % Sim.month_of(maxi(0, int(sim.s.day) - 1)), _yuan(now), C.GREEN if now >= 0 else C.RED, true)
	if books.is_empty():
		_label(w, "第一个月结束后，这里会列出每个月的利润，点开能看收支。", 17, C.MUTED, false, true)
		return
	var total := 0.0
	for b in books:
		total += float(b.rec.profit)
	_pair(w, "以前 %d 个月合计" % books.size(), _yuan(total), C.GREEN if total >= 0 else C.RED, true)
	var shown := books.size() - 1 if book_open == -1 else book_open
	for i in range(books.size() - 1, -1, -1):
		_month_row(w, books[i], i == shown, func():
			book_open = -2 if i == shown else i
			show_manage(tab))
		if i == shown:
			_month_report(w, books[i])


## 一个月一行：左边是月份，右边是利润，点一下展开或收起
func _month_row(v: Node, b: Dictionary, shown: bool, action: Callable) -> void:
	var row := _button(v, "%s 第 %d 年 %d 月" % ["▾" if shown else "▸", b.year, b.month], action)
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var p: float = b.rec.profit
	var l := _label(row, _yuan(p), 20, C.GREEN if p >= 0 else C.RED, true)
	l.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	l.offset_right = -14
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = MOUSE_FILTER_IGNORE


func _month_report(v: Node, b: Dictionary) -> void:
	_pair(v, "入住 %d%%，平均房价 ¥%d" % [int(round(b.rec.occ * 100)), int(b.rec.adr)], "评分 %.1f" % b.rec.rating)
	_profit_table(v, b.sum)
	if b.by.size() > 1:
		_label(v, "各家店的利润", 18, C.AMBER, true)
		for x in b.by:
			_pair(v, x.name, _yuan(x.profit), C.GREEN if x.profit >= 0 else C.RED)


func _profit_table(v: Node, w: Dictionary) -> void:
	_pair(v, "房费收入", _yuan(w.revenue), C.GREEN)
	if float(w.fees) >= 1.0:
		_pair(v, "代管的管理费", _yuan(w.fees), C.GREEN)
	for x in [["平台佣金", w.commission], ["会员折扣和推广", w.promo], ["工资", w.wages], ["租金、房产税和保险" if sim.own().any(func(o): return o.owned) else "租金", w.rent], ["布草和用品", w.supplies], ["水电", w.utilities], ["保养材料", w.maint], ["系统、保险、电梯、设施", w.fixed], ["贷款利息", w.interest], ["一次性支出", w.other]]:
		if float(x[1]) >= 1.0:
			_pair(v, x[0], _yuan(-float(x[1])))
	var p: float = sim.week_profit(w)
	_pair(v, "利润", _yuan(p), C.GREEN if p >= 0 else C.RED, true)
	if float(w.capex) >= 1.0:
		_pair(v, "另外：扩建和电梯投资", _yuan(-float(w.capex)))
	if absf(w.deals) >= 1.0:
		_pair(v, "另外：买卖资产和转让分店", _yuan(w.deals))


func _tab_bank(v: Node, w: Node) -> void:
	var h: Dictionary = sim.player()
	var co: Dictionary = sim.s.co
	var cash: float = sim.live_cash({})
	_label(v, "贷款", 20, C.AMBER, true)
	if co.loans.is_empty():
		_label(v, "现在没有贷款", 19, C.MUTED)
	for i in co.loans.size():
		var x: Dictionary = co.loans[i]
		_pair(v, "%s，%d 年，%s %.1f%%" % [x.name, x.term / 12, "固定" if x.fixed else "浮动", x.rate * 100.0], "还欠 %s" % _yuan(x.left))
		_pair(v, "下次还 %s%s" % [_yuan(Sim.loan_due(x)), "，到期还本金" if x.fixed and int(x.months) > 1 else ""], "还剩 %d 个月" % x.months)
		_act_button(v, "提前还清", func():
			sim.repay(i)
			_did()).disabled = cash < float(x.left)
	if not co.loans.is_empty():
		_pair(v, "偿债能力（近 90 天）", "%.2f" % co.dscr if co.dscr != 0.0 else "还没考核", C.RED if co.dscr != 0.0 and co.dscr < Sim.DSCR_MIN else C.GREEN, true)
		_label(v, "每月考核一次。连续两个月低于 1.2，银行收回贷款，游戏结束。", 16, C.MUTED, false, true)
	v.add_child(HSeparator.new())
	var line: int = sim.credit_line(loan_months)
	if Sim.TERMS.any(func(m): return sim.credit_line(m) > 0):  # 都借不到就不用选
		_label(v, "借多久", 18, C.TEXT)
		_choices(v, Sim.TERMS.map(func(m): return "%d 年" % (m / 12)), Sim.TERMS.find(loan_months), func(i):
			loan_months = Sim.TERMS[i]
			show_manage(tab))
	_pair(v, "还能借", _yuan(line), C.TEXT, true)
	if line <= 0:
		_label(v, "要先经营满 13 周，而且有稳定的利润，银行才肯借。" if sim.s.history.size() < 13 else "按现在的利润和负债，银行不肯再借。", 16, C.MUTED, false, true)
	else:
		loan_amount = clampi(loan_amount, 10000, line)
		var rate: float = sim.loan_rate(loan_months)
		var once: bool = loan_months == Sim.TERMS[0]
		_step_row(v, "借多少", "每月约还 %s" % _yuan(loan_amount * rate / 12.0 if once else Sim.monthly_payment(loan_amount, rate, loan_months)), "%d 万" % (loan_amount / 10000), loan_amount > 10000, loan_amount < line,
			func():
				loan_amount -= 10000
				show_manage(tab),
			func():
				loan_amount += 10000
				show_manage(tab))
		_act_button(v, "借 %d 万，%s利率 %.1f%%" % [loan_amount / 10000, "固定" if once else "浮动", rate * 100.0], func():
			sim.borrow(loan_amount, loan_months)
			_did())
		_label(v, "每月只还利息，满一年要一次还清本金。利率不变。" if once else "每月还本金和利息。利率每年按当时的基准调一次。", 16, C.MUTED, false, true)

	_label(w, "买下%s这栋楼" % Sim.LOTS[h.lot].area, 20, C.AMBER, true)
	var price: float = sim.building_value(h)
	if h.managed:
		_label(w, "这是业主的楼，不能买。", 17, C.MUTED)
	elif h.owned:
		_pair(w, "现在的市价", _yuan(price))
	else:
		_pair(w, "楼价", _yuan(price))
		_pair(w, "首付三成，押金可抵", _yuan(sim.cash_to_buy(h)))
		for months in Sim.BUY_TERMS:
			_pair(w, "每月还款（%d 年）" % (months / 12), _yuan(Sim.monthly_payment(price * Sim.MORTGAGE_LTV, sim.loan_rate(months, true), months)))
		_pair(w, "现在的月租", _yuan(h.rent))
		var r2 := _row(w)
		for months in Sim.BUY_TERMS:
			var b := _button(r2, "买，贷 %d 年 %.1f%%" % [months / 12, sim.loan_rate(months, true) * 100.0], func():
				_confirm("买下整栋楼？", "首付 %s，其余贷款 %d 年。以后不用交租，扩建改成加盖。" % [_yuan(sim.cash_to_buy(h)), months / 12], "买下", func():
					sim.buy_building(months)
					_did()))
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			b.disabled = not sim.can_buy(h, 1.0, months) or cash < sim.cash_to_buy(h)
		_label(w, "利率是浮动的，每年按当时的基准调一次。", 16, C.MUTED, false, true)
		var why: String = sim.buy_blocker(h, 1.0, Sim.BUY_TERMS[1])
		if why == "":
			why = sim.buy_blocker(h, 1.0, Sim.BUY_TERMS[0])
		if why != "":
			_label(w, why, 16, C.MUTED, false, true)
	w.add_child(HSeparator.new())
	_label(w, "买来的破产资产", 20, C.AMBER, true)
	if sim.s.assets.is_empty():
		_label(w, "现在没有。有公司破产时会弹出卡片，经济差的时候更多。", 16, C.MUTED, false, true)
	for a in sim.s.assets:
		var kind: Dictionary = Sim.DEALS[a.asset]
		var gain: float = sim.asset_value(a) - float(a.cost)
		_pair(w, "%s，买价 %s" % [kind.name, _yuan(a.cost)], "约值 %s" % _yuan(sim.asset_value(a)), C.GREEN if gain >= 0 else C.RED, true)
		if a.bad:
			_label(w, "有问题：%s" % kind.bad, 16, C.RED, false, true)
		var r3 := _row(w)
		var wait: float = sim.selling_left(a.id)
		var sell := _act_button(r3, "正在卖，还要 %d 天" % int(ceil(wait)) if wait >= 0.0 else "挂牌卖（%d 天）" % kind.days, func():
			sim.sell_asset(a.id)
			_did())
		sell.disabled = wait >= 0.0
		sell.size_flags_horizontal = SIZE_EXPAND_FILL
		_act_button(r3, "急售，马上拿 %s" % _yuan(sim.asset_value(a) * Sim.RUSH_SALE), func():
			sim.rush_asset(a.id)
			_did()).size_flags_horizontal = SIZE_EXPAND_FILL
	w.add_child(HSeparator.new())
	_label(w, "经济信号", 20, C.AMBER, true)
	for x in sim.signals():
		var word := "很旺" if x.level > 0.5 else ("偏旺" if x.level > 0.15 else ("平稳" if x.level > -0.15 else ("偏冷" if x.level > -0.5 else "很冷")))
		var trend := "比两个月前好" if x.change > 0.2 else ("比两个月前差" if x.change < -0.2 else "变化不大")
		_pair(w, x.name, "%s，%s" % [word, trend], C.GREEN if x.level > 0.15 else (C.RED if x.level < -0.15 else C.TEXT))
	_pair(w, "银行基准利率", "%.1f%%" % (sim.base_rate(int(sim.s.day)) * 100.0))
	_label(w, "差旅预算大约提前两个月反映经济变化，但不一定准。经济变差时，客人变少，楼价也会跌。", 16, C.MUTED, false, true)


## 所有的店，开分店，代管
func _tab_company(v: Node, w: Node) -> void:
	var list: Array = sim.mine()
	_label(v, "你管的店（%d 家）" % list.size(), 20, C.AMBER, true)
	for h in list:
		_hotel_card(v, h)
	_label(w, "公司", 20, C.AMBER, true)
	_pair(w, "现金", _yuan(sim.live_cash({})), C.TEXT, true)
	_pair(w, "欠银行", _yuan(sim.debt()))
	_pair(w, "净资产", _yuan(sim.net_worth()))
	if not sim.s.co.books.is_empty():
		var p: float = sim.s.co.books[-1].rec.profit
		_pair(w, "上个月合计利润", _yuan(p), C.GREEN if p >= 0 else C.RED)
	_pair(w, "商誉", "%d / 100" % int(sim.s.credit))
	w.add_child(HSeparator.new())
	_label(w, "开分店", 20, C.AMBER, true)
	_button(w, "再租一栋楼", _start_expand, true)
	_shortage_note(w)
	_label(w, "分档：0–8 人不用店长，9–18 人 1 位，19–32 人 2 位，33–50 人 3 位，51–72 人 4 位，73–94 人 5 位，之后每多 22 人加 1 位。店长不够也能开业，但没有店长的店会变乱，超出越多越乱。廉价小店前台自己能看店，不受影响。同一个区域开得越多，每家分到的客人越少；所有自己的店共用一个钱包，一家亏钱会拖累全部。", 16, C.MUTED, false, true)
	w.add_child(HSeparator.new())
	_label(w, "替业主管酒店", 20, C.AMBER, true)
	_label(w, "经营满半年，平均评分到 3.6 左右（廉价店 3.4，破旧店不看评分），就会有业主找上门，弹出卡片。钱由业主出，你只拿管理费，最多 %d 家。" % Sim.MANAGED_MAX, 16, C.MUTED, false, true)


func _hotel_card(v: Node, h: Dictionary) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(C.PANEL.darkened(0.3), 8, 12))
	v.add_child(p)
	var c := _col(p)
	c.add_theme_constant_override("separation", 4)
	_pair(c, "%s · %s，%d 间房" % [Sim.LOTS[h.lot].area, h.sign, h.rooms], "营业中" if h.open else ("装修中" if h.bare else "没营业"), C.GREEN if h.open else C.RED, true)
	if h.books.is_empty():
		_label(c, "第一个月还没结束", 17, C.MUTED)
	else:
		var rec: Dictionary = h.books[-1].rec
		_pair(c, "上个月入住 %d%%，评分 %.1f" % [int(round(rec.occ * 100)), sim.rating(h)], _yuan(rec.profit), C.GREEN if rec.profit >= 0 else C.RED)
	_pair(c, "店长", ("没有，你亲自管" if Sim.needs_manager(h) else "不用，前台自己看店") if h.mgr.is_empty() else h.mgr.name)
	_pair(c, "员工心情 %d，%s" % [int(h.mood), Sim.mood_tier(h.mood).name], "%d 星" % h.star if int(h.star) > 0 else "没有星级", C.TEXT if float(h.mood) >= Sim.MOOD_BAD else C.RED)
	var today := int(sim.s.day)
	if h.managed:
		_pair(c, "业主：%s" % h.deal.who, "收入的 %.1f%% + 利润的 %d%%" % [h.deal.base * 100.0, int(round(h.deal.bonus * 100))])
		_pair(c, "合同", "还剩 %d 周" % int(ceil((int(h.deal.until) - today) / 7.0)))
	elif int(h.leave) >= 0:
		_pair(c, "要交楼", "还有 %d 天" % (int(h.leave) - today + 1), C.RED)
	elif not h.owned:
		_pair(c, "租约", "还剩 %d 周" % int(ceil((int(h.lease_end) - today) / 7.0)))
	var r := _row(c)
	_button(r, "去看看", func():
		sim.s.sel = int(h.id)
		show_hotel()).size_flags_horizontal = SIZE_EXPAND_FILL
	if h.managed:
		var quit := _button(r, "不再代管", func():
			_confirm("不再代管？", "合同马上结束，结清管理费。商誉会降一点。", "结束", func():
				sim.quit_managed(h)
				_did()))
		quit.size_flags_horizontal = SIZE_EXPAND_FILL
		quit.disabled = sim.mine().size() < 2
	elif sim.own().size() > 1:
		var got: float = sim.transfer_value(h)
		var sell := _button(r, "转让，拿回 %s" % _yuan(got), func():
			_confirm("转让%s店？" % sim.place(h), "到手 %s，包括转让费和押金。员工和设备都留给接手的人，不能反悔。" % _yuan(got), "转让", func():
				sim.transfer(h)
				_did()))
		sell.size_flags_horizontal = SIZE_EXPAND_FILL
		sell.disabled = float(sim.s.co.cash) + got < 0.0
		if Sim.sell_blocker(h) != "":
			sell.disabled = true
			_label(c, Sim.sell_blocker(h) + "。", 16, C.AMBER, false, true)


func show_over() -> void:
	delete_save()
	_clear()
	_hide_event()
	var fine: bool = sim.s.over in ["retired", "closed"]
	sfx.play("good" if fine else "bad")
	var h := _row(screen)
	h.add_theme_constant_override("separation", 40)
	var a := _col(h, true)
	_gap(a)
	_label(a, {"retired": "转让离场", "bankrupt": "破产", "foreclosed": "银行收回", "closed": "关门离场"}[sim.s.over], 52, C.AMBER if fine else C.RED, true)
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
	_label(pv, "这一路" if fine else "复盘：钱是怎么变少的", 26, C.TEXT, true)
	var worst: Array = sim.s.history.duplicate()
	worst.sort_custom(func(x, y): return x.profit < y.profit)
	_label(pv, "亏得最多的几周", 20, C.AMBER, true)
	for rec in worst.slice(0, 3):
		if rec.profit < 0:
			_pair(pv, "第 %d 周：入住 %d%%，均价 ¥%d" % [rec.week, int(rec.occ * 100), int(rec.adr)], _yuan(rec.profit), C.RED)
	_label(pv, "关键节点", 20, C.AMBER, true)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.scroll_deadzone = 12
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pv.add_child(scroll)
	var list := _col(scroll)
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	for n in sim.s.timeline.slice(-30):
		_label(list, "第 %d 周  %s" % [n.week, n.text], 18, C.TEXT, false, true)
