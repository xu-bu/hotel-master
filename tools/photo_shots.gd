extends SceneTree
## 截选楼界面（三种屏幕）和每种样子的照片大图，看招牌对不对：
## 在后台跑，不开窗口：godot --headless --path . -s tools/background.gd -- tools/photo_shots.gd 输出目录 [只看哪种样子，如 designer_old，不写就全看]
const Background = preload("res://tools/background.gd")
var dir := ""


func _init() -> void:
	_run.call_deferred()


func shot(title: String) -> void:
	for i in 4:
		await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png("%s/%s.png" % [dir, title])


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	dir = args[0]
	await Background.resize(self, Vector2i(1280, 800))
	var ui = load("res://ui/main.tscn").instantiate()
	ui.save_path = "user://photo_shots.dat"
	ui.settings_path = "user://photo_shots.cfg"
	root.add_child(ui)
	ui.sfx.enabled = false
	for px in [Vector2i(1280, 800), Vector2i(2048, 1536), Vector2i(2400, 1080)]:
		await Background.resize(self, px)
		ui.sim.new_game(42)
		ui.show_city()
		await shot("picker_%d" % px.x)
	await Background.resize(self, Vector2i(1280, 800))
	for look in ui.Photos.LOOKS:  # 每种样子的大图，写一个短店名和一个长店名
		if args.size() > 1 and args[1] != look:
			continue
		for title in ["云栖小筑", "江南春晓大酒店"]:
			ui._show_photos(look, title, title, {})
			await shot("%s_%d" % [look if look != "" else "shabby", title.length()])
	quit()
