extends Node
## 音效全部用代码合成，不需要音频文件。
const RATE := 22050
var enabled := true
var _streams := {}
var _players: Array = []
var _started: Array[int] = []
var _ui_player: AudioStreamPlayer


func _ready() -> void:
	# 每个音：[频率, 开始秒, 时长, 音量]
	_streams = {
		"click": _make([[660.0, 0.0, 0.05, 0.35]]),
		"no": _make([[196.0, 0.0, 0.09, 0.4]]),  # 点了灰的按钮
		"hire": _make([[784.0, 0.0, 0.08, 0.32], [1046.5, 0.07, 0.16, 0.32]]),
		"coin": _make([[1175.0, 0.0, 0.05, 0.14], [1568.0, 0.04, 0.12, 0.14]]),
		"event": _make([[880.0, 0.0, 0.16, 0.5], [622.0, 0.15, 0.30, 0.5]]),
		"good": _make([[523.0, 0.0, 0.12, 0.4], [659.0, 0.09, 0.12, 0.4], [784.0, 0.18, 0.28, 0.4]]),
		"bad": _make([[330.0, 0.0, 0.18, 0.5], [247.0, 0.16, 0.36, 0.5]]),
		"open": _make([[1319.0, 0.0, 0.35, 0.35], [1047.0, 0.18, 0.5, 0.35]]),
	}
	_ui_player = AudioStreamPlayer.new()
	add_child(_ui_player)
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
		_started.append(0)


## 按钮点击专用通道：连点或事件音占满时也不会吞掉按键音
func play_ui(key: String) -> void:
	if not enabled or not _streams.has(key):
		return
	_ui_player.stop()
	_ui_player.stream = _streams[key]
	_ui_player.play()


func play(key: String) -> void:
	if not enabled or not _streams.has(key):
		return
	var now := Time.get_ticks_msec()
	for i in _players.size():
		var p: AudioStreamPlayer = _players[i]
		if not p.playing:
			p.stream = _streams[key]
			p.play()
			_started[i] = now
			return
	# 通道全满时抢占最早开始的，避免事件提示音静默丢失
	var oldest := 0
	for i in range(1, _players.size()):
		if _started[i] < _started[oldest]:
			oldest = i
	var p: AudioStreamPlayer = _players[oldest]
	p.stop()
	p.stream = _streams[key]
	p.play()
	_started[oldest] = now


func _make(notes: Array) -> AudioStreamWAV:
	var length := 0.0
	for n in notes:
		length = maxf(length, n[1] + n[2])
	var count := int(length * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / RATE
		var v := 0.0
		for n in notes:
			var u: float = t - n[1]
			if u >= 0.0 and u < n[2]:
				var env := minf(1.0, u / 0.004) * pow(1.0 - u / n[2], 2.0)
				v += (sin(TAU * n[0] * u) + 0.25 * sin(TAU * n[0] * 2.0 * u)) * env * n[3]
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	return s
