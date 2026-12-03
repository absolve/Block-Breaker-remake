class_name Ball
extends CharacterBody2D

## 一颗球。原版球结构（ball_collide 里那些偏移）：
##   +0x04/+0x08 位置（8.8 定点）  +0x0C 速度
##   +0x14/+0x18 半宽/半高（正常 5/5）  +0x38 球模式
## 这里把「半宽半高 + 模式 + 速度」放到每颗球自己身上，
## 因为原版道具就是逐球改这些字段（type 9 变宽、type 10 穿透）。

## 8.8 定点换算后的正常半径
const HALF := 5.0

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


func _draw() -> void:
	if tex != null:
		draw_texture_rect_region(tex,
			Rect2(-Vector2(half_w, half_h), Vector2(half_w, half_h) * 2.0),
			Rect2(0, 0, 10, 10))
	else:
		draw_circle(Vector2.ZERO, maxf(half_w, half_h), Color("fafafa"))
	if mode == 3:
		# 穿透球给一圈淡光，不然看不出和普通球的区别
		draw_arc(Vector2.ZERO, maxf(half_w, half_h) + 1.5, 0.0, TAU, 20,
			Color(0.6, 0.9, 1.0, 0.75), 1.0)