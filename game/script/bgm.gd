extends Node

## 背景音乐（autoload `Bgm`，跨场景不中断）。
##
## 原版只有一首曲子：`title.s3dtex` 同级的 `title.war` → `assets/sound/title.wav`，
## 16000 Hz / 16 bit / 单声道 / 6.7 秒，循环播放。反汇编里的播放入口是
## `0x80A0D838(music, &snd, loop, 7)`，第 3 个参数就是循环标志。
##
## 音量压得比较低（-13 dB），因为它要垫在音效底下全程循环；
## 音效开关 `Save.sound_on`（原版 `+0xC5`）一改，这里跟着停 / 放。

const BGM := "res://assets/sound/title.wav"
const VOLUME_DB := -13.0

var _player: AudioStreamPlayer
var _running := false
var _vol := -1.0


func _ready() -> void:
	# 无头跑自检时不需要出声，也省掉一次 wav 解码
	if DisplayServer.get_name() == "headless":
		return
	_player = AudioStreamPlayer.new()
	var s := load(BGM) as AudioStreamWAV
	if s == null:
		push_warning("bgm.gd: 载入失败 %s" % BGM)
		return
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = 0                    # 0 表示到采样末尾
	_player.stream = s
	_player.volume_db = VOLUME_DB
	add_child(_player)


func _process(_delta: float) -> void:
	if _player == null:
		return
	# 音量滑条（补充功能，原版只有 +0xC5 开关）：跟着 Save.volume 走，一改立刻生效
	var v: float = Save.volume if Save != null else 1.0
	if not is_equal_approx(v, _vol):
		_vol = v
		_player.volume_db = VOLUME_DB + (Save.vol_db() if Save != null else 0.0)
	var on: bool = Save.sound_on if Save != null else true
	if on == _running:
		return
	_running = on
	if on:
		_player.play()
	else:
		_player.stop()
	print_verbose("[bgm] %s（sound_on=%s）" % ["play" if on else "stop", on])


## 音效/音乐统一开关（菜单和暂停页都走这里，改存档 + 立即生效）
static func set_sound(on: bool) -> void:
	if Save != null:
		Save.sound_on = on
		Save.save_to_disk()