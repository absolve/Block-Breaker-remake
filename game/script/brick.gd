class_name Brick
extends StaticBody2D

## 一块砖。只负责「占位 + 显示 + 被撞到时报身份」，不含任何物理响应。
##
## 原版砖块根本不是对象，是 DZK_Screen+0xB38 那张 12×20 的字节表（见 docs 3.4.1）。
## 这里把它实体化成一个 StaticBody2D，是为了让球的 move_and_collide() 能直接告诉我们
## 「撞到了哪一格」，反弹方向仍然由 game.gd 按原版的最小重叠轴算。

const CELL := Vector2(19, 10)

var cell := Vector2i.ZERO      # 网格坐标（原版 grid[row*12 + col]）
var type := 0                  # 砖块类型（原版 grid 里那个字节，撞裂后会变成 10 / 11）
var hp := 0                    # 累计击打点数。原版存在 screen+0xE08 那张第三层网格里，
                               # 只有 4 号钢板砖用；阈值 24 见 game.gd 的 BRICK4_HP
var _sprite: Sprite2D
var _rect := Rect2(0, 0, CELL.x, CELL.y)   # 当前类型在图集里的矩形（来自 brick.bin）

# 物理层 2 = brick（project.godot 里 2d_physics/layer_2）
const LAYER_BRICK := 2


func setup(c: Vector2i, t: int, origin: Vector2, tex: Texture2D, rect: Rect2) -> void:
	cell = c
	type = t
	_rect = rect
	collision_layer = LAYER_BRICK
	collision_mask = 0                       # 静态砖块不主动检测任何东西
	position = origin + Vector2(c.x * CELL.x, c.y * CELL.y)

	var shape := RectangleShape2D.new()
	shape.size = CELL
	var cs := CollisionShape2D.new()
	cs.shape = shape
	cs.position = CELL * 0.5                 # 节点原点在格子左上角
	add_child(cs)

	_sprite = Sprite2D.new()
	_sprite.centered = false
	if tex != null:
		_sprite.texture = tex
		_sprite.region_enabled = true
		_sprite.region_rect = _rect
	add_child(_sprite)


## 换类型（撞裂不碎时用），只换贴图，不碰碰撞盒。
func set_type(t: int, rect: Rect2) -> void:
	type = t
	_rect = rect
	if _sprite != null and _sprite.texture != null:
		_sprite.region_rect = _rect