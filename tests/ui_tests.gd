extends SceneTree
## 界面测试，用真触摸：godot --headless --fixed-fps 60 --path . -s tests/ui_tests.gd -- [屏幕编号 0-2，不填就全跑]
const Sim = preload("res://sim/sim.gd")
const Finger = preload("res://tests/finger.gd")
const PhotoView = preload("res://ui/photo_view.gd")
const MapView = preload("res://ui/map_view.gd")
const HotelView = preload("res://ui/hotel_view.gd")
const SCREENS := [Vector2i(1280, 800), Vector2i(2048, 1536), Vector2i(2400, 1080)]  # 16:10、4:3、长屏
var ui
var f
var failed := 0
var taps := 0
var states := {}


func _init() -> void:
	_run.call_deferred()


func check(ok: bool, what: String, quiet := false) -> void:
	if not ok or not quiet:
		print(("通过  " if ok else "失败  ") + what)
	if not ok:
		failed += 1


func _run() -> void:
	ui = load("res://ui/main.tscn").instantiate()
	ui.save_path = "user://ui_test_%d.dat" % OS.get_process_id()
	ui.settings_path = "user://ui_test_%d.cfg" % OS.get_process_id()
	root.add_child(ui)
	ui.sfx.enabled = false
	f = Finger.new(self, ui)
	_make_states()
	var args := OS.get_cmdline_user_args()
	for i in SCREENS.size():
		if args.is_empty() or int(args[0]) == i:
			root.size = SCREENS[i]
			await f.wait()
			print("== 屏幕 %s" % SCREENS[i])
			await _test_update_gate()
			await _test_new_game()
			await _test_staff()
			await _test_overbook()
			await _test_price_no_limit()
			await _test_steppers()
			await _test_every_button()
			await _test_swipe()
			await _test_speed()
			await _test_pause()
			await _test_kiosk()
			await _test_facilities()
			await _test_home()
			await _test_skip()
			await _test_kit()
			await _test_months()
			await _test_green()
			await _test_company()
			await _test_move_staff()
			await _test_rooms()
			await _test_photos()
			await _test_cities()
			await _test_scroll()
			await _test_rules_order()
			await _test_lease_more()
			await _test_styles()
			await _test_two_kinds()
	await _test_mood_and_stars()
	await _test_promotion()
	ui.delete_save()
	DirAccess.remove_absolute(ui.settings_path)
	print("点了 %d 次，失败 %d 项" % [taps, failed])
	quit(1 if failed else 0)


func tap(c: Control) -> void:
	taps += 1
	await f.tap(c)


func tap_text(text: String) -> void:
	var b: Button = f.find(text)
	check(b != null and not b.disabled, "按钮“%s”可以点" % text, true)
	if b != null:
		await tap(b)


func type_name(text: String) -> void:
	var boxes: Array = ui.find_children("*", "LineEdit", true, false)
	check(not boxes.is_empty(), "签约前有店名输入框", true)
	if boxes.is_empty():
		return
	var box: LineEdit = boxes[0]
	await f.tap(box)
	for c in text:
		var key := InputEventKey.new()
		key.unicode = c.unicode_at(0)
		key.pressed = true
		Input.parse_input_event(key)
		await f.wait(1)


# ---------- 几种局面 ----------

func _make_states() -> void:
	var sim = Sim.new()
	sim.new_game(42)
	sim.choose_lot(0)
	sim.begin_day()
	states["刚签约，没有员工"] = sim.s.duplicate(true)
	sim = Sim.new()
	sim.new_game(42)
	sim.choose_lot(4, {"desk": 1, "cleaners": 2, "tech": 1, "kiosk": true})
	sim.open_hotel()
	for i in 14:
		var r: String = sim.advance()
		while r == "event":
			r = sim.resolve(Sim.default_choice(sim.s.event) if sim.s.event.kind in ["feud"] + Sim.SABOTAGE + Sim.LUCK else 0)  # 辞退了人会不够，要停业
	assert(sim.player().open)
	sim.begin_day()
	sim.s.clock = 0.5
	states["营业 14 周"] = sim.s.duplicate(true)
	sim.s.co.cash = 3000000
	sim.s.event = {"kind": "boiler", "title": "热水设备坏了", "text": "测试", "options": ["修", "凑合修", "不修"], "day": int(sim.s.day) - 1, "t": 0.4}
	for rec in sim.s.history:
		rec.op = 30000.0
	states["有钱，正好出事"] = sim.s.duplicate(true)
	sim.s.event = {}
	sim.player().owned = true
	sim.s.assets = [{"id": 1, "asset": 1, "cost": 150000, "worth": 200000.0, "bad": false}, {"id": 2, "asset": 2, "cost": 600000, "worth": 450000.0, "bad": true}]
	sim.sell_asset(2)
	sim.s.event = {"kind": "deal", "day": int(sim.s.day) - 1, "t": 0.4, "asset": 0, "price": 40000, "fee": 1500, "worth": 60000.0, "bad": false, "title": "一家旅行社破产，低价卖资产", "text": "测试", "options": ["先查", "直接买", "不买"], "need": [1500, 40000, 0]}
	states["楼是自己的"] = sim.s.duplicate(true)
	# 三家店：一家自己管，一家有店长，一家有店长的机场店
	sim.player().owned = false
	sim.s.event = {}
	sim.s.co.cash = 900000
	var who: Dictionary = sim.candidates()[0]
	sim.expand(6, {"desk": 1, "cleaners": 3, "mgr": who, "kiosk": true})
	sim.player().corp = [{"name": "一家设计院", "rooms": 3, "price": 300, "until": int(sim.s.day) + 60}]
	sim.player().gear = {"bed": {"rooms": [0, 1, 2], "day": int(sim.s.day)}}
	sim.expand(5, {"desk": 1, "cleaners": 3, "mgr": sim.candidates()[0], "kiosk": true})
	for i in 3:
		var r: String = sim.advance()
		while r == "event":
			r = sim.resolve(Sim.default_choice(sim.s.event))
	sim.begin_day()
	sim.s.clock = 0.5
	sim.s.event = {}
	sim.s.queue = []
	states["三家店，看有店长的"] = sim.s.duplicate(true)
	sim.s.sel = int(sim.mine()[0].id)
	for back in range(1, 60):  # 房租事件有好几种，这里要房东涨租的
		sim.s.event = sim._lease_offer(sim.mine()[1], int(sim.s.day) - back)
		if sim.s.event.kind == "lease":
			break
	sim.s.event.day = int(sim.s.day) - 1
	sim.s.event.t = 0.4
	states["三家店，房东来谈"] = sim.s.duplicate(true)


## 打开某个局面的某个界面
func open(state: String, screen: String) -> void:
	ui.close_overlay()
	if state != "":
		ui.sim = Sim.new()
		ui.sim.s = states[state].duplicate(true)
	ui.day_seconds = 1000000.0  # 时间几乎不走，变化只可能来自点击
	ui.crew = {}
	ui.build = {}
	ui.expanding = false
	match screen:
		"标题":
			ui.save_game()
			ui.show_title()
		"选楼":
			ui.sim = Sim.new()
			ui.sim.new_game(42)
			ui.picked = 0
			ui.show_city()
		"选员工":
			ui.sim = Sim.new()
			ui.sim.new_game(42)
			ui.picked = 0
			ui.crew = {"desk": 3, "cleaners": 1, "tech": 0, "kiosk": false}
			ui.show_city()
		"选分店": ui._start_expand()
		"选分店员工":
			ui._start_expand()
			ui.crew = {"desk": 3, "cleaners": 1, "tech": 0, "kiosk": false}
			ui.show_city()
		"酒店": ui.show_hotel()
		"结束":
			ui.sim.retire()
			ui.show_over()
		_: ui.show_manage(ui.TABS.find(screen))
	await f.wait(2)


# ---------- 测试 ----------

## 从标题开始，只用手指走到开业
func _test_new_game() -> void:
	ui.delete_save()
	ui.show_title()
	await f.wait()
	await tap_text("新开一局")
	await tap_text("河坊街")
	await tap_text("下一步")
	check(f.find("先起个名字").disabled, "接手店不起名不能往下走")
	await type_name("梧桐小院")
	await tap_text("下一步：选员工")
	var r: Array = f.row("客房员工")
	check(not r.is_empty() and r[2].text == "1 人", "开局默认带最少员工")
	await tap(r[4])
	check(f.row("客房员工")[2].text == "2 人", "开局可以多带一名客房员工")
	await tap_text("签下租约")
	var h: Dictionary = ui.sim.player()
	check(h.sign == "梧桐小院" and h.policy.cleaners == 2 and h.policy.desk == 3 and not h.kiosk, "签约后店名生效，默认三班前台，员工已经在岗")
	check(int(ui.sim.s.co.cash) == 242000 - 5 * Sim.HIRE_COST, "签约扣了 5 个人的招聘费，剩 ¥%s" % Sim.money(ui.sim.s.co.cash))
	await tap_text("开业")
	check(h.open, "第一天就能开业")

	await open("", "选员工")
	await tap(f.row("前台")[3])
	check("强制加班" in f.look(), "只带 2 名前台，提醒要强制加班")
	await tap(f.row("前台")[3])
	check("低于最少配置" in f.look(), "只带 1 名前台，开不了业")
	await tap_text("加一台自助入住机")
	check(f.row("前台")[2].text == "1 人" and not "低于最少配置" in f.look(), "有自助机，1 名前台就够")
	await tap_text("✓ 自助入住机")
	await tap(f.row("前台")[3])
	await tap(f.row("前台")[3])
	await tap_text("签下租约")
	var b: Button = f.find("开业")
	await tap(b)
	check(b.disabled and not ui.sim.player().open, "人手不够，开业按钮点不动")

	await open("", "选员工")
	await tap(f.row("前台")[3])
	await tap_text("签下租约")
	await tap_text("开业")
	check(not ui.sim.player().open and "强制加班开业" in f.look(), "两名前台开业前弹出提醒")
	await tap_text("开业")
	check(ui.sim.player().open and Sim.overtime(ui.sim.player()), "确认后可以加班开业")


## 不是最新版就进不了游戏。用本机的小服务器冒充 GitHub，走真正的网络请求
func _test_update_gate() -> void:
	ui.sim = Sim.new()
	ui.sim.s = states["营业 14 周"].duplicate(true)
	ui.save_game()
	DirAccess.remove_absolute(ui.settings_path)
	ui.updater.current = 3
	for case in [
		["同版本能进", '{"versionCode":3,"versionName":"0.1.3"}', "latest"],
		["网页坏了也能进", "<html>502</html>", "offline"],
		["版本号对不上的文件不算数", '{"versionCode":9,"versionName":"0.1.4"}', "offline"],
		["旧版本进不去", '{"versionCode":4,"versionName":"0.1.4"}', "old"],
		["查到过新版以后，断网也进不去", "", "old"],
	]:
		await _serve(case[1])
		var can: bool = f.find("继续") != null and f.find("新开一局") != null
		check(ui.updater.state == case[2] and can == (case[2] != "old"), "更新检查：%s" % case[0])
	check(f.find("下载新版本") != null and "0.1.4" in f.look() and ui.mode == "", "旧版本只看得到下载和重新检查")
	check(ui.UpdateCheck.apk_url(ui.updater.latest) == "https://github.com/xu-bu/hotel-master/releases/download/v0.1.4/hotel-master-0.1.4.apk", "下载地址正确")
	ui.updater.current = 4
	await _serve("")
	check(f.find("继续") != null, "更新完就能继续玩")
	ui.updater.state = "idle"
	ui.updater.latest = {}


## text 为空表示断网：连一个没人听的端口
func _serve(text: String) -> void:
	var server := TCPServer.new()
	server.listen(0, "127.0.0.1")
	ui.updater.feed = "http://127.0.0.1:%d/update.json" % server.get_local_port()
	if text == "":
		server.stop()
	ui.check_update()
	check(f.find("继续") == null and f.find("新开一局") == null, "检查更新时不能抢先进游戏", true)
	var peer: StreamPeerTCP = null
	var until := Time.get_ticks_msec() + 10000
	while ui.updater.state == "checking" and Time.get_ticks_msec() < until:
		if peer == null and server.is_connection_available():
			peer = server.take_connection()
		if peer != null:
			peer.poll()
			if peer.get_available_bytes() > 0:
				peer.get_data(peer.get_available_bytes())
				peer.put_data(("HTTP/1.1 200 OK\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" % [text.to_utf8_buffer().size(), text]).to_utf8_buffer())
		await process_frame
	server.stop()
	await f.wait()


## 招人：不是加减，是从来应聘的人里挑
func _test_staff() -> void:
	await open("刚签约，没有员工", "经营")
	check(f.row("前台").is_empty(), "员工那几行没有 − 和 +")
	var cash: float = ui.sim.live_cash()
	await tap(f.staff("前台")[4])
	var people: Array = ui.sim.applicants("desk")
	check(people.size() == 3 and people.all(func(p): return "%s（%s），应聘前台" % [p.name, p.sex] in f.look()) and "性格 · " in f.look(), "点“招人”，列出来应聘的 %d 个人和性格" % people.size())
	check("招聘广告" in f.look() and "工服" in f.look() and "培训" in f.look(), "写明招聘费花在哪")
	var hire := func(): return f.buttons().filter(func(b): return b.text == "招" and not b.disabled)
	await tap(hire.call()[1])
	check(ui.overlay != null and "%s，已招，开业当天到岗" % people[1].name in f.look() and absf(ui.sim.live_cash() - cash + Sim.HIRE_COST) < 1.0, "招第二个人，扣一次招聘费，还能接着招")
	await tap(hire.call()[0])
	await tap(f.buttons().filter(func(b): return b.text == "取消")[0])
	check(ui.sim.hiring("desk") == 1 and ui.sim.player().jobs[-1].who.name == people[0].name and absf(ui.sim.live_cash() - cash + Sim.HIRE_COST) < 1.0, "取消先招的那个，留下后招的，钱退了")
	while not hire.call().is_empty():
		await tap(hire.call()[0])
	check(ui.sim.hiring("desk") == 3 and "都招完了" in f.look(), "来应聘的都能招，招完写明下周再来")
	await tap_text("关闭")
	check(f.staff("前台")[2].text == "0→3 人", "关掉后人数变成“%s”" % f.staff("前台")[2].text)
	await tap(f.staff("前台")[3])
	check("员工名单" in f.look(), "点“名单”，打开员工名单")
	await tap_text("关闭")
	for i in 3:
		ui.sim.hire("desk")
	ui.sim.s.day += 7
	ui._show_hire("desk")
	await f.wait()
	check(hire.call().is_empty() and "已经招满" in f.look(), "招满后不能再招，并写明原因")
	ui.sim.s.co.cash = 500
	ui._show_hire("cleaners")
	await f.wait()
	check(hire.call().is_empty() and "现金不够" in f.look(), "没钱时不能招，并写明原因")


## 房价没有上限：一直能加，客人慢慢变少，不会一下子没人
func _test_price_no_limit() -> void:
	await open("营业 14 周", "经营")
	var h: Dictionary = ui.sim.player()
	h.policy.weekday = 1495
	ui.show_manage(ui.tab)
	await f.wait()
	for i in 5:
		await tap(f.row("平日房价")[4])
	check(int(h.policy.weekday) > 1500 or int(ui.sim.player().policy.weekday) > 1500, "平日房价能一直加，现在 ¥%d" % ui.sim.player().policy.weekday)
	check(not f.row("平日房价")[4].disabled and "没有上限" in f.look(), "还能继续加，并写明超过多少客人会变少")


## 超售没有上限，+ 一直能点
func _test_overbook() -> void:
	await open("营业 14 周", "经营")
	var from := int(ui.sim.player().policy.overbook)
	for i in 25:
		await tap(f.row("超售")[4])
	check(int(ui.sim.player().policy.overbook) == from + 25 and not f.row("超售")[4].disabled, "%d 间房，超售能加到“%s”，还能继续加" % [ui.sim.player().rooms, f.row("超售")[2].text])


## 每一行 − 和 +：能点的，点了中间的数字必须变
func _test_steppers() -> void:
	var n := 0
	for place in [["", "选员工"], ["刚签约，没有员工", "经营"], ["营业 14 周", "经营"], ["营业 14 周", "设施"], ["有钱，正好出事", "银行"], ["三家店，看有店长的", "经营"], ["三家店，看有店长的", "选分店员工"]]:
		await open(place[0], place[1])
		var titles: Array = f.rows().map(func(r): return r[0].text)
		for title in titles:
			for side in [3, 4]:
				await open(place[0], place[1])
				var r: Array = f.row(title)
				if r[side].disabled:
					continue
				var before: String = r[2].text
				await tap(r[side])
				if ui.overlay != null:
					await tap(f.buttons()[-1])
				n += 1
				check(f.row(title)[2].text != before, "%s／%s 的 %s：点了以后数字还是 %s" % [place[1], title, r[side].text if is_instance_valid(r[side]) else ("−" if side == 3 else "+"), before], true)
	check(n >= 25, "试了 %d 个 − 和 + 按钮" % n)


## 每个界面上每个能点的按钮都点一次，画面必须有变化
func _test_every_button() -> void:
	var places := [["营业 14 周", "标题"], ["", "选楼"], ["", "选员工"], ["营业 14 周", "结束"], ["三家店，看有店长的", "选分店"], ["三家店，看有店长的", "选分店员工"]]
	for state in states:
		places.append([state, "酒店"])
		for t in ui.TABS:
			places.append([state, t])
	var n := 0
	for place in places:
		await open(place[0], place[1])
		var count: int = f.buttons().size()
		check(count > 0, "%s／%s 没有按钮" % place, true)
		for i in count:
			await open(place[0], place[1])
			var b: Button = f.buttons()[i]
			var text := b.text
			check(b.size.x >= 48 and b.size.y >= 48, "%s／%s 的“%s”太小，手指不好点" % [place[0], place[1], text], true)
			check(b.size.y <= 90 or text == "看照片" or b.has_meta("photos"), "%s／%s 的“%s”太高（%d）" % [place[0], place[1], text, b.size.y], true)
			ui.sfx.enabled = true
			ui.sfx._ui_player.stream = null
			if b.disabled:
				await tap(b)
				check(ui.sfx._ui_player.stream == ui.sfx._streams.no, "%s／%s 灰的“%s”点了没声音" % [place[0], place[1], text], true)
			if b.disabled or b.get_meta("current", false) and not place[1].ends_with("员工"):
				continue  # 灰的，或者点的就是当前已经选中的
			var before: String = f.look()
			var green: bool = b.has_meta("act")
			var money := _money() if place[1] in ui.TABS else ""
			await tap(b)
			n += 1
			if place[1] in ui.TABS:  # 管理界面里时间停着，钱和工程变了就是这个按钮干的
				check(green or _money() == money, "%s／%s 的“%s”点了花钱或开工，却不是绿色" % [place[0], place[1], text], true)
				check(not green or ui.overlay == null, "%s／%s 的“%s”只是打开弹窗，不该是绿色" % [place[0], place[1], text], true)
			check(ui.sfx._ui_player.stream != null, "%s／%s 的“%s”点了没声音" % [place[0], place[1], text], true)
			check(f.look() != before, "%s／%s 的“%s”点了没反应" % [place[0], place[1], text], true)
			if ui.overlay != null:
				await tap_text("关闭" if text in ["", "看照片", "招人", "名单"] else "取消")
				check(ui.overlay == null and f.look() == before, "%s 的弹窗可以取消" % text, true)
	check(n >= 100, "%d 个界面，点了 %d 个按钮，每个都有反应，都有声音" % [places.size(), n])
	# 弹窗里的按钮
	var popups := {
		"员工名单": func(): ui._show_team("desk"), "招人": func():
			ui.sim.hire("desk")
			ui._show_hire("desk"), "换档次": func():
			ui.style_tier = 3
			ui._show_styles(), "调店": func(): ui._show_transfer("desk", ui.sim.player().team.desk[0]), "选房间": func():
			ui.room_pick = {"gear": "ac", "rooms": []}
			ui._show_rooms(),
		"确认": func(): ui._confirm("标题", "内容", "好", func(): pass), "提示": func(): ui._message("标题", "内容"),
	}
	var m := 0
	for key in popups:
		var shop := "三家店，看有店长的" if key == "调店" else "有钱，正好出事"
		await open(shop, "设施")
		popups[key].call()
		await f.wait()
		for i in f.buttons().size():
			await open(shop, "设施")
			popups[key].call()
			await f.wait()
			var b: Button = f.buttons()[i]
			var text := b.text
			ui.sfx._ui_player.stream = null
			check(b.size.y <= 90 or text == "看照片" or b.has_meta("photos"), "%s 里的“%s”太高（%d）" % [key, text, b.size.y], true)
			await tap(b)
			m += 1
			check(ui.sfx._ui_player.stream != null, "%s 里的“%s”点了没声音" % [key, text], true)
	check(m > 30, "弹窗里点了 %d 个按钮，都有声音，都不过高" % m)
	ui.sfx.enabled = false


## 手指按在评价上也能滑动
func _test_swipe() -> void:
	await open("营业 14 周", "口碑")
	var at: Vector2 = ui.left_scroll.get_global_rect().get_center()
	await f.swipe(at, Vector2(0, -200))
	check(ui.left_scroll.scroll_vertical > 50, "评价列表能用手指滑动（滑了 %d）" % ui.left_scroll.scroll_vertical)


## 下拉框选速度；加速时碰到事件会停下来等
func _test_speed() -> void:
	await open("营业 14 周", "酒店")
	ui.day_seconds = 20.0
	ui.sim.s.event = {}
	ui.sim.s.queue = []
	var passed := {}
	for i in 3:
		var b: OptionButton = f.find("速度")
		ui.sfx.enabled = true
		await f.pick(b, i, func(): ui.sfx._ui_player.stream = null)
		check(ui.sfx._ui_player.stream != null, "下拉框选第 %d 项有声音" % (i + 1))
		ui.sfx.enabled = false
		check(ui.speed == ui.SPEEDS[i] and b.text == "速度 %dx" % ui.SPEEDS[i] and not b.get_popup().visible, "下拉框选到 %s" % b.text)
		ui.sim.s.clock = 0.1
		await f.wait(20)
		passed[i] = float(ui.sim.s.clock) - 0.1
	check(absf(passed[1] / passed[0] - 5.0) < 0.6 and absf(passed[2] / passed[0] - 10.0) < 1.2, "5x 快 %.1f 倍，10x 快 %.1f 倍" % [passed[1] / passed[0], passed[2] / passed[0]])
	ui.sim.s.event = {"kind": "walk", "count": 1, "cost": 300, "hotel": int(ui.sim.player().id), "day": int(ui.sim.s.day) - 1, "t": 0.0, "title": "测试", "text": "", "options": ["赔", "不赔"]}
	await f.wait(5)
	var at := float(ui.sim.s.clock)
	await f.wait(20)
	check(float(ui.sim.s.clock) == at and "已暂停" in f.look(), "10x 时碰到事件，时间停下来等")
	await tap_text("赔")
	await f.wait(10)
	check(float(ui.sim.s.clock) != at, "决定以后接着走")
	ui.speed = 1


## 暂停按钮：点一下停住，再点一下接着走
func _test_pause() -> void:
	await open("营业 14 周", "酒店")
	ui.day_seconds = 20.0
	ui.sim.s.event = {}
	ui.sim.s.queue = []
	await tap_text("暂停")
	var at := float(ui.sim.s.clock)
	await f.wait(30)
	check(float(ui.sim.s.clock) == at and f.find("继续") != null and f.find("暂停") == null, "点“暂停”，时间停住，按钮变成“继续”")
	await tap_text("经营")
	await tap_text("回到酒店")
	await f.wait(20)
	check(float(ui.sim.s.clock) == at and f.find("继续") != null, "看完别的界面回来，还是暂停的")
	await tap_text("继续")
	await f.wait(20)
	check(float(ui.sim.s.clock) != at and f.find("暂停") != null, "点“继续”，时间接着走")
	await tap_text("暂停")
	ui.sim.player().reno = 5
	ui.show_hotel()
	await f.wait()
	await tap_text("跳到装修完成")
	check(not ui.paused, "暂停时点“跳到装修完成”，自动取消暂停")
	ui.skipping = -1
	ui.paused = false


## 自助入住机坏了，在经营页修好或换新
func _test_kiosk() -> void:
	await open("有钱，正好出事", "经营")
	var h: Dictionary = ui.sim.player()
	h.kiosk_broken = true
	h.kiosk_wear = 50.0
	ui.show_manage(ui.tab)
	await f.wait()
	check("自助入住机坏了" in f.look() and f.find("换一台新的") != null, "写明机器坏了，可以修也可以换")
	await tap_text("修好")
	check(not h.kiosk_broken and "老化 50%" in f.look(), "用手指修好，显示老化程度")
	await tap_text("换一台新的")
	check(ui.sim.has_job("kiosk") and f.find("正在换新机器").disabled, "用手指换新的，等装好")


## 主页：外观照片随时间和生意变，跳钱，点员工那一格打开名单
func _test_home() -> void:
	await open("营业 14 周", "酒店")
	var v = ui.view
	var h: Dictionary = ui.sim.player()
	check(v is HotelView and v.look == ui.Photos.look_of(h) and v.title == h.sign and v.shown != null, "主页是这家店的外观照片，招牌是自己的店名")
	check(HotelView.sky(0.5).x == 0.0 and HotelView.sky(0.95).x == 1.0 and HotelView.sky(0.75).y == 1.0, "中午亮，夜里黑，傍晚偏橙")
	var all: int = ui.Photos.lights(v.look).windows.size()
	for b in h.board:
		b.merge({"in": 0.0, "arrive": 0.0}, true)
	var full: int = v.lit_windows()
	for b in h.board:
		b.merge({"in": -1.0, "s": "off", "clean": -1.0}, true)
	check(full == all and v.lit_windows() == 0, "住满时 %d 扇窗都亮，没人住就不亮" % all)
	h.flow = [{"t": 0.45, "cash": 200.0, "text": "", "room": 1}, {"t": 0.451, "cash": 150.0, "text": "", "room": 2}, {"t": 0.45, "cash": -900.0, "text": "水电", "room": -1}, {"t": 0.9, "cash": 500.0, "text": "", "room": 3}]
	ui.sim.s.clock = 0.47
	var seen: Array = v.pops().map(func(p): return int(p[0]))
	seen.sort()
	check(seen == [-900, 350], "进账和花钱跳出来，差不多同时的加在一起：%s" % [seen])
	check(v.notice() == "", "正常营业不挂牌子")
	h.reno = 5
	check(v.notice() == "装修中，照常营业", "翻修时挂牌子")
	h.reno = 0
	h.open = false
	check(v.notice() == "暂停营业", "停业时挂牌子")
	h.bond_day = -1
	check(v.notice() == "即将开业", "还没开过业的店，牌子不一样")
	h.bond_day = 99999
	h.open = true
	await ui.get_tree().create_timer(0.0).timeout
	ui._update_live()
	var people: int = ui.sim.people_of(h).size()
	check("%d 人" % people in f.look() and "平均心情 %d" % int(h.mood) in f.look(), "主页显示员工人数和平均心情")
	await tap(f.buttons().filter(func(b): return b.has_meta("team"))[0])
	check(ui.overlay != null and "员工名单" in f.look() and h.team.desk[0].name in f.look(), "点员工那一格，打开员工名单")
	await tap_text("关闭")
	check(ui.mode == "hotel" and ui.overlay == null, "关掉以后还在酒店画面")
	await tap(f.buttons().filter(func(b): return b.has_meta("photos"))[0])
	check(ui.gallery != null and h.sign in f.look() and "外观（1/%d）" % ui.gallery.pages.size() in f.look(), "点主页的酒店图片，进入看照片的界面")
	await tap_text("关闭")
	check(ui.mode == "hotel" and ui.overlay == null, "关掉照片，回到主页")
	ui.sim.s.co.cash += 100000
	await tap(f.buttons().filter(func(b): return b.has_meta("team"))[0])
	await tap_text("招人")
	await tap_text("维修工")
	var techs: int = ui.sim.staff("tech")
	await tap(f.buttons().filter(func(b): return b.text == "招")[0])
	await tap_text("关闭")
	check(ui.mode == "hotel" and ui.overlay == null and ui.sim.hiring("tech") == 1 and ui.sim.staff("tech") == techs, "在主页的名单里招人，招完回到酒店画面")


## 跳到装修完成：直接快进，路上有事先停下来
func _test_skip() -> void:
	await open("有钱，正好出事", "酒店")
	var sim = ui.sim
	sim.s.event = {}
	sim.s.queue = []
	sim.expand(3, {}, {"sign": "云栖小筑", "style": "hostel" if Sim.style_blocker({"rooms": 12, "lot": 3}, "hostel") == "" else "clean", "bare": true})
	var h: Dictionary = sim.player()
	check(h.bare and int(h.reno) > 14, "第二家店正在装修，还有 %d 天" % int(h.reno))
	ui.show_hotel()
	await f.wait()
	check(ui.view.notice() == "装修中" and ui.view.look == h.reno_kind, "装修时外观是选好的风格，挂“装修中”")
	var day := int(sim.s.day)
	var left := int(h.reno)
	await tap_text("跳到装修完成")
	var stops := 0
	for i in 400:
		if ui.skipping < 0 and ui.mode == "hotel" and int(h.reno) > 0:  # 路上另一家店出了新的危险，停下来是对的，接着跳
			await tap_text("跳到装修完成")
			stops += 1
		if ui.skipping < 0 or ui.mode != "hotel":
			break
		if sim.event_visible():
			var frozen := int(sim.s.day)
			await f.wait(5)
			check(int(sim.s.day) == frozen and ui.event_card != null, "快进时碰到要决定的事，先停下来", true)
			stops += 1
			sim.answer(Sim.default_choice(sim.s.event))
		await f.wait(1)
	check(not h.bare and int(h.reno) == 0 and int(sim.s.day) - day == left, "一下跳到 %d 天后，装修刚好完成（中间停了 %d 次）" % [int(sim.s.day) - day, stops])
	check(ui.mode == "hotel" and f.find("跳到装修完成") == null and ui.skipping == -1, "完成后按钮消失，时间正常走")
	# 碰到事件一定停
	h.reno = 14
	h.reno_kind = ""
	sim.s.queue = []
	sim.s.event = {"kind": "walk", "count": 1, "cost": 300, "hotel": int(h.id), "day": int(sim.s.day), "t": 0.5, "title": "测试", "text": "", "options": ["赔", "不赔"]}
	ui._fill_side()
	await tap_text("跳到装修完成")
	await f.wait(10)
	check(sim.event_visible() and ui.skipping >= 0 and "已暂停" in f.look() and f.find("停止快进") != null, "停在事情发生的那一刻，等玩家选")
	await tap_text("停止快进")
	check(ui.skipping == -1, "可以中途停下")
	# 出现新的危险也停
	sim.s.event = {}
	sim.s.queue = []
	h.reno = 200
	ui._fill_side()
	await tap_text("跳到装修完成")
	sim.s.co.dscr_bad = 1
	for i in 20:
		if ui.skipping < 0:
			break
		if sim.event_visible():
			sim.answer(Sim.default_choice(sim.s.event))
		await f.wait(1)
	check(ui.skipping == -1 and int(h.reno) > 100 and "先停下来：还贷能力不够" in f.look(), "快进时出现新的危险，马上停下并写明原因")
	sim.s.co.dscr_bad = 0


## 一次性用品的开关
func _test_kit() -> void:
	await open("营业 14 周", "经营")
	var h: Dictionary = ui.sim.player()
	check(Sim.gives_kit(h), "破旧店默认送")
	await tap_text("让客人自带")
	check(not Sim.gives_kit(h) and "现在每间夜省 ¥%d" % Sim.KIT_COST in f.look(), "点一下改成客人自带，写明省多少")
	await tap_text("送")
	check(Sim.gives_kit(h), "能改回来")
	h.grade = 2
	h.style = "clean"
	ui.show_manage(ui.tab)
	await f.wait()
	check(f.find("让客人自带") == null, "简装以上没有这个选项")


## 只用手指：开第二家店、切换、选店长
## 月报：主页显示上个月的，账本里能翻以前每个月
## 现金、贷款、正在做的事，用来看一个按钮有没有真的做了什么
func _money() -> String:
	return str([roundi(ui.sim.live_cash({})), ui.sim.s.co.loans.size(), ui.sim.s.hotels.map(func(h): return h.jobs.size()), ui.sim.s.assets.size()])


## 点了马上有结果的按钮是绿色，别的不是
func _test_green() -> void:
	var is_green := func(text: String) -> bool: return f.find(text).has_meta("act")
	await open("有钱，正好出事", "经营")
	ui._show_hire("desk")
	await f.wait()
	check(is_green.call("招") and not is_green.call("关闭") and not is_green.call("员工名单"), "应聘名单里“招”是绿色，“关闭”和“员工名单”不是")
	ui._show_team("desk")
	await f.wait()
	check(not is_green.call("招人") and not is_green.call("辞退"), "员工名单里“招人”和“辞退”只是下一步，不是绿色")
	ui._confirm("标题", "内容", "好", func(): pass)
	await f.wait()
	check(is_green.call("好") and not is_green.call("取消"), "确认框里最后那个按钮是绿色，“取消”不是")
	ui.close_overlay()
	await f.wait()
	check(not is_green.call("回到酒店") and not is_green.call("银行"), "“回到酒店”和切换界面的按钮不是绿色")
	ui.show_hotel()
	await f.wait()
	check(not ui.event_buttons.is_empty() and ui.event_buttons.all(func(b): return b.has_meta("act")), "突发事件的每个选择都是绿色")
	await open("刚签约，没有员工", "酒店")
	check(ui.open_button.has_meta("act") and not is_green.call("经营"), "“开业”是绿色")


func _test_months() -> void:
	await open("营业 14 周", "")
	ui.show_hotel()
	await f.wait()
	var books: Array = ui.sim.s.co.books
	check(books.size() == 3 and "月报（%d 月）" % books[-1].month in f.look() and "周报" not in f.look() and "这个月到今天" in f.look(), "主页显示 %d 月的月报和这个月到今天的利润" % books[-1].month)
	await tap_text("看以前每个月的利润")
	check("每个月的利润" in f.look() and books.all(func(b): return "第 1 年 %d 月" % b.month in f.look() and ui._yuan(b.rec.profit) in f.look()), "账本列出 %d 个月，每个月都有利润" % books.size())
	check("▾ 第 1 年 %d 月" % books[-1].month in f.look() and "▸ 第 1 年 %d 月" % books[0].month in f.look(), "默认展开最新的一个月")
	await tap_text("▸ 第 1 年 %d 月" % books[0].month)
	check("▾ 第 1 年 %d 月" % books[0].month in f.look() and ui._yuan(books[0].sum.revenue) in f.look() and ui._yuan(books[-1].sum.revenue) not in f.look(), "点以前的月份，展开那个月的收支")
	await tap_text("▾ 第 1 年 %d 月" % books[0].month)
	check("▾" not in f.look(), "再点一次收起")
	await open("刚签约，没有员工", "账本")
	check("第一个月结束后" in f.look(), "还没有月报时写明什么时候有")
	ui.sim.s.day = 30
	ui.sim.end_day()
	check(ui.sim.s.co.books.is_empty(), "3 月 30 日还没到月底")


func _test_company() -> void:
	await open("有钱，正好出事", "经营")
	ui.sim.s.event = {}
	ui.show_manage(ui.TABS.find("公司"))
	await f.wait()
	await tap_text("再租一栋楼")
	check("你有 1 家" in f.find("火车东站").text and "已经接了" in f.look() and f.find("下一步：起名") != null, "自己的区域写明有几家，还能再租空楼")
	await tap_text("滨江")
	await tap_text("下一步")
	await type_name("江畔客栈")
	await tap_text("下一步：选员工")
	var who: Dictionary = ui.sim.candidates()[1]
	check(Sim.mgr_lines(who).all(func(x): return x in f.look()), "选店长时写明每位的性格")
	await tap(f.buttons().filter(func(b): return b.text == "选")[1])
	check(not "还差 1 位" in f.look(), "选了店长以后，不再提示还差一位")
	await tap_text("签下租约")
	var h: Dictionary = ui.sim.player()
	check(ui.sim.mine().size() == 2 and Sim.LOTS[h.lot].area == "滨江" and h.sign == "江畔客栈" and not h.mgr.is_empty(), "用手指开了第二家店，起了自己的店名，带着店长")
	check(f.find("开业") != null and not f.find("开业").disabled, "有店长的第二家店可以开业")
	await tap_text("开业")
	check(h.open, "第二家店开业")
	await create_timer(0.3).timeout  # 等标签上的感叹号消失
	await tap(f.buttons().filter(func(b): return b.text.ends_with("火车东站"))[0])
	check(Sim.LOTS[ui.sim.player().lot].area == "火车东站" and "火车东站" in ui.live.date.title.text, "点标签切换到另一家店")
	await open("三家店，房东来谈", "酒店")
	check(f.find("签三年") != null and "否则按“答应”处理" in f.look() and f.find("搬走") != null, "房东卡片写明不处理会怎样")


## 用手指把有矛盾的员工调去别的店
func _test_move_staff() -> void:
	await open("三家店，看有店长的", "经营")
	var sim = ui.sim
	var h: Dictionary = sim.player()
	sim._add_staff(h, "cleaners", 2)
	var pair: Array = h.team.cleaners.slice(0, 2)
	sim.s.bonds = [{"a": int(pair[0].id), "b": int(pair[1].id), "kind": -1}]
	var before: int = sim.staff("cleaners")
	await tap(f.staff("客房员工")[3])
	check("和%s闹矛盾，每天 −" % pair[1].name in f.look() and "心情 " in f.look() and "%s（%s）" % [pair[0].name, pair[0].sex] in f.look() and "性格 · " in f.look(), "名单里写明性别、性格、谁和谁闹矛盾、各自的心情")
	pair[0].mood = 20.0
	pair[1].mood = 90.0
	ui._show_team("cleaners")
	await f.wait()
	check("心情 20（快干不下去了）" in f.look() and "心情 90（干劲十足）" in f.look() and "打扫快 10%" in f.look() and "打扫慢 15%–30%" in f.look(), "名单按每个人的心情分档写说明")
	await tap(f.buttons().filter(func(b): return b.text == "调店")[0])
	check("调去哪家店" in f.look() and "地段" in f.look(), "调店时列出别的店，带地段和档位")
	await tap(f.buttons()[0])
	check(sim.staff("cleaners") == before - 1 and ui.overlay == null and int(sim.find_person(int(pair[0].id)).hotel.id) != int(h.id), "人调走了")


## 选房间加装：点几间、装上、钱扣对
func _test_rooms() -> void:
	await open("有钱，正好出事", "设施")
	ui.sim.s.event = {}
	ui.show_manage(ui.tab)
	await f.wait()
	await tap(f.buttons().filter(func(b): return b.text == "选房间")[0])
	check(f.find("先选房间").disabled, "没选房间时不能装")
	for room in ["101", "102", "203"]:
		await tap_text(room)
	await tap_text("102")
	var cash: float = ui.sim.live_cash()
	await tap_text("装 2 间")
	check(ui.sim.has_job("gear") and ui.sim.player().jobs[-1].rooms.size() == 2, "给选中的 2 间房装空调")
	check(absf(cash - ui.sim.live_cash() - Sim.gear_cost("ac", 2)) < 1.0, "加装的钱扣对了")
	await open("有钱，正好出事", "设施")
	ui.sim.s.event = {}
	ui.show_manage(ui.tab)
	await f.wait()
	await tap(f.buttons().filter(func(b): return b.text == "选房间")[1])
	await tap_text("全选")
	await tap_text("装 18 间")
	check(ui.sim.player().jobs[-1].rooms.size() == 18, "一次给整个酒店装床垫")


## 设施：点开看两种，用手指修一个；修好后照片里能翻到
func _test_facilities() -> void:
	await open("有钱，正好出事", "设施")
	var h: Dictionary = ui.sim.player()
	ui.sim.s.event = {}
	ui.sim.s.co.cash = 3000000
	h.fac = {}
	h.jobs = []
	h.merge({"style": "clean", "grade": 2}, true)
	ui.show_manage(ui.tab)
	await f.wait()
	await tap(f.fac("健身房"))
	check("简装" in f.look() and "奢华" in f.look() and "造价" in f.look() and "¥520,000" in f.look(), "点开健身房，看到简装和奢华各要多少钱")
	await tap_text("修奢华的")
	check(ui.overlay == null and ui.sim.has_job("fac", h) and "正在修，还要 42 天" in f.look(), "用手指开工，写明还要几天")
	h.jobs[-1].end = 0
	ui.sim.finish_all_jobs()
	ui.show_manage(ui.tab)
	await f.wait()
	check("健身房  奢华" in f.look() and "每周开销" in f.look(), "修好后写明是哪一种、每周花多少")
	var has: bool = ResourceLoader.exists("res://assets/photos/clean/gym_luxe.png")
	await tap_text("看照片")
	var kinds: Array = ui.gallery.pages.map(func(x): return x.kind)
	check(kinds[0] == "exterior" and "room" in kinds and ("gym_luxe" == kinds[-1]) == has, "修好的设施能在照片里翻到")
	check(("lobby" == kinds[1]) == ResourceLoader.exists("res://assets/photos/clean/lobby.png"), "有大堂照片的话，排在外观后面")
	await tap_text("关闭")
	await tap(f.fac("健身房"))
	await tap_text("关掉现在的健身房")
	await tap_text("关掉")
	check(not h.fac.has("gym") and "健身房  没有" in f.look(), "不想养了，用手指关掉")


func _kind() -> String:
	return ui.gallery.pages[ui.gallery.index].kind


## 管理界面两边的列表：手指按在哪里（字、图、卡片、按钮）都能滑，滑动时不会误点按钮
func _test_scroll() -> void:
	for state in ["营业 14 周", "三家店，看有店长的"]:
		for i in ui.TABS.size():
			await open(state, "酒店")
			ui.show_manage(i)
			await f.wait()
			var lists: Array = ui.screen.find_children("*", "ScrollContainer", true, false).filter(func(x): return x.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED)
			for k in lists.size():
				var list: ScrollContainer = lists[k]
				var room: float = list.get_v_scroll_bar().max_value - list.size.y
				if room < 30.0:  # 内容不够长，不用滑
					continue
				var where := "%s，%s，%s" % [state, ui.TABS[i], "左边" if k == 0 else "右边"]
				var box := list.get_global_rect()
				var before: String = f.look()
				var stuck := 0
				var tried := 0
				for from in [0, int(room)]:
					for x in [0.3, 0.85]:
						for y in range(12, int(box.size.y) - 12, 34):
							list.scroll_vertical = from
							await f.wait(1)
							var at := box.position + Vector2(box.size.x * x, y)
							var by := Vector2(0, -60 if from == 0 else 60)
							f._touch(at, true)
							for n in 3:
								f._drag(at + by * (n + 1) / 3.0, by / 3.0)
							await f.wait(1)
							tried += 1
							stuck += 1 if list.scroll_vertical == from else 0
							f._touch(at + by, false)
							await f.wait(1)
				check(stuck == 0, "%s：从 %d 个位置开始滑，%d 个滑不动" % [where, tried, stuck])
				check(is_instance_valid(list) and ui.overlay == null and f.look() == before, "%s：滑动没有误点按钮" % where)


## “经营”右边：预测在最上面，店长在最下面；标题页有版本号
func _test_rules_order() -> void:
	for state in ["营业 14 周", "三家店，看有店长的"]:
		await open(state, "酒店")
		ui.show_manage(0)
		await f.wait()
		var heads: Array = ui.event_slot.find_children("*", "Label", true, false).map(func(l): return l.text)
		check(heads[0] == "未来 7 天入住预测" and heads.find("店长") > heads.find("城市活动") and heads.find("城市活动") > heads.find("照现在这样经营"), "%s：预测在最上面，店长在最下面" % state)
	ui.show_title()
	await f.wait()
	check("版本 %s" % ProjectSettings.get_setting("application/config/version") in f.look(), "标题页显示版本号")


## 设施页：在租来的楼里多租房间，不用买楼
func _test_lease_more() -> void:
	await open("营业 14 周", "设施")
	var h: Dictionary = ui.sim.player()
	ui.sim.s.co.cash = 500000
	ui.show_manage(ui.tab)
	await f.wait()
	var x: Dictionary = ui.sim.next_lease()
	check("多租第 1 层剩下的部分（多 %d 间房）" % x.rooms in f.look() and "加盖" not in f.look() and "不用买楼" in f.look(), "租来的楼显示多租，不显示加盖")
	await tap_text("租下来（")
	check("搬走时退" in f.look() and "至少要前台" in f.look(), "确认前写明押金、租金和要多少人")
	await tap_text("签约")
	check(h.build.get("stage", "") == "lease" and int(ui.sim.s.co.cash) == 500000 - int(x.cost) and "第 1 层剩下的部分：装修" in f.look(), "签约后开始装修，显示进度")


## 换城市：地图、地段、钱都跟着变；标签不互相挡，也不出地图
func _test_cities() -> void:
	await open("", "选楼")
	for place in [["杭州", "hz", "河坊街"], ["深圳", "sz", "东门"]]:
		await tap_text(place[0])
		var map: Control = ui.find_children("*", "Control", true, false).filter(func(x): return x is MapView)[0]
		var tags: Array = map.get_children().filter(func(x): return x is Button)
		check(map.city == place[1] and tags.size() == Sim.city_lots(place[1]).size() and "在%s选一栋楼" % place[0] in f.look() and place[2] in f.look(), "切到%s，地图上是它的 %d 个地段" % [place[0], tags.size()])
		var area: Rect2 = map.get_global_rect().grow(1.0)
		for i in tags.size():
			var box: Rect2 = tags[i].get_global_rect()
			check(area.encloses(box), "%s的标签没有超出地图：%s" % [place[0], tags[i].text.get_slice("\n", 0)], true)
			for k in i:
				check(not box.grow(-1.0).intersects(tags[k].get_global_rect()), "标签不重叠：%s 和 %s" % [tags[i].text.get_slice("\n", 0), tags[k].text.get_slice("\n", 0)], true)
	check("¥400,000" in f.look(), "深圳的启动资金是 ¥400,000")
	await tap_text("华强北")
	check("振华里" in f.look() and f.find("下一步：起名") == null, "点得开深圳的地段；开局的钱接不起华强北（一流地段，简装）")
	await tap_text("东门")
	await tap_text("下一步：起名")
	check(not "杭州" in f.look(), "起名页面不再出现杭州")
	await tap_text("返回")
	await tap_text("杭州")
	check("¥300,000" in f.look(), "换回杭州，启动资金跟着变")


## 照片：选楼时、自己的店里都能点开和关上；没有照片的楼照常；翻修后换照片
func _test_photos() -> void:
	var Photos = ui.Photos
	for lot in Sim.LOTS:
		check(Photos.missing_char(lot.name) == "", "招牌字体能写“%s”" % lot.name, true)
	check(Photos.missing_char("云栖 小筑 A1") == "" and Photos.missing_char("好😀店") == "😀", "起名时能查出招牌写不出的字")
	for x in [["", "前台"], ["hostel_old", "前台"], ["clean", "大堂"], ["grand_old", "大堂"]]:
		var names: Array = Photos.pages(x[0], {}).filter(func(p): return p[0] == "lobby")
		check(names.is_empty() or names[0][1] == x[1], "“%s”的那张叫%s" % [x[0], x[1]], true)
	for k in Sim.STYLES:
		check(Photos.lobby_file(k + "_old") == k + ("/lobby.png" if k == "hostel" else "/lobby_old.png") and Photos.lobby_file(k) == k + "/lobby.png", "%s旧了以后，大堂换成老化的照片；前台不换" % Sim.STYLES[k].name, true)
	check(Photos.sign_lines("梧桐里 7 号", Vector2(600, 450)) == ["梧桐里", "7号"] and Photos.sign_lines("云栖小筑", Vector2(1400, 450)) == ["云栖小筑"], "方招牌写两行，宽招牌写一行")
	for look in Photos.LOOKS:
		var shot: Dictionary = Photos.LOOKS[look]
		var m: Basis = Photos.to_board(shot.corners)
		var want := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for i in 4:
			var p: Vector3 = m * Vector3(shot.corners[i].x, shot.corners[i].y, 1.0)
			check(Vector2(p.x, p.y).distance_to(want[i] * p.z) < 0.001 * absf(p.z), "%s：招牌第 %d 个角没对齐" % [look, i], true)
		check(look == "" or Sim.STYLES.has(look.trim_suffix("_old")), "照片“%s”有对应的风格" % look, true)
		var spots: Dictionary = Photos.lights(look)
		check(not spots.windows.is_empty() and (spots.windows + [spots.door]).all(func(b): return Rect2(0, 0, 1024, 768).encloses(b)), "照片“%s”标好了门窗" % look, true)
	await open("", "选楼")
	await tap_text("看照片")
	var pics: Array = ui.overlay.find_children("*", "Control", true, false).filter(func(x): return x is PhotoView)
	var last := pics.size() - 1
	check(pics.size() == ui.Photos.pages("", {}).size() and pics[0].shown != null and pics[0].size.x >= ui.size.x - 2 and pics[0].size.y >= ui.size.y - 2, "点看照片，铺满全屏显示外观")
	check("外观（1/%d）" % pics.size() in f.look(), "全屏照片写明当前是哪一张")
	check(f.find("‹ 上一张").disabled and not f.find("下一张 ›").disabled, "第一张不能再往前翻")
	var mid := Vector2(ui.size.x * 0.75, ui.size.y * 0.5)
	f._touch(mid, true)
	await f.wait(1)
	for i in 10:
		f._drag(mid - Vector2(20.0 * (i + 1), 0), Vector2(-20, 0))
		await f.wait(1)
	var g = ui.gallery
	check(absf(g.pages[0].position.x + 200.0) < 3.0 and g.pages[1].visible and g.pages[1].position.x < g.size.x, "手指拖多远，照片就跟多远，旁边露出下一张")
	await ui.get_tree().create_timer(0.2).timeout
	f._touch(mid - Vector2(200, 0), false)
	await ui.get_tree().create_timer(0.5).timeout
	check(g.index == 0 and g.pages[0].position.x == 0.0, "拖得不够远，松手后滑回原来那张")
	await f.swipe(mid, Vector2(-400, 0))
	var half: float = g.at
	await ui.get_tree().create_timer(0.5).timeout
	check(half < 1.0 and g.at == 1.0 and g.pages[1].shown != null, "甩一下，慢慢滑到下一张（松手时在 %.2f）" % half)
	check(_kind() == ("room" if last == 1 else "lobby") and "（2/%d）" % pics.size() in f.look(), "左滑看到第二张照片")
	await f.swipe(Vector2(ui.size.x * 0.25, ui.size.y * 0.5), Vector2(400, 0))
	check(_kind() == "exterior" and "外观（1/%d）" % (last + 1) in f.look(), "右滑回到外观照片")
	for i in last:
		await tap_text("下一张 ›")
	check(_kind() == "room" and f.find("下一张 ›").disabled, "下一张按钮也能切换，最后一张不能再往后翻")
	await tap_text("关闭")
	check(ui.overlay == null and f.find("下一步") != null, "大图能关上")
	var thumb: Control = ui.find_children("*", "Control", true, false).filter(func(x): return x is PhotoView)[0]
	check(thumb.region(Vector2(1024, 768)).encloses(Photos.sign_area("")) and thumb.size.y >= 240, "缩略图够大，招牌是完整的")
	for lot in Sim.LOTS:  # 每家转让的店都有照片，空楼没有
		ui._pick_lot(lot.id)
		ui.show_city()
		check((f.find("看照片") != null) == (ui.sim.takeover_blocker(lot.id) == ""), "%s：转让的店有照片，空楼没有" % lot.area, true)
		if f.find("看照片") != null:
			check(f.find("看照片").get_global_rect().position.y < ui.size.y * 0.45, "%s：不用往下翻就能看到照片" % lot.area, true)
	ui._pick_lot(0)
	ui.show_city()
	await f.wait()
	await tap_text("滨江")
	check(f.find("大楼房东") != null and f.find("大楼房东").disabled, "开局租不了大楼，按钮上写明原因")
	await tap_text("武林广场")
	check("转让费" in f.look() and f.find("现金还差") == null and not f.find("下一步").disabled, "开局的钱够接手一家简装的店")

	await open("刚签约，没有员工", "设施")
	await tap_text("看照片")
	check("外观" in f.look() and "河坊街 · 梧桐里 7 号" in f.look(), "自己的店能看外观和房间")
	await tap_text("关闭")
	var h: Dictionary = ui.sim.player()
	check(Photos.look_of(h) == "", "破旧的店用破旧的照片")
	h.style = "nordic"
	check(Photos.look_of(h) == "nordic_old", "接手以后没翻新，用老化的照片")
	h.cond = Sim.RENO_COND
	h.renewed = true
	check(Photos.look_of(h) == "nordic", "翻新以后换成新的照片")
	h.cond = Photos.AGED - 1.0
	check(Photos.look_of(h) == "nordic_old", "用旧以后又换成老化的照片")


## 接手和空楼：签约前请人查，空楼起名、选风格
func _test_two_kinds() -> void:
	await open("", "选楼")
	check("整店转让" in f.look() and "不要转让费" in f.look() and "旧评价" in f.look(), "接手的店写明来由、转让费和旧评价")
	var cash: int = ui.sim.cash_after_signing(Sim.LOTS[0])
	await tap_text("热水设备不知道好坏")
	check("热水设备老化" in f.look() and ui.sim.cash_after_signing(Sim.LOTS[0]) == cash - Sim.INSPECT_COST, "请人查完，看到老化程度，扣了检查费")
	await tap_text("火车东站")
	await tap_text("租一栋空楼")
	check("空楼" in f.look() and f.find("现金还差").disabled, "开局的钱不够装修大一点的空楼，写明还差多少")

	await open("有钱，正好出事", "选分店")
	ui.sim.s.event = {}
	ui.sim.s.co.cash = 9000000
	ui.show_city()
	await f.wait()
	await tap_text("西湖边" if ui.sim.lot_user(3).is_empty() else "拱宸桥")
	await tap_text("下一步")
	check(f.find("先起个名字").disabled, "空楼没起名不能签约")
	var box: LineEdit = ui.find_children("*", "LineEdit", true, false)[0]
	await f.tap(box)
	for c in "云栖小筑":
		var key := InputEventKey.new()
		key.unicode = c.unicode_at(0)
		key.pressed = true
		Input.parse_input_event(key)
		await f.wait(1)
	check(box.text == "云栖小筑" and f.find("先选装修档次").disabled, "没选档次时按钮写明原因")
	await tap_text("高档")
	check(f.find("先亲手选装修风格").disabled, "选了档次不选具体风格不能签约")
	await tap_text("设计师")
	box = ui.find_children("*", "LineEdit", true, false)[0]
	check(box.text == "云栖小筑" and f.find("签约，开始装修") != null, "打字起名、亲手选风格后可以签约")
	var before: float = ui.sim.live_cash({})
	var cost: int = ui.sim.signing_cost(Sim.LOTS[ui.picked], {}, {"style": "designer"}) + ui.sim.fit_out_cost(Sim.LOTS[ui.picked], "designer")
	await tap_text("签约，开始装修")
	var h: Dictionary = ui.sim.player()
	check(h.sign == "云栖小筑" and h.reno_kind == "designer" and h.bare and absf(before - ui.sim.live_cash({}) - cost) < 2.0, "用手指给空楼起名、选设计师风格，签约开工")
	check(f.find("开业").disabled, "装修期间不能开业")
	check("开业要求" in f.look() and "装修完工" in f.look() and "前台至少" in f.look() and "客房员工至少" in f.look(), "装修期间就把装修和要招的人一次列全")
	h.reno = 1
	ui.sim._reno_day(h)
	var looks: Array = [ui.Photos.look_of(h)]
	await tap_text("设施")
	check("看照片" in f.look(), "装修完能看新照片")
	h.cond = ui.Photos.AGED - 1.0
	looks.append(ui.Photos.look_of(h))
	h.reno_kind = ""
	h.reno = 1
	ui.sim._reno_day(h)
	looks.append(ui.Photos.look_of(h))
	check(looks == ["designer", "designer_old", "designer"], "旧了换成老化照片，翻修后换回来：%s" % " → ".join(looks))


## 装修：六档，廉价一种，其他几种风格，点一种就开工
func _test_styles() -> void:
	await open("有钱，正好出事", "设施")
	check(f.find("选档次和风格") != null, "接手的店也能换风格")
	ui.sim.s.event = {}
	ui.sim.s.co.cash = 9000000
	ui.sim.s.hotels = ui.sim.s.hotels.filter(func(x): return x.player)
	ui.sim.player().lot = 8  # 换成自己装修的楼
	ui.show_manage(ui.tab)
	await f.wait()
	await tap_text("选档次和风格")
	var h: Dictionary = ui.sim.player()
	h.grade = 3
	h.style = "business"
	ui.show_manage(ui.tab)
	await f.wait()
	await tap_text("选档次和风格")
	check(f.find("简装") == null and f.find("中档") != null and f.find("高档") != null and f.find("选日式原木") != null, "现在是中档，不列简装，从中档开始选")
	h.grade = 0
	h.style = ""
	ui.show_manage(ui.tab)
	await f.wait()
	await tap_text("选档次和风格")
	check(f.find("廉价") == null, "普通地段不列廉价档")
	for i in range(2, Sim.TIERS.size()):
		await tap_text(Sim.TIERS[i].name)
		for k in Sim.STYLES:
			if int(Sim.STYLES[k].tier) == i:
				check(Sim.STYLES[k].name in f.look() and Sim.money(Sim.lobby_cost(h, k)) in f.look(), "%s列出了%s，写明大堂的钱" % [Sim.TIERS[i].name, Sim.STYLES[k].name], true)
	check("只有景区" in f.look() and f.find("选江南园林").disabled and Sim.money(ui.sim.renovation_cost(h, "garden")) in f.look(), "这栋楼不能改度假村，写明原因")
	await tap_text("高档")
	await tap(f.find("选新中式"))
	check("新中式" in f.look() and "大堂" in f.look(), "确认框写明选的风格和大堂的钱")
	check("要重新开店吗" in f.look() and f.find("沿用旧店") != null, "开工前问要不要重新开店")
	await tap_text("重新开店")
	check(f.find("重新开店，开始装修") != null, "默认填着旧店名，不改也能开工")
	ui.find_children("*", "LineEdit", true, false)[0].clear()
	ui.find_children("*", "LineEdit", true, false)[0].text_changed.emit("")
	check(f.find("先起个名字").disabled, "店名空着不能开工")
	await type_name("新月楼")
	await tap_text("重新开店，开始装修")
	check(h.reno_kind == "chinese" and int(h.reno) > 0 and h.reopen == "新月楼" and ui.overlay == null, "用手指选新中式，重新开店，改了名")
	h.reno = 0
	h.reno_kind = ""
	h.reopen = ""
	ui.show_manage(ui.tab)
	await f.wait()
	await tap_text("选档次和风格")
	await tap_text("高档")
	await tap(f.find("选新中式"))
	await tap_text("沿用旧店")
	check(h.reno_kind == "chinese" and h.reopen == "", "也可以沿用旧店开工")


## 推广：点一下花钱涨人气
func _test_promotion() -> void:
	await open("有钱，正好出事", "渠道")
	ui.sim.s.event = {}
	var h: Dictionary = ui.sim.player()
	h.style = "clean"
	h.grade = 2
	ui.show_manage(ui.tab)
	await f.wait()
	check("人气 70 以上" in f.look() and "先发笔记" in f.look(), "写明怎么变网红店，没笔记不能买流量")
	var cash: float = ui.sim.live_cash()
	await tap(f.find(ui._yuan(Sim.ADS.notes.cost)))
	check(absf(cash - ui.sim.live_cash() - Sim.ADS.notes.cost) < 1.0 and ui.sim.has_job("ad_notes", h), "用手指请人发笔记，扣一次钱")
	check(f.find("正在做").disabled, "做的时候按钮是灰的")
	h.fame = 80.0
	h.viral = true
	ui.show_manage(ui.tab)
	await f.wait()
	check("网红店" in f.look() and "建议最高房价高 30%" in f.look() and "过气" in f.look(), "红了以后写明好处、代价和什么时候过气")


## 工资、福利和评星
func _test_mood_and_stars() -> void:
	await open("有钱，正好出事", "经营")
	ui.sim.s.event = {}
	ui.show_manage(ui.tab)
	await f.wait()
	var h: Dictionary = ui.sim.player()
	var pay: float = Sim.wages_week(h)
	await tap_text("高 10%")
	check(int(h.policy.pay) == 2 and Sim.wages_week(h) > pay, "用手指给员工加工资")
	await tap_text("员工餐")
	check("meal" in h.perks and "✓ 员工餐" in f.look(), "用手指加员工餐，按钮打勾")
	await tap_text("✓ 员工餐")
	check(h.perks.is_empty(), "再点一下取消")
	# 员工名单：看性格，挑人招
	ui.sim.s.co.cash = 500000
	var coming: int = ui.sim.hiring("cleaners")
	await tap(f.staff("前台")[3])
	check(ui.overlay.find_children("*", "ScrollContainer", true, false)[0].size.y > 400, "名单看得见，没有被压扁")
	check("来了" in f.look() and "：" in f.look(), "名单里能看到员工的特点")
	await tap_text("招人")
	await tap_text("客房员工")
	check(ui.overlay.find_children("*", "ScrollContainer", true, false)[0].size.y > 340, "应聘的人看得见，没有被压扁")
	await tap(f.buttons().filter(func(b): return b.text == "招")[0])
	check(ui.sim.hiring("cleaners") == coming + 1 and not h.jobs[-1].get("who", {}).is_empty() and ui.overlay != null, "挑一个人招进来")
	await tap_text("关闭")
	ui.sim.cancel_hire("cleaners")
	# 拖欠本期工资：二次确认，发薪前可撤销
	h.wages_due = 12000.0
	h.withhold_pay = false
	ui.show_manage(ui.tab)
	await f.wait()
	await tap_text("拖欠本期工资")
	check(ui.overlay != null, "拖欠工资要先确认")
	await tap_text("取消")
	check(not h.withhold_pay and ui.overlay == null, "取消后不拖欠")
	await tap_text("拖欠本期工资")
	await tap_text("确认拖欠")
	check(h.withhold_pay and "已决定拖欠本期工资" in f.look(), "确认后本期工资标记为拖欠")
	await tap_text("撤销拖欠")
	check(not h.withhold_pay, "发薪前可以撤销拖欠")
	await tap_text("口碑")
	await tap_text("三星")
	check("还没有星级" in f.look() and "至少 30 间房" in f.look(), "口碑页列出三星的要求")
	await tap_text("五星")
	check("至少 50 间房" in f.look() and "85%" in f.look(), "切到五星的要求")
	h.rooms = 50
	h.floors = 2
	h.grade = 5
	h.style = "grand"
	h.cond = 100.0
	for p in ui.sim.people_of(h):
		p.mood = 100.0
	h.mood = 100.0
	h.reviews = [[int(ui.sim.s.day), 490.0, 100]]
	h.opened = int(ui.sim.s.day) - 400
	ui.sim.s.co.cash = 900000
	ui.show_manage(ui.tab)
	await f.wait()
	await tap_text("申请 5 星")
	await tap_text("申请")
	check(ui.sim.has_job("star", h), "用手指申请五星")
