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

const SAVE_PATH := "user://block_breaker.cfg"
const LEVEL_COUNT := 51          # +0x37C

var level := 0                   # +0x380
var high: Array[int] = []        # +0x1E4 起那张表
var sound_on := true             # +0xC5
## 音量（0.0 ~ 1.0，菜单里 11 档）。**原版没有这个**：只有 +0xC5 一个布尔开关，
## 所有音效固定 -6 dB、BGM 固定 -13 dB。这里加一条连续音量，属于补充功能。
var volume := 1.0


func _ready() -> void:
	reset_progress()
	load_from_disk()


## 全新存档：只有第 1 关可玩（高分为 0，其余 -1 = 锁）。
func reset_progress() -> void:
	level = 0
	high.clear()
	for i in LEVEL_COUNT:
		high.append(-1)
	high[0] = 0
	sound_on = true
	volume = 1.0
	changed.emit()


## 当前音量对应的 dB 增益（0 档直接给 -80 dB 当静音）
func vol_db() -> float:
	if volume <= 0.001:
		return -80.0
	return linear_to_db(volume)


## 按 0.1 一档设音量并立刻存盘
func set_volume(v: float) -> void:
	volume = clampf(snappedf(v, 0.1), 0.0, 1.0)
	save_to_disk()
	changed.emit()


func is_unlocked(index: int) -> bool:
	if index < 0 or index >= LEVEL_COUNT:
		return false
	return high[index] >= 0


## 通关一关：记分数、解锁下一关、把游标推到下一关。
func finish_level(index: int, score: int) -> void:
	if index >= 0 and index < LEVEL_COUNT and score > high[index]:
		high[index] = score
	if index + 1 < LEVEL_COUNT and high[index + 1] < 0:
		high[index + 1] = 0
	level = clampi(index + 1, 0, LEVEL_COUNT - 1)
	save_to_disk()
	changed.emit()


## 失败：什么也不解锁，只记一下最高分。
func fail_level(index: int, score: int) -> void:
	if index >= 0 and index < LEVEL_COUNT and score > high[index]:
		high[index] = score
	save_to_disk()
	changed.emit()


func best_of(index: int) -> int:
	if index < 0 or index >= LEVEL_COUNT:
		return -1
	return high[index]


func set_level(index: int) -> void:
	level = clampi(index, 0, LEVEL_COUNT - 1)
	changed.emit()


func save_to_disk() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "level", level)
	cfg.set_value("progress", "high", high)
	cfg.set_value("settings", "sound", sound_on)
	cfg.set_value("settings", "volume", volume)
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("Save: 写入失败 %s (%d)" % [SAVE_PATH, err])


func load_from_disk() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	if cfg.has_section_key("progress", "level"):
		level = int(cfg.get_value("progress", "level"))
	if cfg.has_section_key("settings", "sound"):
		sound_on = bool(cfg.get_value("settings", "sound"))
	if cfg.has_section_key("settings", "volume"):
		volume = clampf(float(cfg.get_value("settings", "volume")), 0.0, 1.0)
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