# Block Breaker remake 代码设计规范（Code Design Guidelines）

> 本文档是本项目的**唯一编码规范**：手写代码、AI 生成代码、代码审查一律以它为准。
> 目的是让不同时间、不同人（或不同 AI）写出来的代码风格保持一致，降低阅读与维护成本。

| 项目 | 内容 |
| --- | --- |
| 适用项目 | Block Breaker remake（Godot 4.7，GDScript，GL Compatibility，逻辑 240×320 / 输出 480×640） |
| 文档版本 | v1.0 |
| 更新日期 | 2026-12-05 |
| 主要依据 | **boxHead remake 的 `code_design.md`**（同作者项目，命名与顺序直接对齐）+ Godot 官方《GDScript style guide》 |
| 数值依据 | **`docs/code-analysis.md`**——所有原版数值、砖块表、道具跳转表、速度换算的唯一出处 |

> ⚠️ **务必注意**：本文的命名口径**照搬 boxHead 项目**——函数和变量用 camelCase、
> 私有成员**不加** `_` 前缀。这和 Godot 官方 snake_case 相反，但和同作者另一个项目一致，
> 生成或审查代码时**不要**按官方风格去"纠正"成 snake_case。

---

## 目录

- [0. 强制规则速查](#0-强制规则速查写代码前必读)
- [1. 格式规范](#1-格式规范)
- [2. 命名规范](#2-命名规范)
- [3. 类型与静态类型](#3-类型与静态类型)
- [4. 文档注释](#4-文档注释)
- [5. 代码顺序](#5-代码顺序)
- [6. 项目架构设计](#6-项目架构设计)
- [7. 逆向还原的硬规矩](#7-逆向还原的硬规矩本项目核心)
- [8. Godot 最佳实践](#8-godot-最佳实践)
- [9. 自检与调试钩子](#9-自检与调试钩子)
- [10. 提交前审查清单](#10-提交前审查清单)

---

## 0. 强制规则速查（写代码前必读）

| # | 规则 | 备注 |
| --- | --- | --- |
| 1 | 函数、变量、参数、信号用 **camelCase** | 与 boxHead 一致，**不用**官方的 snake_case |
| 2 | 常量 **CONSTANT_CASE**、类名 **PascalCase**、autoload **PascalCase** | 见 §2 |
| 3 | 私有函数 / 变量用 camelCase，**不加** `_` 前缀 | `hitBrick()`、`sprite` |
| 4 | 引擎回调保留 `_` 且**不**算私有：`_ready` / `_process` / `_draw` | 见 §2.1 |
| 5 | 顺序：`常量 → @export → 成员 → @onready → _ready → 自定义函数 → 其它虚函数放最后` | §5 |
| 6 | 变量声明用 `=`，**不写** `:=` | 见 §3.2 |
| 7 | **每个原版数值必须能追到地址**，注释写清 `0x80Axxxxx` 或 `+0xNN` | §7.1，最重要的规矩 |
| 8 | **不引入物理引擎的"行为"**，只用它做碰撞检测 | §7.2 |
| 9 | 坐标一律按**原版像素**（240×320）算，缩放交给根节点 `scale = 2` | §7.3 |
| 10 | 玩家可见文字走 `UI.font()`，不直接取 `ThemeDB.fallback_font` | §8.5 |
| 11 | 缩进 **Tab**、行宽 ≤ 100、**UTF-8 无 BOM** | §1.1 |
| 12 | 注释符号后**必须一个空格**：`# 文字`、`## 文字` | §1.9 |
| 13 | **`.tscn` / `.tres` 里不能写 `#` 注释**，否则整个场景 `Parse Error` | §6.3 |
| 14 | 新增玩法**必须配一条自检钩子**，不能只靠肉眼看 | §9 |
| 15 | 调试钩子一律自动置 `noSave = true`，不许污染存档 | §9.3 |
| 16 | `game/assets/data/*.json` 入库；`*.bin` 与 `extracted/` 不入库 | §6.1 |
| 17 | 玩家可见文案一律走 `I18n.t("key")`，key 登记在 `game/lang/lang.csv` | §8.5 |

---

## 1. 格式规范

### 1.1 文件与编码

- 编码 **UTF-8，无 BOM**。
  > **⚠️ 踩过的坑**：用 PowerShell `Set-Content -Encoding utf8` 改文件会写入 **BOM**，
  > Godot 对 `.tscn` 直接报 `Parse Error: Expected '['`。脚本化改文件务必用
  > `.NET UTF8Encoding($false)`（PowerShell）或 `encoding="utf-8"`（Python，默认无 BOM）。
- 换行：**仓库内存 LF**（`.gitattributes` 未显式设置，靠 `core.autocrlf=true` 自动转换）。
  工作区看到 CRLF 是正常的，**不要**为换行符单独提一次全文件改动——那会把 diff 撑成整文件。
- 文件结尾保留**一个**换行。
- 缩进用 **Tab**，不用空格。混合缩进会让 Godot 报 `Used space character for indentation`。
- 保存前在脚本编辑器内按 `Ctrl + Alt + L` 格式化。

### 1.2 缩进

- 每个代码块比外层多一级缩进。
- 换行的**连续行**用**两级**缩进，与普通代码块区分。
- **例外**：数组、字典、枚举的续行只用**一级**缩进。

```gdscript
# 好：普通连续行用 2 级缩进
var need: int = clampi(level * 2,
		level * 12, 999)

# 好：数组用 1 级缩进
const PADDLE_W_STEPS = [44.0, 52.0, 60.0]
```

### 1.3 空行

- 函数之间空**两行**；函数内部用**一行**分隔逻辑段落。
- 成员声明块内部（`signal` / `const` / `@onready` / `var`）**不空行**，同类连续写。
- 不同类别的成员块之间可以空一行（`const` 块 → `var` 块 → `@onready` 块），
  让"常量"、"运行期状态"和"节点引用"三层分得开。
- `##` 文档注释紧贴它所描述的成员，注释与成员之间不空行。

### 1.4 行宽

- 单行**不超过 100 字符**，尽量控制在 80 以内（本项目大量贴图 rect 常量会超，属可接受的例外，
  但要在右侧注释里写清楚出处，不要靠超长行塞逻辑）。

### 1.5 一行一语句

```gdscript
# 好
if hp <= 0:
	kill()

# 坏
if hp <= 0: kill()
```

唯一例外是三元表达式：`next = "win" if cleared else "fail"`。

### 1.6 多行语句排版

长条件、长表达式用**括号**换行（优于反斜杠），`and` / `or` 放在**续行行首**。

```gdscript
if (
		ball.pos.x > FIELD.position.x
		and ball.pos.x < FIELD.end.x
		and ball.vel.y > 0.0
):
	pass
```

### 1.7 不要多余的括号

```gdscript
# 好
if has_ball():
	return

# 坏
if (has_ball()):
	return
```

### 1.8 布尔运算符

用 `and` / `or` / `not`，不要 `&&` / `||` / `!`。（当前全部脚本已合规，0 处违规。）

### 1.9 注释

- 普通注释 `#`、文档注释 `##`，符号后**必须跟一个空格**。
- 被注释掉的**代码不加空格**：`#print("disabled")`。
- 优先把注释写在**独立一行**；行尾注释只用于很短的说明（如 `const CELL = Vector2(19, 10)  # 砖块格`）。
- 注释用中文，说明**为什么**这么做，而不是复述代码在做什么。
- **数值注释必须能追到出处**（原版地址 / 反汇编函数名 / `docs/code-analysis.md` 的章节）。
  只写"这里 8 是原版经验值"的注释**不合格**。

### 1.10 空白 / 引号 / 数字

- 运算符两侧、逗号后各留一个空格；不要为"对齐"加多余空格。
  > 本项目常量区**允许**用空格对齐右侧注释（`game.gd` 顶部那一大片），
  > 因为那是"参数表"性质的段落，对齐能显著提升可读性。**新增区域可以对齐，但不要为了对齐
  > 去重排已有段落**。
- 字符串默认用**双引号**；仅当能减少转义时才用单引号。
- 浮点数不省略前后 0：写 `0.234`、`13.0`（不写 `.234`、`13.`）。
- 十六进制用小写：`0xff0000`。

### 1.11 尾随逗号

多行数组 / 字典 / 枚举的最后一项**加尾随逗号**（便于 diff 与增删条目）；单行列表**不加**。

---

## 2. 命名规范

### 2.1 总表

| 对象 | 本项目约定 | 示例 | 来源 |
| --- | --- | --- | --- |
| 函数 | **camelCase** | `func spawnItem()` | boxHead（官方为 snake_case） |
| 变量 | **camelCase** | `var ballSpeedMul` | boxHead（官方为 snake_case） |
| 私有函数 / 变量 | **camelCase，不加 `_` 前缀** | `func hitBrick()`、`var sprite` | boxHead（官方为 `_snake_case`） |
| 常量 | **CONSTANT_CASE** | `const BALL_VY = 156.25` | 官方 |
| 类名 `class_name` | **PascalCase** | `class_name Brick` | 官方 |
| 节点名 | **PascalCase** | `Ball`、`Paddle`、`Bricks`、`Hud/Lives` | 沿用现有场景（**唯一与 boxHead 不同**：那边是 camelCase） |
| 枚举名 | **camelCase** | `enum itemType` | boxHead |
| 枚举成员 | **PascalCase** | `itemType.ExtraBall` | boxHead |
| 信号 | **camelCase，过去式** | `signal levelCleared(index: int)` | boxHead |
| Autoload 单例 | **PascalCase** | `Save`、`Bgm`、`UI` | 官方 |
| 脚本 / 场景文件名 | **snake_case** | `brick_fx.gd`、`ending.tscn` | 官方（避免跨平台大小写问题） |
| 资源文件 | **沿用原版命名** | `brick.png`、`chenggong.png` | 原版资源自带 |

> **例外 1 —— 引擎回调必须保留 `_` 前缀**：`_ready`、`_process`、`_physics_process`、
> `_draw`、`_unhandled_input`、`_input`、`_exit_tree`、`_notification`、`_init`。
> 它们由引擎按名字调用，改名即失效。这一条**优先于**"不加 `_` 前缀"。
>
> **例外 2 —— 未使用的参数保留 `_` 前缀**：`func _process(_delta: float)` 里没有用到 `delta`，
> 就叫 `_delta`；这是"我故意不用"的标记，不是私有语义。
>
> **节点名为什么没跟着改成 camelCase**：现有 6 个场景的节点全是 Godot 编辑器默认的 PascalCase
> （`Bricks` / `Paddle` / `WallLeft` / `Hud/Lives`），改名要同时动 `.tscn` 文件和所有 `$路径`、
> `@onready` 声明，动一个漏一个就是运行期 `null`。收益不抵风险，**保持 PascalCase**，
> 新建节点也沿用这个口径。

### 2.2 禁止占用 Godot 内置名（强制）

自定义变量 / 函数**不得**与 Godot 内置属性、方法、常量、信号重名，否则会产生遮蔽（shadowing）
警告，严重时导致运行期行为异常。

常见必须避开的名称（非完整清单）：

- **节点通用**：`name`、`owner`、`process_mode`、`scene_file_path`
- **`Node2D`**：`position`、`global_position`、`rotation`、`scale`、`skew`、`transform`、`zIndex`、`visible`、`modulate`
- **`Control`**：`size`、`pivotOffset`、`focusMode`、`theme`、`text`
- **`CollisionObject2D`**：`collisionLayer`、`collisionMask`
- **`CharacterBody2D`**：`velocity`、`moveAndSlide`、`moveAndCollide`
- **常见方法**：`get`、`set`、`connect`、`call`、`free`、`queueFree`、`duplicate`、`toString`
- **全局函数**：`abs`、`min`、`max`、`clamp`、`lerp`、`randf`、`randi`、`print`、`range`、`sign`、`snapped`

> 本项目已踩过一次：`ball.gd` 里的位置/速度字段命名必须避开 `position` / `velocity`，
> 否则 `moveAndCollide()` 读到的不是你以为的那个值。现在统一用 `pos` / `vel`。
>
> 编辑器出现 "shadowed variable" 或 "shadowed global identifier" 警告，即说明已踩线。

### 2.3 函数参数不得与成员变量同名（强制）

```gdscript
# ❌ 错：参数 speed 遮蔽了成员，读者会以为改的是成员
func setSpeed(speed: float) -> void:
	ballSpeedMul = speed

# ✅ 对：参数名更具体
func setSpeed(mul: float) -> void:
	ballSpeedMul = mul
```

| 场景 | 做法 |
|---|---|
| 参数与成员同名 | 给参数换个更具体的名字（`speed` → `mul`、`pos` → `worldPos`） |
| 参数确实用不到 | 加下划线前缀（`_delta`） |
| 布尔参数 | 用 `is` / `has` / `can` / `from` 开头（`isWin`、`fromItem`） |

### 2.4 单位进名字（本项目约定）

这个项目里同时存在"逻辑像素 / 秒"和"原版像素 / 帧"两套量纲，**变量名必须能看出是哪套**：

| 后缀 | 含义 | 示例 |
| --- | --- | --- |
| 无后缀 + `pos` | 逻辑像素（当前坐标） | `ball.pos` |
| 注释标 px/s | 已换算成每秒 | `paddleVmax = 522.0` |
| `T` | 秒为单位的倒计时 | `boostT`、`autoLaunchT` |
| `Vm` / `Vh` | 定点值 | `ITEM_MAX_Y` |

**换算只允许在常量定义处发生一次**：`const BALL_VY = 10.0 * ORIG_FPS`。
函数体内**不要**再出现 `* 15.625` 这种魔法乘法。

---

## 3. 类型与静态类型

### 3.1 声明策略（本项目约定，与 boxHead 一致）

- **成员变量、函数参数、返回值**：写了类型就写清楚，能写就写。
- **常量**：类型靠右值，写 `const CELL = Vector2(19, 10)`。
- **局部变量**：不写类型、也**不写 `:=`**，直接 `var v = ...`。
  boxHead 明确规定「局部变量可省略类型；不用 `:=` 推断」，两个项目保持同一口径。

```gdscript
# 好：成员显式、局部用 =
var ballSpeedMul: float = 1.0

func spawnItem(idx: int, cell: Vector2i) -> void:
	var slot = freeSlot()
	if slot < 0:
		return
```

### 3.2 具体类型标注

- 数组元素类型：`Array[Ball]`、`Array[Vector2i]`；字典键值类型：`Dictionary[String, int]`。
  **不支持嵌套**，如 `Array[Array[int]]` 是非法的（本项目 `items` / `drops` 因此保持裸 `Array` / `Dictionary`，
  并在注释里写清元素结构）。
- `$路径` 无法被推断类型，必须显式声明：

```gdscript
@onready var paddle: AnimatableBody2D = $Paddle
```

### 3.3 空值安全

- 用 `as` 强转会**静默变 `null`**：拿到结果后必须判空再使用。
- 对象可能已被释放时，先用 `is_instance_valid()` 判断再访问。
- 本项目高频场景：球的碰撞结果、`get_overlapping_bodies()` 的返回值、`Save.high` 越界读取。

```gdscript
for b in paddle.get_overlapping_bodies():
	if not is_instance_valid(b):
		continue
```

### 3.4 建议开启的警告

「项目设置 → Debug → GDScript」（需开启高级设置）中启用：
`UNSAFE_*` 系列、`SHADOWED_VARIABLE`、`SHADOWED_GLOBAL_IDENTIFIER`、`UNUSED_PARAMETER`。
`UNTYPED_DECLARATION` / `INFERRED_DECLARATION` 可以开：本项目局部变量一律 `var x = ...`，
这两条能提示"这里没写类型"。嫌吵就关掉 `UNTYPED_DECLARATION`，但**不要**为了消警告把 `=` 改回 `:=`。

---

## 4. 文档注释

### 4.1 写法

- 文档注释用 `##`，写在**被说明成员的正上方**。
- 脚本头部的类文档注释推荐分三块：**做什么 / 关键设计决策 / 与原版的对应关系**，
  块与块之间用一行空的 `##` 分隔。`game.gd` 和 `brick.gd` 的头部是范例。
- 普通块内注释用 `#`；只有会被导出到编辑器文档的内容才用 `##`。

```gdscript
class_name Brick
extends StaticBody2D

## 一块砖。只负责「占位 + 显示 + 被撞到时报身份」，不含任何物理响应。
##
## 原版砖块根本不是对象，是 DZK_Screen+0xB38 那张 12×20 的字节表（见 docs 3.4.1）。
## 这里把它实体化成一个 StaticBody2D，是为了让球的 move_and_collide() 能直接告诉我们
## 「撞到了哪一格」，反弹方向仍然由 game.gd 按原版的最小重叠轴算。
```

### 4.2 交叉引用

文档注释内用 BBCode 引用其它符号，方便在编辑器里跳转：
`[method hitBrick]`、`[member hp]`、`[signal levelCleared]`、`[Brick]`、`[b]粗体[/b]`。

### 4.3 反汇编引用格式（本项目约定）

引用原版代码时统一写成：

- 函数：`sub_80A0C3E8`（带完整地址，方便 `python tools/dumpfunc.py 0x80A0C3E8 <size>` 复现）
- 结构体字段：`ctx->+0x18`、`ball->+0x1C`
- 表格：`跳转表 0x80A382F0`、`槽数组 0x80A094CC`
- 常量：`0x2166(8550) = 33.4 px/帧`

**例子（合格）**：

```gdscript
const PADDLE_VMAX_MAX = 33.4 * ORIG_FPS   # 上限 0x2166(8550) = 33.4 px/帧 → 522
```

**例子（不合格）**：

```gdscript
const PADDLE_VMAX_MAX = 522.0   # 挡板最大速度
```

---

## 5. 代码顺序

### 5.1 脚本内顺序（本项目约定）

```text
01. class_name（有就写在最前）
02. extends
03. ## 类文档注释
04. signals
05. enums
06. constants
07. @export 变量
08. 普通成员变量（public 在前，private 在后；private **不带** `_`）
09. @onready 变量（节点引用，**放成员之后**）
10. _ready()（或初始化函数 setup()）
11. 自定义函数（public 在前，private 在后）
12. 其它 Godot 内置虚函数 / 回调（放最后）：
      _init / _enter_tree / _process / _physics_process /
      _input / _unhandled_input / _draw / _notification / _exit_tree ……
13. 内部类（inner class）
```

> 顺序与 boxHead 完全一致：**成员在 `@onready` 之前**，`_ready` 之后先写自定义函数、
> 内置虚函数放最后。全部脚本已按此顺序整体重排过。

`game.gd` 只剩两层：**正式逻辑 → 引擎回调**。自检钩子段整体搬到了 `script/game_debug.gd`
（`game.tscn` 里的 `Debug` 节点），`game.gd` 末尾只留一个空体的 `shotTick()` 当标记方法。

```text
正式逻辑  →  引擎回调（_physics_process / _unhandled_input / _draw）
```

- 正式逻辑内部按主题排：音效 → 暂停/重开 → 挡板 → 球 → 砖块 → 关卡 → 结算 → 道具 → 绘制。
  新函数放进语义最近的那一段，**不要**一律追加到 `_ready` 后面。
- 新的自检钩子加到 `game_debug.gd`：解析在 `parseArgs()`、分派在 `runHooks()`、
  函数按「打印型自检 → 画面演示 → 会改状态的流程自检」三段排。别把钩子塞回 `game.gd`。
- 引擎回调一律在最末，顺序按 Godot 生命周期：`_physics_process` → `_unhandled_input` → `_draw`。
>
> ⚠️ 这里和 Godot 官方推荐（`@onready` 紧跟常量）**相反**，是刻意的。

```gdscript
class_name Brick
extends StaticBody2D

## 一块砖。

const CELL = Vector2(19, 10)

var cell = Vector2i.ZERO
var brickType = 0
var hp = 0
var sprite: Sprite2D

@onready var shape: CollisionShape2D = $Shape

# ---- 自定义函数放前面 ----
func setup(c: Vector2i, t: int) -> void:
	pass

func setType(t: int) -> void:
	pass
```

### 5.2 成员变量与局部变量

- 只在单个函数里用到的值，**不要**提成成员变量。
- 局部变量**就近声明**，靠近首次使用处。
- `@onready` 只用于缓存节点引用（它在 `_ready` 之前求值），不要在 `_init` 里用 `$路径`。

### 5.3 常量分组（本项目约定）

`game.gd` 顶部常量按**主题分块**，块与块之间空一行，每块前有 `# --- 主题 ---` 分隔注释：

```text
路径常量（json / 场景 / 贴图）
原版几何（SCREEN / CELL / GRID_* / PADDLE_W ...）
道具（ITEM_* / 槽位 / 掉落）
原版运动参数（FRAME_HZ / ORIG_FPS / VMAX_* / BALL_VY ...）
```

新增常量**放进语义最近的那一块**，不要在图集路径旁边塞速度值。

> ⚠️ **GDScript 常量不能前置引用**：`ORIG_FPS` 必须定义在所有用它换算的常量**之前**。
> 挪动常量位置时先确认依赖顺序，否则启动就 `Parse Error: Identifier not found`。

---

## 6. 项目架构设计

### 6.1 目录结构

```text
Block-Breaker-remake/                 # 仓库根（本文档所在位置）
├── docs/
│   └── code-analysis.md              # 原版逆向文档（数值与规则的唯一依据，94 KB）
├── oldgame/                          # 原版 .app 归档（入库）
├── extracted/                        # 逆向提取产物：asm / res / code.bin（不入库）
├── tools/                            # Python 逆向与构建脚本（入库）
│   ├── level_dump.py                 # 关卡表 → game/assets/data/levels.json
│   ├── drop_dump.py                  # 掉落表 → drops.json
│   ├── bin_table.py                  # 图集切分表（brick.bin / ball.bin / ...）
│   ├── bake_sprites.py               # frames.json → result_win/fail.png + 三份 SpriteFrames(.tres)
│   ├── dumpfunc.py                   # 按地址 dump 反汇编（第二参数是**字节长度**）
│   ├── war_audio.py / s3dtex.py / sprite_probe.py / dingoo_app.py
│   ├── build.ps1                     # 导出打包
│   └── ghidra/Annotate.java          # Ghidra 批量注释
└── game/                             # Godot 工程根（project.godot 所在）
    ├── autoload/                     # 自动加载脚本（和 script/ 平级，不塞在 script 下面）
    │   ├── save.gd                   # autoload Save
    │   ├── i18n.gd                   # autoload I18n
    │   ├── bgm.gd                    # autoload Bgm
    │   ├── ui_font.gd                # autoload UI
    │   ├── sfx_manager.gd            # autoload Sfx
    │   └── screen_shot.gd            # autoload Shot
    ├── lang/                         # 界面文案：lang.csv + 导入生成的 .translation（后者不入库）
    ├── script/                       # 页面/逻辑 .gd，平铺
    │   ├── game.gd                   # class_name Game，对局主逻辑（最大的一个）
    │   ├── game_debug.gd             # game.tscn 的 Debug 节点：自检钩子的解析与执行
    │   ├── ball.gd / paddle.gd / brick.gd / brick_fx.gd / level_data.gd    # 有 class_name
    │   ├── title.gd / menu.gd / select.gd / help.gd / ending.gd # 页面
    │   ├── item.gd                   # 掉落道具（配 scene/item.tscn）
    │   ├── intro_text.gd             # 开场提示「START / LEVEL n」（配 scene/intro_text.tscn，自己计时）
    │   ├── menu_item.gd             # 可复用菜单行（配 scene/menu_item.tscn，悬停 / 左键确认）
    │   └── select_row.gd            # 选关行子场景
    ├── scene/                        # 与 script/ 一一对应的 .tscn
    │                                 # 子场景：ball.tscn / paddle.tscn / item.tscn / intro_text.tscn / select_row.tscn / menu_item.tscn
    ├── assets/
    │   ├── sprite/                   # 51+ png（全部从原版 .s3dtex 转出）+ 三份烘焙 SpriteFrames
    │   │                             #   result_frames / item_frames / bg_frames.tres（tools/bake_sprites.py 生成）
    │   ├── sound/                    # 10 个 wav（16000 Hz 重采样）
    │   └── data/                     # levels.json / frames.json / drops.json（入库）
    └── README.md                     # 工程说明、目录树、调试钩子表
```

规则：

1. **`script/` 与 `scene/` 平铺且同名对应**：`menu.tscn` ↔ `menu.gd`。
   **唯一的例外是 `autoload/`**：它和 `script/` 平级放在工程根下，只装 `project.godot`
   的 `[autoload]` 段真正挂着的脚本；其余（包括 `game_debug.gd` 这种挂在场景里的辅助节点）
   仍放 `script/` 根部。
2. **新脚本放 `script/` 根部**；移动/改名后必须同步更新所有引用
   （`preload` / `load` 的 `res://` 路径、`.tscn` 的 `[ext_resource path]`、
   `project.godot` 的 autoload、`change_scene_to_file` 的字符串）。**`.gd.uid` 边车要一起搬**。
3. `game/assets/data/*.json` **入库**（文本、可 diff）；`game/assets/data/*.bin` 不入库
   （由 `tools/extract_all.ps1` 从 `.app` 重导）。
4. 截图产物 `game/shot_*.png` 不入库（已在 `.gitignore`）。

> **移动文件的标准做法**：改完用
> `godot --headless --path game --import` 跑一遍，确认无 `Parse Error` / `Failed to load`，
> 再跑一次目标场景确认无运行时报错。

### 6.2 复用：不多造基类（本项目约定）

> 与 boxHead 不同，本项目**没有**场景继承体系——各脚本独立，靠 `class_name` + 组合通信。
> 理由是砖块/球/挡板的行为差异太大，抽象出基类反而增加理解成本。

现有可复用的只有两类：

| 复用点 | 做法 |
| --- | --- |
| 页面骨架（title / menu / select / help / ending） | 每个页面独立 `.tscn`（`Node2D` + 根 `scale=2`），脚本各自实现 `_ready` / `_draw`；截图走全局 autoload `Shot`，场景里不用挂节点 |
| 字体 / 字号 | 统一走 `UI.font()` 与 `UI.SIZE_*`，不各自 `load()` |

新增页面时**照 `help.tscn` / `ending.tscn` 复制**（最小骨架），不要从 `game.tscn` 抄。

### 6.3 节点与属性设置（本项目约定）

> **结构固定的节点一律在 `.tscn` 里建；只有运行期才确定数量的才用代码创建。**

| 情况 | 做法 |
|---|---|
| 挡板、砖块根节点、HUD 根节点、相机等固定结构 | **`.tscn` 里创建**，脚本 `@onready` 取引用 |
| 结构固定但**有自己一套绘制/状态**的（挡板） | 单独做成子场景 `paddle.tscn` + `paddle.gd`，`game.tscn` 里 instance 一份 |
| 数量运行期才定、但**自己带状态和生命周期**的东西（球、掉落道具） | 做成独立 `.tscn`，`const XXX_SCENE = preload(...)` + `instantiate()` |
| 数量运行期才定、且只是「一个数字 + 跟着循环走」的东西 | 代码 `create` 也行，但优先看上一行 |

> **子场景（会被别人 instance 的）根节点不要带变换。** `position / rotation / scale` 留在 `.tscn`
> 会触发编辑器的「节点配置警告：建议不要变换场景的根节点」，而且实例化时基本都会被覆盖，
> 属于假信息。正确做法是根节点保持 `(0,0)`、`1.0`，**由实例方（`game.tscn` 里的 instance
> 节点，或代码 instantiate 之后）摆位置**。`paddle.tscn` 就是这么改的：位置写在 `game.tscn`
> 的 `Paddle` 实例上。

```gdscript
# 好：挡板是子场景，绘制（三段拉伸 + 下沉演出）和档位都在 paddle.gd
const PADDLE_SCRIPT = preload("res://script/paddle.gd")   # 用 preload 取类型，不依赖全局类缓存
@onready var paddle: PADDLE_SCRIPT = $Paddle

# 好：球的结构（形状/层/贴图）在 ball.tscn，运行期只管生成和摆位
var b = BALL_SCENE.instantiate() as Ball
b.position = pos
add_child(b)

# 好：道具自己下落、自己消失、自己发信号，整块逻辑留在 item.gd 里
var it = ITEM_SCENE.instantiate()
itemsRoot.add_child(it)
it.setup(type)
```

> 判据是**这块东西有没有自己的一套状态 / 自己长什么样**。球有尺寸、球模式、贴图矩形，
> 每颗都要自绘，还要自己走一帧碰撞、自己算发射角 —— 结构落进 `ball.tscn`，行为落进
> `ball.gd`，`game.gd` 只剩「谁撞到了、撞了怎么算分、什么时候发球」。
> 挡板同理：三段拉伸、三档宽度、移动加速度、掉球下沉 + 爆炸环全在 `paddle.gd`，
> `game.gd` 里面只问 `paddle.centerX` / `paddle.width()`、推 `paddle.step(delta)`。
> 道具同理（自己下落、自己发信号）。
> 反过来，纯数据节点（砖块的 Sprite2D 之类）没必要各开一个场景。

> **界面文字/选项也走节点**：结算页 `Result`、暂停页 `Pause` 的 Dim / 面板 / Label / 高亮框
> 都写在 `game.tscn` 里（固定结构 + 固定位置），脚本只用 `refreshResult()` / `refreshPause()`
> 填字、挪高亮框。别再回到 `_draw` 里 `draw_string` 自绘那一套。

> **⚠️ 场景资源文件里不能写注释。** `.tscn` / `.tres` 是文本资源格式，**不支持 `#` 注释**，
> 写了整个场景报 `Parse Error`。要给某个属性留说明，写到脚本的 `##`、本文档或 `game/README.md`。

### 6.4 单例（Autoload）

当前六个，脚本都在 `game/autoload/`，顺序即 `project.godot` 里的顺序：

| 名字 | 脚本 | 职责 |
| --- | --- | --- |
| `Save` | `autoload/save.gd` | 存档读写：`level` / `high: Array[int]` / `soundOn` / `volume` / `lang`；`finishLevel()` / `bestOf()` / `volDb()` |
| `I18n` | `autoload/i18n.gd` | 界面语言：切 `TranslationServer` 的 locale，`t(key, args)` 取文案，`languageChanged` 通知页面重刷；语言存 `Save.lang` |
| `Bgm` | `autoload/bgm.gd` | 背景音乐播放与音量跟随 |
| `UI` | `autoload/ui_font.gd` | 字体与字号常量 |
| `Sfx` | `autoload/sfx_manager.gd` | 音效：`play(key)` 临时建播放器、播完自毁；`SOUNDS` 9 个音色、每色 7 路并发、`BASE_DB = -6.0` |
| `Shot` | `autoload/screen_shot.gd` | 截图钩子：解析 `--shot=` / `--shotframe=`，跑够帧数存 PNG 后退出；检测到主场景自带 `shotTick()`（`game.gd`）就让开 |

- 单例之间不要强耦合；对外用 `signal` 暴露事件。
- **全局性的调试工具做成 autoload，别往每个场景挂节点**。截图就是这么收口的：以前 title / menu /
  select / help / ending 各挂一个 `Shot` 节点，五份一模一样的配置，加个场景就得记得补一个；
  现在是 autoload `Shot`，场景里零成本。
- **Autoload 的枚举值不是编译期常量**，用它做 key 的表只能写 `var`，不能写 `const`。
- 新增 autoload 时同步改 `project.godot` 的 `[autoload]` 段，并在 `game/README.md` 的目录树里登记。

### 6.5 数据与逻辑分离

- 关卡、帧表、掉落表全部走 `game/assets/data/*.json`，逻辑只读数据、不硬编码分支。
- 目标：**换关卡/换表只改 json 或加导出脚本，不改 `game.gd`**。
- 表结构变了要同步改 `game/assets/data/README.md` 里的字段说明与生成脚本。

### 6.6 信号驱动

- 模块间通信优先用 `signal`。
- 信号名 **camelCase + 过去式**：`levelCleared`、`itemPicked`。
- 在 `_ready()` 里连接；连到节点的信号在节点释放时自动断开，无需手动 `disconnect`。

### 6.7 分组与物理层

- 物理层严格按 `project.godot` 的 `layer_names` 使用，不要凭记忆写数字：

| 位值 | 层号 | 名称 | 谁在用 |
| ---: | ---: | --- | --- |
| 1 | 1 | paddle | 挡板（`AnimatableBody2D`） |
| 2 | 2 | brick | 砖块（`StaticBody2D`） |
| 4 | 3 | ball | 球（`CharacterBody2D`，`motion_mode = FLOATING`） |

- 砖块 `collision_mask = 0`（静态砖不主动检测任何东西）；
- **只有"谁会动"才需要 mask**，静态物一律 0。

---

## 7. 逆向还原的硬规矩（本项目核心）

这一章是 Block Breaker 区别于普通 Godot 项目的地方，**违反它等于放弃"1:1 还原"这个立项前提**。

### 7.1 数值必须有出处（强制）

任何影响手感/判定/计分的数字，注释里必须能追到：

| 类型 | 写法 |
| --- | --- |
| 反汇编常量 | `# 0x2166(8550) = 33.4 px/帧` |
| 结构体字段 | `# ctx->+0x18 = 关卡参数 {44,52,60}` |
| 函数行为 | `# 见 sub_80A0C3E8（paddle_accel）` |
| 表格 | `# 跳转表 0x80A382F0 有 14 项` |
| 图片切分 | `# chenggong.png #18 (0,207,116×46)` |

拿不准就去查：`python tools/dumpfunc.py 0xADDR 0xSIZE`，或翻 `docs/code-analysis.md` 对应章节。

**改数值前先在 `docs/code-analysis.md` 里找到依据**；找不到依据就别改，写成未决问题记在文档里。

### 7.2 物理引擎只做检测，不做响应（强制）

```text
Ball   CharacterBody2D + CircleShape2D(r=5)，motion_mode = FLOATING
       每帧 move_and_collide(vel * dt)，引擎只回答「会撞到谁、法线朝哪」
Paddle AnimatableBody2D，位置每帧直接写 position
Brick  StaticBody2D，纯占位
```

- **不要**换成 `RigidBody2D`：它会自己算反弹、带摩擦和旋转，原版那套数值全部失效。
- **不要**用 `Area2D` 代替：它只报"重叠了"，不报接触点/法线，还得自己再判方向。
- 反弹的"要不要弹、弹多快、碎不碎"全部手写在 `game.gd`，这是设计不是绕路。

### 7.3 坐标系与单位（强制）

- 场景内一切坐标都是**原版像素**（240×320），根节点 `scale = Vector2(2, 2)` 放大到 480×640 的视口。
  **不要**在子节点里写 2 倍坐标。
- 原版速度是 **px/帧**，本项目是 **px/s**：换算系数统一用 `ORIG_FPS = 15.625`（1000/64ms）。
  换算**只在常量定义处做**（`10.0 * ORIG_FPS`），函数体里不许出现魔法系数。
- 8.8 定点值（`0xA00` = 10.0）在注释里写十进制，方便对照。
- 时间量（倒计时）一律用**秒**，变量名带 `T` 后缀（`boostT`、`autoLaunchT`）。

### 7.4 原版没有的东西要标注（强制）

本项目已有若干**刻意补充**的内容（原版不存在）：

| 内容 | 出处 / 理由 |
| --- | --- |
| 全通关结局页 `ending.tscn` | 原版 `sub_80A0773C` 直接回菜单，没有结局画面 |
| 音量滑条 | 原版只有 `+0xC5` 布尔开关 |
| 菜单里的 LEVEL / HELP 两项 | 原版菜单只有 4 项 |

**新增此类内容时，必须**：① 代码注释里写"原版没有，属补充"；② 在 `game/README.md` 的
"与原版的差异"一节登记。**不许**混在原版行为里让人误以为是还原。

---

## 8. Godot 最佳实践

### 8.1 节点引用

- 用 `@onready` + `$路径` 缓存节点引用，不要在 `_process` 里反复 `get_node()`。
- `$路径` 只在父节点**已就绪**（`_ready` 之后）时才可用，`_init` 里不能用。

### 8.2 生命周期与性能

- 不需要每帧更新的节点，用 `set_process(false)` / `set_physics_process(false)` 关掉回调。
- `_process` / `_physics_process` 里避免分配对象（新建 `Vector2(...)`、数组、拼接字符串）——
  本项目球和砖块数量大，这类分配会直接掉帧。
- 计时用 `Timer` 或 `await get_tree().create_timer(秒).timeout`，少用自增计数。
- 本项目物理 tick 是 64 Hz（`FRAME_HZ = 64.0`），**只用于计时**，不参与速度换算。
  改 `project.godot` 的 physics tick 时，先确认没有代码把它当换算系数用。

### 8.3 资源加载

- 固定路径的资源用 `preload()`（编译期加载，路径写错立即报错）。
- 只有运行期才知道路径的才用 `load()`。
- 频繁复用的贴图缓存到成员变量（`brickTex` / `ballTex`）；一类会成批生成的东西（道具、球）做成
  独立 `.tscn`，用 `const X_SCENE = preload(...)` 拿着场景去 `instantiate()`，别每次 `load` 贴图自己画。
- 图集切分、多帧序列这类「数据形状」烘成 `.tres`（`SpriteFrames` / `AtlasTexture`），由 `tools/bake_sprites.py`
  这类脚本生成，运行期不再手工算 rect。
- ⚠️ `preload` 的路径是**硬编码**的：移动资源后务必同步改。

### 8.4 信号连接

```gdscript
func _ready() -> void:
	Bgm.play_track(0)
```

- 优先在代码里 `.connect()`（便于检索），或用编辑器「节点 → 信号」面板。
- ⚠️ **编辑器**里连的信号，方法名写死在 `.tscn` 的 `[connection ... method=...]` 里，改名时必须一起改。
  本项目脚本内基本不用编辑器连信号，保持这个习惯。

### 8.5 绘制与字体

- 本项目不用 `Control` 主题，所有 UI 都在 `_draw()` 里用 `draw_texture_rect_region()` /
  `draw_string()` 手绘，坐标写死（照原版像素）。这是刻意选择：原版 UI 就是贴图拼的，
  用锚点/容器反而对不上位置。
- 字体统一走 `UI.font()`，字号用 `UI.SIZE_HUGE / TITLE / BODY / SMALL / TINY`。
  **直接写 `ThemeDB.fallback_font` 视为违规**（已批量替换过一次，别加回来）。
  想换 ttf 只改 `ui_font.gd` 的 `FONT_PATH` 一处。
- 贴图切分用 `Rect2(x, y, w, h)` 常量，右侧注释写图集名与序号。
- 界面文字统一走 `I18n.t("key")`，key 写在 `game/lang/lang.csv`（表头 `keys,en,zh`），
  中英各一列。**不要在 `.gd` / `.tscn` 里留下玩家看得到的中文或英文句子**——
  `.tscn` 里的 `text` 只是给编辑器看的占位，运行期一律由脚本写回。
  新增文案的流程见 `game/lang/README.md`。原版整图（帮助页 `bzwz.png`、选关横幅）不翻。

### 8.6 安全与健壮性

- 对象可能已被释放时，先用 `is_instance_valid(node)` 判断再访问。
- 节点 `free()` 后读取它的成员**不会报错，但会静默变 `null`**；需要的数据必须在 `free()` **之前**取出。
- `await` 之后要确认目标仍有效，再继续操作。
- 释放节点用 `queue_free()`，不要直接 `free()`。
- 需要下一帧执行用 `call_deferred()`。
- 除法/取模前确认分母不为 0（如空数组、`Save.high` 长度不足）。

---

## 9. 自检与调试钩子

### 9.1 现有钩子

`game` 场景的钩子全部实现在 `script/game_debug.gd`（`game.tscn` 里的 `Debug` 子节点）：
`parseArgs()` 解析参数、`runHooks()` 等 `Game._ready` 跑完再分派。不带钩子参数时该节点
`set_physics_process(false)`，正式对局零开销。`game.gd` 侧只有两个开关：
`noSave`（不写档）、`suppressDrops`（`--item=N` 时不让关卡自带掉落混进来）。

命令格式（`$c` = `Godot_v4.7.2-stable_win64_console.exe`，工作目录 `game/`）：

```powershell
& $c --headless --path . --quit-after 4000 res://scene/title.tscn -- --auto --level=3
```

| 钩子 | 用途 |
| --- | --- |
| `--auto [--level=N] [--clear]` | 自动对局，撞完所有砖后判定过关 |
| `--hittest` | 8 种砖 × 4 方位 × 高速/低速 的撞击判定矩阵 |
| `--droptest` | 挡板加速曲线，打印极速 |
| `--blasttest --level=N` | 炸弹连锁范围 |
| `--revealtest --level=N` | 透视道具 |
| `--sfxtest` | 逐个播放音效 |
| `--resulttest` | 结算页两种状态 |
| `--pausetest` | 暂停冻结 |
| `--shot=<png>` / `--shotframe=N` | 截图（`N` 小于 5 会全黑，用 12–16）。`game` 场景按物理帧计（`Debug._physics_process`），其它场景走 autoload `Shot` 按渲染帧计 |
| `--level=N` / `--result=win\|fail` / `--menusel=N` | 定位截图状态 |

### 9.2 新增玩法必须配自检（强制）

- 新增判定/掉落/连锁/计时类逻辑时，**同一提交内**加一条 `--xxxxxxtest` 钩子：
  在 `script/game_debug.gd` 的 `parseArgs()` 里认参数、在 `runHooks()` 里分派、
  函数按「打印型自检」那一段放。别再加回 `game.gd`。
- 钩子要调 `game` 的东西一律写成 `game.xxx`（`game.gd` 有 `class_name Game`，静态类型能查出来）。
- 自检要打印**可核对的具体数字**（"24 下碎"、"极速 406"、"炸掉 118 块"），不要只打印 `ok`。
- 自检通过后才能删掉临时钩子；长期有价值的钩子保留并登记到 `game/README.md` 的钩子表。

### 9.3 存档隔离（强制）

- **所有**调试开关（`--auto` / `--clear` / `--result*` / `--break=` / 各 `*test`）在解析时
  必须置 `game.noSave = true`（`parseArgs()` 里往字典塞 `a["noSave"] = true`），禁止污染
  `user://block_breaker.cfg`。`Debug` 是子节点，`_ready` 早于 `Game._ready`，所以这个开关
  一定赶在进关之前生效。
- 新增钩子时照抄现有写法，不要省这一行。

---

## 10. 提交前审查清单

- [ ] 命名：函数/变量/参数/信号 camelCase，私有不带 `_`，常量 CONSTANT_CASE，类/autoload PascalCase。
- [ ] 没有与 Godot 内置名（属性 / 方法 / 全局函数）重名，无 shadow 警告。
- [ ] 函数参数没有与成员变量同名。
- [ ] **每个新数值都有出处注释**（地址 / 字段 / 文档章节）。
- [ ] 速度换算只在常量定义处做一次，函数体里没有 `* 15.625` 之类的魔法数。
- [ ] 没有引入 `RigidBody2D` / `Area2D` 的自动物理响应。
- [ ] 坐标按 240×320 计算，没有出现手写的 2 倍坐标。
- [ ] 新增的"原版没有"的内容已在注释和 `game/README.md` 登记。
- [ ] 脚本顺序：`常量 → @export → 成员 → @onready → _ready → 自定义函数 → 其它内置虚函数放最后`。
- [ ] Tab 缩进、行宽 ≤ 100（贴图 rect 例外）、UTF-8 无 BOM、注释符号后有空格。
- [ ] 字体走 `UI.font()`，没有裸 `ThemeDB.fallback_font`。
- [ ] `.tscn` / `.tres` 里**没有 `#` 注释**，且文件**没有 BOM**。
- [ ] 新增玩法已配自检钩子，且调试开关都置了 `noSave = true`。
- [ ] **移动或改名文件后**，所有引用（`preload` / `load` / `.tscn` 的 `[ext_resource]` /
      autoload / `change_scene_to_file`）与 `.gd.uid` 已同步。
- [ ] 跑过 `godot --headless --path game --import`，无 `Parse Error` / `Failed to load`；
      并跑过对应自检与一次 `--auto`，无 `SCRIPT ERROR`。
- [ ] 新增/修改的文件是否需要入库已确认（`shot_*`、`*.bin`、`export_presets.cfg` 不入库）。