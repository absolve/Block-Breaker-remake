extends Node

## 截图钩子（autoload 名 `Shot`）：任何场景都能截，不用每个场景挂节点。
##
##   godot --path game res://scene/menu.tscn -- --shot=<绝对.png> --shotframe=12
##
## 跑够帧数再存，避免第一帧还没画完拿到黑图。
## 对局（game.tscn）自己有一套按物理帧计的 shotTick()，要和 die / result 状态同步，
## 这里检测到就主动让开，免得两边抢着存图、抢着 quit。

const DEFAULT_FRAME = 12

var path = ""
var at = DEFAULT_FRAME
var n = 0
var checked = false                                # 有没有确认过「主场景自带截图钩子」


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			path = arg.split("=", true, 1)[1]
		elif arg.begins_with("--shotframe="):
			at = int(arg.split("=")[1])
	if path == "":
		set_process(false)


func _process(_delta: float) -> void:
	if path == "":
		return
	if not checked:
		var cs = get_tree().current_scene
		if cs == null:                             # 主场景还没进树，下一帧再看
			return
		checked = true
		if cs.has_method("shotTick"):
			set_process(false)
			return
	n += 1
	if n < at:
		return
	var out = path
	path = ""                                      # 只存一次
	await RenderingServer.frame_post_draw
	var vp = get_viewport()
	if vp == null:
		push_error("screen_shot.gd: 拿不到 viewport")
		get_tree().quit()
		return
	var img = vp.get_texture().get_image()
	var err = img.save_png(out)
	if err != OK:
		push_error("screen_shot.gd: 存图失败 %s (%d)" % [out, err])
	else:
		print("[shot] %s %dx%d" % [out, img.get_width(), img.get_height()])
	get_tree().quit()