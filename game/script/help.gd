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
##
## 页面元素全部在 `help.tscn` 里摆好（黑底 / 整图 / 提示行），这里只管闪烁与返回。

const MENU_SCENE = "res://scene/menu.tscn"
const TIP_BLINK = 1.1            # 秒；亮 0.75、灭 0.35

var t = 0.0

@onready var tip: Label = $Tip

func _ready() -> void:
	UI.applyTo(self)
	tip.text = I18n.t("help.tip")


func _process(delta: float) -> void:
	t += delta
	tip.visible = fmod(t, TIP_BLINK) < 0.75


func _unhandled_input(event: InputEvent) -> void:
	# 进入本页的那一次按键会顺带触发这里，所以等一小会儿再接受输入
	if t < 0.25:
		return
	var mouseClick = event is InputEventMouseButton \
		and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	if event.is_action_pressed("launch") or event.is_action_pressed("pause") or mouseClick:
		get_viewport().set_input_as_handled()
		var err = get_tree().change_scene_to_file(MENU_SCENE)
		if err != OK:
			push_error("help.gd: 打不开 %s (%d)" % [MENU_SCENE, err])
