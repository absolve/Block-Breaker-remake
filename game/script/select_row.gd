class_name SelectRow
extends Node2D

## 选关页的一行：关号 + 最高分（或一把锁）。
##
## 行本身是 `select_row.tscn` 里的四个节点，`setup()` 只改文字和显隐。
## 锁是**两张图**（原版 `suo` 18×11 的左右两半）：
##   `suo_off.png` 左半、灰白（#ACAAAC）——没被选中
##   `suo_on.png`  右半、亮白（#FFFAFF）——光标停在这一行
## 未解锁且没选中时，只把关号压暗，锁自己就靠这两张图分辨，不再整行 `modulate`。

const DIM = Color(0.45, 0.45, 0.45, 1)

@onready var num: Label = $Num
@onready var score: Label = $Score
@onready var lock: Sprite2D = $Lock
@onready var lockSel: Sprite2D = $LockSel


## levelNo 从 1 开始（原版显示的是 world*10 + i + 1）。
func setup(levelNo: int, best: int, isUnlocked: bool, isSel: bool) -> void:
	num.text = "%d" % levelNo
	num.modulate = Color.WHITE if (isUnlocked or isSel) else DIM
	score.text = "%d" % best if isUnlocked else ""
	lock.visible = not isUnlocked and not isSel
	lockSel.visible = not isUnlocked and isSel
