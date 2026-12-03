extends Node

## 调试用：给标题 / 菜单 / 选关这类没有对局钩子的界面截图。
##
##   godot --path game res://scene/menu.tscn -- --shot=<绝对.png> --shotframe=12
##
## 和 game.gd 里的 --shot 一样，跑够帧数再存，避免第一帧还没画完拿到黑图。

const DEFAULT_FRAME := 12

var _path := ""
var _at := DEFAULT_FRAME
var _n := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			_path = arg.split("=", true, 1)[1]
		elif arg.begins_with("--shotframe="):
			_at = int(arg.split("=")[1])


func _process(_delta: float) -> void:
	if _path == "":
		return
	_n += 1
	if _n < _at:
		return
	var out := _path
	_path = ""                                  # 只存一次
	await RenderingServer.frame_post_draw
	var vp := get_viewport()
	if vp == null:
		push_error("screen_shot.gd: 拿不到 viewport")
		get_tree().quit()
		return
	var img := vp.get_texture().get_image()
	var err := img.save_png(out)
	if err != OK:
		push_error("screen_shot.gd: 存图失败 %s (%d)" % [out, err])
	else:
		print("[shot] %s %dx%d" % [out, img.get_width(), img.get_height()])
	get_tree().quit()