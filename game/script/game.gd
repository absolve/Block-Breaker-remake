extends Node2D

## 原版《Block Breaker》对局场景的可玩原型。
##
## 物理节点只干「检测」，位移和反弹全部自己算 —— 这是刻意的：
##   Ball    CharacterBody2D + CircleShape2D(r=5)，motion_mode = FLOATING。
##           每帧 move_and_collide(速度×dt)，引擎告诉我们「会撞到谁、法线朝哪」，
##           但要不要弹、弹多快、砖块碎不碎，全在下面手写。
##   Paddle  AnimatableBody2D + RectangleShape2D(88×8)，位置每帧直接写。
##   Brick   StaticBody2D + RectangleShape2D(19×10)，一格一个节点。
##
## 为什么不用 RigidBody2D：它会自己算反弹、带摩擦和旋转，原版那套数值就失效了。
## 为什么不用 Area2D：它只报「重叠了」，不报接触点和法线，还得自己再判方向。
##
## 坐标系：整个场景按**原版像素**画（240×320），根节点 scale = 2 交给 480×640 的视口。
##
## 关于速度单位：原版 ball_set_speed(ball, dir, 0x1300, 0xA00) 传的是 8.8 定点的
## (19.0, 10.0)，而 set_frame_interval(0x40) 说明是 64 fps。直接按「19 像素/帧」算就是
## 1216 px/s，穿过 240 宽的屏只要 0.2 秒，显然不对；按「/8 像素/帧」则是 152 px/s，
## 一屏约 1.6 秒，符合手感。所以这里取 VEL_SCALE = FRAME_HZ / 8。

signal level_cleared(index: int)

const LEVEL_JSON := "res://assets/data/levels.json"
const SELECT_SCENE := "res://scene/select.tscn"
const BRICK_TEX := "res://assets/sprite/brick.png"   # 图集：砖块本体在第 0 行，19×10 一格
const BALL_TEX := "res://assets/sprite/ball.png"     # 6 帧大小动画，第 0 帧 10×10
const PADDLE_TEX := "res://assets/sprite/racket.png" # 混合图集：挡板条在左上 52×11

# 挡板条 52×11，两端是银灰卡箍、中间一段纯紫——中间拉长不会有拉伸感
# 挡板三片：racket.bin 组 3/4/5 → rect 1/2/0，即左帽 16、中段 20、右帽 16（合计 52×11）。
# 中段按挡板宽度拉伸，两端原样贴。
const PADDLE_SRC_L := Rect2(0, 0, 16, 11)
const PADDLE_SRC_M := Rect2(16, 0, 20, 11)
const PADDLE_SRC_R := Rect2(36, 0, 16, 11)
const PADDLE_CAP_W := 16.0

# 帧表（brick.bin / ball.bin / racket.bin / item.bin / sucessful.bin / failed.bin 解析结果，
# 见 tools/bin_table.py）
const FRAME_JSON := "res://assets/data/frames.json"

# 结算：过关用 chenggong.s3dtex（WIN 图集）+ sucessful.bin 的切分表，
# 失败用 shibai.s3dtex（LOSE 图集）+ failed.bin。两张都是「同一段文字的多档大小」动画图集。
const WIN_TEX := "res://assets/sprite/chenggong.png"
const FAIL_TEX := "res://assets/sprite/shibai.png"

# 场地：casing.s3dtex 里那个透明洞正好是 x6..233 / y23..296，beijing_*.s3dtex 是 228×274，
# 原版就是 gfx_blit(背景, 6, 23) 然后 gfx_blit(casing, 0, 0) 叠边框。
const FIELD := Rect2(6, 23, 228, 274)
const CASING_TEX := "res://assets/sprite/casing.png"
const BG_TEXES := [
	"res://assets/sprite/beijing_a.png",
	"res://assets/sprite/beijing_b.png",
	"res://assets/sprite/beijing_c.png",
	"res://assets/sprite/beijing_d.png",
	"res://assets/sprite/beijing_e.png",
]
const BG_LEVEL_STEP := 10               # 原版 +0x1E0 = 关卡号 / 10（每 10 关换一张背景）

# --- 原版几何（全部来自反汇编） ---
const SCREEN := Vector2(240, 320)
const CELL := Vector2(19, 10)          # 砖块格 19×10
const GRID_ORIGIN := Vector2(6, 32)    # 原版绘制循环：x 从 6 起、y 从 32 起（顶部 32px 是 HUD）
const GRID_COLS := 12                  # +0x374 = 12
const GRID_ROWS := 20                  # +0x378 = 20（关卡文件 26 行是容量）
const BOTTOM_Y := 240.0                # ctx->+0x10 = 0xF000 = 240.0
const PADDLE_HALF := 44.0              # ctx->+0x18 = 关卡参数 {44,52,60}，取第 0 档
const PADDLE_H := 8.0
const BALL_R := 5.0                    # ball->+0x18 ≈ 5

# --- 道具（原版 20 槽 × 12 字节：type / x / y，x==0 表示空槽）---
# 槽数组 0x80A094CC 生成 / 0x80A09514 删除 / 0x80A09534 绘制，全部按 i*12 步进。
const ITEM_TEX := "res://assets/sprite/item.png"
const ITEM_W := 26.0                   # item.png 是 370×22，14 格 × 26px 平铺
const ITEM_H := 22.0
const ITEM_TYPES := 14                 # 效果跳转表 0x80A382F0 有 14 项
const ITEM_SLOTS := 20
const ITEM_FALL := 2.0 * FRAME_HZ      # 0x80A096F0：+0x950 += 0x200，即 2.0px/帧
const ITEM_MAX_Y := 313.0              # 0x80A09CD8：y >> 8 >= 0x139 就删槽
const ITEM_DROP_CHANCE := 0.16         # 原版掉落由关卡脚本触发（见 docs），这里先按概率近似
# 挡板三档半宽：ctx->+0x34 是档位索引，ctx_update 用 +0xAD8 + i*4 取半宽、
# paddle_accel 用同一张表算速度上限。道具 1 升档、道具 11 降档。
const PADDLE_HALF_STEPS := [44.0, 52.0, 60.0]
const PADDLE_VMAX_STEP := 206.0        # 原版 +0x28 每次 ±0xB86(2950)，6000 对应 420
const PADDLE_VMAX_MIN := 318.0         # 下限 0x11C6(4550)
const PADDLE_VMAX_MAX := 626.0         # 上限 0x2166(8550)
const BALL_SPEED_STEP := 0.133         # 原版 +0x1C 每次 ±0x154
const BALL_SPEED_MIN := 0.6
const BALL_SPEED_MAX := 1.6
const ITEM_BOOST_TIME := 7.5           # type 4：+0x1500 = 15，每 500ms 减 1

# --- 原版运动参数 ---
const FRAME_HZ := 64.0                          # set_frame_interval(0x40)
const VEL_SCALE := FRAME_HZ / 8.0               # 见文件头说明 = 8.0
const BALL_VY := 10.0 * VEL_SCALE               # 0xA00 = 10.0 → 80 px/s
const BALL_VX_MAX := 20.0 * VEL_SCALE           # 发射角归一化后 vx 上限 = 2×vy
const PADDLE_V_START := 4.0 * FRAME_HZ          # paddle_accel: vx==0 ? ±4
const PADDLE_ACCEL := 8.0 * FRAME_HZ            # 否则 vx += ±8
const PADDLE_V_MAX := 420.0

@onready var paddle: AnimatableBody2D = $Paddle
@onready var brick_root: Node2D = $Bricks

var ball: Ball = null                    # 0 号球（物理上不再挂在场景里，全部代码创建）
var balls: Array[Ball] = []              # 活着的球；道具 0「多球」最多加到 9 颗
var item_tex: Texture2D
var items: Array = []                    # 20 槽，每槽 null 或 {type, pos}
var item_layer: Node2D                   # 道具图层（z_index 在砖块之上、球和挡板之下）
var paddle_level := 0                    # ctx->+0x34 挡板档位（0/1/2）
var paddle_vmax := PADDLE_V_MAX          # ctx->+0x28，道具 12/13 改它
var ball_speed_mul := 1.0                # 道具 7/8 改球速
var auto_launch_t := 0.0                 # 道具 2：自动发球倒计时（秒）
var boost_t := 0.0                       # 道具 4：挡板强化倒计时（秒）

var lv: LevelData
var brick_tex: Texture2D
var ball_tex: Texture2D
var paddle_tex: Texture2D
var casing_tex: Texture2D
var win_tex: Texture2D
var fail_tex: Texture2D
var bg_texes: Array[Texture2D] = []
var level_index := 0
var bricks := {}                # Vector2i -> 类型（只管计数和取格心）
var brick_nodes := {}           # Vector2i -> Brick
var brick_rects: Array[Rect2] = []   # 类型 → 图集矩形（brick.bin 的 68 组，前 12 组是砖块本体）
var _fx_frames: Array = []      # 组号 → {rect, off}（碎裂爆炸帧，组 12 起）
var _fx_anims: Array = []       # 变体号 → 组号序列（brick.bin 末尾那 6 套）
var win_groups: Array = []          # 组号 → [{rect, off}]（sucessful.bin）
var fail_groups: Array = []         # 组号 → [{rect, off}]（failed.bin）
var win_steps: Array = []           # [{group, frames}]（sucessful.bin 的 10 步）
var fail_steps: Array = []          # [{group, frames}]（failed.bin 的 11 步）
var win_hero := -1                  # 收尾定格用的组号
var fail_hero := -1
var overlay: Node2D                 # 结算图层，z_index 最高，盖住砖块/球/挡板
var fx: BrickFx
var bricks_total := 0

# 结算态：play 正常对局；win 过关；fail 三条命耗尽
var state := "play"
var _result_t := 0.0
var _result_step := 0               # 原版 +0x174：当前第几步（每帧推进一格）

var paddle_x := SCREEN.x * 0.5  # 挡板中心（原版 ctx->+0x0C）
var paddle_vx := 0.0
var ball_attached := true
var lives := 5                  # 原版 +0x390：选关确认和菜单 START 都设 5（0x80A070E8 / 0x80A07724）
var last_dir := 1.0             # 原版 paddle_accel(ctx, 0/1)

var _shot_path := ""            # --shot=<绝对路径>：跑几帧后存一张 png 再退出
var _shot_frames := 0
var _shot_at := 8               # --shotframe=N：第几帧截图（默认 8）
var _break_at := Vector2i(-1, -1)   # --break=列,行：调试用，开局砸掉那一格
var _want_result := ""          # --result=win|fail：调试用，开局直接进结算
var _want_clear := false        # --clear：调试用，开局砸空本关
var _want_item := -1            # --item=N：调试用，开局在随手几格上生成道具
var _show_items := false        # --items：调试用，14 种道具并排铺开
var _freeze_items := false      # --items 时道具不下落，方便截图核对切分

# --- 音效：原版 0x80A0D838(music, &snd, loop, 7) 有 7 个声道，这里每个音色开 6 个播放器轮转 ---
const SFX := {
	"fire": "res://assets/sound/fire.wav",
	"wall": "res://assets/sound/hit_wall.wav",
	"racket": "res://assets/sound/hit_racket.wav",
	"brick": "res://assets/sound/hit_normal.wav",
	"crack": "res://assets/sound/hit_strong.wav",
	"item": "res://assets/sound/item.wav",
	"die": "res://assets/sound/die.wav",
	"win": "res://assets/sound/win.wav",
	"lose": "res://assets/sound/lose.wav",
}
const SFX_VOICES := 6

var _sfx := {}                  # 音色 -> Array[AudioStreamPlayer]
var _sfx_next := {}             # 音色 -> 下一个要用的播放器下标

# --- 得分与耐久（原版 brick_hit 0x80A084B4 的 12 项跳转表） ---
# 2 → 10 → 11 → 碎：前两下只是「裂」，第三下才碎且 +30；1 号绿砖一下碎 +10。
const CRACK_NEXT := {2: 10, 10: 11}
const SCORE_OF_TYPE := {1: 10, 2: 30, 11: 30}

# 碎裂动画变体：brick_hit 里 8 个 sub_80A093FC 调用点传的 a1 值（指令级核对过）。
# 0=蓝色碎屑 1=绿色碎屑 2=橙色火球 3=六帧大火球+圆环 4=四帧火球 5=挡板阵亡（不在砖块里用）
const FX_VARIANT := {0: 0, 1: 0, 2: 4, 3: 2, 4: 4, 5: 0, 6: 3, 7: 3, 8: 3, 9: 3, 10: 4, 11: 1}
const FX_FALLBACK := 0
const RESULT_HOLD := 0.45       # 结算动画放完后多久才接受按键（原版是任意键，这里给点缓冲）

var score := 0
var cleared_count := 0          # 原版 +0x390：累计通关数，结算页最大的那个数字


func _ready() -> void:
	overlay = Node2D.new()
	overlay.z_index = 20                # 砖块 0、特效 5，结算要盖在最上面
	add_child(overlay)
	overlay.draw.connect(_draw_result)
	lv = LevelData.load_file(LEVEL_JSON)
	if lv == null:
		push_error("game.gd: 关卡表载入失败")
		return
	brick_tex = load(BRICK_TEX) as Texture2D
	ball_tex = load(BALL_TEX) as Texture2D
	paddle_tex = load(PADDLE_TEX) as Texture2D
	casing_tex = load(CASING_TEX) as Texture2D
	win_tex = load(WIN_TEX) as Texture2D
	fail_tex = load(FAIL_TEX) as Texture2D
	item_tex = load(ITEM_TEX) as Texture2D
	if item_tex == null:
		push_warning("game.gd: 道具图集缺失 %s" % ITEM_TEX)
	items.resize(ITEM_SLOTS)
	for i in ITEM_SLOTS:
		items[i] = null
	_load_frame_table()
	fx = BrickFx.new()
	fx.z_index = 5                      # 盖在砖块之上（砖块是子节点，默认 z_index 0）
	add_child(fx)
	fx.setup(brick_tex, _fx_frames, _fx_anims)
	# 道具单独一层：原版顺序是「砖块 → 球/挡板 → 道具」，所以压在砖块上、球和挡板下
	item_layer = Node2D.new()
	item_layer.z_index = 3
	add_child(item_layer)
	item_layer.draw.connect(_draw_items)
	for p in BG_TEXES:
		bg_texes.append(load(p) as Texture2D)
	_build_sfx()
	scale = Vector2(2, 2)
	# 进哪一关由存档决定（选关页 / 菜单 CONTINUE 已经写好了 Save.level）
	_load_level(Save.level if Save != null else 0)

	# 无头自检：godot --headless <scene> -- --auto [--level=30]
	var auto := false
	var crack := false
	var fx_demo := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--level="):
			_load_level(int(arg.split("=")[1]))
		elif arg.begins_with("--shot="):
			_shot_path = arg.split("=", true, 1)[1]
		elif arg.begins_with("--shotframe="):
			_shot_at = int(arg.split("=")[1])
		elif arg == "--auto":
			auto = true
		elif arg == "--demo":        # 调试：敲裂 3 块绿砖 + 打碎 3 块，用来看裂纹和分数
			crack = true
		elif arg == "--fx":          # 调试：6 套碎裂纹各播一次
			fx_demo = true
		elif arg.begins_with("--break="):   # 调试：砸掉指定格 --break=列,行
			var cr := arg.split("=")[1].split(",")
			_break_at = Vector2i(int(cr[0]), int(cr[1]))
		elif arg.begins_with("--result="):  # 调试：直接进结算 --result=win / --result=fail
			_want_result = arg.split("=")[1]
		elif arg == "--clear":      # 调试：砸空本关，走真实的过关路径
			_want_clear = true
		elif arg.begins_with("--item="):    # 调试：指定道具编号，开局摆几颗
			_want_item = int(arg.split("=")[1])
		elif arg == "--items":      # 调试：14 种道具一屏铺开
			_show_items = true
	if crack:
		_crack_demo()
	if fx_demo:
		_fx_demo()
	if _break_at.x >= 0 and brick_nodes.has(_break_at):
		_hit_brick(brick_nodes[_break_at] as Brick)
	if _want_clear:
		_clear_demo()
	if _show_items:
		_items_demo()
	if _want_item >= 0:
		_item_demo(_want_item)
	if _want_result != "":
		_enter_result(_want_result)
		# 截图要看到「动画放完、单词停在最后一帧」的样子
		if _shot_path != "":
			_result_t = 1.0
			_result_step = maxi(0, _result_steps().size() - 2)
		if overlay != null:
			overlay.queue_redraw()

	print("[game] level=%d bricks=%d  paddle_half=%.0f  ball_vy=%.0f"
		% [level_index, bricks_total, PADDLE_HALF, BALL_VY])
	if auto:
		_autotest()


## 调试用（`--demo`）：敲裂 3 块类型 2 的砖（2 → 10 → 11），再打碎 3 块，看裂纹贴图和分数。
func _crack_demo() -> void:
	var cracked := 0
	var broken := 0
	for c in brick_nodes.keys():
		if cracked >= 3 and broken >= 3:
			break
		var b: Brick = brick_nodes[c]
		if b.type == 2 and cracked < 3:
			_hit_brick(b)
			_hit_brick(b)
			cracked += 1
		elif b.type == 1 and broken < 3:
			_hit_brick(b)
			broken += 1


## 调试用（`--clear`）：把本关所有砖块砸掉（绿砖要三下），走真实的过关路径。
func _clear_demo() -> void:
	for pass_i in 4:
		for c in brick_nodes.keys().duplicate():
			if brick_nodes.has(c):
				_hit_brick(brick_nodes[c] as Brick)


## 调试用（`--fx`）：把 6 套碎裂序列并排各播一次，用于核对矩形和落点。
func _fx_demo() -> void:
	for v in 6:
		var c := Vector2i(1 + v * 2, 6)
		fx.play(GRID_ORIGIN + Vector2(c.x * CELL.x + 9.0, c.y * CELL.y + 1.0), v)


## 每种音色建一小组播放器，轮流用，避免同一个音效打断自己。
func _build_sfx() -> void:
	for key in SFX:
		var stream := load(SFX[key]) as AudioStream
		if stream == null:
			push_warning("game.gd: 音效缺失 %s" % SFX[key])
			continue
		var voices: Array = []
		for i in SFX_VOICES:
			var p := AudioStreamPlayer.new()
			p.stream = stream
			p.volume_db = -6.0
			add_child(p)
			voices.append(p)
		_sfx[key] = voices
		_sfx_next[key] = 0


func _play(key: String) -> void:
	var voices: Array = _sfx.get(key, [])
	if voices.is_empty():
		return
	var i: int = _sfx_next.get(key, 0)
	_sfx_next[key] = (i + 1) % voices.size()
	var p: AudioStreamPlayer = voices[i]
	p.play()


## 自动打一局，用来在没有窗口的情况下验证物理不会炸（不参与正式运行）。
## 现在是真跑物理帧（引擎节点必须在物理帧里才会更新碰撞状态）。
func _autotest() -> void:
	_launch()
	var frames := 0
	while frames < 3000 and not bricks.is_empty():
		await get_tree().physics_frame
		frames += 1
		if frames % 600 == 0:
			print("[game] autotest tick=%d 球数=%d 剩余=%d attached=%s 命=%d"
				% [frames, balls.size(), bricks.size(), ball_attached, lives])
		if ball_attached:          # 掉底重来后自动再发射
			_launch()
	var bp := Vector2.ZERO
	var bv := Vector2.ZERO
	if ball != null and is_instance_valid(ball):
		bp = ball.position
		bv = ball.vel
	print("[game] autotest: %.1fs 剩余砖块=%d 球=(%.1f,%.1f) 速度=(%.1f,%.1f) 命=%d 分=%d 球数=%d"
		% [frames / FRAME_HZ, bricks.size(), bp.x, bp.y, bv.x, bv.y, lives, score, balls.size()])
	# 结算联调：停在结算态时等 1 秒再推进，确认「过关进下一关 / 失败回第 1 关」这条路是通的
	if state != "play":
		var before := state
		for i in int(FRAME_HZ):
			await get_tree().physics_frame
		_result_continue()
		print("[game] autotest: 结算 %s → state=%s 关=%d 命=%d 分=%d 砖块=%d"
			% [before, state, level_index + 1, lives, score, bricks.size()])
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if state != "play":                 # 结算页里 Esc 也当「继续」，别把玩家推回主菜单
		return
	if event.is_action_pressed("pause"):
		get_tree().change_scene_to_file(SELECT_SCENE)


func _physics_process(delta: float) -> void:
	if state != "play":
		_result_t += delta
		# 原版：+0x17C 每帧 +1，数满该步帧数就换下一步（步表全是 1 帧）
		_advance_result_step()
		if _result_done() and _result_t > RESULT_HOLD and Input.is_action_just_pressed("launch"):
			_result_continue()
		if overlay != null:
			overlay.queue_redraw()
		_shot_tick()
		return

	_update_paddle(delta)
	_update_timers(delta)
	_update_items(delta)
	_update_balls(delta)
	if Input.is_action_just_pressed("launch"):
		_launch()
	queue_redraw()
	_shot_tick()


## 无头截图钩子：跑到第 _shot_at 帧存图退出。
func _shot_tick() -> void:
	if _shot_path == "":
		return
	_shot_frames += 1
	if _shot_frames == _shot_at:
		var img := get_viewport().get_texture().get_image()
		img.save_png(_shot_path)
		print("[game] 截图 -> %s (%dx%d)" % [_shot_path, img.get_width(), img.get_height()])
		get_tree().quit()


## 挡板：vx==0 时起步 4，否则每帧 +8；松手直接清零（没有阻尼，这是手感关键）。
func _update_paddle(delta: float) -> void:
	var left := Input.is_action_pressed("move_left")
	var right := Input.is_action_pressed("move_right")

	if left and right:
		paddle_vx = 0.0
	elif left or right:
		var dir := -1.0 if left else 1.0
		last_dir = dir
		if paddle_vx == 0.0:
			paddle_vx = dir * PADDLE_V_START
		else:
			paddle_vx = clampf(paddle_vx + dir * PADDLE_ACCEL * delta,
				-paddle_vmax, paddle_vmax)
	else:
		paddle_vx = 0.0

	var half := _paddle_half()
	paddle_x = clampf(paddle_x + paddle_vx * delta, half, SCREEN.x - half)
	paddle.position.x = paddle_x       # AnimatableBody2D 自己不会动，位置由我们写


## 当前挡板半宽（ctx->+0x18）。
func _paddle_half() -> float:
	return float(PADDLE_HALF_STEPS[clampi(paddle_level, 0, PADDLE_HALF_STEPS.size() - 1)])


## 档位变了就同步碰撞形状，否则宽挡板只有贴图变宽、判定还是老宽度。
func _apply_paddle_width() -> void:
	var half := _paddle_half()
	var cs := paddle.get_node_or_null("Shape") as CollisionShape2D
	if cs != null:
		var r := RectangleShape2D.new()
		r.size = Vector2(half * 2.0, PADDLE_H)
		cs.shape = r
	paddle_x = clampf(paddle_x, half, SCREEN.x - half)
	paddle.position.x = paddle_x


## 发射：vx = (球x − 挡板x) × vy × 2 / 半宽（原版 launch_ball 0x80A0C490）。
## 多球时每颗贴在挡板上的球都按自己的偏移发出去。
func _launch() -> void:
	var half := _paddle_half()
	var vy := BALL_VY * ball_speed_mul
	var any := false
	for b in balls:
		if not b.attached:
			continue
		var offset := b.position.x - paddle_x
		var v := Vector2(offset * vy * 2.0 / half, -vy)
		v.x = clampf(v.x, -BALL_VX_MAX, BALL_VX_MAX)
		if absf(v.x) < vy * 0.15:
			v.x = vy * 0.15 * signf(offset if offset != 0.0 else last_dir)
		b.vel = v
		b.attached = false
		any = true
	if any:
		ball_attached = false
		_play("fire")


## 球：交给 CharacterBody2D 做一次扫掠检测，撞到谁由引擎报，反弹由我们结算。
## 一帧只结算一次碰撞 —— 原版 ball_collide 也是「撞上就停住，下一帧再走」。
## 多球时逐颗来；未发射的球排在挡板上跟着走。
func _update_balls(delta: float) -> void:
	var attached_list: Array[Ball] = []
	for b in balls:
		if b.attached:
			attached_list.append(b)
	for i in attached_list.size():
		var b := attached_list[i]
		var off := (float(i) - (attached_list.size() - 1) * 0.5) * 12.0
		b.position = Vector2(
			clampf(paddle_x + off, _paddle_half(), SCREEN.x - _paddle_half()),
			BOTTOM_Y - PADDLE_H * 0.5 - b.half_h)

	for b: Ball in balls.duplicate():
		if b.attached or not is_instance_valid(b):
			continue
		var col: KinematicCollision2D = b.move_and_collide(b.vel * delta)
		if col != null:
			var other: Object = col.get_collider()
			if other is Brick:
				var br := other as Brick
				if b.mode != 3:        # 穿透球（道具 10）不反弹，一路穿过去
					_bounce_off(b, br.cell)   # 用原版的最小重叠轴，不用物理法线（角上差别很大）
				_hit_brick(br)
			elif other == paddle:
				_bounce_paddle(b)
				_play("racket")
			else:                      # 左右上三面墙
				b.vel = b.vel.bounce(col.get_normal())
				_play("wall")
		if is_instance_valid(b) and b.position.y > SCREEN.y + b.half_h:
			_drop_ball(b)

	ball_attached = not attached_list.is_empty()


## 打中一块砖：先看它是不是「还能再裂一次」（原版 2 → 10 → 11 → 碎），
## 能裂就只换贴图放轻音，不能裂就碎掉加分。
func _hit_brick(b: Brick) -> void:
	var next: int = CRACK_NEXT.get(b.type, -1)
	if next >= 0:
		bricks[b.cell] = next
		b.set_type(next, _rect_of(next))
		_play("crack")
		return
	var gained: int = SCORE_OF_TYPE.get(b.type, 10)
	score += gained
	_play("brick")
	_break_brick(b)


## 按「最小穿透轴」反射（原版用的是 3×3 探测结果的相对位置判方向）。
func _bounce_off(b: Ball, cell: Vector2i) -> void:
	var center := _cell_rect(cell).get_center()
	var dx := b.position.x - center.x
	var dy := b.position.y - center.y
	# 归一化到半格尺寸再比，避免 19:10 的长宽比干扰
	if absf(dx) / (CELL.x * 0.5) > absf(dy) / (CELL.y * 0.5):
		b.vel.x = absf(b.vel.x) * signf(dx)
	else:
		b.vel.y = absf(b.vel.y) * signf(dy)


## 挡板：按偏移重算角度（和发射同一套公式）。
func _bounce_paddle(b: Ball) -> void:
	if b.vel.y <= 0.0:
		return
	var half := _paddle_half()
	var offset := b.position.x - paddle_x
	var vy := BALL_VY * ball_speed_mul
	b.vel = Vector2(offset * vy * 2.0 / half, -vy)
	b.vel.x = clampf(b.vel.x, -BALL_VX_MAX, BALL_VX_MAX)


# --- 砖块 ---

## 读 frames.json：把 brick.bin 的 68 个组各自第一帧的矩形提出来，按组号顺序排成数组。
## 组号就是 draw_group(..., t) 里的 t，也就是关卡文件里的砖块类型。
func _load_frame_table() -> void:
	var f := FileAccess.open(FRAME_JSON, FileAccess.READ)
	if f == null:
		push_error("game.gd: 帧表 %s 打不开，砖块将退回整块贴图" % FRAME_JSON)
		return
	var data: Variant = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		push_error("game.gd: frames.json 解析失败")
		return
	var sheet: Dictionary = data["brick"]
	var rects: Array = sheet["rects"]
	var groups: Array = sheet["groups"]
	for g in groups:
		var frames: Array = g
		var ridx: int = int(frames[0][0])
		var cell_rect := Rect2(0, 0, CELL.x, CELL.y)
		if ridx >= 0 and ridx < rects.size():
			var r: Array = rects[ridx]
			cell_rect = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
		brick_rects.append(cell_rect)
		# 同一份数据换个形状给动画用：组号 → 矩形 + 微调偏移
		_fx_frames.append({
			"rect": cell_rect,
			"off": Vector2(float(frames[0][2]), float(frames[0][3])),
		})
	var anims: Array = sheet["anims"]
	for a in anims:
		_fx_anims.append(a)
	_load_result_tables(data)


## 结算文字。两张图集都是「同一个词的多档大小」平铺：
##   chenggong.png 232×253：底部 2×2 共四个 WIN（每个 116×46），上面还有小号 WIN 和礼花
##   shibai.png    288×181：右侧一列三档 Lose（每档 144×41），最上面那档字号最大
## 原版状态 15（0x80A064D0）不是「拼图」，而是**每帧只画当前步的那一组**，锚点 (120,108)：
##   draw_group(dst, 120, 108, 0, 0, step.group)   // step 每帧推进一格
## 步表来自 .bin 末尾的 {组号, 帧数}，两张表全是 1 帧一步，所以整段只有 10/11 帧 ≈ 0.16 秒。
func _load_result_tables(data: Dictionary) -> void:
	win_groups = _groups_of(data, "sucessful")
	fail_groups = _groups_of(data, "failed")
	win_steps = _steps_of(data, "sucessful")
	fail_steps = _steps_of(data, "failed")
	win_hero = _hero_group(win_steps, win_groups)
	fail_hero = _hero_group(fail_steps, fail_groups)


## 定格用哪一组：两张图集里除了完整的词，还有「裂成碎片的词」和礼花，
## 取面积最大、位置最靠上的那一组当收尾帧（成功 → 116×46 的 WIN，失败 → 144×41 的 Lose）。
func _hero_group(steps: Array, groups: Array) -> int:
	var best := -1
	var best_area := -1.0
	var best_y := 1e9
	for s in steps:
		var gi: int = int(s["group"])
		if gi < 0 or gi >= groups.size():
			continue
		var area := 0.0
		var top := 1e9
		for f in groups[gi]:
			var r: Rect2 = f["rect"]
			area += r.size.x * r.size.y
			top = minf(top, r.position.y)
		if area > best_area or (is_equal_approx(area, best_area) and top < best_y):
			best = gi
			best_area = area
			best_y = top
	return best


## 组号 → [{rect, off}]，off 是原版 draw_group 的 dx/dy（≈ 负半宽负半高，即块中心对齐）。
func _groups_of(data: Dictionary, sheet_name: String) -> Array:
	var out: Array = []
	if not data.has(sheet_name):
		return out
	var sheet: Dictionary = data[sheet_name]
	var rects: Array = sheet["rects"]
	for frames in sheet["groups"]:
		var one: Array = []
		for f in frames:
			var idx: int = int(f[0])
			var r := Rect2()
			if idx >= 0 and idx < rects.size():
				var a: Array = rects[idx]
				r = Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))
			one.append({"rect": r, "off": Vector2(float(f[2]), float(f[3]))})
		out.append(one)
	return out


func _steps_of(data: Dictionary, sheet_name: String) -> Array:
	var out: Array = []
	if not data.has(sheet_name):
		return out
	var steps: Array = data[sheet_name].get("steps", [])
	if steps.is_empty():
		return out
	for s in steps[0]:                 # 两张表都只有 1 条动画
		out.append({"group": int(s[0]), "frames": int(s[1])})
	return out


func _tiles_of(data: Dictionary, sheet_name: String, groups: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not data.has(sheet_name):
		return out
	var sheet: Dictionary = data[sheet_name]
	var rects: Array = sheet["rects"]
	var gs: Array = sheet["groups"]
	for gi in groups:
		if int(gi) >= gs.size():
			continue
		var frames: Array = gs[int(gi)]
		if frames.is_empty():
			continue
		var idx: int = int(frames[0][0])
		if idx < 0 or idx >= rects.size():
			continue
		var r: Array = rects[idx]
		out.append(Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])))
	return out


func _rect_of(t: int) -> Rect2:
	if t >= 0 and t < brick_rects.size():
		return brick_rects[t]
	return Rect2(0, 0, CELL.x, CELL.y)


## 碎裂特效。原版 brick_hit → sub_80A093FC(screen, 变体, col*19+15, row*10+33)，
## 换成网格坐标就是 origin + (列*19+9, 行*10+1)。
## 但爆炸帧自己的 dy 约为「-半高-2.5」，照抄下来中心会比格子中心高 6.5px、整团飘到上一行；
## 这里补 FX_Y_ADJUST 让它落在被砸的格子上（等模拟器截图再决定要不要还原原版偏移）。
const FX_Y_ADJUST := 6.0


func _play_fx(c: Vector2i, t: int) -> void:
	if fx == null:
		return
	var pos := GRID_ORIGIN + Vector2(c.x * CELL.x + 9.0, c.y * CELL.y + 1.0 + FX_Y_ADJUST)
	fx.play(pos, int(FX_VARIANT.get(t, FX_FALLBACK)))


func _load_level(index: int) -> void:
	level_index = clampi(index, 0, lv.count() - 1)
	for c in brick_root.get_children():
		c.queue_free()
	bricks.clear()
	brick_nodes.clear()
	for b in lv.bricks(level_index):
		var c: Vector2i = b["cell"]
		if c.y >= GRID_ROWS:            # 关卡文件 26 行，只用到前 20 行
			continue
		var t: int = b["type"]
		var node := Brick.new()
		node.setup(c, t, GRID_ORIGIN, brick_tex, _rect_of(t))
		brick_root.add_child(node)
		bricks[c] = t
		brick_nodes[c] = node
	bricks_total = bricks.size()
	_reset_items()
	_reset_ball()


## 重开一颗球：清掉多余球，把 0 号球贴回挡板中心。
## 掉一条命只重置球，挡板档位和球速这些道具状态留着（原版也是同一关内累积）。
func _reset_ball() -> void:
	for b in balls:
		if is_instance_valid(b):
			b.queue_free()
	balls.clear()
	ball_attached = true
	paddle_x = SCREEN.x * 0.5
	paddle_vx = 0.0
	paddle.position.x = paddle_x
	ball = _new_ball(Vector2(paddle_x, BOTTOM_Y - PADDLE_H * 0.5 - BALL_R))
	ball.attached = true
	ball.vel = Vector2.ZERO


## 造一颗球。结构照场景里原来那个 Ball 节点：CharacterBody2D + CircleShape2D，层 1 / 掩码 6。
func _new_ball(pos: Vector2) -> Ball:
	var nb := Ball.new()
	nb.position = pos
	nb.motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	nb.collision_layer = 1
	nb.collision_mask = 6
	nb.z_index = 4                     # 盖在道具层（3）之上
	nb.tex = ball_tex
	var cs := CollisionShape2D.new()
	cs.name = "Shape"
	var circle := CircleShape2D.new()
	circle.radius = BALL_R
	cs.shape = circle
	nb.add_child(cs)
	add_child(nb)
	balls.append(nb)
	return nb


func _break_brick(b: Brick) -> void:
	_play_fx(b.cell, b.type)
	_maybe_drop_item(b.cell)
	bricks.erase(b.cell)
	brick_nodes.erase(b.cell)
	b.collision_layer = 0        # 立刻失去碰撞，不等 queue_free 生效
	b.queue_free()
	if bricks.is_empty():
		level_cleared.emit(level_index)
		_enter_result("win")


## 进入结算：球停住、不再走物理，只推进结算动画等按键。
## 原版在 scene_ingame_step 尾部（0x80A05C10）：+0x1689 = 过关标志、状态 = 15、
## +0x170/+0x174/+0x17C 清零、+0x178 = 步数、+0x180 = 当前步帧数；
## 然后 +0xCC += +0xEC/100（剩余换分）、+0x390++（通关计数）。
func _enter_result(kind: String) -> void:
	state = kind
	_result_t = 0.0
	_result_step = 0
	ball_attached = true
	for b in balls:
		if is_instance_valid(b):
			b.vel = Vector2.ZERO
			b.visible = false          # 结算页原版会把球/道具清掉
	auto_launch_t = 0.0
	boost_t = 0.0
	for i in ITEM_SLOTS:
		items[i] = null
	if item_layer != null:
		item_layer.queue_redraw()
	if kind == "win":
		cleared_count += 1
	_play("win" if kind == "win" else "lose")
	if overlay != null:
		overlay.visible = true
		overlay.queue_redraw()


func _result_steps() -> Array:
	return win_steps if state == "win" else fail_steps


func _advance_result_step() -> void:
	var steps := _result_steps()
	if steps.is_empty():
		return
	if _result_step < steps.size() - 1:
		_result_step += 1


func _result_done() -> bool:
	var steps := _result_steps()
	return steps.is_empty() or _result_step >= steps.size() - 1


func _result_continue() -> void:
	var kind := state
	state = "play"
	_result_t = 0.0
	_result_step = 0
	if overlay != null:
		overlay.visible = false
	if kind == "win":
		# 过关：记分数、解锁下一关（原版把这写进 +0x1E4 那张表）
		if Save != null:
			Save.finish_level(level_index, score)
		if level_index + 1 < lv.count():
			_load_level(level_index + 1)
		else:
			_go_select()            # 打通最后一关，回选关
	else:
		# 失败：命用光，改成回选关重打（原版是回第 1 关，这里刻意偏离，见 README）
		if Save != null:
			Save.fail_level(level_index, score)
		_go_select()


func _go_select() -> void:
	var err := get_tree().change_scene_to_file(SELECT_SCENE)
	if err != OK:
		push_error("game.gd: 打不开 %s (%d)" % [SELECT_SCENE, err])


func _cell_rect(c: Vector2i) -> Rect2:
	return Rect2(GRID_ORIGIN + Vector2(c.x * CELL.x, c.y * CELL.y), CELL)


## 一颗球掉出屏幕：删掉它；**球全掉光才扣命**（原版 +0x390 是剩余球数，掉光才算一次失误）。
func _drop_ball(b: Ball) -> void:
	balls.erase(b)
	_play("die")
	if b == ball:
		ball = null
	b.queue_free()
	if balls.is_empty():
		_lose_life()


func _lose_life() -> void:
	lives -= 1
	if lives <= 0:
		_play("lose")
		_enter_result("fail")
	else:
		_reset_ball()


# --- 道具（原版 20 槽 × 12 字节，0x80A094CC 生成 / 0x80A09514 删除 / 0x80A09534 绘制）---

## 清空道具槽和道具带来的状态。换关时调；丢一条命**不调**（同一关内累积，和原版一致）。
func _reset_items() -> void:
	for i in ITEM_SLOTS:
		items[i] = null
	paddle_level = 0
	paddle_vmax = PADDLE_V_MAX
	ball_speed_mul = 1.0
	auto_launch_t = 0.0
	boost_t = 0.0
	_apply_paddle_width()
	if item_layer != null:
		item_layer.queue_redraw()


func _free_item_slot() -> int:
	for i in ITEM_SLOTS:
		if items[i] == null:
			return i
	return -1


## 生成一颗道具。位置照原版 brick_hit 下半段（0x80A08620 那段）的算法：
##   x = col*19 + 15.5（0x980 = 2432，即半格 9.5，再加格子起点 6）
##   y = row*10 + 33.0（0x2100 = 8448）
## 这两个数都是**屏幕绝对坐标**，不含 GRID_ORIGIN —— 原版网格本来就画在 (6,32)，
## 抵掉之后道具中心正好压在砖块中线上，视觉上就是从砖块位置冒出来往下掉。
func _spawn_item(cell: Vector2i, type: int) -> void:
	var slot := _free_item_slot()
	if slot < 0:
		return
	items[slot] = {
		"type": clampi(type, 0, ITEM_TYPES - 1),
		"pos": Vector2(cell.x * CELL.x + CELL.x * 0.5 + 6.0, cell.y * CELL.y + 33.0),
	}
	if item_layer != null:
		item_layer.queue_redraw()


## 破砖时按概率掉道具。
## 原版并不是"随机掉"：0x80A08FC0 是个关卡脚本执行器，type==3 的条目才在指定格生成道具，
## 类型从同格特效对象的前 4 字节里 rand%4 取。手上还没有这份脚本表，先用概率近似，
## 想关掉就把 ITEM_DROP_CHANCE 调到 0。
func _maybe_drop_item(cell: Vector2i) -> void:
	if _want_item >= 0:            # --item=N 时只发指定的，别混进随机的
		return
	if randf() >= ITEM_DROP_CHANCE:
		return
	_spawn_item(cell, randi() % ITEM_TYPES)


## 道具每帧 +2.0px 下落（0x80A096F0：+0x950 += 0x200），落到 y>=313 或碰到挡板就消失。
func _update_items(delta: float) -> void:
	var half := _paddle_half()
	var pad := Rect2(paddle_x - half, BOTTOM_Y - 5.5, half * 2.0, 11.0)
	var dirty := false
	for i in ITEM_SLOTS:
		var it: Variant = items[i]
		if it == null:
			continue
		dirty = true
		var p: Vector2 = it["pos"]
		if not _freeze_items:
			p.y += ITEM_FALL * delta
			it["pos"] = p
		if p.y >= ITEM_MAX_Y:                     # 0x80A09CD8：y >> 8 >= 0x139 就删
			items[i] = null
			continue
		var r := Rect2(p - Vector2(ITEM_W, ITEM_H) * 0.5, Vector2(ITEM_W, ITEM_H))
		if r.intersects(pad):                     # 0x80A09D24：挡板 AABB 相交就算接住
			_apply_item(int(it["type"]))
			items[i] = null
			_play("item")
	if dirty and item_layer != null:
		item_layer.queue_redraw()


## 14 种道具。逐条对应原版 0x80A382F0 那张跳转表（每行注释是原版改的字段）。
func _apply_item(t: int) -> void:
	print("[item] 吃到 type=%d（生效前：命=%d 分=%d 挡板档=%d 球速×%.2f 球数=%d）"
		% [t, lives, score, paddle_level, ball_speed_mul, balls.size()])
	match t:
		0:                                  # 多球：+0xA98 复制球，一次两颗，上限 9
			_multi_ball()
		1:                                  # 挡板升档：ctx->+0x34 += 1，上限 2
			_set_paddle_level(paddle_level + 1)
		2:                                  # 自动发球：+0x14FC = 30 tick（每 7 帧减 1）
			auto_launch_t = 30.0 * 7.0 / FRAME_HZ
		3:                                  # 加一条命：+0x390 += 1
			lives += 1
		4:                                  # 挡板强化：+0x1500 = 15，每 500ms 减 1
			boost_t = ITEM_BOOST_TIME
		5:                                  # 减一条命并把球清空：+0x390 -= 1 / +0xA98 = 0
			_lose_life_for_item()
		6:                                  # 加分：+0xEC += 20000，结算时 /100 计入
			score += 200
		7:                                  # 球速 +：+0x1C += 0x154
			_scale_ball_speed(BALL_SPEED_STEP)
		8:                                  # 球速 −：+0x1C -= 0x154
			_scale_ball_speed(-BALL_SPEED_STEP)
		9:                                  # 变宽球：半宽 0xA00 / 半高 0x500 / 模式 1
			_set_ball_shape(10.0, 5.0, 1)
		10:                                 # 穿透球：半宽 0x700 / 半高 0x380 / 模式 3
			_set_ball_shape(7.0, 3.5, 3)
		11:                                 # 挡板降档：ctx->+0x34 -= 1，下限 0
			_set_paddle_level(paddle_level - 1)
		12:                                 # 挡板极速 +：ctx->+0x28 += 0xB86
			paddle_vmax = minf(PADDLE_VMAX_MAX, paddle_vmax + PADDLE_VMAX_STEP)
		13:                                 # 挡板极速 −：ctx->+0x28 -= 0xB86
			paddle_vmax = maxf(PADDLE_VMAX_MIN, paddle_vmax - PADDLE_VMAX_STEP)
	var bw := 0.0
	var bm := 0
	if not balls.is_empty():
		bw = balls[0].half_w
		bm = balls[0].mode
	print("[item] 生效后：命=%d 分=%d 挡板档=%d 半宽=%.0f 极速=%.0f 球速×%.2f 球数=%d 球半宽=%.1f 模式=%d"
		% [lives, score, paddle_level, _paddle_half(), paddle_vmax, ball_speed_mul,
			balls.size(), bw, bm])


func _set_paddle_level(v: int) -> void:
	paddle_level = clampi(v, 0, PADDLE_HALF_STEPS.size() - 1)
	_apply_paddle_width()


## 道具 7/8/9/10 都是「逐颗球改属性」，原版那两段都是 for(i < +0xA98) 循环。
func _set_ball_shape(w: float, h: float, mode: int) -> void:
	for b in balls:
		b.set_size(w, h)
		b.mode = mode


func _scale_ball_speed(d: float) -> void:
	var old := ball_speed_mul
	ball_speed_mul = clampf(ball_speed_mul + d, BALL_SPEED_MIN, BALL_SPEED_MAX)
	if old <= 0.0:
		return
	var k := ball_speed_mul / old
	for b in balls:
		b.vel *= k


## 道具 0：复制球。原版是 malloc(0x3C) + 拷贝，方向取自随机一颗球再加随机扰动。
func _multi_ball() -> void:
	if balls.is_empty():
		return
	for n in 2:
		if balls.size() >= 9:
			break
		var src: Ball = balls[randi() % balls.size()]
		var dir := src.vel.normalized()
		if dir == Vector2.ZERO:
			dir = Vector2(0, -1)
		var nb := _new_ball(src.position)
		nb.attached = false
		nb.vel = dir.rotated(randf_range(-0.6, 0.6)) * maxf(src.vel.length(), BALL_VY * ball_speed_mul)


## 道具 5：扣一条命并清空所有球（原版是 +0x390 -= 1 之后直接 +0xA98 = 0）。
func _lose_life_for_item() -> void:
	for b in balls:
		if is_instance_valid(b):
			b.queue_free()
	balls.clear()
	ball = null
	ball_attached = true
	_lose_life()


## 道具 2 / 4 的计时。原版按帧或 500ms 递减，这里统一换秒。
func _update_timers(delta: float) -> void:
	if auto_launch_t > 0.0:
		auto_launch_t -= delta
		if auto_launch_t <= 0.0:
			auto_launch_t = 0.0
			_launch()                  # 到期自动发球（原版 0x80A09658 调 launch_ball）
	if boost_t > 0.0:
		boost_t = maxf(0.0, boost_t - delta)


## 道具图层绘制（item.png 370×22 平铺 14 格 × 26px）。
func _draw_items() -> void:
	if item_layer == null:
		return
	for i in ITEM_SLOTS:
		var it: Variant = items[i]
		if it == null:
			continue
		var p: Vector2 = it["pos"]
		var dst := Rect2(p - Vector2(ITEM_W, ITEM_H) * 0.5, Vector2(ITEM_W, ITEM_H))
		if item_tex != null:
			var t: int = int(it["type"])
			item_layer.draw_texture_rect_region(item_tex, dst, Rect2(t * ITEM_W, 0, ITEM_W, ITEM_H))
		else:
			item_layer.draw_rect(dst, Color("ffcc00"))


## 调试（`--items`）：14 种图标 7×2 铺在场地中间，核对 item.png 的切分是否正确。
func _items_demo() -> void:
	_freeze_items = true
	for i in ITEM_TYPES:
		var slot := _free_item_slot()
		if slot < 0:
			break
		items[slot] = {
			"type": i,
			"pos": Vector2(24.0 + (i % 7) * 30.0, 120.0 + int(i / 7) * 26.0),
		}
	if item_layer != null:
		item_layer.queue_redraw()


## 调试（`--item=N`）：在挡板上方摆 4 颗指定道具，开局就能吃到。
func _item_demo(t: int) -> void:
	for i in 4:
		var slot := _free_item_slot()
		if slot < 0:
			break
		items[slot] = {"type": t, "pos": Vector2(paddle_x, 180.0 + i * 26.0)}
	if item_layer != null:
		item_layer.queue_redraw()


# --- 画（背景 / 挡板 / HUD；砖块自己带 Sprite2D、球自己 _draw，都不走这里） ---

func _draw() -> void:
	# 原版 Scene_Update 第一步：gfx_fill_rect(0x33,0x33,0x33) 清屏
	draw_rect(Rect2(Vector2.ZERO, SCREEN), Color("333333"))

	# 背景 (6,23) → 边框 (0,0)。边框顶端那条就是 HUD，中间那个透明的洞才是场地。
	# 原版顺序：gfx_blit(beijing_[关卡/10], 6, 23) → gfx_blit(casing, 0, 0) → 砖块 → 球/挡板
	if not bg_texes.is_empty():
		var bg := bg_texes[clampi(level_index / BG_LEVEL_STEP, 0, bg_texes.size() - 1)]
		if bg != null:
			draw_texture_rect(bg, FIELD, false)
	if casing_tex != null:
		draw_texture_rect(casing_tex, Rect2(Vector2.ZERO, SCREEN), false)

	# 挡板：原版图集里只有 52×11 一根条（两端银灰卡箍 + 中间纯紫），
	# 而逻辑宽度来自三档半宽（44/52/60），所以卡箍保持原宽、中段横向拉伸补足。
	var half := _paddle_half()
	var top := BOTTOM_Y - 5.5
	var left := paddle_x - half
	if paddle_tex != null:
		var mid_w := half * 2.0 - PADDLE_CAP_W * 2.0
		draw_texture_rect_region(paddle_tex, Rect2(left, top, PADDLE_CAP_W, 11.0), PADDLE_SRC_L)
		draw_texture_rect_region(paddle_tex, Rect2(left + PADDLE_CAP_W, top, mid_w, 11.0), PADDLE_SRC_M)
		draw_texture_rect_region(paddle_tex,
			Rect2(left + PADDLE_CAP_W + mid_w, top, PADDLE_CAP_W, 11.0), PADDLE_SRC_R)
	else:
		var pad := Rect2(paddle_x - half, BOTTOM_Y - PADDLE_H * 0.5, half * 2.0, PADDLE_H)
		draw_rect(pad, Color("c7d2fe"))
		draw_rect(pad, Color("4c1d95"), false, 1.0)
	# 道具 4：原版置 ctx->+0x00 bit3 让挡板换个样子，这里用一层淡光表示还在生效
	if boost_t > 0.0:
		var a := 0.18 + 0.16 * absf(sin(boost_t * 12.0))
		draw_rect(Rect2(left, top, half * 2.0, 11.0), Color(0.5, 1.0, 0.7, a))

	# HUD 数字直接写进边框自带的格子里：球图标右边是命数、中间长条是剩余砖、右上 "LU" 后面是关号
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(39, 16), str(lives),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("ffe066"))
	draw_string(font, Vector2(72, 15), "SCORE %d" % score,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("d8c8ff"))
	draw_string(font, Vector2(214, 16), str(level_index + 1),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("ff8cf0"))
	if ball_attached and state == "play":
		draw_string(font, Vector2(SCREEN.x * 0.5 - 18, BOTTOM_Y + 18), "SPACE",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("fbbf24"))


## 结算画面（画在 overlay 上，所以每条绘制都走 overlay.）。
## 原版状态 15 每帧干这些事：blit 背景 → 清残余碎屑/道具 → 画**当前步那一组** →
## 画三行数字（y=40 大号通关数、y=70 分数、y=208 关号）→ 动画放完且有按键就切下一幕。
## 这里照抄：不压暗、不缩放，单词是「一帧一组」闪过去的。
const RESULT_ANCHOR := Vector2(120, 108)   # 原版 draw_group(dst, 0x78, 0x6C, ...)


func _draw_result() -> void:
	if overlay == null or state == "play":
		return
	var win := state == "win"
	var tex: Texture2D = win_tex if win else fail_tex
	var groups := win_groups if win else fail_groups
	var steps := _result_steps()
	if tex == null or steps.is_empty() or groups.is_empty():
		return

	# 原版最后一步的组号会撞上 len-1 而被跳过（画空），这里改成定格在完整的那个词上，
	# 否则结算页只剩数字，看着像坏了。
	var gi := 0
	if _result_done():
		gi = win_hero if win else fail_hero
	else:
		gi = int(steps[clampi(_result_step, 0, steps.size() - 1)]["group"])
	if gi < 0 or gi >= groups.size():
		gi = 0
	if gi >= 0 and gi < groups.size():
		for f in groups[gi]:
			var r: Rect2 = f["rect"]
			if r.size == Vector2.ZERO:
				continue
			overlay.draw_texture_rect_region(tex, Rect2(RESULT_ANCHOR + (f["off"] as Vector2), r.size), r)

	var font := ThemeDB.fallback_font
	# 三行数字：x 是原版的行号参数（0/1/2），这里居中排
	var big := str(cleared_count)
	var bw := font.get_string_size(big, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	overlay.draw_string(font, Vector2((SCREEN.x - bw) * 0.5, 52.0), big,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("ffe066"))

	var sc := "SCORE %d" % score
	var sw := font.get_string_size(sc, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	overlay.draw_string(font, Vector2((SCREEN.x - sw) * 0.5, 76.0), sc,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("d8c8ff"))

	var lv_txt := "STAGE %d" % (level_index + 1)
	var lw := font.get_string_size(lv_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	overlay.draw_string(font, Vector2((SCREEN.x - lw) * 0.5, 214.0), lv_txt,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("ff8cf0"))

	if _result_done():
		var a := 0.4 + 0.6 * absf(sin(_result_t * 5.0))
		var tip := "SPACE"
		var tw := font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		overlay.draw_string(font, Vector2((SCREEN.x - tw) * 0.5, 246.0), tip,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, a))