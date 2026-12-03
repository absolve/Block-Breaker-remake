extends Control

## 工程骨架入口场景。
##
## 现在只做三件事，用来确认「视口 / 资源 / 脚本」这条链是通的：
##   1. 把原版标题图 splashbg（240x320）按 2 倍铺满 480x640 的竖屏视口；
##   2. 打印视口与资源数量，方便核对 assets/ 是否拷全；
##   3. Esc 退出。
##
## 后续会按 Snake 重制工程的结构展开：main → intro → select → game，
## 分别对应原版的标题、菜单、关卡选择、对局四个界面。

const NATIVE_SIZE := Vector2i(240, 320)
const SPRITE_DIR := "res://assets/sprite"
const SOUND_DIR := "res://assets/sound"


func _ready() -> void:
	if OS.is_debug_build():
		_report()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_tree().quit()
	elif event.is_action_pressed("launch"):
		get_tree().change_scene_to_file("res://scene/game.tscn")


## 只在调试构建里跑，往控制台打一行自检信息。
func _report() -> void:
	var view := get_viewport_rect().size
	print("[block-breaker] viewport=%dx%d (原机 %dx%d, x%d)" % [
		int(view.x), int(view.y),
		NATIVE_SIZE.x, NATIVE_SIZE.y,
		int(view.x) / NATIVE_SIZE.x,
	])
	print("[block-breaker] assets: %d png / %d wav" % [
		_count_files(SPRITE_DIR, "png"),
		_count_files(SOUND_DIR, "wav"),
	])
	var lv := LevelData.load_file()
	if lv == null:
		print("[block-breaker] levels: 载入失败")
	else:
		print("[block-breaker] levels: %d 关, 第 0 关 %d 块, 第 30 关 %d 块" % [
			lv.count(),
			lv.bricks(0).size(),
			lv.bricks(30).size(),
		])


func _count_files(dir_path: String, ext: String) -> int:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_warning("打不开目录: %s" % dir_path)
		return 0
	var total := 0
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.get_extension().to_lower() == ext:
			total += 1
		name = dir.get_next()
	dir.list_dir_end()
	return total