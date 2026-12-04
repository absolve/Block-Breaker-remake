extends Node2D

## 全通关结局页。
##
## 原版**没有**这一屏：最后一关过关后 `sub_80A0773C` 判 `+0x380 >= +0x37C`（51），直接存档回菜单。
## 这页是补的，素材全部复用现成的，没有新画任何东西：
##   - 大 WIN 取 `chenggong.png` 底部 `#18 (0,207,116×46)`（粉白，同一张图里 #19 是橙红版）
##   - 飘落礼花取同一张图中段那 8 团彩色碎片 —— 结算动画组 3/4/5 用的就是这几块
##   - 文字按约定走 ttf（`shuzi_a..g` 点阵数字不接）

const SCREEN := Vector2(240, 320)
const TITLE_SCENE := "res://scene/title.tscn"
const WIN_TEX := "res://assets/sprite/chenggong.png"

## 粉白大 WIN（橙红版是 Rect2(116, 207, 116, 46)）
const WIN_RECT := Rect2(0, 207, 116, 46)

## 8 团礼花碎片的源矩形，全部来自 chenggong.png
const CONFETTI: Array[Rect2] = [
	Rect2(62, 46, 25, 21),
	Rect2(157, 35, 32, 36),
	Rect2(123, 71, 43, 43),
	Rect2(42, 71, 47, 42),
	Rect2(0, 71, 42, 46),
	Rect2(0, 117, 32, 34),
	Rect2(32, 116, 47, 42),
	Rect2(79, 112, 42, 45),
]

const PARTICLE_COUNT := 54
const BASE_SCALE := 0.6

var tex: Texture2D
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _parts: Array = []


func _ready() -> void:
	scale = Vector2(2, 2)
	tex = load(WIN_TEX) as Texture2D
	if tex == null:
		push_error("ending.gd: 缺少 %s" % WIN_TEX)
	_rng.randomize()
	for i in PARTICLE_COUNT:
		_parts.append(_new_part(true))


## anywhere=true 时撒满整屏（开局），false 时从顶部外侧重新落下来
func _new_part(anywhere: bool) -> Dictionary:
	return {
		"ri": _rng.randi_range(0, CONFETTI.size() - 1),
		"p": Vector2(
			_rng.randf_range(-12.0, SCREEN.x + 12.0),
			_rng.randf_range(-SCREEN.y, SCREEN.y) if anywhere else _rng.randf_range(-46.0, -8.0)
		),
		"v": Vector2(_rng.randf_range(-10.0, 10.0), _rng.randf_range(24.0, 64.0)),
		"s": BASE_SCALE * _rng.randf_range(0.7, 1.2),
		"a": _rng.randf_range(0.55, 1.0),
	}


func _process(delta: float) -> void:
	_t += delta
	for i in _parts.size():
		var q: Dictionary = _parts[i]
		var p: Vector2 = q["p"]
		var v: Vector2 = q["v"]
		p += v * delta
		if p.y > SCREEN.y + 40.0 or p.x < -60.0 or p.x > SCREEN.x + 60.0:
			_parts[i] = _new_part(false)
		else:
			q["p"] = p
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	# 进入本页那一次按键会顺带落进来，等一下再收
	if _t < 0.5:
		return
	if event.is_action_pressed("launch") or event.is_action_pressed("pause") \
			or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_go_title()


func _go_title() -> void:
	var err := get_tree().change_scene_to_file(TITLE_SCENE)
	if err != OK:
		push_error("ending.gd: 打不开 %s (%d)" % [TITLE_SCENE, err])


## 所有已解锁关卡的最高分之和
func _total_score() -> int:
	if Save == null:
		return 0
	var sum := 0
	for v in Save.high:
		if v > 0:
			sum += v
	return sum


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, SCREEN), Color("0b0713"))

	# 礼花垫在字后面
	if tex != null:
		for q in _parts:
			var r: Rect2 = CONFETTI[int(q["ri"])]
			var s: float = q["s"]
			var p: Vector2 = q["p"]
			var size := r.size * s
			draw_texture_rect_region(tex,
				Rect2(p - size * 0.5, size), r,
				Color(1, 1, 1, float(q["a"])))

	if tex != null:
		# 大 WIN：按 196 宽等比缩放，居中
		var w := 196.0
		var h := w * WIN_RECT.size.y / WIN_RECT.size.x
		draw_texture_rect_region(tex, Rect2((SCREEN.x - w) * 0.5, 58.0, w, h), WIN_RECT)

	var font := UI.font()
	var title := "ALL CLEAR"
	var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	draw_string(font, Vector2((SCREEN.x - tw) * 0.5, 158.0), title,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("ffe066"))

	var cleared := "%d / %d STAGES" % [Save.LEVEL_COUNT, Save.LEVEL_COUNT]
	var cw := font.get_string_size(cleared, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	draw_string(font, Vector2((SCREEN.x - cw) * 0.5, 184.0), cleared,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("cfc4ff"))

	var sc := "TOTAL SCORE %d" % _total_score()
	var sw := font.get_string_size(sc, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	draw_string(font, Vector2((SCREEN.x - sw) * 0.5, 204.0), sc,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("ff9ce8"))

	if fmod(_t, 1.2) < 0.8:
		var tip := "PRESS SPACE"
		var ptw := font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		draw_string(font, Vector2((SCREEN.x - ptw) * 0.5, 288.0), tip,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.72, 0.7, 0.86, 0.85))