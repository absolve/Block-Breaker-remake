class_name Game
extends Node2D

## 原版《Block Breaker》对局场景的可玩原型。
##
## 物理节点只干「检测」，位移和反弹全部自己算 —— 这是刻意的：
##   Ball    `scene/ball.tscn`：CharacterBody2D + CircleShape2D(r=5)，motion_mode = FLOATING。
##           每帧 move_and_collide(速度×dt)，引擎告诉我们「会撞到谁、法线朝哪」，
##           但要不要弹、弹多快、砖块碎不碎，全在下面手写。
##   Paddle  `scene/paddle.tscn`：AnimatableBody2D + RectangleShape2D(当前档位宽×8)，
##           三段拉伸绘制、档位宽度、掉球下沉演出都在 `paddle.gd` 里；这里只问它在哪。
##   Brick   StaticBody2D + RectangleShape2D(19×10)，一格一个节点。
##
## 为什么不用 RigidBody2D：它会自己算反弹、带摩擦和旋转，原版那套数值就失效了。
## 为什么不用 Area2D：它只报「重叠了」，不报接触点和法线，还得自己再判方向。
##
## 坐标系：整个场景按**原版像素**画（240×320），根节点 scale = 2 交给 480×640 的视口。
##
## 关于速度单位：原版 `ball_set_speed(ball, dir, 0x1300, 0xA00)` 传的是 8.8 定点的
## (19.0, 10.0)，单位是**像素 / 原版帧**。原版一帧多久？
## `set_frame_interval(0x40)` 的参数是**毫秒**，即 64 ms/帧 → 15.625 fps。
##
## 这一点很关键：早先按「64 fps」理解，球的位移被砍成 1/8，而挡板那边用的是另一套
## 经验系数（上限 420），两边尺度不一致，实测就是"挡板飞快、球在爬"。
##
## 现在统一：所有原版速度（px/帧）都乘 `ORIG_FPS` 换成 px/s。
## 校验比例：球 vy=10、挡板上限 33.4 px/帧 → 10/33.4 = 0.30，换算后 156/522 仍是 0.30。

signal levelCleared(index: int)

const LEVEL_JSON = "res://assets/data/levels.json"
const DROP_JSON = "res://assets/data/drops.json"    # b.bin 尾部掉落表（tools/drop_dump.py 导出）
const SELECT_SCENE = "res://scene/select.tscn"
const ENDING_SCENE = "res://scene/ending.tscn"       # 全通关结局页（原版没有，属补充）
const BRICK_TEX = "res://assets/sprite/brick.png"    # 图集：砖块本体在第 0 行，19×10 一格
const BALL_SCENE = preload("res://scene/ball.tscn")  # 一颗球的节点结构（形状/层/贴图都在场景里）
# 挡板本身是独立场景 `scene/paddle.tscn`；这里 preload 只是借它的脚本当**类型注解**，
# 不依赖 `.godot` 的全局类缓存 —— 缓存还没收录 class_name Paddle 时（新 clone / 清过
# .godot / 刚新建脚本）直接写 `Paddle` 会让整个 game.gd 解析失败。
const PADDLE_SCRIPT = preload("res://script/paddle.gd")

# 挡板本体整个搬进了 `scene/paddle.tscn`：三段贴图（左帽/中段/右帽）、三档宽度、
# 移动加速度、掉球下沉 + 爆炸环全在 `paddle.gd`。这里只留几个「对局规则」用得到的常量。

# 帧表（brick.bin / ball.bin / racket.bin / item.bin / sucessful.bin / failed.bin 解析结果，
# 见 tools/bin_table.py）
const FRAME_JSON = "res://assets/data/frames.json"

# 结算：过关用 chenggong.s3dtex（WIN 图集）+ sucessful.bin 的切分表，
# 失败用 shibai.s3dtex（LOSE 图集）+ failed.bin。两张都是「同一段文字的多档大小」动画图集。
# 原版每帧只画「当前步那一组」，一组由好几块拼起来；这里在打包前用
# tools/bake_sprites.py 把它们压成 result_win.png / result_fail.png 两条横向条带，
# 场景里一个 AnimatedSprite2D 直接播（见 assets/sprite/result_frames.tres）。

# 场地：casing.s3dtex 里那个透明洞正好是 x6..233 / y23..296，beijing_*.s3dtex 是 228×274。
# 原版顺序 gfx_blit(背景, 6, 23) → gfx_blit(casing, 0, 0)；这两层现在是 game.tscn 的
# Bg（AnimatedSprite2D，position 6,23）和 Casing 节点，脚本这边只负责切背景帧。
const BG_LEVEL_STEP = 10               # 原版 +0x1E0 = 关卡号 / 10（每 10 关换一张背景）

# 背景图抠图时把「纯色底」抠成透明了（贴图透明区的 RGB 就是底色），
# 所以底下垫一层同色 ColorRect，不然 HUD 下沿会漏出灰底。
const BG_BASE_COLORS = [
	Color8(74, 153, 74),
	Color8(49, 80, 180),
	Color8(189, 117, 230),
	Color8(139, 125, 49),
	Color8(123, 97, 197),
]

# --- 原版几何（全部来自反汇编） ---
const SCREEN = Vector2(240, 320)
const CELL = Vector2(19, 10)        # 砖块格 19×10
const GRID_ORIGIN = Vector2(6, 32)  # 原版绘制循环：x 从 6 起、y 从 32 起（顶部 32px 是 HUD）
const GRID_COLS = 12                # +0x374 = 12
const GRID_ROWS = 20                # +0x378 = 20（关卡文件 26 行是容量）
const BOTTOM_Y = 240.0              # ctx->+0x10 = 0xF000 = 240.0
const PADDLE_H = 8.0                # 挡板碰撞盒高度；全宽/档位表在 paddle.gd
const BALL_R = 5.0                    # ball->+0x18 ≈ 5
# 场地左右边界：casing 那个透明洞就是 x6..233，原版挡板夹取也是 0x600/0xEA00（6.0/234.0）
const FIELD_LEFT = 6.0
const FIELD_RIGHT = 234.0

# --- 原版运动参数 ---
const FRAME_HZ = 64.0    # 重制自己的物理 tick（project.godot），只用于计时/自检
const ORIG_FPS = 15.625  # 原版 1000/64ms，原版「px/帧」→ px/s 的换算系数

# --- 道具（原版 20 槽 × 12 字节：type / x / y，x==0 表示空槽）---
# 原版 0x80A094CC 生成 / 0x80A09514 删除 / 0x80A09534 绘制，全部按 i*12 步进；
# 重制里一颗道具就是一个 item.tscn 节点（item.gd 自己下落、自己判碰撞、自己消失），
# 20 槽上限直接用 Items 容器的子节点数算。图标是 item.png（370×22，14 格 × 26px），
# 切好的 SpriteFrames 见 assets/sprite/item_frames.tres。
const ITEM_SLOTS = 20             # 同屏最多几颗道具（原版 +0xF70 那张 20 槽表）
const ITEM_TYPES = 14             # item.png 一格里 14 种图标（效果表 0x80A382F0 有 14 项）
const ITEM_SCENE = preload("res://scene/item.tscn")   # 道具是独立场景，自己下落自己消失
# 挡板碰撞层在 `paddle.gd` 的 LAYER（20 = bit3 撞球 + bit5 道具检测）：
# 墙也是 4 层，道具要是只认 4 层，贴着墙掉下来的道具会被墙「吃掉」。
# 掉落不再是概率：b.bin 尾段有一张按关索引的表，每关列出若干「格 + 4 个候选道具类型」，
# 钻石砖（3 号）碎时若本格在表里，就从 4 个候选里 rand%4 挑一个生成（见 dropTypesAt）。
# 挡板三档**全宽**：ctx->+0x34 是档位索引，ctx_update 用 +0xAD8 + i*4 取值、
# paddle_accel 用同一张表算速度上限。道具 1 升档、道具 11 降档。
# 关键：这个值是全宽不是半宽 —— 取边界的 sub_80A0D160/0D17C 是 `中心 ± (+0x18)/2`。
# 中档 52 正好等于 racket.bin 里「左 16 + 中 20 + 右 16」三段的原始总宽。
# 表本身已搬进 `paddle.gd`（W_STEPS），这里只留档位默认值给重开/换关调用。
const PADDLE_LEVEL_DEFAULT = 1            # 原版构造函数里 ctx->+0x34 初值就是 1（中档 52）
const PADDLE_VMAX_STEP = 11.5 * ORIG_FPS  # 原版 +0x28 每次 ±0xB86(2950) = 11.5 px/帧 → 180
const PADDLE_VMAX_MIN = 17.8 * ORIG_FPS   # 下限 0x11C6(4550) = 17.8 px/帧 → 278
const PADDLE_VMAX_MAX = 33.4 * ORIG_FPS   # 上限 0x2166(8550) = 33.4 px/帧 → 522
const BALL_SPEED_STEP = 0.133             # 原版 +0x1C 每次 ±0x154
const BALL_SPEED_MIN = 0.6
const BALL_SPEED_MAX = 1.6
const ITEM_BOOST_TIME = 7.5           # type 4：+0x1500 = 15，每 500ms 减 1

const BALL_VY = 10.0 * ORIG_FPS                 # 0xA00 = 10.0 px/帧 → 156.25 px/s
const BALL_VX_MAX = 20.0 * ORIG_FPS             # 发射角归一化后 vx 上限 = 2×vy
# 挡板的速度上限（原版 +0x28，档位起步/加速度/三档宽度都在 `paddle.gd`）见下面的
# PADDLE_VMAX_MAX：道具 12/13 加减、换关重开都拿它当默认值。

# 掉光球后的挡板演出（下沉 18px + 6 帧爆炸环，11 帧收尾）整个在 `paddle.gd`：
# `beginDie()` / `stepDie(delta)` / `endDie()`，帧表和锚点都跟绘制代码放在一起。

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
#
# 音色表、声道池和播放逻辑都搬到了 autoload `Sfx`（script/sfx_manager.gd），
# 这里只留事件 → 音色的映射，调用写成 `Sfx.play("fire")`。

# --- 得分与耐久（原版 brick_hit 0x80A084B4 的 12 项跳转表） ---
# 2 → 10 → 11 → 碎：前两下只是「裂」，第三下才碎且 +30；1 号绿砖一下碎 +10。
const CRACK_NEXT = {2: 10, 10: 11}
# 分值：brick_hit 各分支里的 score += 立即数（0x80A086BC / 0x80A08B48 / 0x80A08D48）。
# 3 号钻石、5 号金砖、0 号机关砖都不加分，所以查不到就返回 0。
const SCORE_OF_TYPE = {1: 10, 2: 30, 11: 30, 4: 50, 6: 70, 7: 70, 8: 70, 9: 70}
const BRICK4_HP = 24       # 0x80A08AD4：slti $v0, $v0, 0x18，累加到 24 才碎

# 碎裂动画变体：brick_hit 里 8 个 sub_80A093FC 调用点传的 a1 值（指令级核对过）。
# 0=蓝色碎屑 1=绿色碎屑 2=橙色火球 3=六帧大火球+圆环 4=四帧火球 5=挡板阵亡（不在砖块里用）
const FX_VARIANT = {0: 0, 1: 0, 2: 4, 3: 2, 4: 4, 5: 0, 6: 3, 7: 3, 8: 3, 9: 3, 10: 4, 11: 1}
const FX_FALLBACK = 0
# 碎裂特效的垂直校正。原版 brick_hit → sub_80A093FC(screen, 变体, col*19+15, row*10+33)，
# 换成网格坐标是 origin + (列*19+9, 行*10+1)；但爆炸帧自己的 dy 约为「-半高-2.5」，
# 照抄下来中心会比格子中心高 6.5px、整团飘到上一行，补这个值让它落在被砸的格子上。
const FX_Y_ADJUST = 6.0
# 0 号机关砖是「炸弹砖」：球撞上去只登记（sub_80A08ECC），不当场碎也不加分；
# 触发队列 sub_80A08FC0 每帧处理一条 —— 先按半径 1 把 3×3 内「非空、非钢板」的砖
# 全登记进来（链式），再清掉这一格、+20 分（+0xCC += 0x14）、播变体 3 的大火球。
const BLAST_SCORE = 20
const BLAST_VARIANT = 3
const BLAST_RADIUS = 1
# 结算动画：原版 draw_group(dst, 0x78, 0x6C, ...) 的锚点 (120,108) 现在是
# Result/ResultAnim（AnimatedSprite2D）的 position，帧表见 result_frames.tres；
# 节奏（每步 3 个物理帧 ≈ 21.3 帧/秒）写在 .tres 的 speed 里。
const RESULT_HOLD = 0.75       # 结算动画放完后多久才接受按键（原版是任意键，这里给点缓冲）
# 结算页两个选项（原版 sub_80A0718C 过关 / sub_80A07440 失败，都是二选一）：
#   过关 0 → sub_80A0773C：+0x380 += 1 载入下一关（最后一关则存档回菜单）
#   过关 1 → 刷新 +0x1E4[关] 最高分 → 状态 14（回菜单）
#   失败 0 → sub_80A07718：+0x390 = 5 命回满 → sub_80A04A8C 重载本关
#   失败 1 → 同上，存档回菜单
# 选中项 y = 119 + 27*sel（反汇编里是 *27 + 0x77），光标固定在 x=45。
# 这些位置现在都摆在 `game.tscn` 的 Result 子树里（Dim / Cleared / Score / Stage /
# Hl / Opt0 / Opt1 / Hint），脚本只负责填字、挪高亮框、按状态切显隐。
const RESULT_ROW_TOP = 112.0   # Opt0 的顶边（Hl 跟着它走）
const RESULT_ROW_STEP = 26.0
# 开场提示（drawIntro）还要从 cdwz 裁字，这里是那 8 行菜单文字的行高
const CDWZ_ROW_H = 15.0
const RESULT_TEXT_W = 126.0

# --- 暂停页（原版菜单，`bzwz.png` 里写的 "Open Menu — Play Key"）---
# 三项一直是原版 cdwz 第 4/5/6 行（CONTINUE GAME / RESTART / QUIT），
# 现在换成场景里的 Label + 一行中文说明，位置写在 `game.tscn` 的 Pause 子树里。
const CDWZ_TEX = "res://assets/sprite/cdwz.png"
const PAUSE_ITEMS = [
	{"text": "CONTINUE GAME", "hint": "继续游戏"},
	{"text": "RESTART", "hint": "重打本关，当前分数保留"},
	{"text": "QUIT", "hint": "放弃本关，回选关"},
]
const PAUSE_ROW_TOP = 125.0    # Opt0 的顶边（Hl 跟着它走）
const PAUSE_DY = 30.0

# --- HUD 数字（shuzi_a 橙=命数 / shuzi_b 绿=分数 / shuzi_c 青=关号，单字尺寸） ---
const DIGIT_A = Vector2(13, 14)     # shuzi_a：命数，橙
const DIGIT_B = Vector2(10, 12)     # shuzi_b：分数，绿
const DIGIT_C = Vector2(13, 14)     # shuzi_c：关号，青

# --- 关卡开场提示（原版状态 5 绘制尾部 0x80A062A0..0x80A06388）---
# 计时器 +0xFAC 初值 0x20 = 32 帧（15.625 帧/秒 ≈ 2.05 秒），>0 才画；
# 进场（含过关进下一关）时由 sub_80A0773C / 装载函数写回 32。
# 两行文字都从 cdwz.png 裁，源行 x 偏移是原版 sub_80A0BE5C 传的参数：
#   行 0 START：源 x=7  → 等效整行左移 7 后画在 (70, 125)
#   行 1 LEVEL：源 x=16 → 左移 16 给关号腾位置，画在 (70, 165)
# 关号用 9×9 小数字（sub_80A06AB0 的 a2=4 → 句柄 +0x310），从 x=150 逐位左对齐。
const INTRO_FRAMES = 32
const INTRO_SECONDS = INTRO_FRAMES / ORIG_FPS   # 32 / 15.625 ≈ 2.05 秒
const INTRO_TEXT_X = 70.0
const INTRO_START_Y = 125.0
const INTRO_LEVEL_Y = 165.0
const INTRO_START_DX = 7.0      # START 行的左移量（原版源 x=7）
const INTRO_LEVEL_DX = 16.0     # LEVEL 行的左移量（原版源 x=16）
const INTRO_NUM_X = 150.0       # 关号起始 x，紧接在 LEVEL 后面
const INTRO_ROW_START = 0       # cdwz 第 0 行 = START
const INTRO_ROW_LEVEL = 1       # cdwz 第 1 行 = LEVEL
const DIGIT_SMALL = Vector2(9, 9)                      # shuzi_f：9×9 白数字
const DIGIT_SMALL_TEX = "res://assets/sprite/shuzi_f.png"


var ball: Ball = null        # 0 号球（物理上不再挂在场景里，全部代码创建）
var balls: Array[Ball] = []  # 活着的球；道具 0「多球」最多加到 9 颗
var ballSpeedMul = 1.0                  # 道具 7/8 改球速
var autoLaunchT = 0.0                   # 道具 2：自动发球倒计时（秒）
var boostT = 0.0                        # 道具 4：挡板强化倒计时（秒），每帧抄给 paddle.boost

var lv: LevelData
var drops: Dictionary = {}               # 掉落表全量：{ levelIndex: { Vector2i(col,row): Array[4] } }
var brickTex: Texture2D
var levelIndex = 0
var bricks = {}                    # Vector2i -> 类型（只管计数和取格心）
var brickNodes = {}                # Vector2i -> Brick
var layer2 = {}                    # Vector2i -> 下层类型（原版 +0xCA0 那张表），金砖碎后逐列浮上来
var revealStep = 0                 # 原版 +0xAF8：浮现进度，0=没在浮现，1..7=当前往哪两列搬
var brickRects: Array[Rect2] = []  # 类型 → 图集矩形（brick.bin 的 68 组，前 12 组是砖块本体）
var fxFrames: Array = []           # 组号 → {rect, off}（碎裂爆炸帧，组 12 起）
var fxAnims: Array = []            # 变体号 → 组号序列（brick.bin 末尾那 6 套）
var pauseCursor = 0
var cdwzTex: Texture2D
var introDigitTex: Texture2D   # 开场提示里的 9×9 关号数字（shuzi_f）
var introT = 0.0               # 原版 +0xFAC：开场提示剩余时间（秒），>0 才画
var fx: BrickFx
var bricksTotal = 0

# 结算态：play 正常对局；die 掉光球的挡板爆炸；win 过关；fail 三条命耗尽
var state = "play"
var resultT = 0.0
var resultSel = 0       # 原版 +0x1508（过关）/ +0x184（失败）：结算页选中项 0/1
var resultUiDone = false  # 结算 UI 是否已经切到「定格 + 出选项」那一版（避免每帧重填）

var ballAttached = true
var lives = 5      # 原版 +0x390：选关确认和菜单 START 都设 5（0x80A070E8 / 0x80A07724）

var score = 0
var clearedCount = 0          # 原版 +0x390：累计通关数，结算页最大的那个数字

var blastQueue: Array[Vector2i] = []  # 0 号机关砖的引爆队列（原版 +0x10F0，12 字节/条）

# 调试脚本（Debug 节点 / game_debug.gd）会改这两个开关，正式逻辑只读不写。
var noSave = false           # 自检时不写档，免得把进度/最高分写脏
var suppressDrops = false    # --item=N 时置真：关卡自带的掉落先别混进来

@onready var paddle: PADDLE_SCRIPT = $Paddle   # 挡板：位置/档位/绘制都在 paddle.gd
@onready var brickRoot: Node2D = $Bricks
@onready var itemsRoot: Node2D = $Items        # 道具容器：道具场景都挂在这下面
@onready var overlay: Node2D = $Result         # 结算层，z_index 最高
@onready var resultSprite: AnimatedSprite2D = $Result/ResultAnim  # WIN / Lose 动画
@onready var pauseLayer: Node2D = $Pause       # 暂停层，比结算层再高一层
@onready var hud: Node2D = $Hud                # HUD 层：数字节点 + 开场提示（draw 回调里画）
@onready var bgSprite: AnimatedSprite2D = $Bg  # 背景：按关卡切帧
@onready var bgBase: ColorRect = $BgBase       # 背景底色，垫在背景图下面
# 结算页 / 暂停页的字全是 Label（ttf，不再用 cdwz 那张点阵菜单字），
# 场景里摆好，这里只管填字、挪高亮框、切显隐。
@onready var resultDim: ColorRect = $Result/Dim
@onready var resultCleared: Label = $Result/Cleared
@onready var resultScore: Label = $Result/Score
@onready var resultStage: Label = $Result/Stage
@onready var resultHl: Panel = $Result/Hl
@onready var resultOpts: Array = [$Result/Opt0, $Result/Opt1]
@onready var resultHint: Label = $Result/Hint
@onready var pauseHl: Panel = $Pause/Hl
@onready var pauseOpts: Array = [$Pause/Opt0, $Pause/Opt1, $Pause/Opt2]
@onready var pauseHint: Label = $Pause/Hint
# HUD 数字：原版是 3 张数字条贴图（shuzi_a 橙=命数 / shuzi_b 绿=分数 / shuzi_c 青=关号），
# 一格里 10 个数字，靠 region_rect 取单字。等以后接 ttf 字体时把这几个 Sprite2D 换回 Label 即可。
@onready var hudLives: Sprite2D = $Hud/Lives
@onready var hudScoreDigits: Array = [$Hud/Score0, $Hud/Score1, $Hud/Score2,
	$Hud/Score3, $Hud/Score4]
@onready var hudLevelTens: Sprite2D = $Hud/Level0
@onready var hudLevelOnes: Sprite2D = $Hud/Level1
@onready var hudPrompt: Label = $Hud/Prompt


## 2 倍放大。必须放在 `_enter_tree`：子节点（挡板 / 三面墙）这时还没进树，
## 它们的物理刚体会带着缩放一起创建。要是等 `_ready` 才设，这些刚体在物理服务器里
## 会先按 1 倍登记，重生出来的道具（带缩放）就会和「没缩放的挡板」判一次假重叠。
func _enter_tree() -> void:
	scale = Vector2(2, 2)


func _ready() -> void:
	UI.applyTo(self)                # 结算 / 暂停 / HUD 的 Label 统一挂 ttf
	cdwzTex = load(CDWZ_TEX) as Texture2D
	introDigitTex = load(DIGIT_SMALL_TEX) as Texture2D
	hud.draw.connect(drawIntro)
	lv = LevelData.load_file(LEVEL_JSON)
	if lv == null:
		push_error("game.gd: 关卡表载入失败")
		return
	loadDrops()
	brickTex = load(BRICK_TEX) as Texture2D
	loadFrameTable()
	fx = BrickFx.new()
	fx.z_index = 5                      # 盖在砖块之上（砖块是子节点，默认 z_index 0）
	add_child(fx)
	fx.setup(brickTex, fxFrames, fxAnims)
	# 进哪一关由存档决定（选关页 / 菜单 CONTINUE 已经写好了 Save.level）
	loadLevel(Save.level if Save != null else 0)
	# 自检 / 调试钩子（--auto / --shot / --xxxxtest）全在子节点 `Debug` 上，见 game_debug.gd。
	# 它比本节点先 ready（子节点顺序），所以能在 loadLevel 之前把 noSave 设好。


## 暂停：只改状态、不碰物理 —— `_physics_process` 在 `state == "pause"` 时直接返回，
## 球和道具全部停在原地（原版是 Play Key 开菜单，`bzwz.png` 里写着 "Open Menu — Play Key"）。
func openPause() -> void:
	state = "pause"
	pauseCursor = 0
	refreshPause()
	hud.queue_redraw()          # 开场提示只在状态 5 画，开菜单要让它消失


func closePause() -> void:
	state = "play"
	pauseLayer.visible = false
	hud.queue_redraw()


func pauseConfirm() -> void:
	match pauseCursor:
		0:                              # CONTINUE GAME
			closePause()
		1:                              # RESTART：本关从头来，分数不扣
			closePause()
			restartLevel(false)
		2:                              # QUIT：回选关
			pauseLayer.visible = false
			goSelect()


## 重打本关：挡板档位、球速倍率、强化计时这些道具状态全部归零，
## 只保留累计分数（原版 RESTART 走的是重新装载关卡那条路）。
func restartLevel(clearScore = true) -> void:
	lives = 5
	if clearScore:
		# 原版失败重试 +0xCC 清零（sub_80A07718 → sub_80A04A8C 重载本关）；
		# 暂停页的 RESTART 是玩家自己重来，分数照留。
		score = 0
	loadLevel(levelIndex)          # 档位 / 球速 / 道具计时由 loadLevel 里的 resetItems() 归零


## 暂停页：场景里的 Pause 子树（Dim / Box / Title / Hl / Opt0..2 / Hint）已经搭好，
## 这里只切显隐、按光标挪高亮框、把当前项的中文说明填进 Hint。
func refreshPause() -> void:
	pauseLayer.visible = state == "pause"
	if not pauseLayer.visible:
		return
	pauseCursor = posmod(pauseCursor, PAUSE_ITEMS.size())
	for i in PAUSE_ITEMS.size():
		var opt: Label = pauseOpts[i]
		opt.text = PAUSE_ITEMS[i]["text"]
		opt.modulate.a = 1.0 if i == pauseCursor else 0.5
	pauseHl.position.y = PAUSE_ROW_TOP + PAUSE_DY * pauseCursor - 1.0
	pauseHint.text = PAUSE_ITEMS[pauseCursor]["hint"]


func digitRect(strip: Vector2, d: int) -> Rect2:
	return Rect2(d * strip.x, 0, strip.x, strip.y)


## 关卡开场提示：进场后约 2 秒叠在场地中央（原版 +0xFAC 倒计时，状态 5 绘制尾部）。
## 两行文字从 cdwz 裁、按原版源 x 偏移左移；关号接在 LEVEL 后面用 9×9 小数字逐位排。
## 原版在这里还先 blit 了一张 +0x358 的小图到 (40,108)，那张图没能在提取资源里对上号
## （宽度应约 160、高 ≤15），重制先不画它，只保留「START / LEVEL n」这两行。
func drawIntro() -> void:
	if introT <= 0.0 or state != "play":
		return
	if cdwzTex != null:
		hud.draw_texture_rect_region(cdwzTex,
			Rect2(INTRO_TEXT_X - INTRO_START_DX, INTRO_START_Y, RESULT_TEXT_W, 13.0),
			Rect2(0, CDWZ_ROW_H * INTRO_ROW_START + 1, RESULT_TEXT_W, 13.0))
		hud.draw_texture_rect_region(cdwzTex,
			Rect2(INTRO_TEXT_X - INTRO_LEVEL_DX, INTRO_LEVEL_Y, RESULT_TEXT_W, 13.0),
			Rect2(0, CDWZ_ROW_H * INTRO_ROW_LEVEL + 1, RESULT_TEXT_W, 13.0))
	if introDigitTex != null:
		var no = str(levelIndex + 1)
		for i in no.length():
			hud.draw_texture_rect_region(introDigitTex,
				Rect2(INTRO_NUM_X + i * DIGIT_SMALL.x, INTRO_LEVEL_Y, DIGIT_SMALL.x, DIGIT_SMALL.y),
				digitRect(DIGIT_SMALL, int(no[i])))


## HUD 数字 + 发射提示。每帧都会被调，所以只在值真的变了时才写节点属性。
func refreshHud() -> void:
	var r: Rect2 = digitRect(DIGIT_A, clampi(lives, 0, 9))
	if hudLives.region_rect != r:
		hudLives.region_rect = r
	var txt = str(maxi(score, 0))
	for i in hudScoreDigits.size():
		var d: Sprite2D = hudScoreDigits[i]
		var on = i < txt.length()
		if d.visible != on:
			d.visible = on
		if on:
			r = digitRect(DIGIT_B, int(txt[i]))
			if d.region_rect != r:
				d.region_rect = r
	var no = clampi(levelIndex + 1, 0, 99)
	# 十位：整数除法就是要丢掉小数
	@warning_ignore("integer_division")
	var tens = digitRect(DIGIT_C, no / 10)
	if hudLevelTens.region_rect != tens:
		hudLevelTens.region_rect = tens
	var ones = digitRect(DIGIT_C, no % 10)
	if hudLevelOnes.region_rect != ones:
		hudLevelOnes.region_rect = ones
	var prompt: bool = ballAttached and state == "play"
	if hudPrompt.visible != prompt:
		hudPrompt.visible = prompt


## 发射：把贴在挡板上的球逐颗甩出去（角度公式在 `ball.gd` 的 `launchFrom()`，
## 分母是 `paddle.width()` 那个**全宽**）。多球时每颗按自己的偏移发，边缘正好 45°。
func launch() -> void:
	var w = paddle.width()
	var vy = BALL_VY * ballSpeedMul
	var any = false
	for b in balls:
		if not b.attached:
			continue
		b.launchFrom(b.position.x - paddle.centerX, w, vy, BALL_VX_MAX, paddle.lastDir)
		any = true
	if any:
		ballAttached = false
		Sfx.play("fire")


## 球：交给 CharacterBody2D 做一次扫掠检测，撞到谁由引擎报，反弹由我们结算。
## 一帧只结算一次碰撞 —— 原版 ball_collide 也是「撞上就停住，下一帧再走」。
## 多球时逐颗来；未发射的球排在挡板上跟着走。
func updateBalls(delta: float) -> void:
	var attachedList: Array[Ball] = []
	for b in balls:
		if b.attached:
			attachedList.append(b)
	for i in attachedList.size():
		var b = attachedList[i]
		var off = (float(i) - (attachedList.size() - 1) * 0.5) * 12.0
		var edge = paddle.halfWidth()
		b.position = Vector2(
			clampf(paddle.centerX + off, edge + FIELD_LEFT, FIELD_RIGHT - edge),
			BOTTOM_Y - PADDLE_H * 0.5 - b.halfH)

	for b: Ball in balls.duplicate():
		if b.attached or not is_instance_valid(b):
			continue
		# 位移和扫掠在 ball.gd 里（它自己知道要乘根节点的 scale）；撞到谁、怎么结算还在这边。
		var col: KinematicCollision2D = b.step(delta, scale)
		if col != null:
			var other: Object = col.get_collider()
			if other is Brick:
				var br = other as Brick
				if b.mode != 3:        # 穿透球（道具 10）不反弹，一路穿过去
					# 用原版的最小重叠轴，不用物理法线（角上差别很大）
					b.bounceOffCell(cellRect(br.cell).get_center(), CELL)
				hitBrick(br, b)
			elif other == paddle:
				bouncePaddle(b)
				Sfx.play("racket")
			else:                      # 左右上三面墙
				b.vel = b.vel.bounce(col.get_normal())
				Sfx.play("wall")
		if is_instance_valid(b) and b.fellBelow(SCREEN.y):
			dropBall(b)

	ballAttached = not attachedList.is_empty()


## 打中一块砖。分派规则照抄 sub_80A084B4 的 12 项跳转表：
##   1       一击碎 +10
##   2 / 10  快球一击碎 +30；慢球只裂（2→10→11）
##   3       一击碎，不加分（钻石）
##   4       钢板，累计 24 点才碎（慢球 1、快球 2），+50
##   5       一击碎，不加分，必定吐一个道具
##   6 / 7 / 8 / 9  半砖半铁：只有「砖」那半边能打碎，+70
## 6/7 是上下分（6 上砖下铁、7 上铁下砖），8/9 是左右分（8 左砖右铁、9 左铁右砖），
## 铁的那半撞上去只弹球不伤砖，跟贴图完全对得上。
func hitBrick(b: Brick, hittingBall: Ball = null) -> void:
	var t = b.type
	# 0 号机关砖：撞上不当场碎，只排进引爆队列（下一帧起连锁），分数等真炸掉时给 +20
	if t == 0:
		enqueueBlast(b.cell)
		return
	# 调试脚本（--crack / --break）没有球，按「慢球 + 左上象限」处理，
	# 这样 2 号砖只会裂不会碎，正好用来核对裂纹贴图。
	var side = 0
	var fast = false
	if hittingBall != null:
		side = hitSide(b, hittingBall)
		# 原版 0x80A08A34 判的是球速标量 `+0x1C >= 0xA00`（也就是没被减速道具削过），
		# 不是向量长度 —— 用长度比任何非零速度都「够快」，会因为恒真而失效。
		fast = ballSpeedMul >= 1.0

	if t == 2 or t == 10:
		if not fast:                        # 慢球只裂，不碎
			var nxt: int = CRACK_NEXT.get(t, 11)
			bricks[b.cell] = nxt
			b.setType(nxt, rectOf(nxt))
			Sfx.play("wall")                   # 原版 0x80A08A70：裂而没碎播 hit_wall
			return
	elif t == 4:
		b.hp += 2 if fast else 1
		if b.hp < BRICK4_HP:
			Sfx.play("wall")                   # 原版 0x80A08A70：钢板挨一下也是闷响
			return
	elif t >= 6 and t <= 9:
		if not sideAllows(t, side):
			Sfx.play("wall")                   # 撞在铁那半边：只有闷响，砖不掉血
			return
	elif t == 5:
		revealStep = 1                    # 原版 0x80A0898C：金砖碎 → +0xAF8 = 1，下层开始浮现

	score += SCORE_OF_TYPE.get(t, 0)
	# 碎砖音分两种：2 号绿砖（含裂纹态 10/11）用 hit_strong，其余用 hit_normal
	Sfx.play("strong" if (t == 2 or t == 10 or t == 11) else "brick")
	breakBrick(b)
	if t == 5:
		stepReveal()                      # 原版：清格后当帧就调一次 sub_80A066B0


## 球撞在格子的哪个象限（原版 0x80A08060 那段算的就是这个）：
## 0 = 左上、1 = 右上、2 = 左下、3 = 右下，bit0 是左右、bit1 是上下。
func hitSide(b: Brick, hittingBall: Ball) -> int:
	var c = cellRect(b.cell).get_center()
	var x = 1 if c.x < hittingBall.position.x - hittingBall.halfW + 1.0 else 0
	var y = 1 if c.y < hittingBall.position.y - hittingBall.halfH + 1.0 else 0
	return y * 2 + x


## 半砖半铁砖只认一个方位：6 从上、7 从下、8 从左、9 从右。
func sideAllows(t: int, side: int) -> bool:
	match t:
		6: return side < 2
		7: return side >= 2
		8: return (side & 1) == 0
		9: return (side & 1) == 1
	return true


## 挡板：按偏移重算角度（和发射同一套公式）。
func bouncePaddle(b: Ball) -> void:
	if b.vel.y <= 0.0:
		return
	var w = paddle.width()
	var offset = b.position.x - paddle.centerX
	var vy = BALL_VY * ballSpeedMul
	b.vel = Vector2(offset * vy * 2.0 / w, -vy)
	b.vel.x = clampf(b.vel.x, -BALL_VX_MAX, BALL_VX_MAX)


# --- 砖块 ---


## 读 frames.json：把 brick.bin 的 68 个组各自第一帧的矩形提出来，按组号顺序排成数组。
## 组号就是 draw_group(..., t) 里的 t，也就是关卡文件里的砖块类型。
func loadFrameTable() -> void:
	var f = FileAccess.open(FRAME_JSON, FileAccess.READ)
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
		var cellBox = Rect2(0, 0, CELL.x, CELL.y)
		if ridx >= 0 and ridx < rects.size():
			var r: Array = rects[ridx]
			cellBox = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
		brickRects.append(cellBox)
		# 同一份数据换个形状给动画用：组号 → 矩形 + 微调偏移
		fxFrames.append({
			"rect": cellBox,
			"off": Vector2(float(frames[0][2]), float(frames[0][3])),
		})
	var anims: Array = sheet["anims"]
	for a in anims:
		fxAnims.append(a)


## 结算动画（WIN / Lose）现在整段烘焙成 result_frames.tres，由 Result/ResultAnim 播放，
## 帧表载入只留砖块的。烘焙脚本：tools/bake_sprites.py（读 frames.json 的 sucessful / failed）。


func rectOf(t: int) -> Rect2:
	if t >= 0 and t < brickRects.size():
		return brickRects[t]
	return Rect2(0, 0, CELL.x, CELL.y)


func playFx(c: Vector2i, t: int, variant = -1) -> void:
	if fx == null:
		return
	var pos = GRID_ORIGIN + Vector2(c.x * CELL.x + 9.0, c.y * CELL.y + 1.0 + FX_Y_ADJUST)
	fx.play(pos, int(FX_VARIANT.get(t, FX_FALLBACK)) if variant < 0 else variant)


func loadLevel(index: int) -> void:
	levelIndex = clampi(index, 0, lv.count() - 1)
	# 背景按关卡分组换（原版 gfx_blit(beijing_[关卡/10], 6, 23)）：
	# Bg 是 AnimatedSprite2D，bg_frames.tres 里的帧号就是背景索引，直接切帧不播。
	if bgSprite != null and bgSprite.sprite_frames != null:
		var last := bgSprite.sprite_frames.get_frame_count("bg") - 1
		# 每 BG_LEVEL_STEP 关换一张背景，整除正好是背景序号
		@warning_ignore("integer_division")
		var bgIndex := clampi(levelIndex / BG_LEVEL_STEP, 0, maxi(last, 0))
		bgSprite.stop()
		bgSprite.frame = bgIndex
		bgBase.color = BG_BASE_COLORS[clampi(bgIndex, 0, BG_BASE_COLORS.size() - 1)]
	for c in brickRoot.get_children():
		c.queue_free()
	bricks.clear()
	brickNodes.clear()
	for b in lv.bricks(levelIndex):
		var c: Vector2i = b["cell"]
		if c.y >= GRID_ROWS:            # 关卡文件 26 行，只用到前 20 行
			continue
		var t: int = b["type"]
		var node = Brick.new()
		node.setup(c, t, GRID_ORIGIN, brickTex, rectOf(t))
		brickRoot.add_child(node)
		bricks[c] = t
		brickNodes[c] = node
	layer2.clear()
	var l2 = lv.layer2(levelIndex)
	for y in range(mini(l2.size(), GRID_ROWS)):
		var row: String = l2[y]
		for x in range(mini(row.length(), GRID_COLS)):
			var ch = row[x]
			if ch == ".":
				continue
			layer2[Vector2i(x, y)] = ch.hex_to_int()
	revealStep = 0
	bricksTotal = remaining()        # 下层也要算进总数（原版装载时就是这么数的）
	blastQueue.clear()
	resetItems()
	resetBall()
	# 开场提示重新计时（原版装载关卡时写 +0xFAC = 0x20，过关进下一关同样）
	introT = INTRO_SECONDS
	if hud != null:
		hud.queue_redraw()


## 重开一颗球：清掉多余球，把 0 号球贴回挡板中心。
## 掉一条命只重置球，挡板档位和球速这些道具状态留着（原版也是同一关内累积）。
func resetBall() -> void:
	for b in balls:
		if is_instance_valid(b):
			b.queue_free()
	balls.clear()
	ballAttached = true
	paddle.resetToCenter()
	ball = newBall(Vector2(paddle.centerX, BOTTOM_Y - PADDLE_H * 0.5 - BALL_R))
	ball.holdOn()


## 造一颗球。节点结构（CircleShape2D / 层 1 / 掩码 6 / z 4 / 贴图）全在 `scene/ball.tscn`，
## 这里只管摆位置、挂进场景、登记到 `balls` 数组。
func newBall(pos: Vector2) -> Ball:
	var nb = BALL_SCENE.instantiate() as Ball
	nb.position = pos
	add_child(nb)
	balls.append(nb)
	return nb


func breakBrick(b: Brick) -> void:
	playFx(b.cell, b.type)
	if not suppressDrops:               # --item=N 时只发指定的，别混进关卡的
		maybeDropItem(b.cell, b.type)
	removeBrick(b.cell, b)


## 把一块砖从网格里拿掉：清字典、断碰撞、销毁节点，最后检查是否过关。
func removeBrick(cell: Vector2i, b: Brick) -> void:
	bricks.erase(cell)
	brickNodes.erase(cell)
	b.collision_layer = 0        # 立刻失去碰撞，不等 queue_free 生效
	b.queue_free()
	if remaining() == 0:
		levelCleared.emit(levelIndex)
		enterResult("win")


## 0 号机关砖：撞上只登记，不当场碎（原版 0x80A08A04 分支调两次 sub_80A08ECC 就跳出）。
## 登记会去重，同一格不会排两次。
func enqueueBlast(cell: Vector2i) -> void:
	if not blastQueue.has(cell):
		blastQueue.append(cell)


## 每帧处理一条引爆（原版 sub_80A08FC0，队列 +0x10F0 每条 12 字节 {x, y, type}）。
## 顺序照原版：先看这格还是不是 0 号砖，是就按半径 1 扩散；然后清格、+20、播大火球。
## 被扩散登记进来的 0 号砖下一帧还会继续扩散，所以成片的机关砖会连锁炸完。
func stepBlast() -> void:
	if blastQueue.is_empty():
		return
	var cell: Vector2i = blastQueue.pop_front()
	if not bricks.has(cell):
		return
	if bricks[cell] == 0:                # 原版：bl=0 才扩散（sub_80A08DA4 半径 1）
		for dy in range(-BLAST_RADIUS, BLAST_RADIUS + 1):
			for dx in range(-BLAST_RADIUS, BLAST_RADIUS + 1):
				var c = Vector2i(cell.x + dx, cell.y + dy)
				if not bricks.has(c):
					continue                 # 空
				if bricks[c] == 4:
					continue                 # 钢板不被引爆
				enqueueBlast(c)
	var t: int = bricks[cell]
	if t == 3:
		maybeDropItem(cell, 3)        # 原版：被炸的是钻石砖就先按掉落表出道具
	score += BLAST_SCORE
	playFx(cell, t, BLAST_VARIANT)
	var node: Brick = brickNodes.get(cell)
	if node != null:
		removeBrick(cell, node)


## 5 号金砖碎掉后，下层（原版 +0xCA0）从中心列向两侧逐列浮上来。
##
## 原版 `sub_80A066B0`：`step = +0xAF8`，每调用一次搬两列——
## 第 0 段地址 `0xC9F + row*12 + 6 + step` 读到的是 `layer2[row][step+5]`，
## 第 1 段 `0xCA1 + row*12 + 6 - step` 是 `layer2[row][7-step]`。
## 所以 step=1 搬列 6（两段重合）、2 搬 7/5、3 搬 8/4 …… 7 搬 12(越界)/0，
## 12 列全覆盖；搬完 `6 < step` 成立，`+0xAF8` 归零。
## 覆盖是**无条件**的——上层有砖也会被顶掉（关 25 那种上下层重叠的关就是这样）。
func stepReveal() -> void:
	if revealStep <= 0:
		return
	var step = revealStep
	# 中线列号（12 列 → 6），整数除法取整
	@warning_ignore("integer_division")
	var mid = GRID_COLS / 2
	var cols = [mid + step - 1, mid + 1 - step]
	for row in range(GRID_ROWS):
		for col in cols:
			if col < 0 or col >= GRID_COLS:
				continue
			var c = Vector2i(col, row)
			if not layer2.has(c):
				continue
			var t: int = layer2[c]
			layer2.erase(c)
			var old: Brick = brickNodes.get(c)
			if old != null:                      # 上层被顶掉：不播特效、不加分、不查掉落
				old.collision_layer = 0
				old.queue_free()
				brickNodes.erase(c)
				bricks.erase(c)
			var node = Brick.new()
			node.setup(c, t, GRID_ORIGIN, brickTex, rectOf(t))
			brickRoot.add_child(node)
			bricks[c] = t
			brickNodes[c] = node
	revealStep += 1
	if mid < step:                               # 原版 slt(6, step) → 归零
		revealStep = 0


## 还剩几块「要打的砖」。原版装载关卡时 `if (t != 4) +0x384++` —— 4 号钢板砖
## 是半永久障碍，不算进过关条件（它 24 下才碎，真要求打完就没人能过关了）。
func remaining() -> int:
	var n = 0
	for c in bricks:
		if bricks[c] != 4:
			n += 1
	# 还没浮上来的下层砖也算数（原版装载时把 +0xCA0 也算进 +0x384，钢板不豁免）。
	# 上层已经有砖的格子原版只数上层，所以这里用 has(c) 跳过。
	for c in layer2:
		if not bricks.has(c):
			n += 1
	return n


## 进入结算：球停住、不再走物理，只推进结算动画等按键。
## 原版在 scene_ingame_step 尾部（0x80A05C10）：+0x1689 = 过关标志、状态 = 15、
## +0x170/+0x174/+0x17C 清零、+0x178 = 步数、+0x180 = 当前步帧数；
## 然后 +0xCC += +0xEC/100（剩余换分）、+0x390++（通关计数）。
func enterResult(kind: String) -> void:
	state = kind
	resultT = 0.0
	resultSel = 0
	resultUiDone = false
	ballAttached = true
	for b in balls:
		if is_instance_valid(b):
			b.vel = Vector2.ZERO
			b.visible = false          # 结算页原版会把球/道具清掉
	autoLaunchT = 0.0
	boostT = 0.0
	clearItems()
	if kind == "win":
		clearedCount += 1
	Sfx.play("win" if kind == "win" else "lose")
	startResultAnim(kind)
	hud.queue_redraw()                 # 开场提示只在 play 画，切走时得重画一次才会清掉
	brickRoot.visible = false          # 结算层自带遮罩，砖墙跟着压暗（原来在 _draw 里关）
	paddle.visible = false             # 原版结算页只留背景 + 数字 + 选项，挡板收起
	refreshResult()


## 开播 WIN / Lose。两条动画烘焙在 result_frames.tres 里（win 11 帧 / fail 11 帧），
## 最后一帧是「全透明」，播到那儿字自然消失，正好对应原版切到选项页那一刻。
func startResultAnim(kind: String) -> void:
	if resultSprite == null or resultSprite.sprite_frames == null:
		return
	if not resultSprite.sprite_frames.has_animation(kind):
		push_warning("game.gd: result_frames.tres 里没有 %s 动画" % kind)
		return
	resultSprite.visible = true
	resultSprite.animation = kind
	resultSprite.frame = 0
	resultSprite.play()


## 定格：直接停在最后一帧（截图钩子用，等价于改造前 resultStep 跳到倒数第二步）。
func resultSpriteJumpEnd() -> void:
	if resultSprite == null or resultSprite.sprite_frames == null:
		return
	resultSprite.stop()
	var last: int = resultSprite.sprite_frames.get_frame_count(resultSprite.animation) - 1
	resultSprite.frame = maxi(last, 0)


func stopResultAnim() -> void:
	if resultSprite == null:
		return
	resultSprite.stop()
	resultSprite.visible = false


## 动画播到最后一帧就算「字清完了，可以出选项菜单」。
func resultDone() -> bool:
	if resultSprite == null or resultSprite.sprite_frames == null:
		return true
	var count := resultSprite.sprite_frames.get_frame_count(resultSprite.animation)
	if count <= 0:
		return true
	return resultSprite.frame >= count - 1


func resultContinue() -> void:
	var kind = state
	var sel = resultSel
	state = "play"
	resultT = 0.0
	resultSel = 0
	resultUiDone = false
	stopResultAnim()
	brickRoot.visible = true
	paddle.visible = true
	if overlay != null:
		overlay.visible = false
	if kind == "win":
		# 先记成绩（原版无论选哪个都会刷新 +0x1E4[关]）
		if Save != null and not noSave:
			Save.finishLevel(levelIndex, score)
		if sel == 0:
			# 选项 0 = NEXT（原版 sub_80A0773C：+0x380 += 1 载入下一关）
			if levelIndex + 1 < lv.count():
				loadLevel(levelIndex + 1)
			else:
				goEnding()            # 打通最后一关 → 结局页（原版这里直接回菜单）
		else:
			goSelect()                # 选项 1 = SAVE（状态 14 回菜单）
	else:
		if Save != null and not noSave:
			Save.failLevel(levelIndex, score)
		if sel == 0:
			restartLevel()            # 选项 0 = RETRY（原版 +0x390 = 5 后重载本关）
		else:
			goSelect()                # 选项 1 = SAVE


func goSelect() -> void:
	var err = get_tree().change_scene_to_file(SELECT_SCENE)
	if err != OK:
		push_error("game.gd: 打不开 %s (%d)" % [SELECT_SCENE, err])


## 全通关：原版最后一关过关选 NEXT 时直接回菜单，这里多插一页结局（ENDING_SCENE）。
func goEnding() -> void:
	var err = get_tree().change_scene_to_file(ENDING_SCENE)
	if err != OK:
		push_error("game.gd: 打不开 %s (%d)" % [ENDING_SCENE, err])


func cellRect(c: Vector2i) -> Rect2:
	return Rect2(GRID_ORIGIN + Vector2(c.x * CELL.x, c.y * CELL.y), CELL)


## 一颗球掉出屏幕：删掉它；**球全掉光才扣命**（原版 +0x390 是剩余球数，掉光才算一次失误）。
func dropBall(b: Ball) -> void:
	balls.erase(b)
	if b == ball:
		ball = null
	b.queue_free()
	if balls.is_empty():
		# 原版 0x80A06204：球全掉光（+0xa98 归零）那一刻才播 die（id 2），
		# 多球时一颗一颗掉不该连成一片「掉球音」。
		Sfx.play("die")
		loseLife()


func loseLife() -> void:
	lives -= 1
	startDie()


## 球全掉光 → 挡板下沉演出：对应原版 0x80A0621C 给挡板置位 0x2000（0x80A0CC60），
## 之后 0x80A0C5C8 每帧把 +0x1C 加一，0x80A0CCA4 按这个计数叠爆炸帧并让 y 往下走。
## 演出期间 state = "die"：砖块和背景留着，道具和计时全停，挡板不参与碰撞。
func startDie() -> void:
	state = "die"
	paddle.beginDie()                 # 计时归零 + 碰撞层关掉
	hud.queue_redraw()                # 开场提示只在 play 画，切走时得重画一次才会清掉


## 演出推进：挡板自己数帧（11 帧 ≈ 0.70s），数完返回 true 就收尾。
func updateDie(delta: float) -> void:
	if paddle.stepDie(delta):
		finishDie()


## 演出收尾：位置回 120/240（原版 0x80A0C62C 的复位，resetBall 里已含）。
func finishDie() -> void:
	paddle.endDie()
	if lives <= 0:
		enterResult("fail")             # 死完才进结算，原版 lose（id 3）也在这时播
		return
	state = "play"
	resetBall()


# --- 道具（原版 20 槽 × 12 字节，0x80A094CC 生成 / 0x80A09514 删除 / 0x80A09534 绘制）---
# 现在一颗道具就是一个 item.tscn 场景节点，挂到 Items 容器下自己下落、自己消失；
# 20 槽上限直接用容器子节点数算，不再维护数组。


## 清空场上道具和道具带来的状态。换关时调；丢一条命**不调**（同一关内累积，和原版一致）。
func resetItems() -> void:
	clearItems()
	paddle.setLevel(PADDLE_LEVEL_DEFAULT)
	paddle.vmax = PADDLE_VMAX_MAX
	ballSpeedMul = 1.0
	autoLaunchT = 0.0
	boostT = 0.0


## 立刻清掉场上的道具（进结算、换关、重打都走这里）。
func clearItems() -> void:
	if itemsRoot == null:
		return
	for it in itemsRoot.get_children():
		it.queue_free()


func itemCount() -> int:
	return itemsRoot.get_child_count() if itemsRoot != null else 0


## 道具自己跑 _physics_process，game 这边不逐帧推它；只要按 state 开关容器的 process_mode，
## 暂停 / 掉球演出 / 结算时道具就一起停住（原版这几种状态也停道具）。
func syncItemsProcess() -> void:
	if itemsRoot == null:
		return
	var want: Node.ProcessMode = Node.PROCESS_MODE_INHERIT if state == "play" \
		else Node.PROCESS_MODE_DISABLED
	if itemsRoot.process_mode != want:
		itemsRoot.process_mode = want


## 按「类型 + 屏幕坐标」放一颗道具（掉落和调试钩子共用）。
## 吃到时的回调走 call_deferred：道具是在 body_entered（物理查询 flush 中）里发的信号，
## 这时直接 add_child 新球/改碰撞会报 "Can't change this state while flushing queries"。
func spawnItemAt(type: int, pos: Vector2) -> void:
	if itemsRoot == null or itemCount() >= ITEM_SLOTS:
		return
	var it = ITEM_SCENE.instantiate()
	it.setup(type)
	it.position = pos
	it.collected.connect(func(t: int) -> void: applyItem.call_deferred(t))
	itemsRoot.add_child(it)


## 破砖时照原版掉落表决定掉不掉。
## 原版只有两条分支会调生成函数 sub_80A094CC：3 号钻石砖碎裂（0x80A0862C）、
## 0 号机关砖触发（0x80A091D8）。所以别的砖型一律不掉。
## 两处都是「遍历 +0xF70 的预置表，按 row/col 匹配当前格，命中后从该条的 4 个候选
## 类型里 |rand| % 4 挑一个」。候选表就是 b.bin 尾段那张（tools/drop_dump.py 导出）。
func maybeDropItem(cell: Vector2i, btype: int) -> void:
	if btype != 3 and btype != 0:
		return
	var types = dropTypesAt(cell)
	if types.is_empty():
		return
	# 位置照原版 brick_hit 下半段（0x80A08620）：x = col*19 + 15.5（半格 9.5 + 格子起点 6），
	# y = row*10 + 33.0。都是**屏幕绝对坐标**，不含 GRID_ORIGIN —— 网格本来就画在 (6,32)，
	# 抵掉之后道具中心正好压在砖块中线上，视觉上就是从砖块位置冒出来往下掉。
	var pos = Vector2(cell.x * CELL.x + CELL.x * 0.5 + 6.0, cell.y * CELL.y + 33.0)
	spawnItemAt(types[randi() % types.size()], pos)


## 本关这一格挂的候选类型；不在表里返回空数组。
func dropTypesAt(cell: Vector2i) -> Array:
	var m: Dictionary = drops.get(levelIndex, {})
	return m.get(cell, [])


## 载入 b.bin 尾段的掉落表。格式：u16 关数 → u32×关数 段偏移 → 每关
## `00 00 01 18 | u16 条数` + 每条 13 字节 `00 00 06 00 | x:u16 | y:u8 |
## 候选类型×4 | row | col`。原始数据里 col 字段比真实列号少 1（关 0 的 8 条
## 逐条对过：+1 后 8/8 命中钻石砖），这里在载入时统一补上。
func loadDrops() -> void:
	var raw = FileAccess.get_file_as_string(DROP_JSON)
	if raw.is_empty():
		push_warning("game.gd: 掉落表缺失 %s，道具将不再掉落" % DROP_JSON)
		return
	var data = JSON.parse_string(raw)
	if typeof(data) != TYPE_DICTIONARY or not data.has("levels"):
		push_warning("game.gd: 掉落表格式异常 %s" % DROP_JSON)
		return
	for l in data["levels"]:
		var m = {}
		for it in l.get("items", []):
			var col: int = int(it["col"]) + 1
			var row: int = int(it["row"])
			if col < 0 or col >= GRID_COLS or row < 0 or row >= GRID_ROWS:
				continue                     # 原表里有少量越界/空格残留，丢掉
			var key = Vector2i(col, row)
			if not m.has(key):
				var arr: Array = []
				for t in it["types"]:
					arr.append(int(t))           # JSON 里是 float，转回 int
				m[key] = arr
		drops[int(l["index"])] = m


## 吃道具由 item.gd 的 `collected` 信号接过来（道具自己判碰撞、自己消失），
## 这里只管让类型生效；原版 0x80A09D24 那套 AABB 相交判断已经交给 Area2D。


## 14 种道具。逐条对应原版 0x80A382F0 那张跳转表（每行注释是原版改的字段）。
func applyItem(t: int) -> void:
	print("[item] 吃到 type=%d（生效前：命=%d 分=%d 挡板档=%d 球速×%.2f 球数=%d）"
		% [t, lives, score, paddle.level, ballSpeedMul, balls.size()])
	match t:
		0:                                  # 多球：+0xA98 复制球，一次两颗，上限 9
			multiBall()
		1:                                  # 挡板升档：ctx->+0x34 += 1，上限 2
			paddle.setLevel(paddle.level + 1)
		2:                                  # 自动发球：+0x14FC = 30 tick（每 7 帧减 1）
			autoLaunchT = 30.0 * 7.0 / FRAME_HZ
		3:                                  # 加一条命：+0x390 += 1
			lives += 1
		4:                                  # 挡板强化：+0x1500 = 15，每 500ms 减 1
			boostT = ITEM_BOOST_TIME
		5:                                  # 减一条命并把球清空：+0x390 -= 1 / +0xA98 = 0
			loseLifeForItem()
		6:                                  # 加分：+0xEC += 20000，结算时 /100 计入
			score += 200
		7:                                  # 球速 +：+0x1C += 0x154
			scaleBallSpeed(BALL_SPEED_STEP)
		8:                                  # 球速 −：+0x1C -= 0x154
			scaleBallSpeed(-BALL_SPEED_STEP)
		9:                                  # 变宽球：半宽 0xA00 / 半高 0x500 / 模式 1
			setBallShape(10.0, 5.0, 1)
		10:                                 # 穿透球：半宽 0x700 / 半高 0x380 / 模式 3
			setBallShape(7.0, 3.5, 3)
		11:                                 # 挡板降档：ctx->+0x34 -= 1，下限 0
			paddle.setLevel(paddle.level - 1)
		12:                                 # 挡板极速 +：ctx->+0x28 += 0xB86
			paddle.vmax = minf(PADDLE_VMAX_MAX, paddle.vmax + PADDLE_VMAX_STEP)
		13:                                 # 挡板极速 −：ctx->+0x28 -= 0xB86
			paddle.vmax = maxf(PADDLE_VMAX_MIN, paddle.vmax - PADDLE_VMAX_STEP)
	var bw = 0.0
	var bm = 0
	if not balls.is_empty():
		bw = balls[0].halfW
		bm = balls[0].mode
	print("[item] 生效后：命=%d 分=%d 挡板档=%d 全宽=%.0f 极速=%.0f 球速×%.2f 球数=%d 球半宽=%.1f 模式=%d"
		% [lives, score, paddle.level, paddle.width(), paddle.vmax, ballSpeedMul,
			balls.size(), bw, bm])


## 道具 7/8/9/10 都是「逐颗球改属性」，原版那两段都是 for(i < +0xA98) 循环。
func setBallShape(w: float, h: float, mode: int) -> void:
	for b in balls:
		b.setSize(w, h)
		b.mode = mode


func scaleBallSpeed(d: float) -> void:
	var old = ballSpeedMul
	ballSpeedMul = clampf(ballSpeedMul + d, BALL_SPEED_MIN, BALL_SPEED_MAX)
	if old <= 0.0:
		return
	var k = ballSpeedMul / old
	for b in balls:
		b.vel *= k


## 道具 0：复制球。原版是 malloc(0x3C) + 拷贝，方向取自随机一颗球再加随机扰动。
func multiBall() -> void:
	if balls.is_empty():
		return
	for n in 2:
		if balls.size() >= 9:
			break
		var src: Ball = balls[randi() % balls.size()]
		var dir = src.vel.normalized()
		if dir == Vector2.ZERO:
			dir = Vector2(0, -1)
		var nb = newBall(src.position)
		nb.attached = false
		nb.vel = dir.rotated(randf_range(-0.6, 0.6)) * maxf(src.vel.length(), BALL_VY * ballSpeedMul)


## 道具 5：扣一条命并清空所有球（原版是 +0x390 -= 1 之后直接 +0xA98 = 0）。
func loseLifeForItem() -> void:
	for b in balls:
		if is_instance_valid(b):
			b.queue_free()
	balls.clear()
	ball = null
	ballAttached = true
	Sfx.play("lose")                          # 原版道具区 0x80A09AC8：减命道具固定播 lose（id 3）
	loseLife()


## 道具 2 / 4 的计时。原版按帧或 500ms 递减，这里统一换秒。
func updateTimers(delta: float) -> void:
	if autoLaunchT > 0.0:
		autoLaunchT -= delta
		if autoLaunchT <= 0.0:
			autoLaunchT = 0.0
			launch()                  # 到期自动发球（原版 0x80A09658 调 launch_ball）
	if boostT > 0.0:
		boostT = maxf(0.0, boostT - delta)
	if paddle.boost != boostT:
		paddle.boost = boostT         # 泛光只在挡板自己那边画，这里负责把剩余秒数抄过去


## 结算画面：UI 全在 `game.tscn` 的 Result 子树里（Dim / Cleared / Score / Stage /
## Hl / Opt0 / Opt1 / Hint），WIN / Lose 那句大字由 Result/ResultAnim 自己播。
## 这里只按状态填字、挪高亮框、切显隐 —— 原来那套 overlay._draw 自绘不要了。
func refreshResult() -> void:
	overlay.visible = state != "play"
	if not overlay.visible:
		return
	# 动画阶段（WIN / 礼花正播）只轻压，否则字被压成灰的、礼花也看不见；
	# 定格后压到 0.62，保证选项读得清。
	var done = resultDone()
	resultUiDone = done
	resultDim.color.a = 0.62 if done else 0.25
	resultCleared.text = str(clearedCount)
	resultScore.text = "SCORE %d" % score
	resultStage.text = "STAGE %d" % (levelIndex + 1)
	resultHint.visible = done
	resultHl.visible = done
	for i in resultOpts.size():
		var opt: Label = resultOpts[i]
		opt.visible = done
		if i == 0:
			opt.text = "NEXT STAGE" if state == "win" else "RESTART"
		opt.modulate.a = 1.0 if i == resultSel else 0.5
	resultHl.position.y = RESULT_ROW_TOP + RESULT_ROW_STEP * resultSel


# --- 自检钩子 ---
# 全部搬到了子节点 `Debug`（script/game_debug.gd）：参数解析、hitTest / dropTestRun /
# blastTest / revealTest / sfxTest / resultTest / autotest / pauseTest、画面演示和截图都在那边。
# 这里只留一个**空方法**当标记：autoload `Shot` 靠 `current_scene.has_method("shotTick")`
# 判断「这个场景自己有截图逻辑」，对局场景要按物理帧截、跟 die / result 状态对齐，所以不走它。
func shotTick() -> void:
	pass


# --- 引擎回调（按 code_design.md §5.1 放最末） ---

func _physics_process(delta: float) -> void:
	refreshHud()
	syncItemsProcess()
	if state == "pause":                # 暂停：什么都不推进
		return
	if state == "die":                  # 挡板爆炸：只推进演出，砖块/道具/球全停
		updateDie(delta)
		return
	if state != "play":
		var prevSel = resultSel
		resultT += delta
		var done = resultDone()
		if done and resultT > RESULT_HOLD:
			# 原版按键：bit0|bit2（左/上）→ 选中 -1 夹 0；bit1|bit3（右/下）→ +1 夹 1
			if Input.is_action_just_pressed("ui_up") or Input.is_action_just_pressed("ui_left"):
				resultSel = maxi(resultSel - 1, 0)
			if Input.is_action_just_pressed("ui_down") or Input.is_action_just_pressed("ui_right"):
				resultSel = mini(resultSel + 1, 1)
			if Input.is_action_just_pressed("launch"):
				resultContinue()
		# 只在「光标挪了」或「动画刚定格该出选项了」时重填一次 UI
		if resultSel != prevSel or (done and not resultUiDone):
			refreshResult()
		return

	paddle.step(delta)
	updateTimers(delta)
	if introT > 0.0:                  # 开场提示：原版 +0xFAC 每帧 -1，钳 0
		introT = maxf(introT - delta, 0.0)
		hud.queue_redraw()
	updateBalls(delta)                # 道具自己走 _physics_process，这里不再逐帧驱动
	stepBlast()                       # 机关砖引爆队列：每帧一条，和原版同节奏
	stepReveal()                      # 金砖碎后的下层浮现：每帧两列（原版主循环里无条件调）
	if Input.is_action_just_pressed("launch"):
		launch()


func _unhandled_input(event: InputEvent) -> void:
	if state == "pause":
		get_viewport().set_input_as_handled()
		if event.is_action_pressed("pause"):
			closePause()
		elif event.is_action_pressed("ui_up"):
			pauseCursor = wrapi(pauseCursor - 1, 0, PAUSE_ITEMS.size())
			refreshPause()
		elif event.is_action_pressed("ui_down"):
			pauseCursor = wrapi(pauseCursor + 1, 0, PAUSE_ITEMS.size())
			refreshPause()
		elif event.is_action_pressed("launch") or event.is_action_pressed("ui_accept"):
			pauseConfirm()
		return
	if state != "play":                 # 结算页里 Esc 也当「继续」，别把玩家推回主菜单
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		openPause()
