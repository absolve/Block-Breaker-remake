# 工具与格式说明

这个目录放的是"把老游戏拆开"的工具链：解析容器、解资源、反汇编取逻辑。
目标是把 `oldgame/Block Breaker (English).app` 拆成能在 Godot 里重建的东西。

依赖：Python 3.10+，`pillow`、`capstone`（你机器上都装好了）。Ghidra 另算，见 `ghidra/README.md`。

## 1. 这个 .app 是什么

丁果 A320 的原生程序，跑在 Ingenic JZ4740（MIPS32 **小端**）上。文件不是 ELF，
是厂家自己的 `CCDL` 容器：头部给出段表，`RAWD` 段就是整块被载入内存的代码镜像，
资源包则按 0x10000 对齐塞在镜像后面。

已确认的关键参数（后面写反汇编器、Ghidra 导入都要用）：

| 项 | 值 |
| --- | --- |
| 载入基址 | `0x80A00000` |
| 程序入口 | `0x80A00310` |
| 导出函数 | `getext` @ `0x80A003F4`、`AppMain` @ `0x80A0040C` |
| 代码镜像 | `0xA10 .. 0x3F778`，共 `0x3ED68` 字节 |
| 屏幕 | **竖屏 240 × 320**（`casing.s3dtex` / `splashbg.s3dtex` 正好是这个尺寸） |

## 2. 工具

| 脚本 | 作用 |
| --- | --- |
| `dingoo_app.py` | 解析 CCDL 头、导出 `code.bin`、拆出所有 pak 里的文件 |
| `s3dtex.py` | `.s3dtex` 纹理 → PNG（16bpp RGB565 / 8bpp 调色板两种都支持） |
| `war_audio.py` | `.war` 音频 → WAV（4bit IMA ADPCM，单声道） |
| `s2d_dis.py` | MIPS32 反汇编、函数表、字符串表、交叉引用 |
| `bin_dump.py` | 那堆小 `.bin` 数据表的查看器 |
| `bin_table.py` | `*.bin` **帧表**（图集切分表）解析器：rect 表 + 动画组 + 碎裂序列，`--json` 导出 `game/assets/data/frames.json` |
| `level_dump.py` | `b.bin` 关卡数据 → 文本网格 / 统计（51 关，格式见 3.6） |
| `drop_dump.py` | `b.bin` 尾段掉落表解析：每关「格 + 4 个候选道具类型」，`--json` 导出 `game/assets/data/drops.json`，`-l 0 3` 看明细 |
| `dumpfunc.py` | 按地址区间从 `disasm.asm` 里抠出单个函数的反汇编，`python dumpfunc.py 0x80A050A0 0x2B0` |
| `statedump.py` | 扫全代码里所有写 `+0xD8`（目标状态）的常量，重建状态跳转图。只认「`sw $reg, 0xd8` 前最近一次给该 reg 赋常量」，所以状态值经寄存器传参的路径会漏（例如 97 暂停、17 过关后），遇到空档用 `dumpfunc.py` 单看函数体 |
| `sprite_probe.py` | 贴图核对：`zoom` 放大、`sheet` 拼对照表、`rows` 按行量包围盒、`cols` 找词块边界（见 3.7） |
| `extract_all.ps1` | 上面全部跑一遍 |
| `ghidra/` | Ghidra 导入参数 + 初始化脚本 |

一键：

```powershell
.\tools\extract_all.ps1
```

单步（按需）：

```powershell
py -3 tools\dingoo_app.py info   "oldgame\Block Breaker (English).app"
py -3 tools\dingoo_app.py unpack "oldgame\Block Breaker (English).app" -o extracted
py -3 tools\s3dtex.py extracted\res\pak_0x250000 -o extracted\png\pak1
py -3 tools\war_audio.py extracted\res\pak_0x250000 -o extracted\wav --rate 11025
py -3 tools\s2d_dis.py asm --app "oldgame\Block Breaker (English).app" -o extracted\asm
py -3 tools\s2d_dis.py xref 0x80a37d70 --app "oldgame\Block Breaker (English).app"
py -3 tools\s2d_dis.py around 0x80a14d78 --app "oldgame\Block Breaker (English).app" -n 60
```

产物：

```
extracted/
  code.bin              MIPS 镜像，基址 0x80A00000
  res/pak_0x050000/     66 个原始文件（48 纹理 / 10 音频 / 8 bin）
  res/pak_0x250000/     70 个原始文件（51 纹理 / 10 音频 / 9 bin）
  png/pak_*/            转换后的 PNG（带 color key 透明）
  wav/pak_*/            转换后的 WAV
  asm/disasm.asm        带函数标签、字符串注释的反汇编
  asm/functions.csv     函数地址/大小/文件偏移
  asm/strings.csv       字符串地址表
  asm/string_xrefs.csv  谁引用了哪个字符串
```

两个 pak 内容不完全一样：`0x050000` 像是较早/变体的一版（少了 `basefont.bin`、`gamelogo`、
`menuui`、`item1`，部分贴图尺寸也不同），`0x250000` 是完整那份。重建时以 pak1 为准。

## 3. 格式细节（逆向结果）

### 3.1 CCDL 容器

```
0x00  char magic[4]   "CCDL"
0x04  u32  version    0x00010000
0x08  u32  flags      0x00020001
0x0C  u32  section_count
0x20  section[count]，每项 0x20 字节
      char name[4]    "IMPT" 导入表 / "EXPT" 导出表 / "RAWD" 代码+数据
      u32  type
      u32  offset
      u32  size
```

`IMPT` 是引擎 API 的跳转表（`0x80A000A0` 起，每项 12 字节：`u16 0x0002 / u32 目标 / u32 ?`），
`EXPT` 是导出函数表（本作只有 `getext` 和 `AppMain`）。

### 3.2 资源包（pak）

紧跟在 `RAWD` 之后，按 0x10000 对齐：

```
u16  count
count × { char name[0x20]; u32 offset }   offset 相对本包起点
文件数据区（第一条记录紧贴表尾）
```

工具是靠"名字可打印 + 第一条 offset 正好等于表长"自动认出 pak 的，所以换别的丁果游戏也通用。

### 3.3 .s3dtex 纹理

```
u16 version   1 = 8bpp 调色板, 2 = 16bpp RGB565
u16 flags     0x0001/0x4001/0x0003/0x4003（用途未确认，与像素格式无关）
u32 width
u32 height
u32 extra     多为 -1 或"子图/帧数"，语义未确认
version 2: width*height 个 u16 RGB565（行优先）
version 1: 256 个 u16 RGB565 调色板 + width*height 个 u8 索引
```

校验方式：`16 + w*h*2`（或 `16 + 512 + w*h`）与文件大小完全相等，两个包里 99 张贴图全部对得上
（唯一例外是每个 pak 的最后一张 `xzgk_a.s3dtex`，它的长度要靠包尾推出，工具会按 0xFF 填充裁掉）。

透明色是 color key，不是 alpha 通道；各图取值不同（`brick` 是 `0x0007`、`ball` 是 `0x0005`、
`casing` 是 `0x000E`）。默认 `auto` 取像素 (0,0) 当 key，但对 `casing` 这类 (0,0) 落在圆角上的图会失败
（整块场地被当成不透明紫色，盖住背景）——改用 `--key freq`（取出现次数最多的颜色）即可，
`casing` 用两种写法结果一致，透明洞都是 `x6..233 / y23..296`：

```
python tools\s3dtex.py extracted\res\pak_0x250000\casing.s3dtex -o game\assets\sprite\casing.png --key freq
```

`--key none` 输出不透明 RGB。仍然要大字纯色未抠的还有 `casing_a`（键 `0x00006a`）、
`shuzi_d/e`、`ksks`、`suo`，做菜单/结算界面时再逐张处理。

### 3.4 .war 音频

裸数据、无文件头，4bit IMA/DVI ADPCM 单声道。三条依据：

1. 二进制 `0x38ed8` 处躺着一份完整的 89 项 IMA step table（int32）；
2. 每个 `.war` 的 nibble 直方图是 IMA 的典型分布（0~3、8~11 高频，12~15 几乎为零）；
3. 解码后包络有明显起音和衰减，是真实音效/音乐，不是噪声。

**采样率不在文件里**，引擎播放时固定。按 22050 解，`title.war` 约 4.9 秒、`win/lose` 约 0.9 秒、
打击音效 20~160 毫秒——尺寸上说得通，但仍建议自己在机器上听一遍：

```powershell
py -3 tools\war_audio.py extracted\res\pak_0x250000\title.war -o test.wav --rate 11025
```

如果 11025 那版才不显慢/不显快，就把 `extract_all.ps1` 里的 `--rate` 改掉。

### 3.5 小 .bin 数据表（帧表，已完全解出）

`ball/racket/brick/item/failed/sucessful.bin` 结构一致，**就是图集切分表**：

```
u8   version          实测恒 1
u8   未知             实测 0
u8   rectCount
rect[rectCount]       4 字节/条，顺序 {x, y, w, h}
u8   groupCount       组号 = draw_group() 的第 7 参 = 砖块/道具/球皮的类型
每组：
     u8   pad         实测恒 1（读了丢弃）
     u8   unknown[5]  实测全 0
     u8   frameCount
     frame[]          4 字节/条 {rectIndex, flags, dx, dy}，dx/dy 有符号偏移，flags bit0/1 = 水平/垂直翻转
u8   animCount
每个动画： u8 len, len 组 {u8 group, u8 1}
```

**坑**：头是 3 字节，不是 4。以前按 4 字节对齐解析，会把整张表错位一格，
拼出「首字节是 y、字段是 `{y,w,h,x}`」的假象——y 其实一直明写在记录里。

```
python tools\bin_table.py                       # 打印六张表的组表
python tools\bin_table.py --json                # 顺带导出 game/assets/data/frames.json
python tools\bin_table.py --tile brick 3        # 查 brick 第 3 组用哪个矩形
```

`SHEETS` 现在是 `brick / ball / racket / item / sucessful / failed`，后两张是结算用的
`chenggong`（WIN）与 `shibai`（Lose）：它们同样是「版本 1 + 3 字节头」的同构表，
但对应图集是**同一个词的多档大小平铺**（WIN 是底部 2×2 四个 116×46），取一个词条就够。

已确认的结论：

- `brick.bin`：63 条 rect、68 组、6 套碎裂动画。前 12 组就是砖块类型 0..11
  （组 0 → (76,0)、组 1 → (0,0)、组 2 → (19,0)…），类型 2→10→11 是绿砖的三段裂纹，
  这是「组号=类型号、无偏移」最硬的旁证。
- `ball.bin`：6 条 rect、6 组，组 → rect 是 `2/3/1/0/2/2`（球不按顺序放帧，组 3 才是正面球）。
- `racket.bin`：15 条 rect、16 组；组 3/4/5 → 左帽 16×11、中段 20×11、右帽 16×11；组 8..14 是挡板碎裂动画。
- `item.bin`：15 条 rect、14 组，全是 20×19 的道具图标。

`str.bin` 是文本表：开头一段 u16 像是每字符宽度（15,15,15,15,14,4,5,10...），
后面是位打包的文本数据，尚未解码。菜单里其实是中文（`menuui.s3dtex` 上直接写着
"1—10关 / 11—20关 / 高分榜"），说明所谓 English 版主要改的是 UI 文案。

### 3.6 `b.bin` 关卡数据（不是精灵表！）

`b.bin` 是**关卡数据**，由 `0x80A0A148(screen, levelIndex)` 从 `.\res\b.bin` 读入。
所有多字节字段是**大端**（和其它 bin 相反）。

```
u16 version = 2
u32 end_of_levels + 10
u32 file_size - 10
u16 level_count = 51
u32 table[level_count]        累计结束偏移，相对 base
base = 12 + 4*count = 216
单关 634 字节:
  u16 0 | u16 12 (列) | u16 26 (行) | u16 0x10 | u16 0x08
  12*26 个 2 字节单元格 {A, B}:  A=上层砖(0xFF空, 0x00..0x09类型), B=下层砖(同一套编码, 5 号金砖碎后浮现)
  1 字节 0xFF 对齐
```

`python tools/level_dump.py` 可直接列出 51 关的砖块数/类型分布，`-l 0 3` 打印网格。

尾段 `[32550, 38964)` 的 6414 字节是**道具掉落表**（和前面相反，字段是**小端**）：

```
u16 count = 51
u32 offsets[count]           每关段末偏移，相对数据起点
数据起点 = 2 + 4*count = 206
每关: {00 00 01 18} | u16 条数 N | N × 13 字节
记录: 00 00 06 00 | x:u16 LE | y:u8 | 候选类型 ×4 | row | col
```

`x/y` 按 16×8 步进（`x = 16*col+7`、`y = 8*row+3`），是移植前的坐标，只有 `row/col` 能用；
原始数据里 **col 比真实列号少 1**。`python tools/drop_dump.py` 做解析与核对，
`-l 0` 看单关明细，`--json` 重写 `game/assets/data/drops.json`。

**尾段解析完就到底了**，`b.bin` 没有更多数据。剩下两块和网格有关的运行时结构不在文件里，
在 `DZK_Screen` 实例上（`docs/code-analysis.md` 3.4.4 有完整读法）：

| 地址 | 结构 | 用途 |
| --- | --- | --- |
| `+0xB38` | 360 字节 = 12×20 | 砖块类型网格，`-1` = 空 |
| `+0xCA0` | 360 字节 | 下层砖网格（5 号金砖碎后从中心向两侧逐列搬上来，`sub_80A066B0`） |
| `+0xE08` | 360 字节 | 每格耐久，只有 4 号钢板用（24 点） |
| `+0x10E8` / `+0x10EC` / `+0x10F0` | 索引 + **12 字节/条**数组（86 条，`memset 0x40C`） | 0 号机关砖的引爆队列，`{x:i32, y:i32, type:i32}` |

## 4. 建议的推进顺序

1. **先跑通还原**：`title.war` 和几张贴图拿出来，确认色彩和时长没有系统性偏差（这一步只要听/看一眼）。
2. **把 UI 贴图切图**：`brick.s3dtex` 是 209×135 的整张图集，砖块、道具、数字、爆炸都在里面，
   切图规则要去 `brick.bin` 的对表里找，或者直接在 Godot 里手工 AtlasTexture。
3. **进 Ghidra 啃 `Brick::DZK_Screen`**：关卡数据、砖块属性、道具效果都在这个类里，
   配合 `string_xrefs.csv` 能很快摸到资源加载和音效触发的入口。
4. **神隐资源**：`explosion_bricks` / `timeface` / `menu` / `ingameui` / `Number` / `Characters1`
   这些名字在代码里被引用，但 pak 里没有对应文件——说明是没做完或被删掉的资源，
   写文档时别把它们当成缺失。

> `extracted/` 里是原游戏的素材和代码，别提交进仓库：建议在 `.gitignore` 加一行 `extracted/`
> （这个文件我没动，你自己决定要不要加）。