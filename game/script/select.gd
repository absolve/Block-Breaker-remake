extends Node2D

## 选关（原版状态 48，`0x80A06CEC` + 0x80A06F98 的输入段）。
##
## 反汇编读出来的结构：
##   +0x1E0   当前世界号（0..4），左右键切换
##   +0x1DC   世界内第几关（0..9），上下键切换
##   +0x380   全局关卡号 = world * 10 + index
##   +0x1E4   每 4 字节一项的最高分；**< 0 = 未解锁**，确认键直接忽略（0x80A070D8）
##   +0x31C   世界横幅贴图数组（bt.s3dtex 切成 5 条，每行 23px），blit 在 (6, 28)
##   +0x304   选中高亮框，y = 88 + 16 * index
##
## 关卡行：y = 0x5A + 16 * i（即 90 起、行距 16）；高分画在 x = 0xAB(171)；
## 未解锁的关在 x = 0xAB 画 suo（18×11）。
##
## 确认后原版把 +0x390 设成 5（命数），分数清零，状态 98 → new_level → 状态 5。

const SCREEN := Vector2(240, 320)
const MENU_SCENE := "res://scene/menu.tscn"
const GAME_SCENE := "res://scene/game.tscn"
const BT := "res://assets/sprite/bt.png"
const SUO := "res://assets/sprite/suo.png"
const TITLE_TEX := "res://assets/sprite/xzgk.png"

const WORLD_COUNT := 5
const PER_WORLD := 10
## `b.bin` 里是 51 关，但 `bt.png` 只有 5 条横幅（194×115，每条 23px）。
## 第 51 关没地方另起一个世界，就挂在最后一个世界的末尾多占一行（y = 90 + 16*10 = 250）。
## 原版没有选关页，51 关本来是一条链，这里只是把它也摆出来方便进。
const TOTAL_LEVELS := 51
const ROW_Y0 := 90.0               # 原版 0x5A
const ROW_DY := 16.0
const ROW_X := 14.0
const ROW_W := 212.0
const SCORE_X := 171.0
const BANNER_X := 6.0
const BANNER_Y := 28.0
const BANNER_H := 23.0             # bt 是 194x115，5 条各 23px

var bt: Texture2D
var suo: Texture2D
var title_tex: Texture2D

var world := 0
var index := 0
var _t := 0.0


func _ready() -> void:
	scale = Vector2(2, 2)
	bt = load(BT) as Texture2D
	suo = load(SUO) as Texture2D
	title_tex = load(TITLE_TEX) as Texture2D
	# 从存档里的当前关反推出世界与行号
	world = clampi(Save.level / PER_WORLD, 0, WORLD_COUNT - 1)
	index = clampi(Save.level - world * PER_WORLD, 0, _rows_of(world) - 1)
	if bt == null:
		push_error("select.gd: 缺少 %s" % BT)


## 该世界有几行：前四个世界 10 行，最后一个世界多一行放第 51 关。
func _rows_of(w: int) -> int:
	if w == WORLD_COUNT - 1:
		return TOTAL_LEVELS - w * PER_WORLD      # 4 → 11
	return PER_WORLD


func _process(delta: float) -> void:
	_t += delta
	if Input.is_action_just_pressed("move_left"):
		world = wrapi(world - 1, 0, WORLD_COUNT)
		index = clampi(index, 0, _rows_of(world) - 1)
	elif Input.is_action_just_pressed("move_right"):
		world = wrapi(world + 1, 0, WORLD_COUNT)
		index = clampi(index, 0, _rows_of(world) - 1)
	elif Input.is_action_just_pressed("ui_up"):
		index = wrapi(index - 1, 0, _rows_of(world))
	elif Input.is_action_just_pressed("ui_down"):
		index = wrapi(index + 1, 0, _rows_of(world))
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("launch"):
		get_viewport().set_input_as_handled()
		_confirm()
	elif event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_go(MENU_SCENE)


func _confirm() -> void:
	var lv := world * PER_WORLD + index
	if lv >= TOTAL_LEVELS:
		return                          # 最后一行之外（理论上进不来）
	if not Save.is_unlocked(lv):
		return                          # 原版：+0x1E4[lv] < 0 直接返回，连声音都没有
	Save.set_level(lv)
	_go(GAME_SCENE)


func _go(path: String) -> void:
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("select.gd: 打不开 %s (%d)" % [path, err])


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(0.04, 0.04, 0.07, 1))

	# 顶部一条淡渐变，让横幅有衬底
	draw_rect(Rect2(0, 0, SCREEN.x, 56), Color(0.10, 0.10, 0.18, 1))

	# 世界横幅：bt 的第 world 条（每条 23px，本身带左右尖角装饰）
	if bt != null:
		var src := Rect2(0, world * BANNER_H, 194, BANNER_H)
		draw_texture_rect_region(bt, Rect2(BANNER_X, BANNER_Y, 194, BANNER_H), src)

	# 页标题
	if title_tex != null:
		draw_texture_rect(title_tex, Rect2((SCREEN.x - 103) * 0.5, 8, 103, 15), false)

	# 选中高亮：细边框，压在行底下
	var hy := ROW_Y0 - 2.0 + ROW_DY * index
	draw_rect(Rect2(ROW_X - 6, hy, ROW_W + 12, ROW_DY), Color(1, 1, 1, 0.08))
	draw_rect(Rect2(ROW_X - 6, hy, ROW_W + 12, ROW_DY), Color(1, 0.85, 0.4, 0.85), false, 1.0)

	# 关卡行（原版 y = 0x5A + 16i，高分画在 x = 0xAB）；最后一个世界多一行第 51 关
	var font := UI.font()
	for i in _rows_of(world):
		var lv := world * PER_WORLD + i
		var y := ROW_Y0 + ROW_DY * i
		var unlocked := Save.is_unlocked(lv)
		var dim := 1.0 if unlocked else 0.40
		draw_string(font, Vector2(ROW_X + 4, y + 11), "%d" % (lv + 1),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.90 * dim, 0.92 * dim, 1.0 * dim, 1))
		if unlocked:
			draw_string(font, Vector2(SCORE_X, y + 11), "%d" % Save.best_of(lv),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0 * dim, 0.86 * dim, 0.45 * dim, 1))
		elif suo != null:
			draw_texture_rect(suo, Rect2(SCORE_X, y + 3, 18, 11), false, Color(1, 1, 1, 0.7))

	# 底部操作提示
	var tip := "←→ 世界    ↑↓ 选关    SPACE 开始    ESC 菜单"
	var tw := font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	draw_string(font, Vector2((SCREEN.x - tw) * 0.5, 310), tip,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.75, 0.78, 0.9, 0.85))