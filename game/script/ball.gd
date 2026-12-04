class_name Ball
extends CharacterBody2D

## 一颗球。原版球结构（ball_collide 里那些偏移）：
##   +0x04/+0x08 位置（8.8 定点）  +0x0C 速度
##   +0x14/+0x18 半宽/半高（正常 5/5）  +0x38 球模式
## 这里把「半宽半高 + 模式 + 速度」放到每颗球自己身上，
## 因为原版道具就是逐球改这些字段（type 9 变宽、type 10 穿透）。

## 8.8 定点换算后的正常半径
const HALF := 5.0

## ball.png 是横排 6 格、每格 10px：0 紫球 / 1 绿球 / 2~5 橙红碎块。
## 原版画球走 sub_80A2F7A4 -> sub_80A2EB6C，第 7 个参数直接拿球对象 +0x38 当帧号；
## 而 +0x38 只在两处被写：道具 9（变宽球）写 1、道具 10（穿透球）写 3。
## 所以原版真实生效的皮肤只有「普通 = 帧 0」「变宽 = 帧 1」两套。
const FRAME_CELL := 10.0
const FRAME_NORMAL := 0
const FRAME_WIDE := 1

## 绘制尺寸恒为子图自带的 10×10。原版 sub_80A2EB6C 用段表里的 {子图号, 翻转位, dx, dy}
## 拼图，宽高直接取子图 rect，没有任何缩放因子 —— 所以变宽球只是碰撞盒变 20 宽，
## 贴图仍是 10×10，靠「变绿」告诉玩家它生效了。
const DRAW_SIZE := 10.0

var vel := Vector2.ZERO
var attached := true      # 还没发射，贴在挡板上
var mode := 0             # 0 普通；3 穿透砖块（原版 +0x38 == 3 时跳过反弹）
var half_w := HALF
var half_h := HALF
var tex: Texture2D


## 换尺寸：type 9 变宽球 / type 10 穿透球都会走这里。
## 碰撞形状跟着放大，否则「看着大、判定还是 5px」。
func set_size(w: float, h: float) -> void:
	half_w = w
	half_h = h
	var cs := get_node_or_null("Shape") as CollisionShape2D
	if cs != null:
		var c := CircleShape2D.new()
		c.radius = maxf(w, h)
		cs.shape = c
	queue_redraw()


## 帧号 = 原版 +0x38。只有「变宽球」有独立皮肤（道具 9 写 1）；
## 穿透球（道具 10 写 3）在原版会掉进橙红碎块帧，明显是遗留，这里回落到普通帧。
func _frame() -> int:
	return FRAME_WIDE if mode == 1 else FRAME_NORMAL


func _draw() -> void:
	if tex != null:
		var fx := _frame() * FRAME_CELL
		draw_texture_rect_region(tex,
			Rect2(-DRAW_SIZE * 0.5, -DRAW_SIZE * 0.5, DRAW_SIZE, DRAW_SIZE),
			Rect2(fx, 0, FRAME_CELL, FRAME_CELL))
	else:
		draw_circle(Vector2.ZERO, HALF, Color("fafafa"))
	if mode == 3:
		# 穿透球给一圈淡光，不然看不出和普通球的区别
		draw_arc(Vector2.ZERO, DRAW_SIZE * 0.5 + 1.5, 0.0, TAU, 20,
			Color(0.6, 0.9, 1.0, 0.75), 1.0)