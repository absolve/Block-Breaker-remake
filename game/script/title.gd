extends Node2D

## 标题页。
##
## 原版没有独立的「标题 → 菜单」两段：状态 7（0x80A050A0）就是「标题底图 + 4 项菜单」一页。
## 这里按体验把它拆成两页 —— 标题页只放 splashbg 和「按 Space」提示，菜单另起一页。
## 拆分的理由写在 docs/code-analysis.md 3.6。
##
## 底图 / 暗带 / 两行文字全部是 `title.tscn` 里的节点，这里只处理闪烁与按键。

const MENU_SCENE = "res://scene/menu.tscn"
const HINT_BLINK = 0.55          # 秒；亮 0.55 灭 0.35


var t = 0.0

@onready var press: Label = $Press
@onready var build: Label = $Build

func _ready() -> void:
	UI.applyTo(self)
	press.text = I18n.t("title.press")
	build.text = I18n.t("title.build")


func _process(delta: float) -> void:
	t += delta
	press.visible = fmod(t, HINT_BLINK + 0.35) < HINT_BLINK


func _unhandled_input(event: InputEvent) -> void:
	# 原版菜单确认键是 0x10（A 键）；这里 launch 与 pause 都算「开始」，左键点一下也进
	if event.is_action_pressed("launch") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		goMenu()
	elif event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		get_viewport().set_input_as_handled()
		goMenu()


func goMenu() -> void:
	var err = get_tree().change_scene_to_file(MENU_SCENE)
	if err != OK:
		push_error("title.gd: 打不开 %s (%d)" % [MENU_SCENE, err])
