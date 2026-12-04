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
const DROP_JSON := "res://assets/data/drops.json"    # b.bin 尾部掉落表（tools/drop_dump.py 导出）
const SELECT_SCENE := "res://scene/select.tscn"
const ENDING_SCENE := "res://scene/ending.tscn"   # 全通关结局页（原版没有，属补充）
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
const PADDLE_W := 44.0                 # ctx->+0x18 = 关卡参数 {44,52,60}，**整块挡板的全宽**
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
# 掉落不再是概率：b.bin 尾段有一张按关索引的表，每关列出若干「格 + 4 个候选道具类型」，
# 钻石砖（3 号）碎时若本格在表里，就从 4 个候选里 rand%4 挑一个生成（见 _drop_types_at）。
# 挡板三档**全宽**：ctx->+0x34 是档位索引，ctx_update 用 +0xAD8 + i*4 取值、
# paddle_accel 用同一张表算速度上限。道具 1 升档、道具 11 降档。
# 关键：这个值是全宽不是半宽 —— 取边界的 sub_80A0D160/0D17C 是 `中心 ± (+0x18)/2`。
# 中档 52 正好等于 racket.bin 里「左 16 + 中 20 + 右 16」三段的原始总宽。
const PADDLE_W_STEPS := [44.0, 52.0, 60.0]
const PADDLE_LEVEL_DEFAULT := 1        # 原版构造函数里 ctx->+0x34 初值就是 1（中档 52）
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
var paddle_level := PADDLE_LEVEL_DEFAULT  # ctx->+0x34 挡板档位（0/1/2），原版初值 1
var paddle_vmax := PADDLE_V_MAX          # ctx->+0x28，道具 12/13 改它
var ball_speed_mul := 1.0                # 道具 7/8 改球速
var auto_launch_t := 0.0                 # 道具 2：自动发球倒计时（秒）
var boost_t := 0.0                       # 道具 4：挡板强化倒计时（秒）

var lv: LevelData
var drops: Dictionary = {}               # 掉落表全量：{ level_index: { Vector2i(col,row): Array[4] } }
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
var _layer2 := {}               # Vector2i -> 下层类型（原版 +0xCA0 那张表），金砖碎后逐列浮上来
var _reveal_step := 0           # 原版 +0xAF8：浮现进度，0=没在浮现，1..7=当前往哪两列搬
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
var pause_layer: Node2D             # 暂停图层，比 overlay 还高一层
var pause_cursor := 0
var cdwz_tex: Texture2D
var arrow_tex: Texture2D
var fx: BrickFx
var bricks_total := 0

# 结算态：play 正常对局；win 过关；fail 三条命耗尽
var state := "play"
var _result_t := 0.0
var _result_step := 0               # 原版 +0x174：当前第几步（每帧推进一格）
var _result_tick := 0               # 步间节流计数（见 RESULT_STEP_TICKS）
var _result_anim := false           # --resultanim：截结算动画中间帧用，不跳到定格
var _result_sel := 0                # 原版 +0x1508（过关）/ +0x184（失败）：结算页选中项 0/1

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
var _drop_test := false         # --droptest：核对掉落表落点
var _blast_queue: Array[Vector2i] = []   # 0 号机关砖的引爆队列（原版 +0x10F0，12 字节/条）
var _blast_test_flag := false   # --blasttest
var _reveal_test_flag := false  # --revealtest
var _sfx_test_flag := false     # --sfxtest
var _result_test_flag := false  # --resulttest
var _no_save := false           # 调试测试时禁用写档，免得把进度/最高分写脏

# --- 音效 ---
# 原版把 10 个 .war 挂在 `+0x08 + id*16`，id 0..9 依次是
# title(0) win(1) die(2) lose(3) hit_strong(4) hit_normal(5) hit_wall(6)
# hit_racket(7) item(8) fire(9)，全部走 `sub_80A0D838(mgr, 音效对象, 声道, 7, loop)`，
# 音量固定 7、音效 loop=0。声道池是 1..7，先找空闲的（`sub_80A0D9C8` 返回 0 表示可用）。
#
# 事件 → id 的对应全从反汇编读出（括号里是设 `$a1` 的地址）：
#   发射       9 fire        0x80A0CB5C
#   撞墙       6 hit_wall    0x80A2F780
#   撞板       7 hit_racket  0x80A2F960
#   1 号砖碎   5 hit_normal  0x80A08BB8
#   2 号砖碎   4 hit_strong  0x80A08BB0（延迟槽 0x80A08954 后进 0x80A08BB0）
#   砖没碎     6 hit_wall    0x80A08A70（绿砖只裂 / 钢板挨一下）
#   撞铁半边   6 hit_wall    0x80A08A70
#   钢板碎     6 hit_wall    0x80A08B90 → 0x80A08A70
#   吃道具     8 item        0x80A09764
#   球掉落     2 die         0x80A06204（0xa98 = 0 时）
#   过关       1 win         0x80A05BFC
#   没命       3 lose        0x80A061A4 / 0x80A09AC8
const SFX := {
	"fire": "res://assets/sound/fire.wav",
	"wall": "res://assets/sound/hit_wall.wav",
	"racket": "res://assets/sound/hit_racket.wav",
	"brick": "res://assets/sound/hit_normal.wav",
	"strong": "res://assets/sound/hit_strong.wav",
	"item": "res://assets/sound/item.wav",
	"die": "res://assets/sound/die.wav",
	"win": "res://assets/sound/win.wav",
	"lose": "res://assets/sound/lose.wav",
}
const SFX_VOICES := 7              # 原版声道池就是 1..7 共七个
const SFX_VOLUME_DB := -6.0

var _sfx := {}                  # 音色 -> Array[AudioStreamPlayer]
var _sfx_next := {}             # 音色 -> 下一个要用的播放器下标

# --- 得分与耐久（原版 brick_hit 0x80A084B4 的 12 项跳转表） ---
# 2 → 10 → 11 → 碎：前两下只是「裂」，第三下才碎且 +30；1 号绿砖一下碎 +10。
const CRACK_NEXT := {2: 10, 10: 11}
# 分值：brick_hit 各分支里的 score += 立即数（0x80A086BC / 0x80A08B48 / 0x80A08D48）。
# 3 号钻石、5 号金砖、0 号机关砖都不加分，所以查不到就返回 0。
const SCORE_OF_TYPE := {1: 10, 2: 30, 11: 30, 4: 50, 6: 70, 7: 70, 8: 70, 9: 70}
const BRICK4_HP := 24          # 0x80A08AD4：slti $v0, $v0, 0x18，累加到 24 才碎
const BRICK4_DROP := 4         # 0x80A08A3C：快球一次加 2 点，`s4` 还额外 +4
const FAST_BALL := BALL_VY     # 0x80A08A34：球速 >= 0xA00（10.0 × 8）算快球

# 碎裂动画变体：brick_hit 里 8 个 sub_80A093FC 调用点传的 a1 值（指令级核对过）。
# 0=蓝色碎屑 1=绿色碎屑 2=橙色火球 3=六帧大火球+圆环 4=四帧火球 5=挡板阵亡（不在砖块里用）
const FX_VARIANT := {0: 0, 1: 0, 2: 4, 3: 2, 4: 4, 5: 0, 6: 3, 7: 3, 8: 3, 9: 3, 10: 4, 11: 1}
const FX_FALLBACK := 0
# 0 号机关砖是「炸弹砖」：球撞上去只登记（sub_80A08ECC），不当场碎也不加分；
# 触发队列 sub_80A08FC0 每帧处理一条 —— 先按半径 1 把 3×3 内「非空、非钢板」的砖
# 全登记进来（链式），再清掉这一格、+20 分（+0xCC += 0x14）、播变体 3 的大火球。
const BLAST_SCORE := 20
const BLAST_VARIANT := 3
const BLAST_RADIUS := 1
const RESULT_HOLD := 0.75       # 结算动画放完后多久才接受按键（原版是任意键，这里给点缓冲）
# 原版步表每步 1 帧（64Hz 下 10 步只有 0.16 秒），礼花出现在组 3/4/5 里，肉眼基本抓不到。
# 这里每步停 3 个物理帧，总长约 0.47 秒，能看清「WIN 由小长大 + 礼花炸开」再进菜单。
const RESULT_STEP_TICKS := 3
# 结算页两个选项（原版 sub_80A0718C 过关 / sub_80A07440 失败，都是二选一）：
#   过关 0 → sub_80A0773C：+0x380 += 1 载入下一关（最后一关则存档回菜单）
#   过关 1 → 刷新 +0x1E4[关] 最高分 → 状态 14（回菜单）
#   失败 0 → sub_80A07718：+0x390 = 5 命回满 → sub_80A04A8C 重载本关
#   失败 1 → 同上，存档回菜单
# 选中项 y = 119 + 27*sel（反汇编里是 *27 + 0x77），光标固定在 x=45。
const RESULT_ROW_Y := 119.0
const RESULT_ROW_STEP := 27.0
const RESULT_CURSOR_X := 45.0
# 两行选项文字来自 cdwz.png（126×120，8 行 × 15px，每行相对 126 宽居中）：
#   行 0 START / 1 LEVEL / 2 NEXT STAGE / 3 HELP / 4 CONTINUE GAME / 5 RESTART / 6 QUIT / 7 SOUND ON OFF
# 和反汇编里 sub_80A0BE5C 传的源行 y 完全对得上：
#   过关 → y=30（NEXT STAGE）+ y=90（QUIT）；失败 → y=75（RESTART）+ y=90（QUIT）
const CDWZ_ROW_H := 15.0
const MENU_ROW_NEXT := 2
const MENU_ROW_RESTART := 5
const MENU_ROW_QUIT := 6
const RESULT_TEXT_W := 126.0

# --- 暂停页（原版菜单，`bzwz.png` 里写的 "Open Menu — Play Key"）---
# 三项直接复用 cdwz 第 4/5/6 行：CONTINUE GAME / RESTART / QUIT，
# 那三行在主菜单里没用上，正是留给这里的。
const CDWZ_TEX := "res://assets/sprite/cdwz.png"
const ARROW_TEX := "res://assets/sprite/jiantou.png"
const PAUSE_ITEMS := [
	{"row": 4, "hint": "继续游戏"},
	{"row": 5, "hint": "重打本关，当前分数保留"},
	{"row": 6, "hint": "放弃本关，回选关"},
]
const PAUSE_X := 57.0           # (240 - 126) / 2
const PAUSE_W := 126.0
const PAUSE_Y0 := 128.0
const PAUSE_DY := 30.0

var score := 0
var cleared_count := 0          # 原版 +0x390：累计通关数，结算页最大的那个数字


func _ready() -> void:
	overlay = Node2D.new()
	overlay.z_index = 20                # 砖块 0、特效 5，结算要盖在最上面
	add_child(overlay)
	overlay.draw.connect(_draw_result)
	cdwz_tex = load(CDWZ_TEX) as Texture2D
	arrow_tex = load(ARROW_TEX) as Texture2D
	pause_layer = Node2D.new()
	pause_layer.z_index = 30            # 比结算页还高：结算页里开不出暂停，但保险
	pause_layer.visible = false
	add_child(pause_layer)
	pause_layer.draw.connect(_draw_pause)
	lv = LevelData.load_file(LEVEL_JSON)
	if lv == null:
		push_error("game.gd: 关卡表载入失败")
		return
	_load_drops()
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
	var hit_test := false
	var want_pause := false
	var pause_test := false
	var want_skin := -1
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
		elif arg.begins_with("--resultanim="):  # 调试：进结算但保留动画，用来截中间帧
			_want_result = arg.split("=")[1]
			_result_anim = true
		elif arg == "--clear":      # 调试：砸空本关，走真实的过关路径
			_want_clear = true
		elif arg.begins_with("--item="):    # 调试：指定道具编号，开局摆几颗
			_want_item = int(arg.split("=")[1])
		elif arg == "--items":      # 调试：14 种道具一屏铺开
			_show_items = true
		elif arg == "--hittest":    # 调试：逐类型 × 逐方位打一遍，核对耐久和半砖半铁
			hit_test = true
		elif arg == "--pause":      # 调试：开局直接进暂停页（截图用）
			want_pause = true
		elif arg == "--pausetest":  # 调试：验证暂停停住 + CONTINUE / RESTART
			pause_test = true
		elif arg == "--droptest":   # 调试：核对掉落表落点
			_drop_test = true
		elif arg == "--blasttest":  # 调试：把所有 0 号砖引爆一遍，核对连锁范围
			_blast_test_flag = true
		elif arg == "--revealtest": # 调试：碎掉 5 号金砖，看下层逐列浮现对不对
			_reveal_test_flag = true
		elif arg == "--sfxtest":    # 调试：核对音效资源与「事件 → 音效」映射
			_sfx_test_flag = true
		elif arg == "--resulttest": # 调试：验证结算页二选一的四条出口
			_result_test_flag = true
		elif arg.begins_with("--padlevel="):  # 调试：直接指定挡板档位 0/1/2（截图对比宽度用）
			_set_paddle_level(int(arg.split("=")[1]))
		elif arg.begins_with("--skin="):      # 调试：直接给所有球套皮肤 0 紫 / 1 绿（变宽球），截图对比用
			want_skin = int(arg.split("=")[1])
	# 任何调试分支都会走真实的过关/失败流程，顺手把写档关掉，
	# 否则每跑一次 --auto --clear 就把存档进度往前推一关。
	for a2 in OS.get_cmdline_user_args():
		if a2.begins_with("--auto") or a2.begins_with("--clear") \
				or a2.begins_with("--result") or a2.begins_with("--break="):
			_no_save = true
	if hit_test:
		_hit_test()
	if _drop_test:
		_drop_test_run()
	if _blast_test_flag:
		_blast_test()
	if _reveal_test_flag:
		_reveal_test()
	if _sfx_test_flag:
		_sfx_test()
	if _result_test_flag:
		_result_test()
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
	if want_skin == 1:                       # 变宽球：原版写 +0x38=1，画 ball.png 第 1 格（绿）
		_set_ball_shape(10.0, 5.0, 1)
	elif want_skin == 0:                     # 普通球：+0x38=0，第 0 格（紫）
		_set_ball_shape(5.0, 5.0, 0)
	if want_pause:
		_open_pause()
	if _want_result != "":
		_enter_result(_want_result)
		# 截图默认跳到「动画放完、单词停在最后一帧」的样子；--resultanim 则保留动画，
		# 用 --shotframe 停在中间某一步（看 WIN 长大、礼花炸开用）。
		if _shot_path != "" and not _result_anim:
			_result_t = 1.0
			_result_step = maxi(0, _result_steps().size() - 2)
		if overlay != null:
			overlay.queue_redraw()

	print("[game] level=%d bricks=%d  paddle_w=%.0f(档%d)  ball_vy=%.0f"
		% [level_index, bricks_total, _paddle_w(), paddle_level, BALL_VY])
	if pause_test:
		_pause_test()
	if auto:
		_autotest()


## 调试用（--hittest）：造一颗假球，把 1/3/4/5/6/7/8/9 号砖逐方位各打一次，
## 打印「碎 / 没碎」，用来核对 4 号钢板的 24 点耐久和 6–9 号的半砖半铁。
## 球放在格中心左上/右上/左下/右下 20px 处，逼 _hit_side 算出 0..3 四个象限。
func _hit_test() -> void:
	var names := {1: "黄砖", 3: "钻石", 4: "钢板", 5: "金砖",
		6: "上砖下铁", 7: "上铁下砖", 8: "左砖右铁", 9: "左铁右砖"}
	var ball := Ball.new()
	ball.half_w = 5.0
	ball.half_h = 5.0
	ball.vel = Vector2(FAST_BALL, 0.0)          # 快球
	for t in [1, 3, 4, 5, 6, 7, 8, 9]:
		var marks: Array[String] = []
		for side in 4:
			var b := Brick.new()
			b.cell = Vector2i(1, 1)
			b.type = t
			b.collision_layer = Brick.LAYER_BRICK
			var c := _cell_rect(b.cell).get_center()
			var ox := -20.0 if (side & 1) == 0 else 20.0    # 球在左 / 右
			var oy := -20.0 if side < 2 else 20.0           # 球在上 / 下
			ball.position = c + Vector2(ox, oy)
			_hit_brick(b, ball)
			marks.append("碎" if b.collision_layer == 0 else "没")
			b.free()
		print("[hit] type %d %s 左上=%s 右上=%s 左下=%s 右下=%s"
			% [t, names[t], marks[0], marks[1], marks[2], marks[3]])

	# 4 号钢板：慢球一下一下磨，看是不是第 24 下才碎
	var slow := Ball.new()
	slow.half_w = 5.0
	slow.half_h = 5.0
	slow.vel = Vector2(FAST_BALL * 0.5, 0.0)
	var plate := Brick.new()
	plate.cell = Vector2i(1, 1)
	plate.type = 4
	plate.collision_layer = Brick.LAYER_BRICK
	slow.position = _cell_rect(plate.cell).get_center()
	var broke_at := -1
	for i in 40:
		_hit_brick(plate, slow)
		if plate.collision_layer == 0:
			broke_at = i + 1
			break
	print("[hit] type 4 慢球第 %d 下碎（阈值 %d）" % [broke_at, BRICK4_HP])
	get_tree().quit()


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
	# 最后再用一颗快球把「11 号裂纹砖」打碎：这条路径播 hit_strong（原版 4 号音），
	# 慢球永远走不到，得单独验一次。
	for c in brick_nodes.keys():
		var b2: Brick = brick_nodes[c]
		if b2.type != 11:
			continue
		var fast := Ball.new()
		fast.half_w = 5.0
		fast.half_h = 5.0
		fast.vel = Vector2(FAST_BALL, 0.0)
		fast.position = _cell_rect(b2.cell).get_center() + Vector2(1.0, 1.0)
		_hit_brick(b2, fast)
		print("[crack] 快球打碎 11 号裂纹砖（应播 strong / hit_strong）")
		break


## 调试用（`--clear`）：把本关所有砖块砸掉，走真实的过关路径。
## 直接调 _break_brick，绕开耐久/方位判定，否则钢板砖和半砖半铁根本清不完。
func _clear_demo() -> void:
	_layer2.clear()                      # 下层也算剩余砖块，不清掉永远过不了关
	for c in brick_nodes.keys().duplicate():
		if brick_nodes.has(c):
			_break_brick(brick_nodes[c] as Brick)


## 调试用（`--droptest`）：把掉落表逐关摊开，核对落点是不是都在 3 号钻石砖 /
## 0 号机关砖上。原表里有少量越界和空格残留（载入时已丢弃），所以「其它」不为 0。
func _drop_test_run() -> void:
	var per: Array = []
	var total := 0
	var hit := 0
	var other := 0
	var miss := 0
	for i in lv.count():
		var m: Dictionary = drops.get(i, {})
		per.append(m.size())
		var types := {}
		for b in lv.bricks(i):
			types[b["cell"]] = b["type"]
		for cell in m:
			total += 1
			var t: int = types.get(cell, -1)
			if t == 3 or t == 0:
				hit += 1
			elif t < 0:
				miss += 1
			else:
				other += 1
	print("[droptest] 每关点数 %s" % [per])
	print("[droptest] 合计 %d 点：0/3 号砖 %d、别的砖型 %d、空格 %d" % [total, hit, other, miss])
	print("[droptest] 第 0 关表 %s" % [drops.get(0, {})])
	print("[droptest] 第 0 关实测掉落 %d" % _count_test_drops(0))
	# 真砸一遍：本关所有挂表的钻石砖，看道具槽涨没涨
	var before := 0
	for i in ITEM_SLOTS:
		if items[i] != null:
			before += 1
	var smashed := 0
	for c in brick_nodes.keys().duplicate():
		var t: int = bricks.get(c, -1)
		if t == 3 and drops.get(level_index, {}).has(c):
			_hit_brick(brick_nodes[c] as Brick)
			smashed += 1
	var after := 0
	for i in ITEM_SLOTS:
		if items[i] != null:
			after += 1
	print("[droptest] 砸掉本关 %d 个挂钩钻石砖：道具槽 %d -> %d" % [smashed, before, after])


## 数一数第 i 关里「钻石/机关砖且表里有条目」的格数，等于该关理论上会掉几次。
func _count_test_drops(i: int) -> int:
	var m: Dictionary = drops.get(i, {})
	var n := 0
	for b in lv.bricks(i):
		var c: Vector2i = b["cell"]
		var t: int = b["type"]
		if (t == 3 or t == 0) and m.has(c):
			n += 1
	return n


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
			p.volume_db = SFX_VOLUME_DB
			add_child(p)
			voices.append(p)
		_sfx[key] = voices
		_sfx_next[key] = 0


func _play(key: String) -> void:
	# 原版 +0xC5 音效开关：关掉之后所有声道都不出声
	if Save != null and not Save.sound_on:
		print_verbose("[sfx] %s（静音）" % key)
		return
	var voices: Array = _sfx.get(key, [])
	if voices.is_empty():
		return
	var i: int = _sfx_next.get(key, 0)
	_sfx_next[key] = (i + 1) % voices.size()
	var p: AudioStreamPlayer = voices[i]
	# 音量滑条（补充功能）：在原版固定的 -6 dB 上叠加存档里的增益
	p.volume_db = SFX_VOLUME_DB + (Save.vol_db() if Save != null else 0.0)
	p.play()
	print_verbose("[sfx] %s → 声道 %d/%d" % [key, i + 1, voices.size()])


## 自动打一局，用来在没有窗口的情况下验证物理不会炸（不参与正式运行）。
## 现在是真跑物理帧（引擎节点必须在物理帧里才会更新碰撞状态）。
func _autotest() -> void:
	_launch()
	var frames := 0
	while frames < 3000 and _remaining() > 0:
		await get_tree().physics_frame
		frames += 1
		if frames % 600 == 0:
			print("[game] autotest tick=%d 球数=%d 剩余=%d attached=%s 命=%d"
				% [frames, balls.size(), _remaining(), ball_attached, lives])
		if ball_attached:          # 掉底重来后自动再发射
			_launch()
	var bp := Vector2.ZERO
	var bv := Vector2.ZERO
	if ball != null and is_instance_valid(ball):
		bp = ball.position
		bv = ball.vel
	print("[game] autotest: %.1fs 剩余砖块=%d 球=(%.1f,%.1f) 速度=(%.1f,%.1f) 命=%d 分=%d 球数=%d"
		% [frames / FRAME_HZ, _remaining(), bp.x, bp.y, bv.x, bv.y, lives, score, balls.size()])
	# 结算联调：停在结算态时等 1 秒再推进，确认「过关进下一关 / 失败回第 1 关」这条路是通的
	if state != "play":
		var before := state
		for i in int(FRAME_HZ):
			await get_tree().physics_frame
		# 最后一关过关会切到结局页，本节点随即释放，之后连 get_tree() 都是 null
		if before == "win" and level_index + 1 >= lv.count():
			print("[game] autotest: 第 %d 关（最后一关）通过，切结局页" % (level_index + 1))
			_result_continue()
			return
		_result_continue()
		print("[game] autotest: 结算 %s → state=%s 关=%d 命=%d 分=%d 砖块=%d"
			% [before, state, level_index + 1, lives, score, _remaining()])
	get_tree().quit()


## 调试用（--pausetest）：验证暂停真的停住、CONTINUE / RESTART 两条路都对。
## 球是 CharacterBody2D 但没有自己的 _physics_process，全靠 _update_balls 推，
## 所以 state == "pause" 时球应该原地不动 —— 这里就是量这个位移。
func _pause_test() -> void:
	_launch()
	for i in 200:
		await get_tree().physics_frame
		if ball != null and not ball_attached:
			break
	var p0: Vector2 = ball.position if ball != null else Vector2.ZERO
	_open_pause()
	for i in 90:
		await get_tree().physics_frame
	var p1: Vector2 = ball.position if ball != null else Vector2.ZERO
	print("[pause] 暂停 90 帧球位移 %.3f（应为 0.000）state=%s" % [p0.distance_to(p1), state])

	pause_cursor = 0                    # CONTINUE GAME
	_pause_confirm()
	print("[pause] CONTINUE → state=%s" % state)
	for i in 90:
		await get_tree().physics_frame
	var p2: Vector2 = ball.position if ball != null else Vector2.ZERO
	print("[pause] 继续后 90 帧球位移 %.3f（应 > 0）" % p1.distance_to(p2))

	var keys: Array = brick_nodes.keys()
	var guard := 0
	for k in keys:                      # 先砸掉两块，RESTART 之后应该回满
		if guard >= 2:
			break
		if bricks.get(k, 0) != 4:
			_hit_brick(brick_nodes[k] as Brick)
			guard += 1
	var before := _remaining()
	var score_before := score
	pause_cursor = 1                    # RESTART
	_pause_confirm()
	print("[pause] RESTART 剩余 %d → %d（应回满 %d）分数 %d → %d（应保留）paddle_level=%d"
		% [before, _remaining(), bricks_total, score_before, score, paddle_level])
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if state == "pause":
		get_viewport().set_input_as_handled()
		if event.is_action_pressed("pause"):
			_close_pause()
		elif event.is_action_pressed("ui_up"):
			pause_cursor = wrapi(pause_cursor - 1, 0, PAUSE_ITEMS.size())
			pause_layer.queue_redraw()
		elif event.is_action_pressed("ui_down"):
			pause_cursor = wrapi(pause_cursor + 1, 0, PAUSE_ITEMS.size())
			pause_layer.queue_redraw()
		elif event.is_action_pressed("launch") or event.is_action_pressed("ui_accept"):
			_pause_confirm()
		return
	if state != "play":                 # 结算页里 Esc 也当「继续」，别把玩家推回主菜单
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_open_pause()


## 暂停：只改状态、不碰物理 —— `_physics_process` 在 `state == "pause"` 时直接返回，
## 球和道具全部停在原地（原版是 Play Key 开菜单，`bzwz.png` 里写着 "Open Menu — Play Key"）。
func _open_pause() -> void:
	state = "pause"
	pause_cursor = 0
	pause_layer.visible = true
	pause_layer.queue_redraw()


func _close_pause() -> void:
	state = "play"
	pause_layer.visible = false
	queue_redraw()


func _pause_confirm() -> void:
	match pause_cursor:
		0:                              # CONTINUE GAME
			_close_pause()
		1:                              # RESTART：本关从头来，分数不扣
			_close_pause()
			_restart_level(false)
		2:                              # QUIT：回选关
			pause_layer.visible = false
			_go_select()


## 重打本关：挡板档位、球速倍率、强化计时这些道具状态全部归零，
## 只保留累计分数（原版 RESTART 走的是重新装载关卡那条路）。
func _restart_level(clear_score := true) -> void:
	paddle_level = PADDLE_LEVEL_DEFAULT
	paddle_vmax = PADDLE_V_MAX
	ball_speed_mul = 1.0
	boost_t = 0.0
	auto_launch_t = 0.0
	lives = 5
	if clear_score:
		# 原版失败重试 +0xCC 清零（sub_80A07718 → sub_80A04A8C 重载本关）；
		# 暂停页的 RESTART 是玩家自己重来，分数照留。
		score = 0
	_apply_paddle_width()
	_load_level(level_index)
	queue_redraw()


func _draw_paddle() -> void:
	# 挡板：原版图集里只有 52×11 一根条（两端银灰卡箍各 16 + 中间纯紫 20），
	# 三档**全宽** 44/52/60 —— 中档正好是原始 52，其余靠中段拉伸补足（12 / 20 / 28 px）。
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


func _draw_pause() -> void:
	if pause_layer == null or state != "pause":
		return
	pause_layer.draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(0, 0, 0, 0.74))
	var box := Rect2(PAUSE_X - 16, PAUSE_Y0 - 30, PAUSE_W + 32, PAUSE_DY * PAUSE_ITEMS.size() + 22)
	pause_layer.draw_rect(box, Color(0.08, 0.08, 0.13, 0.95))
	pause_layer.draw_rect(box, Color(0.55, 0.62, 0.9, 0.85), false, 1.0)

	var font := UI.font()
	var title := "PAUSE"
	var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	pause_layer.draw_string(font, Vector2((SCREEN.x - tw) * 0.5, PAUSE_Y0 - 10), title,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.85, 0.9, 1.0, 0.95))

	for i in PAUSE_ITEMS.size():
		var y := PAUSE_Y0 + PAUSE_DY * i
		var dim := 1.0 if i == pause_cursor else 0.5
		var col := Color(dim, dim, dim, 1)
		if i == pause_cursor:
			pause_layer.draw_rect(Rect2(PAUSE_X - 8, y - 4, PAUSE_W + 16, 21),
				Color(1, 1, 1, 0.10))
			pause_layer.draw_rect(Rect2(PAUSE_X - 8, y - 4, PAUSE_W + 16, 21),
				Color(1, 0.85, 0.4, 0.9), false, 1.0)
		var row: int = PAUSE_ITEMS[i]["row"]
		if cdwz_tex != null:
			pause_layer.draw_texture_rect_region(cdwz_tex,
				Rect2(PAUSE_X, y, PAUSE_W, 13), Rect2(0, 15 * row + 1, PAUSE_W, 13), col)
		if i == pause_cursor and arrow_tex != null:
			pause_layer.draw_texture_rect(arrow_tex, Rect2(PAUSE_X - 30, y - 2, 16, 18), false)
			pause_layer.draw_texture_rect(arrow_tex, Rect2(PAUSE_X + PAUSE_W + 14, y - 2, -16, 18), false)

	var hint: String = PAUSE_ITEMS[pause_cursor]["hint"]
	var hint_y := box.position.y + box.size.y + 15
	pause_layer.draw_rect(Rect2(0, hint_y - 11, SCREEN.x, 17), Color(0, 0, 0, 0.62))
	var hw := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	pause_layer.draw_string(font, Vector2((SCREEN.x - hw) * 0.5, hint_y),
		hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.75, 0.88, 1.0, 0.95))


func _physics_process(delta: float) -> void:
	if state == "pause":                # 暂停：什么都不推进，只留截图钩子
		_shot_tick()
		return
	if state != "play":
		_result_t += delta
		# 原版：+0x17C 每帧 +1，数满该步帧数就换下一步（步表全是 1 帧）
		_advance_result_step()
		if _result_done() and _result_t > RESULT_HOLD:
			# 原版按键：bit0|bit2（左/上）→ 选中 -1 夹 0；bit1|bit3（右/下）→ +1 夹 1
			if Input.is_action_just_pressed("ui_up") or Input.is_action_just_pressed("ui_left"):
				_result_sel = maxi(_result_sel - 1, 0)
			if Input.is_action_just_pressed("ui_down") or Input.is_action_just_pressed("ui_right"):
				_result_sel = mini(_result_sel + 1, 1)
			if Input.is_action_just_pressed("launch"):
				_result_continue()
		if overlay != null:
			overlay.queue_redraw()
		_shot_tick()
		return

	_update_paddle(delta)
	_update_timers(delta)
	_update_items(delta)
	_update_balls(delta)
	_step_blast()                       # 机关砖引爆队列：每帧一条，和原版同节奏
	_step_reveal()                      # 金砖碎后的下层浮现：每帧两列（原版主循环里无条件调）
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


## 当前挡板**全宽**（ctx->+0x18，原版反弹公式的分母就是它）。
func _paddle_w() -> float:
	return float(PADDLE_W_STEPS[clampi(paddle_level, 0, PADDLE_W_STEPS.size() - 1)])


## 当前挡板半宽（= 全宽 / 2，取边界和绘制用）。
func _paddle_half() -> float:
	return _paddle_w() * 0.5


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


## 发射：vx = (球x − 挡板x) × vy × 2 / **全宽**（原版 launch_ball 0x80A06044 分母是 +0x18）。
## 多球时每颗贴在挡板上的球都按自己的偏移发出去。边缘发射正好 45°。
func _launch() -> void:
	var w := _paddle_w()
	var vy := BALL_VY * ball_speed_mul
	var any := false
	for b in balls:
		if not b.attached:
			continue
		var offset := b.position.x - paddle_x
		var v := Vector2(offset * vy * 2.0 / w, -vy)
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
				_hit_brick(br, b)
			elif other == paddle:
				_bounce_paddle(b)
				_play("racket")
			else:                      # 左右上三面墙
				b.vel = b.vel.bounce(col.get_normal())
				_play("wall")
		if is_instance_valid(b) and b.position.y > SCREEN.y + b.half_h:
			_drop_ball(b)

	ball_attached = not attached_list.is_empty()


## 打中一块砖。分派规则照抄 sub_80A084B4 的 12 项跳转表：
##   1       一击碎 +10
##   2 / 10  快球一击碎 +30；慢球只裂（2→10→11）
##   3       一击碎，不加分（钻石）
##   4       钢板，累计 24 点才碎（慢球 1、快球 2），+50
##   5       一击碎，不加分，必定吐一个道具
##   6 / 7 / 8 / 9  半砖半铁：只有「砖」那半边能打碎，+70
## 6/7 是上下分（6 上砖下铁、7 上铁下砖），8/9 是左右分（8 左砖右铁、9 左铁右砖），
## 铁的那半撞上去只弹球不伤砖，跟贴图完全对得上。
func _hit_brick(b: Brick, ball: Ball = null) -> void:
	var t := b.type
	# 0 号机关砖：撞上不当场碎，只排进引爆队列（下一帧起连锁），分数等真炸掉时给 +20
	if t == 0:
		_enqueue_blast(b.cell)
		return
	# 调试脚本（--crack / --break）没有球，按「慢球 + 左上象限」处理，
	# 这样 2 号砖只会裂不会碎，正好用来核对裂纹贴图。
	var side := 0
	var fast := false
	if ball != null:
		side = _hit_side(b, ball)
		fast = ball.vel.length() >= FAST_BALL

	if t == 2 or t == 10:
		if not fast:                        # 慢球只裂，不碎
			var nxt: int = CRACK_NEXT.get(t, 11)
			bricks[b.cell] = nxt
			b.set_type(nxt, _rect_of(nxt))
			_play("wall")                   # 原版 0x80A08A70：裂而没碎播 hit_wall
			return
	elif t == 4:
		b.hp += 2 if fast else 1
		if b.hp < BRICK4_HP:
			_play("wall")                   # 原版 0x80A08A70：钢板挨一下也是闷响
			return
	elif t >= 6 and t <= 9:
		if not _side_allows(t, side):
			_play("wall")                   # 撞在铁那半边：只有闷响，砖不掉血
			return
	elif t == 5:
		_reveal_step = 1                    # 原版 0x80A0898C：金砖碎 → +0xAF8 = 1，下层开始浮现

	score += SCORE_OF_TYPE.get(t, 0)
	# 碎砖音分两种：2 号绿砖（含裂纹态 10/11）用 hit_strong，其余用 hit_normal
	_play("strong" if (t == 2 or t == 10 or t == 11) else "brick")
	_break_brick(b)
	if t == 5:
		_step_reveal()                      # 原版：清格后当帧就调一次 sub_80A066B0


## 球撞在格子的哪个象限（原版 0x80A08060 那段算的就是这个）：
## 0 = 左上、1 = 右上、2 = 左下、3 = 右下，bit0 是左右、bit1 是上下。
func _hit_side(b: Brick, ball: Ball) -> int:
	var c := _cell_rect(b.cell).get_center()
	var x := 1 if c.x < ball.position.x - ball.half_w + 1.0 else 0
	var y := 1 if c.y < ball.position.y - ball.half_h + 1.0 else 0
	return y * 2 + x


## 半砖半铁砖只认一个方位：6 从上、7 从下、8 从左、9 从右。
func _side_allows(t: int, side: int) -> bool:
	match t:
		6: return side < 2
		7: return side >= 2
		8: return (side & 1) == 0
		9: return (side & 1) == 1
	return true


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
	var w := _paddle_w()
	var offset := b.position.x - paddle_x
	var vy := BALL_VY * ball_speed_mul
	b.vel = Vector2(offset * vy * 2.0 / w, -vy)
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


func _play_fx(c: Vector2i, t: int, variant := -1) -> void:
	if fx == null:
		return
	var pos := GRID_ORIGIN + Vector2(c.x * CELL.x + 9.0, c.y * CELL.y + 1.0 + FX_Y_ADJUST)
	fx.play(pos, int(FX_VARIANT.get(t, FX_FALLBACK)) if variant < 0 else variant)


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
	_layer2.clear()
	var l2 := lv.layer2(level_index)
	for y in range(mini(l2.size(), GRID_ROWS)):
		var row: String = l2[y]
		for x in range(mini(row.length(), GRID_COLS)):
			var ch := row[x]
			if ch == ".":
				continue
			_layer2[Vector2i(x, y)] = ch.hex_to_int()
	_reveal_step = 0
	bricks_total = _remaining()        # 下层也要算进总数（原版装载时就是这么数的）
	_blast_queue.clear()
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
	if _want_item < 0:                   # --item=N 时只发指定的，别混进关卡的
		_maybe_drop_item(b.cell, b.type)
	_remove_brick(b.cell, b)


## 把一块砖从网格里拿掉：清字典、断碰撞、销毁节点，最后检查是否过关。
func _remove_brick(cell: Vector2i, b: Brick) -> void:
	bricks.erase(cell)
	brick_nodes.erase(cell)
	b.collision_layer = 0        # 立刻失去碰撞，不等 queue_free 生效
	b.queue_free()
	if _remaining() == 0:
		level_cleared.emit(level_index)
		_enter_result("win")


## 0 号机关砖：撞上只登记，不当场碎（原版 0x80A08A04 分支调两次 sub_80A08ECC 就跳出）。
## 登记会去重，同一格不会排两次。
func _enqueue_blast(cell: Vector2i) -> void:
	if not _blast_queue.has(cell):
		_blast_queue.append(cell)


## 每帧处理一条引爆（原版 sub_80A08FC0，队列 +0x10F0 每条 12 字节 {x, y, type}）。
## 顺序照原版：先看这格还是不是 0 号砖，是就按半径 1 扩散；然后清格、+20、播大火球。
## 被扩散登记进来的 0 号砖下一帧还会继续扩散，所以成片的机关砖会连锁炸完。
func _step_blast() -> void:
	if _blast_queue.is_empty():
		return
	var cell: Vector2i = _blast_queue.pop_front()
	if not bricks.has(cell):
		return
	if bricks[cell] == 0:                # 原版：bl=0 才扩散（sub_80A08DA4 半径 1）
		for dy in range(-BLAST_RADIUS, BLAST_RADIUS + 1):
			for dx in range(-BLAST_RADIUS, BLAST_RADIUS + 1):
				var c := Vector2i(cell.x + dx, cell.y + dy)
				if not bricks.has(c):
					continue                 # 空
				if bricks[c] == 4:
					continue                 # 钢板不被引爆
				_enqueue_blast(c)
	var t: int = bricks[cell]
	if t == 3:
		_maybe_drop_item(cell, 3)        # 原版：被炸的是钻石砖就先按掉落表出道具
	score += BLAST_SCORE
	_play_fx(cell, t, BLAST_VARIANT)
	var node: Brick = brick_nodes.get(cell)
	if node != null:
		_remove_brick(cell, node)


## 5 号金砖碎掉后，下层（原版 +0xCA0）从中心列向两侧逐列浮上来。
##
## 原版 `sub_80A066B0`：`step = +0xAF8`，每调用一次搬两列——
## 第 0 段地址 `0xC9F + row*12 + 6 + step` 读到的是 `layer2[row][step+5]`，
## 第 1 段 `0xCA1 + row*12 + 6 - step` 是 `layer2[row][7-step]`。
## 所以 step=1 搬列 6（两段重合）、2 搬 7/5、3 搬 8/4 …… 7 搬 12(越界)/0，
## 12 列全覆盖；搬完 `6 < step` 成立，`+0xAF8` 归零。
## 覆盖是**无条件**的——上层有砖也会被顶掉（关 25 那种上下层重叠的关就是这样）。
func _step_reveal() -> void:
	if _reveal_step <= 0:
		return
	var step := _reveal_step
	var mid := GRID_COLS / 2                     # 12/2 = 6
	var cols := [mid + step - 1, mid + 1 - step]
	for row in range(GRID_ROWS):
		for col in cols:
			if col < 0 or col >= GRID_COLS:
				continue
			var c := Vector2i(col, row)
			if not _layer2.has(c):
				continue
			var t: int = _layer2[c]
			_layer2.erase(c)
			var old: Brick = brick_nodes.get(c)
			if old != null:                      # 上层被顶掉：不播特效、不加分、不查掉落
				old.collision_layer = 0
				old.queue_free()
				brick_nodes.erase(c)
				bricks.erase(c)
			var node := Brick.new()
			node.setup(c, t, GRID_ORIGIN, brick_tex, _rect_of(t))
			brick_root.add_child(node)
			bricks[c] = t
			brick_nodes[c] = node
	_reveal_step += 1
	if mid < step:                               # 原版 slt(6, step) → 归零
		_reveal_step = 0


## 调试用（`--blasttest`）：把本关所有 0 号砖登记一次，跑到队列排空，打印炸掉多少块。
func _blast_test() -> void:
	var before := bricks.size()
	var zero := 0
	for c in bricks:
		if bricks[c] == 0:
			zero += 1
			_enqueue_blast(c)
	var guard := 0
	while not _blast_queue.is_empty() and guard < 4000:
		_step_blast()
		guard += 1
	print("[blasttest] 0 号砖 %d 块，砖块 %d -> %d，队列残留 %d，分数 %d"
		% [zero, before, bricks.size(), _blast_queue.size(), score])


## 调试用（`--revealtest`）：碎掉本关 5 号金砖，逐帧推进下层浮现，打印每一步搬了哪两列。
func _reveal_test() -> void:
	var node: Brick = null
	for c in brick_nodes:
		var b := brick_nodes[c] as Brick
		if b.type == 5:
			node = b
			break
	print("[revealtest] 关 %d：下层 %d 格，金砖 %s，砖块 %d，剩余 %d"
		% [level_index, _layer2.size(), "有" if node != null else "无",
			bricks.size(), _remaining()])
	if node == null:
		print("[revealtest] 本关没有 5 号金砖，下层永远不出现")
		return
	_hit_brick(node)                     # 走真实路径：碎金砖 → 当帧搬一次（step 1）
	print("  step 1：砖块 %d，下层剩 %d，剩余 %d" % [bricks.size(), _layer2.size(), _remaining()])
	var guard := 0
	while _reveal_step > 0 and guard < 32:
		var before := _layer2.size()
		var step := _reveal_step
		_step_reveal()
		print("  step %d：搬 %d 格，下层剩 %d，砖块 %d，剩余 %d"
			% [step, before - _layer2.size(), _layer2.size(), bricks.size(), _remaining()])
		guard += 1
	print("[revealtest] 结束：下层残留 %d，砖块 %d，剩余 %d" % [_layer2.size(), bricks.size(), _remaining()])


## 调试用（`--sfxtest`）：核对音效资源、声道池和原版「事件 → 音效」映射。
func _sfx_test() -> void:
	print("[sfxtest] sound_on=%s  声道池=%d  音量=%.1f dB"
		% [str(Save.sound_on if Save != null else true), SFX_VOICES, SFX_VOLUME_DB])
	for key in SFX:
		var path: String = SFX[key]
		var s := load(path) as AudioStreamWAV
		if s == null:
			print("  %-7s 载入失败！ %s" % [key, path])
			continue
		var voices: Array = _sfx.get(key, [])
		print("  %-7s %6.2fs  %5d Hz  %5d B  × %d 声道  %s"
			% [key, s.get_length(), s.mix_rate, s.data.size(), voices.size(),
			   path.get_file()])
	print("[sfxtest] 原版映射：")
	print("  发射 9 fire / 撞墙 6 hit_wall / 撞板 7 hit_racket")
	print("  1 号砖碎 5 hit_normal / 2 号砖碎 4 hit_strong / 没碎·铁半边·钢板 6 hit_wall")
	print("  吃道具 8 item / 球掉落 2 die / 过关 1 win / 没命 3 lose / BGM 0 title")
	print("[sfxtest] 试播一遍（无头模式听不到，只看有没有报错）")
	for key in SFX:
		_play(key)
	print("[sfxtest] done")


## 调试用（`--resulttest`）：把结算页四个出口各走一遍，验证 1:1 的行为
## （过关 NEXT / 过关 SAVE / 失败 RETRY / 失败 SAVE）。
func _result_test() -> void:
	_no_save = true                 # 不写档：这个自检只验证状态转移
	print("[rtest] 起点 level=%d lives=%d score=%d" % [level_index, lives, score])
	# ① 过关 → 选 NEXT：关号 +1，分数清零，重新进 play
	var l0 := level_index
	_enter_result("win")
	_result_t = 99.0
	_result_sel = 0
	_result_continue()
	print("[rtest] win/NEXT STAGE : %d → %d  state=%s  score=%d" % [l0, level_index, state, score])
	# ② 过关 → 选 SAVE（原版选项 1 = QUIT：刷最高分 + 存档后回菜单）
	_load_level(0)
	_enter_result("win")
	_result_sel = 1
	print("[rtest] win/QUIT       : 会调 _go_select（切到 select.tscn）")
	# ③ 失败 → 选 RESTART：本关重开、命回 5、分数清零
	_load_level(3)
	lives = 1
	score = 999
	_enter_result("fail")
	_result_sel = 0
	_result_continue()
	print("[rtest] fail/RESTART  : level=%d  lives=%d  score=%d  state=%s"
		% [level_index, lives, score, state])
	# ④ 失败 → 选 QUIT
	_enter_result("fail")
	_result_sel = 1
	print("[rtest] fail/QUIT     : 会调 _go_select（切到 select.tscn）")
	_result_sel = 0
	state = "play"
	_no_save = false
	print("[rtest] done")


## 还剩几块「要打的砖」。原版装载关卡时 `if (t != 4) +0x384++` —— 4 号钢板砖
## 是半永久障碍，不算进过关条件（它 24 下才碎，真要求打完就没人能过关了）。
func _remaining() -> int:
	var n := 0
	for c in bricks:
		if bricks[c] != 4:
			n += 1
	# 还没浮上来的下层砖也算数（原版装载时把 +0xCA0 也算进 +0x384，钢板不豁免）。
	# 上层已经有砖的格子原版只数上层，所以这里用 has(c) 跳过。
	for c in _layer2:
		if not bricks.has(c):
			n += 1
	return n


## 进入结算：球停住、不再走物理，只推进结算动画等按键。
## 原版在 scene_ingame_step 尾部（0x80A05C10）：+0x1689 = 过关标志、状态 = 15、
## +0x170/+0x174/+0x17C 清零、+0x178 = 步数、+0x180 = 当前步帧数；
## 然后 +0xCC += +0xEC/100（剩余换分）、+0x390++（通关计数）。
func _enter_result(kind: String) -> void:
	state = kind
	_result_t = 0.0
	_result_step = 0
	_result_tick = 0
	_result_sel = 0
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
	# 节流：原版是每个物理帧推进一步，这里每 RESULT_STEP_TICKS 帧才推进，慢到能看清
	_result_tick += 1
	if _result_tick < RESULT_STEP_TICKS:
		return
	_result_tick = 0
	if _result_step < steps.size() - 1:
		_result_step += 1


func _result_done() -> bool:
	var steps := _result_steps()
	return steps.is_empty() or _result_step >= steps.size() - 1


func _result_continue() -> void:
	var kind := state
	var sel := _result_sel
	state = "play"
	_result_t = 0.0
	_result_step = 0
	_result_tick = 0
	_result_sel = 0
	if overlay != null:
		overlay.visible = false
	if kind == "win":
		# 先记成绩（原版无论选哪个都会刷新 +0x1E4[关]）
		if Save != null and not _no_save:
			Save.finish_level(level_index, score)
		if sel == 0:
			# 选项 0 = NEXT（原版 sub_80A0773C：+0x380 += 1 载入下一关）
			if level_index + 1 < lv.count():
				_load_level(level_index + 1)
			else:
				_go_ending()            # 打通最后一关 → 结局页（原版这里直接回菜单）
		else:
			_go_select()                # 选项 1 = SAVE（状态 14 回菜单）
	else:
		if Save != null and not _no_save:
			Save.fail_level(level_index, score)
		if sel == 0:
			_restart_level()            # 选项 0 = RETRY（原版 +0x390 = 5 后重载本关）
		else:
			_go_select()                # 选项 1 = SAVE


func _go_select() -> void:
	var err := get_tree().change_scene_to_file(SELECT_SCENE)
	if err != OK:
		push_error("game.gd: 打不开 %s (%d)" % [SELECT_SCENE, err])


## 全通关：原版最后一关过关选 NEXT 时直接回菜单，这里多插一页结局（ENDING_SCENE）。
func _go_ending() -> void:
	var err := get_tree().change_scene_to_file(ENDING_SCENE)
	if err != OK:
		push_error("game.gd: 打不开 %s (%d)" % [ENDING_SCENE, err])


func _cell_rect(c: Vector2i) -> Rect2:
	return Rect2(GRID_ORIGIN + Vector2(c.x * CELL.x, c.y * CELL.y), CELL)


## 一颗球掉出屏幕：删掉它；**球全掉光才扣命**（原版 +0x390 是剩余球数，掉光才算一次失误）。
func _drop_ball(b: Ball) -> void:
	balls.erase(b)
	if b == ball:
		ball = null
	b.queue_free()
	if balls.is_empty():
		# 原版 0x80A06204：球全掉光（+0xa98 归零）那一刻才播 die（id 2），
		# 多球时一颗一颗掉不该连成一片「掉球音」。
		_play("die")
		_lose_life()


func _lose_life() -> void:
	lives -= 1
	if lives <= 0:
		_enter_result("fail")             # 由 _enter_result 播 lose（id 3），这里不再重复
	else:
		_reset_ball()


# --- 道具（原版 20 槽 × 12 字节，0x80A094CC 生成 / 0x80A09514 删除 / 0x80A09534 绘制）---

## 清空道具槽和道具带来的状态。换关时调；丢一条命**不调**（同一关内累积，和原版一致）。
func _reset_items() -> void:
	for i in ITEM_SLOTS:
		items[i] = null
	paddle_level = PADDLE_LEVEL_DEFAULT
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


## 破砖时照原版掉落表决定掉不掉。
## 原版只有两条分支会调生成函数 sub_80A094CC：3 号钻石砖碎裂（0x80A0862C）、
## 0 号机关砖触发（0x80A091D8）。所以别的砖型一律不掉。
## 两处都是「遍历 +0xF70 的预置表，按 row/col 匹配当前格，命中后从该条的 4 个候选
## 类型里 |rand| % 4 挑一个」。候选表就是 b.bin 尾段那张（tools/drop_dump.py 导出）。
func _maybe_drop_item(cell: Vector2i, btype: int) -> void:
	if btype != 3 and btype != 0:
		return
	var types := _drop_types_at(cell)
	if types.is_empty():
		return
	_spawn_item(cell, types[randi() % types.size()])


## 本关这一格挂的候选类型；不在表里返回空数组。
func _drop_types_at(cell: Vector2i) -> Array:
	var m: Dictionary = drops.get(level_index, {})
	return m.get(cell, [])


## 载入 b.bin 尾段的掉落表。格式：u16 关数 → u32×关数 段偏移 → 每关
## `00 00 01 18 | u16 条数` + 每条 13 字节 `00 00 06 00 | x:u16 | y:u8 |
## 候选类型×4 | row | col`。原始数据里 col 字段比真实列号少 1（关 0 的 8 条
## 逐条对过：+1 后 8/8 命中钻石砖），这里在载入时统一补上。
func _load_drops() -> void:
	var raw := FileAccess.get_file_as_string(DROP_JSON)
	if raw.is_empty():
		push_warning("game.gd: 掉落表缺失 %s，道具将不再掉落" % DROP_JSON)
		return
	var data = JSON.parse_string(raw)
	if typeof(data) != TYPE_DICTIONARY or not data.has("levels"):
		push_warning("game.gd: 掉落表格式异常 %s" % DROP_JSON)
		return
	for l in data["levels"]:
		var m := {}
		for it in l.get("items", []):
			var col: int = int(it["col"]) + 1
			var row: int = int(it["row"])
			if col < 0 or col >= GRID_COLS or row < 0 or row >= GRID_ROWS:
				continue                     # 原表里有少量越界/空格残留，丢掉
			var key := Vector2i(col, row)
			if not m.has(key):
				var arr: Array = []
				for t in it["types"]:
					arr.append(int(t))           # JSON 里是 float，转回 int
				m[key] = arr
		drops[int(l["index"])] = m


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
	print("[item] 生效后：命=%d 分=%d 挡板档=%d 全宽=%.0f 极速=%.0f 球速×%.2f 球数=%d 球半宽=%.1f 模式=%d"
		% [lives, score, paddle_level, _paddle_w(), paddle_vmax, ball_speed_mul,
			balls.size(), bw, bm])


func _set_paddle_level(v: int) -> void:
	paddle_level = clampi(v, 0, PADDLE_W_STEPS.size() - 1)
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
	_play("lose")                          # 原版道具区 0x80A09AC8：减命道具固定播 lose（id 3）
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

	# 原版状态 16/17 只留背景 + 数字 + 选项，砖块/球/挡板都不画
	if brick_root != null:
		brick_root.visible = state == "play"

	# 挡板：原版图集里只有 52×11 一根条（两端银灰卡箍各 16 + 中间纯紫 20），
	# 三档**全宽** 44/52/60 —— 中档正好是原始 52，其余靠中段拉伸补足（12 / 20 / 28 px）。
	# 结算/暂停时不画（原版状态 16/17 早把挡板和球清掉了）。
	if state == "play":
		_draw_paddle()

	# HUD 数字直接写进边框自带的格子里：球图标右边是命数、中间长条是剩余砖、右上 "LU" 后面是关号
	var font := UI.font()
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

	# 原版是两段：状态 15 播 WIN/LOSE 逐帧动画，播完切到状态 16/17 的选项菜单页。
	# 这里照拆：动画阶段只画当前步那一组，播完后整张字清掉，只留数字 + 选项。
	if not _result_done():
		var gi := int(steps[clampi(_result_step, 0, steps.size() - 1)]["group"])
		if gi >= 0 and gi < groups.size():
			for f in groups[gi]:
				var r: Rect2 = f["rect"]
				if r.size == Vector2.ZERO:
					continue
				overlay.draw_texture_rect_region(tex, Rect2(RESULT_ANCHOR + (f["off"] as Vector2), r.size), r)

	# 原版状态 16/17 第一件事是 blit(+0xAE8) 铺背景。实测 splashbg（240×320）不是它 ——
	# 那张是标题 logo，铺上去跟文字打架。剩下最合理的解释是沿用对局那层 beijing_*（结算页
	# 是从对局画面直接切过去的），也就是 _draw 已经画好的底，这里只补一层压暗保证字能读。
	# 动画阶段（WIN/礼花正播）只轻压，否则字被压成灰的、礼花也看不见。
	var dim_a := 0.25 if not _result_done() else 0.62
	overlay.draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(0.03, 0.02, 0.08, dim_a))

	var font := UI.font()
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
		# 原版二选一：两行文字都从 cdwz 裁（过关 NEXT STAGE / QUIT，失败 RESTART / QUIT），
		# x 居中；光标 jiantou.png 钉在 (45, 119 + 27*sel)。
		for i in 2:
			var sel := i == _result_sel
			var row := MENU_ROW_QUIT if i == 1 else (MENU_ROW_NEXT if state == "win" else MENU_ROW_RESTART)
			var ty := 124.0 if i == 0 else 150.0
			var dim := 1.0 if sel else 0.5
			var col := Color(dim, dim, dim, 1.0)
			if cdwz_tex != null:
				overlay.draw_texture_rect_region(cdwz_tex,
					Rect2((SCREEN.x - RESULT_TEXT_W) * 0.5, ty, RESULT_TEXT_W, 13.0),
					Rect2(0, CDWZ_ROW_H * row + 1, RESULT_TEXT_W, 13.0), col)
			if sel and arrow_tex != null:
				# jiantou 本身是很深的紫，暗底上给点提亮，否则看不出选中
				overlay.draw_texture_rect(arrow_tex,
					Rect2(RESULT_CURSOR_X, RESULT_ROW_Y + RESULT_ROW_STEP * i - 2.0, 16, 18),
					false, Color(2.2, 1.9, 2.6, 1.0))
		var hint := "UP/DOWN  SPACE"
		var hw := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		overlay.draw_string(font, Vector2((SCREEN.x - hw) * 0.5, 268.0), hint,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.55, 0.52, 0.7, 0.9))