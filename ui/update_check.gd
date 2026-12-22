extends Node
## 启动时查有没有新版本。做法和 tv-controller 一样：读最新 Release 附带的 update.json，
## 不用 api.github.com（没登录时每小时只能查 60 次，共享网络很容易被拒）。
signal finished

const REPO := "https://github.com/xu-bu/hotel-master"
const FEED := REPO + "/releases/latest/download/update.json"
const WAIT_SECONDS := 8.0

var feed := FEED
var current := code_of(str(ProjectSettings.get_setting("application/config/version")))
var state := "idle"  # idle / checking / latest / old / offline
var latest := {}  # {"code": 3, "name": "0.1.3"}
var settings_path := ""


## 版本号最后一段就是构建号："0.1.3" -> 3
static func code_of(version: String) -> int:
	return int(version.get_slice(".", version.get_slice_count(".") - 1))


## 读 update.json。格式不对就返回空，不当成新版本。
static func parse(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {}
	var code = json.data.get("versionCode")
	var title = json.data.get("versionName")
	if typeof(code) != TYPE_FLOAT or typeof(title) != TYPE_STRING:
		return {}
	var pattern := RegEx.create_from_string("^\\d+\\.\\d+\\.\\d+$")
	if code < 1 or pattern.search(title) == null or code_of(title) != int(code):
		return {}
	return {"code": int(code), "name": title}


## 下载地址只由版本号拼出来，永远指向自己的仓库
static func apk_url(info: Dictionary) -> String:
	return "%s/releases/download/v%s/hotel-master-%s.apk" % [REPO, info.name, info.name]


func start() -> void:
	# 以前查到过更新的版本：断网也不能进
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) == OK:
		latest = parse(str(cfg.get_value("update", "latest", "")))
	state = "checking"
	var http := HTTPRequest.new()
	http.timeout = WAIT_SECONDS
	http.body_size_limit = 65536
	add_child(http)
	http.request_completed.connect(func(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray):
		http.queue_free()
		_done(body.get_string_from_utf8() if result == HTTPRequest.RESULT_SUCCESS and status == 200 else ""))
	# 时间戳绕开缓存
	if http.request("%s?t=%d" % [feed, int(Time.get_unix_time_from_system())], ["User-Agent: hotel-master"]) != OK:
		http.queue_free()
		_done.call_deferred("")


func _done(text: String) -> void:
	var info := parse(text)
	if not info.is_empty():
		latest = info
		var cfg := ConfigFile.new()
		cfg.load(settings_path)
		cfg.set_value("update", "latest", JSON.stringify({"versionCode": info.code, "versionName": info.name}))
		cfg.save(settings_path)
	if not latest.is_empty() and int(latest.code) > current:
		state = "old"
	else:
		state = "offline" if info.is_empty() else "latest"
	finished.emit()
