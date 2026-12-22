extends Control
## 界面。只读 sim 的状态、调用 sim 的操作，不含经营规则。
const C = preload("res://ui/palette.gd")
const Sim = preload("res://sim/sim.gd")
const Sfx = preload("res://ui/sfx.gd")
const BuildingView = preload("res://ui/building_view.gd")
const MapView = preload("res://ui/map_view.gd")
const ForecastView = preload("res://ui/forecast_view.gd")
const LineView = preload("res://ui/line_view.gd")
const TABS := ["经营", "预测", "设施", "口碑", "账本"]
const MAINT_NAME := ["不保养", "普通", "好保养"]

var save_path := "user://save.dat"
var settings_path := "user://settings.cfg"
var sim = Sim.new()
var sfx
var draft: Dictionary = {}
var tab := 0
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
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and overlay == null:
		if not sim.s.is_empty() and sim.s.over == "" and not sim.s.hotels.is_empty():
			save_game()
		show_title()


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
	f.store_var({"s": sim.s, "draft": draft})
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
	draft = data.draft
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
	var h := _row(screen)
	h.add_theme_constant_override("separation", 40)
	var left := _col(h, true)
	_gap(left)
	_label(left, "Hotel Master", 64, C.AMBER, true)
	_label(left, "租一栋小楼，在真实的规则下活下来。", 24, C.TEXT)
	_label(left, "一回合是一周。没有时间压力，也不能回档。", 20, C.MUTED)
	var space := Control.new()
	space.custom_minimum_size.y = 24
	left.add_child(space)
	if load_game() and sim.s.over == "":
		var go := _button(left, "继续：第 %d 周，现金 %s" % [sim.week_no(), _yuan(sim.player().cash)], _resume, true)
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
	art.show_hotel({"rooms": 12, "floors": 3, "occupied": 7, "dirty": 7, "open": true, "reno": 0}, 3)


## 继续游戏。如果退出时停在事件上，要把事件重新弹出来
func _resume() -> void:
	show_hotel()
	if not sim.s.event.is_empty():
		_show_event()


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
		draft = sim.player().policy.duplicate()
		tab = 0
		save_game()
		show_hotel(), true, "good").size_flags_horizontal = SIZE_EXPAND_FILL


# ---------- 主界面 ----------

func _kpi(parent: Node, title: String, value: String, note: String, color := C.TEXT) -> void:
	var p := PanelContainer.new()
	p.size_flags_horizontal = SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", _box(C.PANEL, 10, 10))
	parent.add_child(p)
	var v := _col(p)
	v.add_theme_constant_override("separation", 0)
	_label(v, title, 16, C.MUTED)
	var r := _row(v)
	_label(r, value, 28, color, true)
	var n := _label(r, note, 16, C.MUTED)
	n.size_flags_vertical = SIZE_SHRINK_END


func show_hotel() -> void:
	_clear()
	var h: Dictionary = sim.player()
	var last: Dictionary = sim.s.history[-1] if not sim.s.history.is_empty() else {}
	var root := _col(screen)
	var top := _row(root)
	_kpi(top, "第 %d 周 · %s" % [sim.week_no(), Sim.LOTS[h.lot].area], "营业中" if h.open else "未营业", "翻修还有 %d 天" % h.reno if h.reno > 0 else "", C.GREEN if h.open else C.RED)
	_kpi(top, "现金", _yuan(h.cash), "上周 %s" % _yuan(last.profit) if not last.is_empty() else "", C.RED if h.cash < 15000 else C.TEXT)
	_kpi(top, "入住率", "%d%%" % int(round(last.occ * 100)) if not last.is_empty() else "—", "均价 ¥%d" % int(last.adr) if not last.is_empty() else "上周")
	_kpi(top, "评分", "%.1f" % sim.rating(h), "近 90 天")

	var mid := _row(root)
	mid.size_flags_vertical = SIZE_EXPAND_FILL
	var left := _col(mid, true)
	var view := BuildingView.new()
	view.size_flags_vertical = SIZE_EXPAND_FILL
	view.clip_contents = true
	left.add_child(view)
	view.show_hotel(h, int(sim.s.day))
	for text in _live_warnings().slice(0, 3):
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _box(Color("4a2a2c"), 8, 10))
		left.add_child(p)
		_label(p, text, 18, Color("ffd2c8"), false, true)

	var right := PanelContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.size_flags_vertical = SIZE_EXPAND_FILL
	mid.add_child(right)
	var rv := _col(right)
	var tabs := _row(rv)
	tabs.add_theme_constant_override("separation", 6)
	for i in TABS.size():
		var b := _button(tabs, TABS[i], func():
			tab = i
			show_hotel(), i == tab)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rv.add_child(scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 14)
	scroll.add_child(pad)
	var body := _col(pad)
	[_tab_rules, _tab_forecast, _tab_facility, _tab_reviews, _tab_ledger][tab].call(body)

	var foot := _row(root)
	_button(foot, "菜单", func():
		save_game()
		show_title())
	var cost := _staff_change_cost()
	_label(foot, "招聘和遣散费 %s，结束本周时支付" % _yuan(cost) if cost > 0 else "", 18, C.AMBER).size_flags_vertical = SIZE_SHRINK_CENTER
	_gap(foot)
	if not h.open:
		var ready := _draft_can_open()
		var ob := _button(foot, "开业", _open, ready, "open")
		ob.disabled = not ready
		ob.custom_minimum_size.x = 180
	var end := _button(foot, "结束本周", _end_week, h.open)
	end.custom_minimum_size.x = 220


## 实时警告：没开业的提示要跟着草稿变
func _live_warnings() -> Array:
	var h: Dictionary = sim.player()
	var out: Array = []
	if not h.open:
		var need := Sim.min_cleaners(h)
		if _draft_can_open():
			out.append("人手够了，可以开业。不开业没有收入，租金照付。")
		else:
			out.append("还不能开业：至少要前台 1 人、客房 %d 人。租金照付。" % need)
	var saved: Array = sim.s.last_report.get("warnings", [])
	for w in saved:
		if not str(w).begins_with("酒店没有营业"):
			out.append(w)
	return out


func _draft_can_open() -> bool:
	return int(draft.desk) >= 1 and int(draft.cleaners) >= Sim.min_cleaners(sim.player())


func _staff_change_cost() -> int:
	var p: Dictionary = sim.player().policy
	var total := 0
	for d in [int(draft.cleaners) - int(p.cleaners), int(draft.desk) - int(p.desk), Sim.techs(draft) - Sim.techs(p)]:
		total += d * Sim.HIRE_COST if d > 0 else -d * Sim.FIRE_COST
	return total


func _open() -> void:
	sim.set_policy(draft)
	sim.open_hotel()
	save_game()
	show_hotel()


func _stepper(parent: Node, key: String, title: String, hint: String, value: String, step: int, lo: int, hi: int) -> void:
	var r := _row(parent)
	var v := _col(r)
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.size_flags_vertical = SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", 0)
	_label(v, title, 20)
	_label(v, hint, 15, C.MUTED, false, true)
	var change := func(delta: int):
		draft[key] = clampi(int(draft[key]) + delta, lo, hi)
		save_game()
		show_hotel()
	var minus := _button(r, "−", func(): change.call(-step))
	minus.disabled = int(draft[key]) <= lo
	var l := _label(r, value, 22, C.TEXT, true)
	l.custom_minimum_size.x = 92
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_vertical = SIZE_SHRINK_CENTER
	var plus := _button(r, "+", func(): change.call(step))
	plus.disabled = int(draft[key]) >= hi


func _tab_rules(v: Node) -> void:
	var h: Dictionary = sim.player()
	var fair := int(sim.fair_price(h))
	_stepper(v, "weekday", "平日房价", "周日到周四。合理价约 ¥%d，上限 ¥%d" % [fair, Sim.LOTS[h.lot].cap], "¥%d" % draft.weekday, 5, 80, 900)
	_stepper(v, "weekend", "周末房价", "周五和周六", "¥%d" % draft.weekend, 5, 80, 900)
	_stepper(v, "surge", "快满房时涨价", "预测入住率超过 85% 时", "+%d%%" % draft.surge, 5, 0, 50)
	_stepper(v, "discount", "冷清时降价", "预测入住率低于 50% 时", "−%d%%" % draft.discount, 5, 0, 40)
	_stepper(v, "overbook", "超售", "多卖一些，抵消订了不来的客人", "%d%%" % draft.overbook, 5, 0, 15)
	_stepper(v, "desk", "前台", "至少 1 人，每周 ¥%s" % Sim.money(Sim.DESK_WEEK), "%d 人" % draft.desk, 1, 0, 1)
	_stepper(v, "cleaners", "客房员工", "至少 %d 人，每人每周 ¥%s，疲劳 %d" % [Sim.min_cleaners(h), Sim.money(Sim.CLEANER_WEEK), int(h.fatigue)], "%d 人" % draft.cleaners, 1, 0, 6)
	var upkeep: int = Sim.MAINT_COST[draft.maint] * int(h.rooms) + Sim.techs(draft) * Sim.TECH_WEEK
	_stepper(v, "maint", "日常保养", "每周 ¥%s%s。只能让房子旧得慢" % [Sim.money(upkeep), "，含 1 名维修工" if Sim.techs(draft) > 0 else ""], MAINT_NAME[draft.maint], 1, 0, 2)


func _tab_forecast(v: Node) -> void:
	var h: Dictionary = sim.player()
	# 用还没生效的草稿规则试算，看完立刻还原
	var old_policy: Dictionary = h.policy
	var old_open: bool = h.open
	h.policy = draft
	h.open = true
	var rows: Array = []
	for i in 7:
		var d := int(sim.s.day) + i
		var f: Dictionary = sim.forecast(h, d)
		rows.append({"occ": f.occ, "low": f.low, "high": f.high, "price": sim.price_on(h, d), "label": Sim.WEEKDAY[d % 7], "hot": f.occ > 0.85, "cold": f.occ < 0.5})
	h.policy = old_policy
	h.open = old_open
	_label(v, "下周入住预测" if h.open else "如果现在开业的入住预测", 22, C.TEXT, true)
	var chart := ForecastView.new()
	chart.custom_minimum_size.y = 250
	chart.rows = rows
	v.add_child(chart)
	_label(v, "黄色会自动涨价，红色会自动降价。竖线是误差范围。", 16, C.MUTED, false, true)
	_label(v, "城市活动", 22, C.TEXT, true)
	var ev: Array = sim.upcoming_events(28)
	if ev.is_empty():
		_label(v, "未来四周没有大事", 19, C.MUTED)
	for e in ev:
		var wait := int(e.start) - int(sim.s.day)
		var who: String = "所有客人" if e.seg == "all" else Sim.SEG_NAME[e.seg]
		_pair(v, "%s（%s%s）" % [e.name, who, "变多" if e.mult > 1.0 else "变少"], "%d 天后，%s" % [wait, Sim.WEEKDAY[int(e.start) % 7]] if wait > 0 else "正在进行", C.GREEN if e.mult > 1.0 else C.RED)
	_label(v, "对手", 22, C.TEXT, true)
	var o: Dictionary = sim.rival()
	if o.is_empty():
		_label(v, "对手已经关门，暂时没有竞争", 19, C.MUTED)
	else:
		_pair(v, "%s（%s，%s）" % [o.name, Sim.LOTS[o.lot].area, Sim.RIVAL_TYPES[o.type]], "%d 间房" % o.rooms)
		_pair(v, "平日 / 周末房价", "¥%d / ¥%d" % [o.policy.weekday, o.policy.weekend])
		_pair(v, "评分", "%.1f" % sim.rating(o))


func _bar(parent: Node, value: float, color: Color) -> void:
	var b := ProgressBar.new()
	b.value = value
	b.show_percentage = false
	b.custom_minimum_size.y = 14
	b.add_theme_stylebox_override("background", _box(C.RAISED, 7, 0))
	b.add_theme_stylebox_override("fill", _box(color, 7, 0))
	parent.add_child(b)


func _tab_facility(v: Node) -> void:
	var h: Dictionary = sim.player()
	_pair(v, "房间状态", "%d / 100" % int(h.cond), C.TEXT, true)
	_bar(v, h.cond, C.GREEN if h.cond >= 65 else (C.AMBER if h.cond >= 50 else C.RED))
	_label(v, "房子会一直变旧，保养只能让它慢一点。要变新只能翻修。", 17, C.MUTED, false, true)
	var cost: int = sim.renovation_cost(h)
	var rb := _button(v, "翻修全部房间（%s，两周）" % _yuan(cost), func():
		_confirm("开始翻修？", "花费 %s。工期两周，期间一半房间不能卖，住客会嫌吵。完工后房间状态变成 %d。" % [_yuan(cost), int(Sim.RENO_COND)], "开始翻修", func():
			sim.renovate()
			save_game()
			show_hotel()))
	rb.disabled = h.reno > 0 or h.cash < cost
	v.add_child(HSeparator.new())
	var seen: bool = int(h.known_wear) >= 0
	_pair(v, "热水设备老化", "%d / 100（第 %d 周检查）" % [h.known_wear, int(h.known_wear_day) / 7 + 1] if seen else "不知道，要请人检查", C.TEXT, true)
	if seen:
		_bar(v, h.known_wear, C.GREEN if h.known_wear < 45 else (C.AMBER if h.known_wear < 60 else C.RED))
	_label(v, "超过 60 就随时可能坏，急修要 ¥9,000。", 17, C.MUTED, false, true)
	var r := _row(v)
	var ib := _button(r, "请人检查（¥%s）" % Sim.money(Sim.INSPECT_COST), func():
		sim.inspect()
		save_game()
		show_hotel())
	ib.size_flags_horizontal = SIZE_EXPAND_FILL
	ib.disabled = h.cash < Sim.INSPECT_COST
	var sb := _button(r, "保养设备（¥%s）" % Sim.money(Sim.SERVICE_COST), func():
		sim.service()
		save_game()
		show_hotel())
	sb.size_flags_horizontal = SIZE_EXPAND_FILL
	sb.disabled = h.cash < Sim.SERVICE_COST


func _tab_reviews(v: Node) -> void:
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


func _days_until(period: int) -> int:
	var age := int(sim.s.day) - int(sim.player().opened)
	return period - age % period


func _tab_ledger(v: Node) -> void:
	var h: Dictionary = sim.player()
	_label(v, "接下来的付款", 22, C.TEXT, true)
	_pair(v, "租金", "%d 天后付 %s" % [_days_until(30), _yuan(h.rent)])
	var days := _days_until(14)
	_pair(v, "工资", "%d 天后付约 %s" % [days, _yuan(float(h.wages_due) + Sim.wages_week(h) / 7.0 * days)])
	_pair(v, "还没到账的企业账款", _yuan(sim.receivable_total(h)))
	var low: Dictionary = sim.cash_low_point()
	_pair(v, "未来 35 天现金最低", "%s（%d 天后）" % [_yuan(low.cash), low.days], C.RED if low.cash < 0 else C.GREEN)
	var cash: Array = []
	for rec in sim.s.history:
		cash.append(float(rec.cash))
	if cash.size() >= 2:
		_label(v, "每周末的现金", 22, C.TEXT, true)
		var line := LineView.new()
		line.custom_minimum_size.y = 110
		line.values = cash
		v.add_child(line)
	if not sim.s.last_report.is_empty():
		_label(v, "上周收支", 22, C.TEXT, true)
		_profit_table(v, sim.s.last_report.week)
	v.add_child(HSeparator.new())
	_pair(v, "净资产", _yuan(sim.net_worth()))
	_pair(v, "转让费（看过去 13 周利润）", _yuan(sim.goodwill()))
	_button(v, "转让酒店，结束这一局", func():
		_confirm("转让酒店？", "你会带着 %s 离开，这一局就此结束，不能反悔。" % _yuan(sim.sale_value()), "转让", func():
			sim.retire()
			show_over()))


func _profit_table(v: Node, w: Dictionary) -> void:
	_pair(v, "房费收入", _yuan(w.revenue), C.GREEN)
	for x in [["平台佣金", w.commission], ["工资", w.wages], ["租金", w.rent], ["布草和用品", w.supplies], ["水电", w.utilities], ["保养材料", w.maint], ["保险和系统", w.fixed], ["一次性支出", w.other]]:
		if float(x[1]) >= 1.0:
			_pair(v, x[0], _yuan(-float(x[1])))
	var p: float = sim.week_profit(w)
	_pair(v, "利润", _yuan(p), C.GREEN if p >= 0 else C.RED, true)


# ---------- 推进一周 ----------

func _end_week() -> void:
	sim.set_policy(draft)
	_after(sim.advance())


func _after(res: String) -> void:
	# 员工可能在事件里离职，草稿要跟上实际人数
	draft = sim.player().policy.duplicate()
	match res:
		"event":
			save_game()
			show_hotel()
			_show_event()
		"week":
			save_game()
			show_hotel()
			_show_report()
		"over":
			show_over()


func _show_event() -> void:
	sfx.play("event")
	var e: Dictionary = sim.s.event
	var v := _modal(660)
	_label(v, "第 %d 周 %s" % [int(e.day) / 7 + 1, Sim.WEEKDAY[int(e.day) % 7]], 18, C.MUTED)
	_label(v, e.title, 30, C.AMBER, true)
	_label(v, e.text, 21, C.TEXT, false, true)
	_label(v, "现金 %s" % _yuan(sim.player().cash), 18, C.MUTED)
	for i in e.options.size():
		_button(v, e.options[i], func():
			close_overlay()
			_after(sim.resolve(i)))


func _show_report() -> void:
	var rep: Dictionary = sim.s.last_report
	var rec: Dictionary = rep.rec
	sfx.play("good" if rec.profit >= 0 else "bad")
	var v := _modal(900)
	_label(v, "第 %d 周周报" % rec.week, 30, C.TEXT, true)
	var cols := _row(v)
	cols.add_theme_constant_override("separation", 36)
	var a := _col(cols, true)
	_profit_table(a, rep.week)
	var b := _col(cols, true)
	_pair(b, "入住率", "%d%%" % int(round(rec.occ * 100)))
	_pair(b, "平均房价", "¥%d" % int(rec.adr))
	_pair(b, "评分", "%.2f" % rec.rating)
	_pair(b, "现金", _yuan(rec.cash), C.RED if rec.cash < 15000 else C.TEXT)
	_label(b, "发生了什么", 20, C.AMBER, true)
	if rep.reasons.is_empty():
		_label(b, "平稳的一周", 18, C.MUTED)
	for x in rep.reasons:
		_label(b, "· " + x, 18, C.TEXT, false, true)
	for x in rep.warnings:
		_label(b, "! " + x, 18, C.RED, false, true)
	_button(v, "开始第 %d 周" % sim.week_no(), close_overlay, true)


func show_over() -> void:
	delete_save()
	_clear()
	sfx.play("good" if sim.s.over == "retired" else "bad")
	var h := _row(screen)
	h.add_theme_constant_override("separation", 40)
	var a := _col(h, true)
	_gap(a)
	_label(a, "转让离场" if sim.s.over == "retired" else "破产", 52, C.AMBER if sim.s.over == "retired" else C.RED, true)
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
	_label(pv, "复盘：钱是怎么变少的" if sim.s.over == "bankrupt" else "这一路", 26, C.TEXT, true)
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
