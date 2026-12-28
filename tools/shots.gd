extends SceneTree
## 在后台走一遍流程并截图，不开窗口：godot --headless --path . -s tools/background.gd -- tools/shots.gd 输出目录
const Finger = preload("res://tests/finger.gd")
const Background = preload("res://tools/background.gd")
var ui
var finger
var dir := ""
var bad := 0


func _init() -> void:
	dir = OS.get_cmdline_user_args()[0]
	_run.call_deferred()


func expect(ok: bool, what: String) -> void:
	if not ok:
		print("不对：", what)
		bad += 1


func shot(title: String) -> void:
	for i in 3:
		await process_frame
	RenderingServer.force_draw()  # 不等信号：窗口被挡住时信号可能不来
	root.get_texture().get_image().save_png("%s/%s.png" % [dir, title])


## 用真触摸点按钮，按文字找
func press(text: String) -> void:
	var b: Button = finger.find(text)
	expect(b != null and not b.disabled, "按钮找不到或不可点 " + text)
	if b != null:
		await finger.tap(b)


## 点某一行的 + 号
## 点“招人”，招第一个来应聘的，再关掉
func hire(role: String) -> void:
	var r: Array = finger.staff(role)
	expect(not r.is_empty(), "找不到招人按钮 " + role)
	if not r.is_empty():
		await finger.tap(r[4])
		await press("招")
		await press("关闭")


func plus(row_title: String) -> void:
	var r: Array = finger.row(row_title)
	expect(not r.is_empty() and not r[4].disabled, "+ 找不到或不可点 " + row_title)
	if not r.is_empty():
		await finger.tap(r[4])


## 让时间走到指定的天数和时刻，事件一律选第一项
func play_until(day: int, clock: float, answer := true) -> void:
	var guard := 0
	while ui.mode == "hotel" and guard < 20000:
		if int(ui.sim.s.day) > day + 1 or (int(ui.sim.s.day) == day + 1 and ui.sim.s.clock >= clock):
			return
		if answer and ui.event_card != null and ui.sim.event_visible():
			await press(ui.sim.s.event.options[0])
		await process_frame
		guard += 1


func _run() -> void:
	await Background.resize(self, Vector2i(1280, 800))
	ui = load("res://ui/main.tscn").instantiate()
	ui.save_path = "user://shots_save.dat"
	ui.settings_path = "user://shots_settings.cfg"
	ui.delete_save()
	root.add_child(ui)
	ui.sfx.enabled = false
	finger = Finger.new(self, ui)
	await shot("01_title")
	ui.updater.state = "old"
	ui.updater.latest = {"code": 9, "name": "0.1.9"}
	ui.show_title()
	await shot("01b_update")
	ui.updater.state = "idle"
	ui.show_title()
	await press("新开一局")
	ui.sim.new_game(42)
	await shot("02_city")
	await press("西湖边")
	await shot("02d_empty")
	await press("半山")
	await shot("02g_poor")
	await press("武林广场")
	await shot("02e_takeover")
	await press("深圳")
	await shot("02h_sz")
	await press("会展中心")
	await shot("02i_sz_big")
	await press("科技园")
	await shot("02j_sz_tech")
	await press("杭州")
	await press("河坊街")
	await press("下一步")
	await shot("02a_name")
	var name_box: LineEdit = ui.find_children("*", "LineEdit", true, false)[0]
	name_box.text = "梧桐小院"
	name_box.text_changed.emit(name_box.text)
	await press("下一步：选员工")
	await plus("客房员工")
	await shot("02b_crew")
	# 故意一个人都不带，检查开业按钮
	await press("加一台自助入住机")
	await shot("02f_kiosk")
	await press("✓ 自助入住机")
	for title in ["前台", "前台", "前台", "客房员工", "客房员工"]:
		await finger.tap(finger.row(title)[3])
	await press("签下租约")
	expect(ui.open_button != null and ui.open_button.disabled, "没人手时开业按钮应该是灰的")
	await press("经营")
	var frozen: float = ui.sim.s.clock
	for i in 30:
		await process_frame
	expect(ui.sim.s.clock == frozen, "管理界面里时间应该停住")
	for i in 3:
		await hire("前台")
	await hire("客房员工")
	await shot("02c_hiring")
	await press("回到酒店")
	for i in 20:
		await process_frame
	expect(ui.sim.s.clock > frozen, "回到酒店后时间应该继续走")
	await shot("03_hiring")
	ui.day_seconds = 0.6
	await play_until(3, 0.2)
	await press("开业")
	await play_until(6, 0.0)
	ui.day_seconds = 8.0
	await play_until(6, 0.45)
	await shot("04_morning")
	await play_until(6, 0.71)
	await shot("05_checkin")
	await play_until(6, 0.9)
	await shot("06_night")
	ui._show_team("desk")
	await shot("06b_team")
	ui.close_overlay()
	ui.sim.player().open = false
	await shot("06c_closed")
	ui.sim.player().open = true
	ui.day_seconds = 0.25
	await play_until(100, 0.5)
	await shot("07_week15")
	# 退出再继续，进度不变
	ui.day_seconds = 1000000.0  # 真触摸要花几帧，先让时间停住
	var cash: float = ui.sim.live_cash()
	await press("菜单")
	await press("继续")
	expect(absf(ui.sim.live_cash() - cash) < 2.0, "退出再继续，现金应该不变")
	# 事件卡片
	ui.sim._push_event({"kind": "boiler", "title": "热水设备坏了", "text": "设备老化太久，今天彻底罢工，全楼没有热水。", "options": ["今天急修，换新零件（¥9,000）", "先凑合修一下（¥2,500，停 2 天热水，还会再坏）", "暂时不修（一直没有热水）"], "day": int(ui.sim.s.day) - 1, "t": 0.0})
	ui.day_seconds = 20.0
	await process_frame
	await shot("08_event")
	var was: Dictionary = ui.sim.s.event
	ui.sim.s.event = was.duplicate()
	ui.sim.s.event.merge({"kind": "walk", "title": "1 位客人到店，没有房了", "text": ui.sim.full_text(9, 3, 0, 0) + ui.sim.walk_why(1, 0, ""), "options": ["转去别的酒店，付房费和车费（¥560）", "道歉退款，不赔偿（会有差评）"], "count": 1, "cost": 560}, true)
	await process_frame
	await shot("08b_noroom")
	# 随机事件：恶意竞争和其他，还有经营页写着哪些事在影响这家店
	var luck := RandomNumberGenerator.new()
	luck.seed = 7
	var keep: Dictionary = ui.sim.s.duplicate(true)
	for kind in ui.Sim.SABOTAGE + ui.Sim.LUCK:
		ui.sim.s.event = {}
		ui.sim.s.queue = []
		ui.sim._random_event(ui.sim.player(), kind, int(ui.sim.s.day) - 1, luck)
		ui.sim.s.event.t = 0.0
		await process_frame
		await shot("09_" + kind)
		if kind in ["war", "road", "film", "tour"]:
			ui.sim.answer(0)
	ui.sim.s.event = {}
	await press("经营")
	for x in ui.find_children("*", "ScrollContainer", true, false):
		x.scroll_vertical = 420
	await process_frame
	await shot("09_happening")
	await press("回到酒店")
	ui.sim.s = keep
	ui.sim.s.event = was
	await process_frame
	for i in ui.TABS.size():
		await press(ui.TABS[i])
		if i == 1:
			await shot("20_event_paused")
			await press("今天急修")
		await shot("1%d_tab" % i)
	# 破产公司的资产：查清楚、买下、挂牌卖
	ui.sim.s.event = {}
	ui.sim.s.queue = []
	ui.sim.s.co.cash += 2000000
	ui.sim._push_event({"kind": "deal", "day": int(ui.sim.s.day) - 1, "t": 0.0, "asset": 2, "price": 640000, "fee": 8500, "worth": 880000.0, "bad": false, "title": "一家连锁餐饮公司破产，低价卖资产", "text": "临街小铺面，评估价 ¥850,000，现在只要 ¥640,000。东西便宜，但可能藏着问题。", "options": ["先花 ¥8,500 请人查清楚", "不查，直接买（¥640,000）", "不买"], "need": [8500, 640000, 0]})
	await press("回到酒店")
	await shot("21_deal")
	await press("先花")
	await shot("22_deal_checked")
	await press("买下")
	await press("银行")
	expect(ui.sim.s.assets.size() == 1, "应该买到了铺面")
	await press("挂牌卖")
	await shot("23_assets")
	# 在租来的楼里多租房间
	ui.show_manage(ui.TABS.find("设施"))
	await shot("23d_lease")
	await press("租下来")
	await shot("23e_lease_confirm")
	await press("取消")
	# 买楼、翻修、加盖
	ui.sim.s.co.cash += 2000000
	for i in 13:
		ui.sim.s.history[-1 - i].op = 30000.0
	ui.show_manage(ui.TABS.find("银行"))
	ui.sim._add_loan("经营贷款", 60000.0, 12)
	await press("5 年")
	await shot("23b_bank")
	await press("1 年")
	await shot("23c_bank_short")
	ui.sim.s.co.loans = []
	await press("买，贷 15 年")
	await press("买下")
	expect(ui.sim.player().owned, "应该买下了楼")
	await press("设施")
	await press("加盖第")
	await press("提交申请")
	expect(not ui.sim.player().build.is_empty(), "应该在等审批")
	ui.sim._stage(ui.sim.player(), "work", 30, false)
	await shot("15_owned")
	await press("设施")
	await shot("24_own_photo")
	await press("看照片")
	await shot("25_own_large")
	await press("关闭")
	ui.sim.player().build = {}
	ui.show_manage(ui.tab)
	# 签一栋空楼：起名、选风格、装修，完工后再看装修选项
	ui.sim.s.co.cash += 20000000
	ui.sim.s.hotels = ui.sim.s.hotels.filter(func(h): return h.player)
	await press("公司")
	await press("再租一栋楼")
	await press("西湖边")
	await press("半山")
	await shot("29a_need")
	await press("下一步：起名")
	await shot("29a2_cheap")
	await press("返回")
	await press("河坊街")
	await shot("29a3_again")
	await press("西湖边")
	await shot("29_empty")
	await press("下一步：起名")
	await shot("29b_noname")
	var box: LineEdit = ui.find_children("*", "LineEdit", true, false)[0]
	box.text = "云栖小筑"
	box.text_changed.emit(box.text)
	await press("高档")
	await press("设计师")
	await shot("29c_build")
	await press("签约，开始装修")
	await shot("29d_fitting")
	ui.sim.s.co.loans = []
	ui.sim.s.assets = []
	await press("跳到装修完成")
	for i in 200:
		if ui.skipping < 0:
			break
		if ui.sim.event_visible():
			ui.sim.answer(ui.Sim.default_choice(ui.sim.s.event))
		await process_frame
	await shot("29d2_skipped")
	expect(not ui.sim.player().bare, "应该跳到了装修完成")
	ui.show_manage(ui.TABS.find("设施"))
	await shot("29e_done")
	await finger.tap(finger.fac("自助餐厅"))
	await shot("24b_facility")
	await press("取消")
	ui.sim.player().cond = 60.0
	ui.show_manage(ui.tab)
	await press("看照片")
	await shot("29f_aged")
	await press("关闭")
	ui.sim.player().cond = 98.0
	ui.show_manage(ui.tab)
	await press("选档次和风格")
	await press("高档")
	await shot("26_styles")
	await press("选轻奢")
	await shot("26c_reopen")
	await press("重新开店")
	await shot("26d_rename")
	await press("返回")
	await press("取消")
	await press("选档次和风格")
	await press("度假村")
	await shot("26b_resort")
	await press("取消")
	ui.sim.s.sel = int(ui.sim.mine()[0].id)
	await press("口碑")
	await shot("27_stars")
	await press("经营")
	await press("员工餐")
	ui.left_scroll.scroll_vertical = 2000
	await shot("28_mood")
	var crew: Array = ui.sim.player().team.desk
	ui.sim.s.bonds = [{"a": int(crew[0].id), "b": int(crew[1].id), "kind": -1}] if crew.size() > 1 else []
	ui._show_team("desk")
	await shot("28b_team")
	ui.sim.hire("desk", ui.sim.player(), ui.sim.applicants("desk")[0])
	ui._show_hire("desk")
	await shot("28d_hire")
	ui.sim.cancel_hire("desk")
	for i in crew.size():
		crew[i].mood = [90.0, 72.0, 22.0][i % 3]
	ui._show_team("desk")
	await shot("28c_moods")
	ui.sim.s.bonds = []
	await press("关闭")
	var promo: Dictionary = ui.sim.player()
	promo.fame = 42.0
	await press("渠道")
	await shot("36_promo")
	promo.fame = 83.0
	promo.viral = true
	ui.show_manage(ui.tab)
	await shot("36b_viral")
	await press("回到酒店")
	await shot("36c_hotel")
	promo.viral = false
	promo.fame = 0.0
	await press("设施")
	# 三家店：自己管一家，店长管一家，店长再管一家大的
	await press("公司")
	await press("再租一栋楼")
	await press("滨江")
	await shot("30_expand")
	await press("下一步")
	var expand_box: LineEdit = ui.find_children("*", "LineEdit", true, false)[0]
	expand_box.text = "江畔客栈"
	expand_box.text_changed.emit(expand_box.text)
	await press("下一步：选员工")
	await finger.tap(finger.buttons().filter(func(b): return b.text == "选")[0])
	ui.find_children("*", "ScrollContainer", true, false).map(func(x): x.scroll_vertical = 2000)
	await shot("31_expand_crew")
	await press("签下租约")
	await press("开业")
	ui.sim.expand(9, {"desk": 3, "cleaners": 5, "mgr": ui.sim.candidates()[0], "kiosk": true})
	ui.sim.open_hotel()
	ui.sim.player().corp = [{"name": "一家设计院", "rooms": 4, "price": 300, "until": int(ui.sim.s.day) + 80}]
	ui.sim.player().gear = {"bed": {"rooms": range(12), "day": int(ui.sim.s.day)}}
	ui.day_seconds = 0.25
	await play_until(int(ui.sim.s.day) + 16, 0.6)
	ui.day_seconds = 1000000.0
	ui.sim.s.event = {}
	ui.sim.s.queue = []
	await shot("32_three")
	for t in ui.TABS:
		await press(t)
		await shot("33_%d" % ui.TABS.find(t))
	var before := int(ui.sim.s.sel)
	var few: Dictionary = ui.sim.mine().filter(func(h): return int(h.rooms) > 30)[0]
	few.policy.desk = 1
	few.tech = 0
	ui.sim.s.sel = int(few.id)
	await press("经营")
	ui.left_scroll.scroll_vertical = 430
	await shot("33b_short")
	ui.sim.s.sel = before
	await press("设施")
	await finger.tap(finger.buttons().filter(func(b): return b.text == "选房间")[1])
	for room in ["301", "302", "405"]:
		await press(room)
	await shot("34_rooms")
	await press("取消")
	ui.sim.s.event = ui.sim._lease_offer(ui.sim.player(), int(ui.sim.s.day) - 1)
	ui.sim.s.event.t = 0.0
	await press("回到酒店")
	await shot("35_lease")
	await finger.tap(finger.find("速度"))
	await shot("35b_speed")
	ui.show_hotel()
	ui.sim.s.event = {}
	ui.sim.s.sel = int(ui.sim.mine()[0].id)
	ui.show_hotel()
	ui.day_seconds = 1.0
	await play_until(int(ui.sim.s.day) + 2, 0.7)
	await shot("16_building")
	ui.sim.retire()
	ui.show_over()
	await shot("18_over")
	print("流程结束，问题 %d 个" % bad)
	quit(1 if bad else 0)
