extends Node

## 全局字体出口（autoload 名 `UI`）。
##
## 原版所有文字都是**点阵表**：`shuzi_a..g` 是数字、`cdwz.s3dtex` 是菜单字、
## `bzwz.s3dtex` 是帮助页整图。重制不追那几张点阵表（用户已定：直接上 ttf），
## 于是所有 `draw_string` 都走同一个字体对象 —— 这里把它收成一个单点出口。
##
## 以后想换成自己的像素 ttf，只改 `FONT_PATH` 一行，全工程一起生效。
## 留空 = 用引擎内置字体（Godot 4 自带一套 Noto Sans，中文靠系统 fallback）。
##
## 当前字体：阿里巴巴普惠体 3.0 85 Bold（免费商用），来自 BoxHead 重制工程，文件名不改。

const FONT_PATH = "res://assets/font/AlibabaPuHuiTi-3-85-Bold.ttf"

## 常用字号，避免各处散落魔法数字
const SIZE_HUGE = 20     # 结局页 ALL CLEAR
const SIZE_TITLE = 11
const SIZE_BODY = 10
const SIZE_SMALL = 9
const SIZE_TINY = 8

var cachedFont: Font


func _ready() -> void:
	cachedFont = ThemeDB.fallback_font
	if FONT_PATH != "":
		var f: Variant = load(FONT_PATH)
		if f is Font:
			cachedFont = f
		else:
			push_warning("ui_font.gd: %s 载不进来，回退内置字体" % FONT_PATH)


func font() -> Font:
	# autoload 的 _ready 早于场景，但保险起见兜一层
	if cachedFont == null:
		cachedFont = ThemeDB.fallback_font
	return cachedFont


## 把字体挂到 root 子树里所有 Label 上。
## 节点本身在 `.tscn` 里摆，字体是运行期资源，只能在这里注入 —— 各页面 `_ready` 调一次即可。
func applyTo(root: Node) -> void:
	var f: Font = font()
	for n in root.find_children("*", "Label", true, false):
		(n as Label).add_theme_font_override("font", f)