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
##
## 页面全部是 `select.tscn` 的节点：横幅 / 页标题 / 高亮框 / 11 个 `select_row.tscn` 实例 / 提示。
## 这里只换横幅的 region、移高亮框、往行里填数字。

const MENU_SCENE = "res://scene/menu.tscn"
const GAME_SCENE = "res://scene/game.tscn"

const WORLD_COUNT = 5
const PER_WORLD = 10
## `b.bin` 里是 51 关，但 `bt.png` 只有 5 条横幅（194×115，每条 23px）。
## 第 51 关没地方另起一个世界，就挂在最后一个世界的末尾多占一行（y = 90 + 16*10 = 250）。
## 原版没有选关页，51 关本来是一条链，这里只是把它也摆出来方便进。
const TOTAL_LEVELS = 51
const ROW_Y0 = 90.0               # 原版 0x5A
const ROW_DY = 16.0
const BANNER_W = 194.0
const BANNER_H = 23.0             # bt 是 194x115，5 条各 23px
## 横幅是原版 blit 在 (6, 28) 的一条水平条，位置和角度由这里统一摆死：
## 编辑器里手滑拖过/转过 Banner 再保存，场景就会变歪，所以 _ready 里强制复位。
#const BANNER_POS = Vector2(6, 28)


var world = 0
var index = 0
var t = 0.0

@onready var banner: Sprite2D = $Banner
@onready var hl: Panel = $Hl
@onready var rows: Array = $Rows.get_children()
@onready var tipLabel: Label = $Tip

func _ready() -> void:
	UI.applyTo(self)
	tipLabel.text = I18n.t("select.tip")
	# 横幅永远是水平一条：位置/旋转/缩放复位，不吃编辑器里误拖的变换
	#banner.position = BANNER_POS
	banner.rotation = 0.0
	banner.scale = Vector2.ONE
	# 从存档里的当前关反推出世界与行号：每 PER_WORLD 关一个世界，这里就是要整除
	@warning_ignore("integer_division")
	world = clampi(Save.level / PER_WORLD, 0, WORLD_COUNT - 1)
	index = clampi(Save.level - world * PER_WORLD, 0, rowsOf(world) - 1)
	refresh()


## 该世界有几行：前四个世界 10 行，最后一个世界多一行放第 51 关。
func rowsOf(w: int) -> int:
	if w == WORLD_COUNT - 1:
		return TOTAL_LEVELS - w * PER_WORLD      # 4 → 11
	return PER_WORLD


## 把当前世界 / 光标刷到节点上：横幅、高亮框、每行的数字与锁。
func refresh() -> void:
	banner.region_rect = Rect2(0, world * BANNER_H, BANNER_W, BANNER_H)
	hl.position.y = ROW_Y0 - 2.0 + ROW_DY * index
	var n = rowsOf(world)
	for i in rows.size():
		var r: SelectRow = rows[i]
		r.visible = i < n
		if not r.visible:
			continue
		var lv = world * PER_WORLD + i
		r.setup(lv + 1, Save.bestOf(lv), Save.isUnlocked(lv), i == index)


func confirm() -> void:
	var lv = world * PER_WORLD + index
	if lv >= TOTAL_LEVELS:
		return                          # 最后一行之外（理论上进不来）
	if not Save.isUnlocked(lv):
		return                          # 原版：+0x1E4[lv] < 0 直接返回，连声音都没有
	Save.setLevel(lv)
	go(GAME_SCENE)


func go(path: String) -> void:
	var err = get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("select.gd: 打不开 %s (%d)" % [path, err])


func _process(delta: float) -> void:
	t += delta
	if Input.is_action_just_pressed("move_left"):
		world = wrapi(world - 1, 0, WORLD_COUNT)
		index = clampi(index, 0, rowsOf(world) - 1)
	elif Input.is_action_just_pressed("move_right"):
		world = wrapi(world + 1, 0, WORLD_COUNT)
		index = clampi(index, 0, rowsOf(world) - 1)
	elif Input.is_action_just_pressed("ui_up"):
		index = wrapi(index - 1, 0, rowsOf(world))
	elif Input.is_action_just_pressed("ui_down"):
		index = wrapi(index + 1, 0, rowsOf(world))
	refresh()


## 鼠标落在哪一行（按可见行数夹到 0..n-1）。
func rowAt(pos: Vector2) -> int:
	var n = rowsOf(world)
	var i = int((pos.y - ROW_Y0) / ROW_DY)
	return clampi(i, 0, n - 1)


func hitRow(pos: Vector2) -> bool:
	var bottom = ROW_Y0 + ROW_DY * rowsOf(world)
	return pos.x >= 0.0 and pos.x <= 240.0 and pos.y >= ROW_Y0 and pos.y <= bottom


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if hitRow(event.position):
			var i = rowAt(event.position)
			if i != index:
				index = i
				refresh()
	elif event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if hitRow(event.position):
			index = rowAt(event.position)
			refresh()
			confirm()
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("launch"):
		get_viewport().set_input_as_handled()
		confirm()
	elif event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		go(MENU_SCENE)
