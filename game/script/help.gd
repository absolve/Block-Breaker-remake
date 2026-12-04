extends Node2D

## 操作说明页。
##
## 原版这张图就是 `bzwz.s3dtex`（188×109，黑底白字，标题 "Break Brick" 已经画在图里），
## 内容是四行「动作 → 按键」：
##
##     Move Left    Left Key
##     Move Right   Right Key
##     Emit Ball    Mode Key
##     Open Menu    Play Key
##
## 「Open Menu」对应的就是游戏里的暂停菜单（对应本作 Esc）。原版没有单独的帮助状态，
## 是从菜单里点 HELP 直接把这张图 blit 到屏幕上，按任意键退回 —— 这里照这个做法。

const SCREEN := Vector2(240, 320)
const MENU_SCENE := "res://scene/menu.tscn"
const SPLASH := "res://assets/sprite/splashbg.png"
const BZWZ := "res://assets/sprite/bzwz.png"

const IMG_Y := 88.0               # 图 188×109，居中偏上，下面留一行提示

var splash: Texture2D
var bzwz: Texture2D
var _t := 0.0


func _ready() -> void:
	scale = Vector2(2, 2)
	splash = load(SPLASH) as Texture2D
	bzwz = load(BZWZ) as Texture2D
	if bzwz == null:
		push_error("help.gd: 缺少 %s" % BZWZ)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	# 进入本页的那一次按键会顺带触发这里，所以等一小会儿再接受输入
	if _t < 0.25:
		return
	if event.is_action_pressed("launch") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		var err := get_tree().change_scene_to_file(MENU_SCENE)
		if err != OK:
			push_error("help.gd: 打不开 %s (%d)" % [MENU_SCENE, err])


func _draw() -> void:
	# bzwz.png 自带不透明黑底，铺任何花背景都会露出一块方块，所以整页就用黑的
	draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(0, 0, 0, 1))

	if bzwz != null:
		var w := float(bzwz.get_width())
		var h := float(bzwz.get_height())
		var x := (SCREEN.x - w) * 0.5
		draw_texture_rect(bzwz, Rect2(x, IMG_Y, w, h), false)

	var font := UI.font()
	var tip := "SPACE / ESC 返回"
	if fmod(_t, 1.1) < 0.75:
		var tw := font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		draw_string(font, Vector2((SCREEN.x - tw) * 0.5, 248), tip,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.75, 0.78, 0.9, 0.9))