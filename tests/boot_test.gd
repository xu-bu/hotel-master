extends SceneTree
## 最基本的检查：游戏能打开，能新开一局、签约、进酒店画面。发布前在 GitHub 上跑，全套测试在本地跑。
## godot --headless --path . -s tests/boot_test.gd
var failed := 0


func _init() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("通过  " if ok else "失败  ") + what)
	if not ok:
		failed += 1


func _run() -> void:
	var ui = load("res://ui/main.tscn").instantiate()
	ui.save_path = "user://boot_test.dat"
	ui.settings_path = "user://boot_test.cfg"
	root.add_child(ui)
	ui.sfx.enabled = false
	await process_frame
	check(ui.screen.get_child_count() > 0, "标题画面能打开")
	ui.sim.new_game(42)
	ui.show_city()
	await process_frame
	check(ui.mode != "hotel" and ui.screen.get_child_count() > 0, "选楼画面能打开")
	ui.sim.choose_lot(0, {"desk": 3, "cleaners": 1, "tech": 0}, {"sign": "梧桐小院"})
	ui.sim.open_hotel()
	ui.show_hotel()
	for i in 10:
		await process_frame
	check(ui.mode == "hotel" and float(ui.sim.s.clock) > 0.0, "酒店画面能打开，时间会走")
	for i in ui.TABS.size():
		ui.show_manage(i)
		await process_frame
	check(ui.mode == "manage", "每个管理页都能打开")
	ui.delete_save()
	print("失败 %d 项" % failed)
	quit(1 if failed else 0)
