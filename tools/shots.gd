extends SceneTree
## 开窗口走一遍流程并截图：godot --path . -s tools/shots.gd -- 输出目录
var ui
var dir := ""
var bad := 0


func _init() -> void:
	dir = OS.get_cmdline_user_args()[0]
	_run.call_deferred()


func shot(title: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [dir, title])


## 真的去点按钮，按文字找
func press(text: String) -> void:
	for b in ui.find_children("*", "Button", true, false):
		if b.text.begins_with(text) and not b.is_queued_for_deletion() and b.is_visible_in_tree():
			if b.disabled:
				print("按钮不可点：", text)
				bad += 1
				return
			b.pressed.emit()
			await process_frame
			return
	print("找不到按钮：", text)
	bad += 1


func _run() -> void:
	ui = load("res://ui/main.tscn").instantiate()
	ui.save_path = "user://shots_save.dat"
	ui.settings_path = "user://shots_settings.cfg"
	ui.delete_save()
	root.add_child(ui)
	await shot("01_title")
	await press("新开一局")
	ui.sim.new_game(42)
	await shot("02_city")
	await press("签下租约")
	await shot("03_unstaffed")
	for b in ui.find_children("*", "Button", true, false):
		if b.text == "开业" and not b.disabled:
			print("没人手时开业按钮应该是灰的")
			bad += 1
	ui.draft.desk = 1
	ui.draft.cleaners = 1
	ui.show_hotel()
	await press("开业")
	await press("结束本周")
	var seen_event := false
	for i in 14:
		var guard := 0
		while not ui.sim.s.event.is_empty() and guard < 10:
			if not seen_event:
				seen_event = true
				await shot("05_event")
				# 停在事件上时退出再继续，事件要还在
				ui.save_game()
				ui.show_title()
				await press("继续")
				if ui.overlay == null:
					print("继续游戏后事件没有弹出来")
					bad += 1
			await press(ui.sim.s.event.options[0])
			guard += 1
		if ui.sim.s.over != "":
			break
		if i == 2:
			await shot("04_report")
		await press("开始第")
		ui.draft.overbook = 15
		await press("结束本周")
	while not ui.sim.s.event.is_empty():
		await press(ui.sim.s.event.options[0])
	ui.close_overlay()
	for i in 5:
		await press(ui.TABS[i])
		await shot("1%d_tab" % i)
	ui.sim.renovate()
	ui.show_hotel()
	await shot("16_reno")
	ui.show_title()
	await shot("17_title_continue")
	ui.sim.retire()
	ui.show_over()
	await shot("18_over")
	print("流程结束，问题 %d 个，见过事件：%s" % [bad, seen_event])
	quit(1 if bad else 0)
