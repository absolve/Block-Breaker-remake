class_name MenuItem
extends Control

## 可复用的菜单行：一个高亮框 + 一行居中文字。
##
## 主菜单、暂停页、结算页共用这一个场景。行本身只画选中态；鼠标命中由
## 父级脚本在 `_unhandled_input` 里按 `global_rect` 判断（不走 `_gui_input`，
## 避免背景 Control 抢占事件、父子冒泡不一致的问题）。键盘操作也在父级。

## 未选中行的文字亮度（主菜单偏亮，弹窗偏暗；由 setup 覆盖）
const DEFAULT_DIM = 0.8

@onready var hl: Panel = $Hl
@onready var label: Label = $Label

var index = 0


## 刷新这一行的文字、选中态与亮度。
func setup(i: int, text: String, selected: bool, dim: float = DEFAULT_DIM) -> void:
	index = i
	label.text = text
	var v: float = 1.0 if selected else dim
	label.modulate = Color(v, v, v, 1)
	hl.visible = selected


## 鼠标点/悬停是否落在这一行（坐标为 viewport 全局坐标）。
func contains(pos: Vector2) -> bool:
	return get_global_rect().has_point(pos)
