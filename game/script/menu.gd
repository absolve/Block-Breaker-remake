extends Node2D

## 主菜单（原版状态 7，`0x80A050A0`）。
##
## 反汇编读出来的结构：
##   +0xAE8   背景贴图，blit(0,0)
##   +0x354   字体对象，4 项菜单文字都用它画（居中，x = (240-w)/2）
##   +0x364   选中高亮框，y = 75 + 32 * 光标
##   +0xFA0   光标，0..3，上下键移动（bit0/bit2 上、bit1/bit3 下）
##
## 原版菜单文字是从 `cdwz.s3dtex` 那张「8 行菜单文字」里按行切的点阵图。
## 重制改成 `MenuItem`（ttf，走 `UI`）：一是跟暂停页 / 结算页统一复用，
## 二是点阵图没法跟着语言变 —— 切中文时字必须现画。文案全部来自 `lang/lang.csv`。
##
## 原版只有 4 项（START / CONTINUE / SOUND / QUIT），这里补 LEVEL / HELP / LANGUAGE 三项。
##
## 底图 / logo / 7 个菜单项 / 说明 / 音量条 / 底部提示全部是 `menu.tscn`
## 的节点，这里只负责光标引起的**状态**（文字、亮度），不建任何节点。

const SELECT_SCENE = "res://scene/select.tscn"
const GAME_SCENE = "res://scene/game.tscn"
const HELP_SCENE = "res://scene/help.tscn"

# 菜单项 → `lang.csv` 里的 key；hint 是底部那行说明的 key
const ITEMS = [
	{"key": "menu.start", "hint": "menu.hint.start"},
	{"key": "menu.continue", "hint": "menu.hint.continue"},
	{"key": "menu.level", "hint": "menu.hint.level"},
	{"key": "menu.help", "hint": "menu.hint.help"},
	{"key": "menu.sound", "hint": "menu.hint.sound"},
	{"key": "menu.language", "hint": "menu.hint.language"},
	{"key": "menu.quit", "hint": "menu.hint.quit"},
]
const LEVEL_INDEX = 2
const HELP_INDEX = 3
const SOUND_INDEX = 4
const LANG_INDEX = 5
const QUIT_INDEX = 6

const DIM = 0.8                  # 未选中项的亮度（ttf 比原版点阵细，太暗会看不清）


var cursor = 0

var items: Array[MenuItem] = []
@onready var hintLabel: Label = $Hint
@onready var tipLabel: Label = $Tip
@onready var volCells: Array = $Volume.get_children()

func _ready() -> void:
	UI.applyTo(self)
	for c in $Items.get_children():
		items.append(c as MenuItem)
	# 截图/调试用：--menusel=N 直接把光标放到第 N 项（音量条只在 SOUND 行出现）
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--menusel="):
			cursor = clampi(int(a.get_slice("=", 1)), 0, ITEMS.size() - 1)
	# 切语言后整页重取一遍字
	I18n.languageChanged.connect(func(_lang: String) -> void: refresh())
	refresh()


## 第 i 项当前该显示的文字。SOUND / LANGUAGE 带状态后缀，其余直接取表。
func itemText(i: int) -> String:
	if i == SOUND_INDEX:
		var on: String = "menu.on" if Save.soundOn else "menu.off"
		return "%s  %s" % [I18n.t("menu.sound"), I18n.t(on)]
	if i == LANG_INDEX:
		return "%s  %s" % [I18n.t("menu.language"), I18n.langName()]
	return I18n.t(ITEMS[i]["key"])


## 把光标状态刷到行节点上：文字、亮度、高亮框、说明、音量条。
func refresh() -> void:
	for i in items.size():
		items[i].setup(i, itemText(i), i == cursor, DIM)
	refreshHint()
	refreshVolume()


func refreshHint() -> void:
	var txt: String
	if cursor == SOUND_INDEX:
		txt = I18n.t("menu.volume", [int(round(Save.volume * 10.0))])
	else:
		txt = I18n.t(ITEMS[cursor]["hint"])
	if hintLabel.text != txt:
		hintLabel.text = txt
	var tip: String = I18n.t("menu.tip")
	if tipLabel.text != tip:
		tipLabel.text = tip


## 音量条：10 格，只在选中 SOUND 时出现；关音效时整条变灰。
func refreshVolume() -> void:
	var s = cursor == SOUND_INDEX
	var lvl = int(round(Save.volume * 10.0))
	for i in volCells.size():
		var c: ColorRect = volCells[i]
		var onCell = i < lvl
		if c.visible != s:
			c.visible = s
		if not s:
			continue
		var col = Color(1, 0.8, 0.33, 1)
		if not Save.soundOn:
			col = Color(0.45, 0.45, 0.5, 0.85) if onCell else Color(1, 1, 1, 0.1)
		elif not onCell:
			col = Color(1, 1, 1, 0.18)
		if c.color != col:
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
	elif cursor == LANG_INDEX:              # 空格也当「切下一个语言」
		I18n.toggleLang()
	elif cursor == QUIT_INDEX:
		get_tree().quit()


func go(path: String) -> void:
	var err = get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("menu.gd: 打不开 %s (%d)" % [path, err])


## 鼠标命中哪一行，没命中返回 -1。
func hitItem(pos: Vector2) -> int:
	for i in items.size():
		if items[i].contains(pos):
			return i
	return -1


func onHovered(i: int) -> void:
	if i == cursor:
		return
	cursor = i
	refresh()


func onPressed(i: int) -> void:
	cursor = i
	confirm()


func _process(_delta: float) -> void:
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
	elif cursor == LANG_INDEX:
		# 停在 LANGUAGE 行时：左右切语言
		if Input.is_action_just_pressed("ui_left") or Input.is_action_just_pressed("ui_right"):
			I18n.toggleLang()
		elif up or Input.is_action_just_pressed("move_left"):
			cursor = wrapi(cursor - 1, 0, ITEMS.size())
		elif down or Input.is_action_just_pressed("move_right"):
			cursor = wrapi(cursor + 1, 0, ITEMS.size())
	elif up or Input.is_action_just_pressed("move_left"):
		cursor = wrapi(cursor - 1, 0, ITEMS.size())
	elif down or Input.is_action_just_pressed("move_right"):
		cursor = wrapi(cursor + 1, 0, ITEMS.size())
	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var i = hitItem(event.position)
		if i >= 0:
			onHovered(i)
	elif event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var i = hitItem(event.position)
		if i >= 0:
			get_viewport().set_input_as_handled()
			onPressed(i)
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("launch"):
		get_viewport().set_input_as_handled()
		confirm()
	elif event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		go("res://scene/title.tscn")
