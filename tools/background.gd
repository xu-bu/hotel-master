extends SceneTree
## 在后台跑截图工具，不开窗口、不抢焦点（只能在 Mac 上用）：
## godot --headless --path . -s tools/background.gd -- tools/shots.gd 输出目录
## 用的是编辑器“嵌入运行”的方式。这种方式要连着编辑器，画面大小也由编辑器发过来，这里冒充编辑器。
const LIMIT_MS := 110000


func _init() -> void:
	_run.call_deferred()


## 给截图工具用：换画面大小，等换好再继续
static func resize(tree: SceneTree, px: Vector2i) -> void:
	EngineDebugger.send_message("shots:size", [px])
	while tree.root.size != px:
		await tree.process_frame


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var server := TCPServer.new()
	server.listen(0, "127.0.0.1")
	var pid := OS.create_process(OS.get_executable_path(), ["--path", ProjectSettings.globalize_path("res://"), "--embedded", "--remote-debug", "tcp://127.0.0.1:%d" % server.get_local_port(), "--wid", "1", "--editor-pid", str(OS.get_process_id()), "--fixed-fps", "30", "--disable-vsync", "-s", args[0], "--"] + Array(args.slice(1)))
	var peer: StreamPeerTCP = null
	var broke := false
	while OS.is_process_running(pid):
		if Time.get_ticks_msec() > LIMIT_MS:
			print("超时，停掉")
			broke = true
			OS.kill(pid)
			break
		if peer == null and server.is_connection_available():
			peer = server.take_connection()
		if peer != null:
			peer.poll()
			while peer.get_status() == StreamPeerTCP.STATUS_CONNECTED and peer.get_available_bytes() > 4:
				var m = peer.get_var()  # [消息, 线程, 内容]
				if typeof(m) != TYPE_ARRAY or m.size() < 3:
					continue
				if m[0] == "shots:size":
					peer.put_var(["embed:window_size", 1, m[2]])
				elif m[0] == "debug_enter":  # 脚本出错会停下来等编辑器，直接结束
					print("ERROR 脚本出错：", m[2][1])
					broke = true
					OS.kill(pid)
		await process_frame
	quit(1 if broke else OS.get_process_exit_code(pid))
