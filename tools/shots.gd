extends SceneTree
## 开窗口走一遍流程并截图：godot --path . --fixed-fps 30 --disable-vsync -s tools/shots.gd -- 输出目录
var ui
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


## 真的去点按钮，按文字找
func press(text: String) -> void:
	for b in ui.find_children("*", "Button", true, false):
		if b.text.begins_with(text) and not b.is_queued_for_deletion() and b.is_visible_in_tree():
			expect(not b.disabled, "按钮不可点 " + text)
			if not b.disabled:
				b.pressed.emit()
				await process_frame
			return
	expect(false, "找不到按钮 " + text)


## 点某一行的 + 号
func plus(row_title: String) -> void:
	for l in ui.find_children("*", "Label", true, false):
		if l.text == row_title and l.is_visible_in_tree():
			var row: Node = l.get_parent().get_parent()
			row.get_child(row.get_child_count() - 1).pressed.emit()
			await process_frame
			return
	expect(false, "找不到这一行 " + row_title)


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
	ui = load("res://ui/main.tscn").instantiate()
	ui.save_path = "user://shots_save.dat"
	ui.settings_path = "user://shots_settings.cfg"
	ui.delete_save()
	root.add_child(ui)
	ui.sfx.enabled = false
	await shot("01_title")
	await press("新开一局")
	ui.sim.new_game(42)
	await shot("02_city")
	await press("签下租约")
	expect(ui.open_button != null and ui.open_button.disabled, "没人手时开业按钮应该是灰的")
	await press("经营")
	var frozen: float = ui.sim.s.clock
	for i in 30:
		await process_frame
	expect(ui.sim.s.clock == frozen, "管理界面里时间应该停住")
	await plus("前台")
	await plus("客房员工")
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
	ui.day_seconds = 0.25
	await play_until(100, 0.5)
	await shot("07_week15")
	# 退出再继续，进度不变
	var cash: float = ui.sim.live_cash()
	await press("菜单")
	await press("继续")
	expect(absf(ui.sim.live_cash() - cash) < 2.0, "退出再继续，现金应该不变")
	# 事件卡片
	ui.sim._push_event({"kind": "boiler", "title": "热水设备坏了", "text": "设备老化太久，今天彻底罢工，全楼没有热水。", "options": ["今天急修，换新零件（¥9,000）", "先凑合修一下（¥2,500，停 2 天热水，还会再坏）", "暂时不修（一直没有热水）"], "day": int(ui.sim.s.day) - 1, "t": 0.0})
	ui.day_seconds = 20.0
	await process_frame
	await shot("08_event")
	for i in ui.TABS.size():
		await press(ui.TABS[i])
		if i == 1:
			await shot("20_event_paused")
			await press("今天急修")
		await shot("1%d_tab" % i)
	# 买楼、翻修、加盖
	ui.sim.player().cash += 2000000
	for i in 13:
		ui.sim.s.history[-1 - i].op = 30000.0
	ui.show_manage(4)
	await press("买，固定")
	await press("买下")
	expect(ui.sim.player().owned, "应该买下了楼")
	await press("设施")
	await press("加盖第")
	await press("提交申请")
	expect(not ui.sim.player().build.is_empty(), "应该在等审批")
	ui.sim._stage(ui.sim.player(), "work", 30, false)
	await shot("15_owned")
	await press("回到酒店")
	ui.day_seconds = 1.0
	await play_until(int(ui.sim.s.day) + 2, 0.7)
	await shot("16_building")
	ui.sim.retire()
	ui.show_over()
	await shot("18_over")
	print("流程结束，问题 %d 个" % bad)
	quit(1 if bad else 0)
