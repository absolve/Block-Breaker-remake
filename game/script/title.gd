extends Node2D

## 标题页。
##
## 原版没有独立的「标题 → 菜单」两段：状态 7（0x80A050A0）就是「标题底图 + 4 项菜单」一页。
## 这里按体验把它拆成两页 —— 标题页只放 splashbg 和「按 Space」提示，菜单另起一页。
## 拆分的理由写在 docs/code-analysis.md 3.6。

const SCREEN := Vector2(240, 320)
const MENU_SCENE := "res://scene/menu.tscn"
const SPLASH := "res://assets/sprite/splashbg.png"

const HINT_Y := 288.0
const HINT_BLINK := 0.55          # 秒；亮 0.55 灭 0.35

var splash: Texture2D
var _t := 0.0


func _ready() -> void:
	scale = Vector2(2, 2)
	splash = load(SPLASH) as Texture2D
	if splash == null:
		push_error("title.gd: 缺少 %s" % SPLASH)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	# 原版菜单确认键是 0x10（A 键）；这里 launch 与 pause 都算「开始」
	if event.is_action_pressed("launch") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_go_menu()


func _go_menu() -> void:
	var err := get_tree().change_scene_to_file(MENU_SCENE)
	if err != OK:
		push_error("title.gd: 打不开 %s (%d)" % [MENU_SCENE, err])


func _draw() -> void:
	# 底图：splashbg 本身自带 Block Breaker 大 logo，直接铺满
	if splash != null:
		draw_texture_rect(splash, Rect2(Vector2.ZERO, SCREEN), false)

	# 下方一圈暗色带，压住底图花纹让提示读得清
	draw_rect(Rect2(0, 258, SCREEN.x, 40), Color(0, 0, 0, 0.42))

	# 闪烁提示
	var phase := fmod(_t, HINT_BLINK + 0.35)
	if phase < HINT_BLINK:
		var font := ThemeDB.fallback_font
		var one := "PRESS SPACE"
		var w1 := font.get_string_size(one, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var p := Vector2((SCREEN.x - w1) * 0.5, HINT_Y)
		# 原版文字都是「黑描边 + 白字」，这里先画四个方向的影子
		for off in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
			draw_string(font, p + off, one, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0, 0, 0, 0.9))
		draw_string(font, p, one, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 1))

	# 版本行
	var font2 := ThemeDB.fallback_font
	draw_string(font2, Vector2(6, 314), "REMAKE BUILD", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.8, 0.8, 0.9, 0.55))