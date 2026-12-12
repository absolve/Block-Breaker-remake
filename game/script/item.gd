extends Area2D
## 掉落的道具：一个独立场景。自己往下走、自己清掉，碰到挡板就算被吃到。
## 原版是「20 槽数组 + 一个绘制循环」（0x80A094CC 生成 / 0x80A09514 删除 / 0x80A09534 绘制），
## 这里换成引擎节点：位置跟着节点走，碰撞交给 Area2D，类型只决定播哪条动画。

## 被挡板吃到时发出去，game.gd 接住后调 applyItem(kind) 并播音效。
signal collected(kind: int)

const TYPES = 14            # item.png 一格里 14 种图标
const FALL = 31.25          # 原版 0x80A096F0：+0x950 += 0x200（2 px/帧 = 31.25 px/s，64 Hz 每帧 0.49 px）
const MAX_Y = 313.0         # 原版 0x80A09CD8：y >> 8 >= 0x139 就删

var type = 0                # 0..13，对应 item.png 第几格
var falling = true          # --items 截图时冻住下落，方便核对切图

@onready var sprite: AnimatedSprite2D = $Sprite


func _ready() -> void:
	sprite.animation = "t%d" % type
	body_entered.connect(onBodyEntered)


## 出生前由 game.gd 调一次决定类型。切动画放在 _ready 里做，
## 因为这时 @onready 的 sprite 才就绪（add_child 之后才跑 _ready）。
func setup(t: int) -> void:
	type = clampi(t, 0, TYPES - 1)


func _physics_process(delta: float) -> void:
	if not falling:
		return
	position.y += FALL * delta
	if position.y >= MAX_Y:
		queue_free()


## 碰到挡板（挡板上的道具检测层，见 paddle.gd 的 LAYER）：报类型、播音效、自己消失。
func onBodyEntered(_body: Node2D) -> void:
	collected.emit(type)
	Sfx.play("item")
	queue_free()