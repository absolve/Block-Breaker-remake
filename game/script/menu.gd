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
##
## 底图 / logo / 6 个文字段 / 高亮框 / 箭头 / 说明 / 音量条 / 底部提示全部是 `menu.tscn` 的节点，
## 这里只负责光标引起的**状态**（亮度、位置、显隐），不建任何节点。

const SELECT_SCENE = "res://scene/select.tscn"
const GAME_SCENE = "res://scene/game.tscn"
const HELP_SCENE = "res://scene/help.tscn"

const MENU_Y0 = 118.0
const MENU_DY = 26.0

# 菜单项 → cdwz 行号。行 0=START 1=LEVEL 3=HELP 4=CONTINUE GAME 6=QUIT 7=SOUND ON OFF
# 原版只有 4 项（START / CONTINUE / SOUND / QUIT，+0xFA0 上限 3），没有选关和帮助入口；
# 这里补 LEVEL / HELP 两项，见 docs 3.6 的偏离说明。顺序照原版：START / CONTINUE 在前。
const ITEMS = [
	{"row": 0, "hint": "从第 1 关开始"},
	{"row": 4, "hint": "接着上次的进度"},
	{"row": 1, "hint": "选关"},
	{"row": 3, "hint": "操作说明"},
	{"row": 7, "hint": "开 / 关音效"},
	{"row": 6, "hint": "退出游戏"},
]
const LEVEL_INDEX = 2
const HELP_INDEX = 3
const SOUND_INDEX = 4
const QUIT_INDEX = 5

const DIM = 0.55                 # 未选中项的亮度


var cursor = 0
var t = 0.0

@onready var itemSprites: Array[Sprite2D] = [
	$Items/Item0, $Items/Item1, $Items/Item2, $Items/Item3, $Items/Item4, $Items/Item5,
]
@onready var hl: Panel = $Hl
@onready var arrowL: Sprite2D = $ArrowL
@onready var arrowR: Sprite2D = $ArrowR
@onready var sndOn: Sprite2D = $SndOn
@onready var sndOff: Sprite2D = $SndOff
@onready var hintLabel: Label = $Hint
@onready var volCells: Array = $Volume.get_children()

func _ready() -> void:
	UI.applyTo(self)
	# 截图/调试用：--menusel=N 直接把光标放到第 N 项（音量条只在 SOUND 行出现）
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--menusel="):
			cursor = clampi(int(a.get_slice("=", 1)), 0, ITEMS.size() - 1)
	refresh()


## 把光标状态刷到节点上：亮度、高亮框与箭头的位置、说明文字、音量条。
func refresh() -> void:
	for i in itemSprites.size():
		var v: float = 1.0 if i == cursor else DIM
		itemSprites[i].modulate = Color(v, v, v, 1)
	var y = MENU_Y0 + MENU_DY * cursor - 3.0
	hl.position.y = y
	arrowL.position.y = y
	arrowR.position.y = y
	sndOn.visible = Save.soundOn
	sndOff.visible = not Save.soundOn
	refreshHint()
	refreshVolume()


func refreshHint() -> void:
	if cursor == SOUND_INDEX:
		hintLabel.text = "← → 调节音量（%d / 10）" % int(round(Save.volume * 10.0))
	else:
		hintLabel.text = ITEMS[cursor]["hint"]


## 音量条：10 格，只在选中 SOUND 时出现；关音效时整条变灰。
func refreshVolume() -> void:
	var s = cursor == SOUND_INDEX
	var lvl = int(round(Save.volume * 10.0))
	for i in volCells.size():
		var c: ColorRect = volCells[i]
		c.visible = s
		if not s:
			continue
		var onCell = i < lvl
		var col = Color(1, 0.8, 0.33, 1)
		if not Save.soundOn:
			col = Color(0.45, 0.45, 0.5, 0.85) if onCell else Color(1, 1, 1, 0.1)
		elif not onCell:
			col = Color(1, 1, 1, 0.18)
		c.color = col


func confirm() -> void:
	if cursor == 0:                         # START：从第 1 关重头打
		Save.setLevel(0)
		go(GAME_SCENE)
	elif cursor == 1:                       # CONTINUE：接着上次
		go(GAME_SCENE)
	elif cursor == LEVEL_INDEX:             # LEVEL：进选关
		go(SELECT_SCENE)
	elif cursor == HELP_INDEX:
		go(HELP_SCENE)
	elif cursor == SOUND_INDEX:
		Save.soundOn = not Save.soundOn
		Save.saveToDisk()
	elif cursor == QUIT_INDEX:
		get_tree().quit()


func go(path: String) -> void:
	var err = get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("menu.gd: 打不开 %s (%d)" % [path, err])


func _process(delta: float) -> void:
	t += delta
	var up = Input.is_action_just_pressed("ui_up")
	var down = Input.is_action_just_pressed("ui_down")
	if cursor == SOUND_INDEX:
		# 停在 SOUND 行时：左右调音量（补充功能），上下照旧移光标
		if Input.is_action_just_pressed("ui_left"):
			Save.setVolume(Save.volume - 0.1)
		elif Input.is_action_just_pressed("ui_right"):
			Save.setVolume(Save.volume + 0.1)
		elif up:
			cursor = wrapi(cursor - 1, 0, ITEMS.size())
		elif down:
			cursor = wrapi(cursor + 1, 0, ITEMS.size())
	elif up or Input.is_action_just_pressed("move_left"):
		cursor = wrapi(cursor - 1, 0, ITEMS.size())
	elif down or Input.is_action_just_pressed("move_right"):
		cursor = wrapi(cursor + 1, 0, ITEMS.size())
	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("launch"):
		get_viewport().set_input_as_handled()
		confirm()
	elif event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		go("res://scene/title.tscn")
