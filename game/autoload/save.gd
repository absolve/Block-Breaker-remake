extends Node

## 全局进度与设置（autoload 名：Save）。
##
## 字段对照原版 `Brick::DZK_Screen`：
##   +0x37C  总关卡数 51
##   +0x380  当前关卡号
##   +0x1E4 起，每 4 字节一项：第 k 关的最高分。**值 < 0 表示这一关还没解锁**
##   +0xC5   音效开关
##
## 原版把这些都放在内存里（选关页直接读 +0x1E4 判锁，见 0x80A070D4）。
## 丁果机器有没有落盘不清楚，这里补一个 ConfigFile，存在 user:// 下。

signal changed

const SAVE_NAME = "block_breaker.cfg"
const USER_SAVE_PATH = "user://" + SAVE_NAME
const LEVEL_COUNT = 51          # +0x37C

## 真实落盘路径。编辑器里走 `user://`（Windows 上是
## `%APPDATA%\Godot\app_userdata\Block Breaker Remake\`）；
## 导出的 exe 放在可执行文件同目录，整个文件夹拷走就带着存档和设置。
## exe 目录不可写（例如装在 Program Files）时自动回退到 `user://`。
var SAVE_PATH: String = USER_SAVE_PATH

var level = 0              # +0x380
var high: Array[int] = []  # +0x1E4 起那张表
var soundOn = true         # +0xC5
## 音量（0.0 ~ 1.0，菜单里 11 档）。**原版没有这个**：只有 +0xC5 一个布尔开关，
## 所有音效固定 -6 dB、BGM 固定 -13 dB。这里加一条连续音量，属于补充功能。
var volume = 1.0
## 界面语言（`zh` / `en`）。同样原版没有，由 `I18n` 读写。
var lang = "zh"


func _ready() -> void:
	SAVE_PATH = resolveSavePath()
	if not OS.has_feature("editor"):
		print("[save] 存档路径 %s" % SAVE_PATH)
	resetProgress()
	loadFromDisk()


## 决定存档存哪儿：编辑器用 user://，导出的可执行文件用 exe 同目录。
func resolveSavePath() -> String:
	if OS.has_feature("editor"):
		return USER_SAVE_PATH
	var dir = OS.get_executable_path().get_base_dir()
	if dir.is_empty():
		return USER_SAVE_PATH
	var abs = dir.path_join(SAVE_NAME)
	# 用一个临时文件探一下目录能不能写（直接拿存档本身试会清掉进度）
	var probePath = abs + ".probe"
	var probe = FileAccess.open(probePath, FileAccess.WRITE)
	if probe == null:
		push_warning("Save: exe 目录不可写（%s，err=%d），回退到 %s"
			% [abs, FileAccess.get_open_error(), USER_SAVE_PATH])
		return USER_SAVE_PATH
	probe.close()
	DirAccess.remove_absolute(probePath)
	return abs


## 全新存档：只有第 1 关可玩（高分为 0，其余 -1 = 锁）。
func resetProgress() -> void:
	level = 0
	high.clear()
	for i in LEVEL_COUNT:
		high.append(-1)
	high[0] = 0
	soundOn = true
	volume = 1.0
	lang = "zh"
	changed.emit()


## 当前音量对应的 dB 增益（0 档直接给 -80 dB 当静音）
func volDb() -> float:
	if volume <= 0.001:
		return -80.0
	return linear_to_db(volume)


## 按 0.1 一档设音量并立刻存盘
func setVolume(v: float) -> void:
	volume = clampf(snappedf(v, 0.1), 0.0, 1.0)
	saveToDisk()
	changed.emit()


func isUnlocked(index: int) -> bool:
	if index < 0 or index >= LEVEL_COUNT:
		return false
	return high[index] >= 0


## 通关一关：记分数、解锁下一关、把游标推到下一关。
func finishLevel(index: int, score: int) -> void:
	if index >= 0 and index < LEVEL_COUNT and score > high[index]:
		high[index] = score
	if index + 1 < LEVEL_COUNT and high[index + 1] < 0:
		high[index + 1] = 0
	level = clampi(index + 1, 0, LEVEL_COUNT - 1)
	saveToDisk()
	changed.emit()


## 失败：什么也不解锁，只记一下最高分。
func failLevel(index: int, score: int) -> void:
	if index >= 0 and index < LEVEL_COUNT and score > high[index]:
		high[index] = score
	saveToDisk()
	changed.emit()


func bestOf(index: int) -> int:
	if index < 0 or index >= LEVEL_COUNT:
		return -1
	return high[index]


## 选关页 / 菜单 START 改游标时立刻落盘，免得选完关直接退出又跳回旧关。
func setLevel(index: int) -> void:
	level = clampi(index, 0, LEVEL_COUNT - 1)
	saveToDisk()
	changed.emit()


func saveToDisk() -> void:
	var cfg = ConfigFile.new()
	cfg.set_value("progress", "level", level)
	cfg.set_value("progress", "high", high)
	cfg.set_value("settings", "sound", soundOn)
	cfg.set_value("settings", "volume", volume)
	cfg.set_value("settings", "lang", lang)
	var err = cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("Save: 写入失败 %s (%d)" % [SAVE_PATH, err])


func loadFromDisk() -> void:
	var cfg = ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	if cfg.has_section_key("progress", "level"):
		level = int(cfg.get_value("progress", "level"))
	if cfg.has_section_key("settings", "sound"):
		soundOn = bool(cfg.get_value("settings", "sound"))
	if cfg.has_section_key("settings", "volume"):
		volume = clampf(float(cfg.get_value("settings", "volume")), 0.0, 1.0)
	if cfg.has_section_key("settings", "lang"):
		lang = str(cfg.get_value("settings", "lang"))
	if cfg.has_section_key("progress", "high"):
		var raw: Variant = cfg.get_value("progress", "high")
		if raw is Array:
			var arr: Array = raw
			high.clear()
			for i in LEVEL_COUNT:
				high.append(-1)
			for i in mini(arr.size(), LEVEL_COUNT):
				high[i] = int(arr[i])
			if high[0] < 0:
				high[0] = 0
	changed.emit()
