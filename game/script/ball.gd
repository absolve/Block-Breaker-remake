class_name Ball
extends CharacterBody2D

## 一颗球。节点结构在 `scene/ball.tscn`：CharacterBody2D（motion_mode = FLOATING）
## + CircleShape2D(r=5) 子节点 `Shape`，层 1 / 掩码 6 / z 4（盖在道具层之上），贴图走 `ball.png`。
## 场景里只摆「一颗球长什么样」，位置和速度由 `game.gd` 每帧写。
##
## 原版球结构（ball_collide 里那些偏移）：
##   +0x04/+0x08 位置（8.8 定点）  +0x0C 速度
##   +0x14/+0x18 半宽/半高（正常 5/5）  +0x38 球模式
## 这里把「半宽半高 + 模式 + 速度」放到每颗球自己身上，
## 因为原版道具就是逐球改这些字段（type 9 变宽、type 10 穿透）。

## 8.8 定点换算后的正常半径，与 `scene/ball.tscn` 里 CircleShape2D 的 radius 一致
const HALF = 5.0

## **+0x38 是 ball.bin 的「组号」，不是「第几格」**（早期按 x=帧号×10 直接切是错的）。
## 组表：0 → rect(20,1,8×8)、1 → rect(28,0,11×11)、2 → 绿球(10,0,10×10)、3 → 紫球(0,0,10×10)，
## dx/dy 也写在 ball.bin 里。所以原版默认皮肤是那颗 **8×8 橙红火球**（组 0），
## 变宽球是 11×11 的同款大火球，紫色球反而是穿透球（道具 10 写 +0x38=3）。
## 这里把组号压成表下标：0 普通 / 1 变宽 / 2 穿透。
const BALL_RECT = [Rect2(20, 1, 8, 8), Rect2(28, 0, 11, 11), Rect2(0, 0, 10, 10)]
const BALL_OFF = [Vector2(-4, -4), Vector2(-6, -5), Vector2(-5, -5)]

@export var tex: Texture2D            ## 球图集（ball.png），场景里填好，skin 只改取图矩形

var vel = Vector2.ZERO
var attached = true  # 还没发射，贴在挡板上
var mode = 0         # 0 普通；3 穿透砖块（原版 +0x38 == 3 时跳过反弹）
var halfW = HALF
var halfH = HALF


## 换尺寸：type 9 变宽球 / type 10 穿透球都会走这里。
## 碰撞形状跟着放大，否则「看着大、判定还是 5px」。
func setSize(w: float, h: float) -> void:
	halfW = w
	halfH = h
	var cs = get_node_or_null("Shape") as CollisionShape2D
	if cs != null:
		var c = CircleShape2D.new()
		c.radius = maxf(w, h)
		cs.shape = c
	queue_redraw()


## 贴在挡板上待发射时的姿态：速度为 0、标记未发射。
func holdOn() -> void:
	attached = true
	vel = Vector2.ZERO


## 从挡板上发射：vx = (球x − 挡板x) × vy × 2 / **挡板全宽**（原版 launch_ball 0x80A06044
## 分母是 +0x18）。`offset` 是球相对挡板中心的偏移，边缘发射正好 45°；
## 夹角太小（贴正中）就按 vy 的 15% 兜底，方向沿用挡板最后的移动方向 `fallbackDir`。
func launchFrom(offset: float, paddleWidth: float, vy: float, maxVx: float,
		fallbackDir: float) -> void:
	var v = Vector2(offset * vy * 2.0 / paddleWidth, -vy)
	v.x = clampf(v.x, -maxVx, maxVx)
	if absf(v.x) < vy * 0.15:
		v.x = vy * 0.15 * signf(offset if offset != 0.0 else fallbackDir)
	vel = v
	attached = false


## 走一帧：交给 CharacterBody2D 做一次扫掠检测，撞到谁原样返回（null = 一路无阻）。
## `worldScale` 是根节点的 2 倍缩放 —— move_and_collide 吃的是全局像素，
## 而 vel 是 240×320 坐标系里的逻辑像素，不乘回去球就只有一半速度。
func step(delta: float, worldScale: Vector2) -> KinematicCollision2D:
	return move_and_collide(vel * delta * worldScale)


## 掉出场底（原版：球心越过 +0x30 的下边界就丢球）
func fellBelow(bottom: float) -> bool:
	return position.y > bottom + halfH


## 撞砖反弹：按「最小穿透轴」反射（原版用的是 3×3 探测结果的相对位置判方向）。
## `cellCenter` 是砖格中心，`cellSize` 是格宽高（19×10）——归一化到半格再比，
## 免得 19:10 的长宽比把左右判定放大。
func bounceOffCell(cellCenter: Vector2, cellSize: Vector2) -> void:
	var dx = position.x - cellCenter.x
	var dy = position.y - cellCenter.y
	if absf(dx) / (cellSize.x * 0.5) > absf(dy) / (cellSize.y * 0.5):
		vel.x = absf(vel.x) * signf(dx)
	else:
		vel.y = absf(vel.y) * signf(dy)


## 帧号 = 原版 +0x38。这里换算成 BALL_RECT / BALL_OFF 的下标。
func frame() -> int:
	if mode == 1:
		return 1
	if mode == 3:
		return 2
	return 0


func _draw() -> void:
	if tex != null:
		var i = frame()
		draw_texture_rect_region(tex, Rect2(BALL_OFF[i], BALL_RECT[i].size), BALL_RECT[i])
	else:
		draw_circle(Vector2.ZERO, HALF, Color("fafafa"))
	if mode == 3:
		# 穿透球给一圈淡光，不然看不出和普通球的区别
		draw_arc(Vector2.ZERO, HALF + 1.5, 0.0, TAU, 20,
			Color(0.6, 0.9, 1.0, 0.75), 1.0)