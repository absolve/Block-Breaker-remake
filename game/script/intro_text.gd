extends Node2D

## 关卡开场提示：「START / LEVEL n」两行，进场后约 2 秒自己消失。
## 独立场景 `scene/intro_text.tscn`（2026-12-11 从 game.gd 的 `drawIntro()` 抽出来），
## 由 `game.tscn` 实例成 `Intro` 节点，对局脚本只负责调 `play()` / `suspend()` / `stop()`。
##
## 原版：状态 5 绘制尾部 0x80A062A0..0x80A06388，计时器 +0xFAC 初值 0x20（32 帧）；
## 进场（含过关进下一关）时由 sub_80A0773C / 装载函数写回 32。
## 两行文字来自 `cdwz.png`（原版从源 x=7 / 16 取、画在 (70,125) / (70,165)）；
## 关号接在 LEVEL 后面，用 ttf 白字 + 黑描边 —— 原版那套 9×9 的 `shuzi_f` 点阵是
## 近黑色（R16G20B16），压在深绿草地上几乎看不见。
##
## 背景是 `bjkuang_b.png`（90×89）横拼两段：原版 `sub_80A06C44` 在 (40,108) 画一次、
## 再按纹理宽度把 x 加到 130 画一次，围出 180×89 的框。素材本身只有上下两条「黑-白-黑」
## 双线、中间 y=12..76 是色键全透，所以框里能看见对局画面；再垫一块同尺寸的 50% 黑
## `Shade` 才压得住砖块，否则字会被砖块穿过去。
##
## 位置按 240 宽居中（原版整体偏右 10）：框落在 30..210，START 在 (57,125) 显示 96..143.5，
## LEVEL 连同关号在 89..150.5，两者中心都是 119.75。
##
## 坐标就是原版 240×320 设计稿的绝对坐标（根节点不带变换，实例直接挂在 Game 下）。

const FRAMES = 32
const FRAME_TIME = 0.064          # 原版一拍 64 ms
const SECONDS = FRAMES * FRAME_TIME   # 32 拍 = 2.048 秒

## 剩余时间（秒），>0 才显示
var t = 0.0


func _ready() -> void:
	visible = false
	set_process(false)


## 显示第 level_no 关（从 1 数起）。装载关卡 / 重打本关都调它重新计时。
func play(level_no: int) -> void:
	$Num.text = str(level_no)
	t = SECONDS
	visible = true
	set_process(true)


## 暂停 / 死球演出：藏起来但计时留着，回到 `play` 时接着显示剩下的时间（原版计时器不归零）。
func suspend() -> void:
	visible = false
	set_process(false)


## 回到 `play`（暂停菜单关掉 / 挡板演出收尾）。
func resume() -> void:
	visible = t > 0.0
	set_process(t > 0.0)


## 彻底收掉（进结算、回菜单）。原版只在读档/换关时才重新写 +0xFAC。
func stop() -> void:
	t = 0.0
	visible = false
	set_process(false)


func _process(delta: float) -> void:
	if t <= 0.0:
		return
	t = maxf(t - delta, 0.0)
	if t <= 0.0:
		visible = false
		set_process(false)