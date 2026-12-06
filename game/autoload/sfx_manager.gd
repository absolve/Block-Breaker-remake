extends Node
## 音效管理器（autoload 名 `Sfx`）。
## 参考 E:\boxHead-remake 的 autoload/sfxManage.gd：不预先建固定声道轮转，
## 而是每次播放现 new 一个 AudioStreamPlayer，播完自己 queue_free ——
## 同一个音效连响两声不会互相打断，也不用维护轮转指针。
## 区别只有一个：每种音色仍然限 7 路并发（原版声道池就是 1..7），
## 免得一堆撞墙音同时叠成噪音。

const SOUNDS = {
	"fire": "res://assets/sound/fire.wav",
	"wall": "res://assets/sound/hit_wall.wav",
	"racket": "res://assets/sound/hit_racket.wav",
	"brick": "res://assets/sound/hit_normal.wav",
	"strong": "res://assets/sound/hit_strong.wav",
	"item": "res://assets/sound/item.wav",
	"die": "res://assets/sound/die.wav",
	"win": "res://assets/sound/win.wav",
	"lose": "res://assets/sound/lose.wav",
}
const VOICES = 7            # 原版声道池 1..7 共七路
const BASE_DB = -6.0        # 原版声道音量固定 7，折算成 -6 dB

var streams: Dictionary = {}    # 音色 -> AudioStream（_ready 里一次性载入）
var live: Dictionary = {}       # 音色 -> 正在响的播放器数


func _ready() -> void:
	for key in SOUNDS:
		var s = load(SOUNDS[key]) as AudioStream
		if s == null:
			push_warning("sfx: 音效缺失 %s" % SOUNDS[key])
			continue
		streams[key] = s
		live[key] = 0


## 原版 +0xC5 音效开关：关掉之后所有声道都不出声。
func isMuted() -> bool:
	return Save != null and not Save.soundOn


## 音量滑条（补充功能）：在原版固定的 -6 dB 上叠加存档里的增益。
func volumeDb() -> float:
	return BASE_DB + (Save.volDb() if Save != null else 0.0)


func stream(key: String) -> AudioStream:
	return streams.get(key)


## 播一个音色。key 不在 SOUNDS 里就当没听见。
func play(key: String) -> void:
	if isMuted():
		print_verbose("[sfx] %s（静音）" % key)
		return
	var s = streams.get(key)
	if s == null:
		return
	var n: int = live.get(key, 0)
	if n >= VOICES:
		return                          # 这一路已经满了，和原版「找不到空声道就丢」一致
	live[key] = n + 1
	var p = AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = volumeDb()
	p.finished.connect(onVoiceFinished.bind(key, p))
	add_child(p)
	p.play()
	print_verbose("[sfx] %s → 第 %d/%d 路" % [key, n + 1, VOICES])


## 一路播完：减计数、回收播放器。绑 key 和节点，避免闭包抓到循环变量。
func onVoiceFinished(key: String, p: AudioStreamPlayer) -> void:
	live[key] = maxi(0, int(live.get(key, 1)) - 1)
	if is_instance_valid(p):
		p.queue_free()


## 切场景想立刻静音时调（目前没人调，留着给结局页之类用）。
func stopAll() -> void:
	for c in get_children():
		if c is AudioStreamPlayer:
			c.stop()
			c.queue_free()
	for key in live:
		live[key] = 0