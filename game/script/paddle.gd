class_name Paddle
extends AnimatableBody2D

## 挡板：一根 52×11 的贴图条按档位拉长，外加掉球时的下沉 + 爆炸环演出。
##
## 原版 ctx 里跟挡板有关的字段：
##   +0x0C 中心 x        +0x18 **全宽**（44 / 52 / 60）   +0x28 速度上限
##   +0x34 档位 0/1/2    +0x1C 掉球演出计数（0x80A0C5C8 每帧 +1）
##
## 贴图 racket.bin 组 3/4/5 → 左帽 16 / 中段 20 / 右帽 16（合计 52×11）。
## 中段按挡板宽度拉伸、两端原样贴：中档正好是原始 52，其余补 8 / 8 px。
## 掉球演出**不换图** —— 原版 0x80A0CCA4 是同一根条整体下沉，尾部再叠动画 1（组 9..14）
## 的爆炸环，锚点固定在挡板左边界 +0x14。
##
## 速度常量一律按 **px/s** 写（项目固定 64 Hz，delta 恒为 1/64，不再走「原版 px/帧 × 帧率」
## 的换算）；掉球演出按原版 64 ms/帧 的秒制推进，跟物理 tick 无关。

# 三档**全宽**：ctx->+0x34 索引 +0xAD8 + i*4 那张表
const W_STEPS = [44.0, 52.0, 60.0]
const LEVEL_DEFAULT = 1
const HEIGHT = 8.0             # 碰撞盒高度（贴图 11 高，上下各多 1.5）
const LAYER = 20               # bit3 撞球 / bit5 道具检测
const FIELD_LEFT = 6.0         # casing 透明洞左沿
const FIELD_RIGHT = 234.0

# 移动：vx==0 时起步给一次，否则每帧加速；松手直接清零（没有阻尼，手感关键）。
# 项目固定 64 Hz（project.godot 的 physics_ticks_per_second = 64，delta 恒为 1/64），
# 所以这里**直接写 px/s**，换算关系 px/s = 原版 px/帧 × 15.625：
# 原版上限 33.4 px/帧（522 px/s）在 240 宽场地里偏快，重制开局取 300 px/s（19.2 px/帧），
# 加速度也从 8 放缓到 5 px/帧²（1220.7 px/s²），按住约 0.25 s 到满速。
const V_START = 62.5          # 4 px/帧 → 62.5 px/s（64 Hz 下每帧 0.98 px）
const ACCEL = 1220.70    # 5 px/帧² → 5 × 15.625²（px/s²）
const V_MAX = 300         # 开局/换关时的速度上限（19.2 px/帧）
# 道具 12 的加速天花板：原版 +0x28 上限 0x2166 = 33.4 px/帧 = 522 px/s，
# 重制留 406.25（26 px/帧）。**必须比 V_MAX 大**，否则道具 12 一加就被夹住、看着完全没反应。
const V_MAX_CAP = 406.25

# 贴图切片 + 绘制位置（节点原点在挡板中心，贴图 11 高 → 上沿 -5.5）
const SRC_L = Rect2(0, 0, 16, 11)
const SRC_M = Rect2(16, 0, 20, 11)
const SRC_R = Rect2(36, 0, 16, 11)
const CAP_W = 16.0
const DRAW_TOP = -5.5

# 掉球演出：11 帧 × 64 ms = 0.704 s，只有画得出爆炸帧的前 6 帧才往下沉 3px
const DIE_FRAMES = 11
const DIE_FRAME_TIME = 0.064      # 原版一拍 64 ms，演出用它当步长（不是物理 tick）
const DIE_SINK = 3.0
const DIE_SINK_FRAMES = 6
const DIE_ANCHOR_X = 20.0

# --- 两种状态贴图（都在 racket.bin 同一张图集里，组的成员是 bin_table.py 解出来的）---
# 组 6 / 7 = rect 3（7×5 的灰色金属夹），道具 4「挡板强化」把 ctx->+0x00 的 bit3 置上时，
# 原版在 0x80A0CE00 分支里画两次：一次贴左沿 +5，一次贴右沿 −15+4。强化期间一直显示。
const CLAMP_SRC = Rect2(52, 0, 7, 5)
const CLAMP_LEFT_DX = 5.0
const CLAMP_RIGHT_DX = -11.0      # 右端 = 全宽 − 15 + 4

# 组 8 = 5 块拼成的橙色磁力条（都在 y=33 那一行），道具 2「磁铁」把 bit1 置上时，
# 原版在 0x80A0CEB0 分支里沿挡板循环画：(全宽 − 30) / 15 次，x 从 left + 15 起步、每格 15。
const MAGNET_BITS = [
	[Rect2(0, 33, 13, 5), Vector2(-13, -3)],
	[Rect2(14, 33, 8, 5), Vector2(0, -3)],
	[Rect2(23, 33, 13, 5), Vector2(20, -3)],
	[Rect2(14, 33, 8, 5), Vector2(8, -3)],
	[Rect2(14, 33, 8, 5), Vector2(16, -3)],
]
const MAGNET_STEP_X = 15.0
const MAGNET_START_X = 15.0
const MAGNET_INSET = 30.0
# 动画 1 六帧，每帧是 [子图 rect, 相对锚点的 dx/dy]（组 9..14 原文抄下来）
const DIE_BURST = [
	[[Rect2(0, 11, 13, 13), Vector2(-4, -9)]],                                          # 组 9
	[[Rect2(13, 11, 17, 17), Vector2(-6, -10)], [Rect2(0, 11, 13, 13), Vector2(-20, -3)],
		[Rect2(0, 11, 13, 13), Vector2(11, 0)]],                                        # 组 10
	[[Rect2(36, 11, 24, 22), Vector2(-10, -13)], [Rect2(13, 11, 17, 17), Vector2(-22, -5)],
		[Rect2(13, 11, 17, 17), Vector2(8, -2)],
		[Rect2(0, 11, 13, 13), Vector2(13, -19)]],                                      # 组 11
	[[Rect2(60, 11, 27, 27), Vector2(-13, -14)], [Rect2(36, 11, 24, 22), Vector2(-26, -9)],
		[Rect2(36, 11, 24, 22), Vector2(4, -4)],
		[Rect2(13, 11, 17, 17), Vector2(12, -20)]],                                     # 组 12
	[[Rect2(60, 11, 27, 27), Vector2(-27, -11)], [Rect2(60, 11, 27, 27), Vector2(3, -2)],
		[Rect2(36, 11, 24, 22), Vector2(10, -22)]],                                     # 组 13
	[[Rect2(60, 11, 27, 27), Vector2(10, -23)]],                                        # 组 14
]

@export var tex: Texture2D

var centerX = 120.0     # 原版 +0x0C
var level = LEVEL_DEFAULT       # 原版 +0x34
var vmax = V_MAX                # 原版 +0x28（道具 12/13 改它）
var vx = 0.0
var lastDir = 1.0               # 原版 paddle_accel(ctx, 0/1)：留给发射角兜底用
var boost = 0.0                 # 道具 4 剩余秒数 → 原版 +0x00 的 bit3
var magnet = false              # 道具 2 生效中 → 原版 +0x00 的 bit1（计时器在对局里）
var dieT = -1.0                 # >= 0 表示正在演掉球


func _ready() -> void:
	centerX = position.x
	applyLevel()


## 当前**全宽**（原版反弹公式的分母就是它）。
func width() -> float:
	return float(W_STEPS[clampi(level, 0, W_STEPS.size() - 1)])


func halfWidth() -> float:
	return width() * 0.5


## 档位变了就同步碰撞形状，否则宽挡板只有贴图变宽、判定还是老宽度。
func setLevel(v: int) -> void:
	level = clampi(v, 0, W_STEPS.size() - 1)
	applyLevel()


func applyLevel() -> void:
	var half = halfWidth()
	var cs = get_node_or_null("Shape") as CollisionShape2D
	if cs != null:
		var r = RectangleShape2D.new()
		r.size = Vector2(half * 2.0, HEIGHT)
		cs.shape = r
	centerX = clampf(centerX, FIELD_LEFT + half, FIELD_RIGHT - half)
	position.x = centerX
	queue_redraw()


## 回中（掉球演出收尾 / 重开本关）：位置回 120、速度清零。
func resetToCenter() -> void:
	centerX = 120.0
	vx = 0.0
	position.x = centerX
	queue_redraw()


## 一帧的移动：左右键 → 加速度 → 撞场地边界夹住。位置每帧直接写回节点。
func step(delta: float) -> void:
	var left = Input.is_action_pressed("move_left")
	var right = Input.is_action_pressed("move_right")
	if left and right:
		vx = 0.0
	elif left or right:
		var dir = -1.0 if left else 1.0
		lastDir = dir
		if vx == 0.0:
			vx = dir * V_START
		else:
			vx = clampf(vx + dir * ACCEL * delta, -vmax, vmax)
	else:
		vx = 0.0

	var half = halfWidth()
	centerX = clampf(centerX + vx * delta, FIELD_LEFT + half, FIELD_RIGHT - half)
	position.x = centerX
	if vx != 0.0 or boost > 0.0 or magnet:
		queue_redraw()


## 掉球演出开场：挡板不再参与碰撞，计时从头走。
func beginDie() -> void:
	dieT = 0.0
	collision_layer = 0
	queue_redraw()


## 推进一步，返回「演出是否已经放完」（11 帧 × 64 ms ≈ 0.70 s）。
func stepDie(delta: float) -> bool:
	dieT += delta
	queue_redraw()
	return dieT >= DIE_FRAME_TIME * float(DIE_FRAMES)


## 演出收尾：恢复碰撞层，回到不演出的样子。
func endDie() -> void:
	dieT = -1.0
	collision_layer = LAYER
	queue_redraw()


## 演出走到第几帧（原版一帧 64 ms，按 DIE_FRAME_TIME 折算，和物理 tick 无关）。
func dieFrame() -> int:
	if dieT < 0.0:
		return -1
	return clampi(int(dieT / DIE_FRAME_TIME), 0, DIE_FRAMES - 1)


func _draw() -> void:
	if tex == null:
		return
	var half = halfWidth()
	var f = dieFrame()
	var sink = 0.0 if f < 0 else DIE_SINK * minf(float(f), float(DIE_SINK_FRAMES))
	var top = DRAW_TOP + sink
	var left = -half           # 节点原点在挡板中心，本地坐标往左挪半宽就是左沿
	var midW = half * 2.0 - CAP_W * 2.0

	draw_texture_rect_region(tex, Rect2(left, top, CAP_W, 11.0), SRC_L)
	draw_texture_rect_region(tex, Rect2(left + CAP_W, top, midW, 11.0), SRC_M)
	draw_texture_rect_region(tex, Rect2(left + CAP_W + midW, top, CAP_W, 11.0), SRC_R)

	# 道具 4「挡板强化」：原版 bit3 置上时两端各贴一个金属夹（组 6 / 组 7）
	if boost > 0.0:
		var total = half * 2.0
		draw_texture_rect_region(tex, Rect2(left + CLAMP_LEFT_DX, top - 5.0, CLAMP_SRC.size.x, CLAMP_SRC.size.y), CLAMP_SRC)
		draw_texture_rect_region(tex, Rect2(left + total + CLAMP_RIGHT_DX, top - 5.0, CLAMP_SRC.size.x, CLAMP_SRC.size.y), CLAMP_SRC)

	# 道具 2「磁铁」：原版 bit1 置上时沿挡板铺橙色磁力条（组 8），窄档算出来是 0 格就不画
	if magnet:
		var n = int((half * 2.0 - MAGNET_INSET) / MAGNET_STEP_X)
		for i in n:
			var bx = left + MAGNET_START_X + float(i) * MAGNET_STEP_X
			for seg in MAGNET_BITS:
				var r: Rect2 = seg[0]
				var off: Vector2 = seg[1]
				draw_texture_rect_region(tex, Rect2(Vector2(bx, top) + off, r.size), r)

	if f >= 0 and f < DIE_BURST.size():
		var anchor = Vector2(left + DIE_ANCHOR_X, top)
		for seg in DIE_BURST[f]:
			var r: Rect2 = seg[0]
			var off: Vector2 = seg[1]
			draw_texture_rect_region(tex, Rect2(anchor + off, r.size), r)
