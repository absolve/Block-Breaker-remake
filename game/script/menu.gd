extends Node2D

## 主菜单（原版状态 7，`0x80A050A0`）。
##
## 反汇编读出来的结构：
##   +0xAE8   背景贴图，blit(0,0)
##   +0x354   字体对象，4 项菜单文字都用它画（居中，x = (240-w)/2）
##   +0x364   选中高亮框，y = 75 + 32 * 光标
##   +0xFA0   光标，0..3，上下键移动（bit0/bit2 上、bit1/bit3 下）
##   确认键 0x10 分四路：0 → new_level；1 → 关卡 +1 续玩；2 → +0xC5 ^= 1 音效；3 → 存高分后进状态 14
##
## 文字这里没有走 str.bin，而是直接从 cdwz.s3dtex 那张「8 行菜单文字」里按行切 ——
## 它是同一套字模，切出来跟原版像素一致，省掉解 str.bin 这一步（见 docs 第 8 节）。

const SCREEN := Vector2(240, 320)
const SELECT_SCENE := "res://scene/select.tscn"
const GAME_SCENE := "res://scene/game.tscn"
const HELP_SCENE := "res://scene/help.tscn"
const SPLASH := "res://assets/sprite/splashbg.png"
const CDWZ := "res://assets/sprite/cdwz.png"
const ARROW := "res://assets/sprite/jiantou.png"
const HL := "res://assets/sprite/xuankuang_b.png"

# cdwz 是 126x120，正好 8 行 × 15px；每行文字相对这 126 宽居中
const MENU_X := 57.0                  # (240 - 126) / 2
const MENU_W := 126.0
const MENU_Y0 := 118.0
const MENU_DY := 26.0
const ROW_H := 15.0

# logo 区：从 splashbg 里裁出 “Block Breaker” 那一段
const LOGO_SRC := Rect2(0, 55, 240, 100)
const LOGO_DST := Rect2(0, 18, 240, 100)

# 菜单项 → cdwz 行号。行 0=START 1=LEVEL 3=HELP 4=CONTINUE GAME 6=QUIT 7=SOUND ON OFF
# 原版只有 4 项（START / CONTINUE / SOUND / QUIT，+0xFA0 上限 3），没有选关和帮助入口；
# 这里补 LEVEL / HELP 两项，见 docs 3.6 的偏离说明。顺序照原版：START / CONTINUE 在前。
const ITEMS := [
	{"row": 0, "hint": "从第 1 关开始"},
	{"row": 4, "hint": "接着上次的进度"},
	{"row": 1, "hint": "选关"},
	{"row": 3, "hint": "操作说明"},
	{"row": 7, "hint": "开 / 关音效"},
	{"row": 6, "hint": "退出游戏"},
]
const LEVEL_INDEX := 2
const HELP_INDEX := 3
const SOUND_INDEX := 4
const QUIT_INDEX := 5

var splash: Texture2D
var cdwz: Texture2D
var arrow: Texture2D
var hl: Texture2D
var cursor := 0
var _t := 0.0


func _ready() -> void:
	scale = Vector2(2, 2)
	splash = load(SPLASH) as Texture2D
	cdwz = load(CDWZ) as Texture2D
	arrow = load(ARROW) as Texture2D
	hl = load(HL) as Texture2D
	if cdwz == null:
		push_error("menu.gd: 缺少 %s" % CDWZ)
	# 截图/调试用：--menusel=N 直接把光标放到第 N 项（音量条只在 SOUND 行出现）
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--menusel="):
			cursor = clampi(int(a.get_slice("=", 1)), 0, ITEMS.size() - 1)


func _process(delta: float) -> void:
	_t += delta
	var up := Input.is_action_just_pressed("ui_up")
	var down := Input.is_action_just_pressed("ui_down")
	if cursor == SOUND_INDEX:
		# 停在 SOUND 行时：左右调音量（补充功能），上下照旧移光标
		if Input.is_action_just_pressed("ui_left"):
			Save.set_volume(Save.volume - 0.1)
		elif Input.is_action_just_pressed("ui_right"):
			Save.set_volume(Save.volume + 0.1)
		elif up:
			cursor = wrapi(cursor - 1, 0, ITEMS.size())
		elif down:
			cursor = wrapi(cursor + 1, 0, ITEMS.size())
	elif up or Input.is_action_just_pressed("move_left"):
		cursor = wrapi(cursor - 1, 0, ITEMS.size())
	elif down or Input.is_action_just_pressed("move_right"):
		cursor = wrapi(cursor + 1, 0, ITEMS.size())
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("launch"):
		get_viewport().set_input_as_handled()
		_confirm()
	elif event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_go("res://scene/title.tscn")


func _confirm() -> void:
	if cursor == 0:                         # START：从第 1 关重头打
		Save.set_level(0)
		_go(GAME_SCENE)
	elif cursor == 1:                       # CONTINUE：接着上次
		_go(GAME_SCENE)
	elif cursor == LEVEL_INDEX:             # LEVEL：进选关
		_go(SELECT_SCENE)
	elif cursor == HELP_INDEX:
		_go(HELP_SCENE)
	elif cursor == SOUND_INDEX:
		Save.sound_on = not Save.sound_on
		Save.save_to_disk()
	elif cursor == QUIT_INDEX:
		get_tree().quit()


func _go(path: String) -> void:
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("menu.gd: 打不开 %s (%d)" % [path, err])


func _draw() -> void:
	# 底：深色 + 顶部 logo。原版菜单页背景就是 splashbg（+0xAE8），
	# 但直接整张铺会让菜单文字压在 logo 上，这里把 logo 裁到顶部、下面留深色
	draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(0.05, 0.05, 0.10, 1))
	if splash != null:
		draw_texture_rect_region(splash, LOGO_DST, LOGO_SRC)

	# 选中高亮：原版 +0x364 是 y = 75 + 32*光标 的横条
	var hy := MENU_Y0 - 3.0 + MENU_DY * cursor
	draw_rect(Rect2(MENU_X - 10, hy, MENU_W + 20, ROW_H + 4), Color(1, 1, 1, 0.10))
	draw_rect(Rect2(MENU_X - 10, hy, MENU_W + 20, ROW_H + 4), Color(1, 0.85, 0.4, 0.9), false, 1.0)

	# 4 项文字：从 cdwz 第 row 行裁 126×15（行起 y = 15*row + 1，高 13）
	var font := UI.font()
	for i in ITEMS.size():
		var row: int = ITEMS[i]["row"]
		var y := MENU_Y0 + MENU_DY * i
		var dim := 0.55 if i != cursor else 1.0
		var col := Color(dim, dim, dim, 1)
		if i == SOUND_INDEX:
			# 行 7 实测三段：SOUND x8..58 / ON x64..84 / OFF x89..118（相对 126 宽）
			draw_texture_rect_region(cdwz, Rect2(MENU_X + 8, y, 51, 13), Rect2(8, ROW_H * 7 + 1, 51, 13), col)
			var on := Save.sound_on
			var seg := Rect2(64, ROW_H * 7 + 1, 21, 13) if on else Rect2(89, ROW_H * 7 + 1, 30, 13)
			draw_texture_rect_region(cdwz, Rect2(MENU_X + 64, y, seg.size.x, 13), seg,
				Color(0.6, 1.0, 0.6) if on else Color(1.0, 0.55, 0.55))
		else:
			var src := Rect2(0, ROW_H * row + 1, MENU_W, 13)
			draw_texture_rect_region(cdwz, Rect2(MENU_X, y, MENU_W, 13), src, col)

	# 左右小箭头指向当前项
	if arrow != null:
		var ay := MENU_Y0 + MENU_DY * cursor - 3.0
		draw_texture_rect(arrow, Rect2(MENU_X - 26, ay, 16, 18), false)
		draw_texture_rect(arrow, Rect2(MENU_X + MENU_W + 10, ay, -16, 18), false)

	# 当前项说明
	var hint: String = ITEMS[cursor]["hint"]
	if cursor == SOUND_INDEX:
		hint = "← → 调节音量（%d / 10）" % int(round(Save.volume * 10.0))
	var hw := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	draw_string(font, Vector2((SCREEN.x - hw) * 0.5, 290), hint,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.7, 0.85, 1.0, 0.9))

	# 音量条：10 格，只在选中 SOUND 时出现
	if cursor == SOUND_INDEX:
		var cells := 10
		var cw := 7.0
		var gap := 2.0
		var total := cells * cw + (cells - 1) * gap
		var x0 := (SCREEN.x - total) * 0.5
		var lvl := int(round(Save.volume * cells))
		for i in cells:
			var on_cell := i < lvl
			var col := Color(1, 0.8, 0.33, 1)
			if not Save.sound_on:
				col = Color(0.45, 0.45, 0.5, 0.85) if on_cell else Color(1, 1, 1, 0.1)
			elif not on_cell:
				col = Color(1, 1, 1, 0.18)
			draw_rect(Rect2(x0 + i * (cw + gap), 270, cw, 7), col)

	# 底部操作提示
	var tip := "↑↓ 选择    SPACE 确认    ESC 返回标题"
	var tw := font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	draw_string(font, Vector2((SCREEN.x - tw) * 0.5, 309), tip,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.75, 0.78, 0.9, 0.8))