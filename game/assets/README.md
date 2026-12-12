# assets —— 从原版 `.app` 提取出来的素材

这里的文件全部由 `../tools/extract_all.ps1` 从原版 `oldgame/Block Breaker (English).app` 生成，
源包是文件里的第二个 pak（`@0x250000`，完整版），提取产物本体留在仓库根的 `extracted/`（已 gitignore），
本目录是挑出来、要进工程的那一份副本。

**唯一例外是 `font/`**：那份 ttf 不是原版提取物，是从 BoxHead 重制工程借来的开源字体。

## 目录

| 目录 | 内容 | 数量 |
| --- | --- | --- |
| `sprite/` | `.s3dtex` 转出来的 PNG | 51 |
| `sound/` | `.war` 解码出来的 WAV（IMA ADPCM → 22050Hz 单声道） | 10 |
| `font/` | `AlibabaPuHuiTi-3-85-Bold.ttf`（阿里巴巴普惠体 3.0 85 Bold，免费商用；**不是原版提取物**，是从 BoxHead 重制工程借来的系统字体，文件名不改） | 1 |
| `data/` | 原包里的表数据 `.bin`，暂未解析，留着做关卡/文字还原（**不入库**，重跑 `extract_all.ps1` 即可） | 9 |

## 贴图口径

- 原图是 8bpp 调色板 / 16bpp RGB565，**没有 alpha 通道**；透明靠 color key 实现，
  提取时按像素 `(0,0)` 取色做 key，所以边缘可能是硬边、个别图（如 `casing`）色键取到黑框。
  需要重做时用 `python tools/s3dtex.py <file> --key freq`。
- 单张图常是**图集**，不是单个精灵。实际切分尺寸在原包的 `.bin` 表里（`brick.bin`、`ball.bin`、
  `racket.bin`、`item.bin` 等），字段含义见 `../tools/README.md`。
- 尺寸即原机像素，工程里统一按 **2 倍** 使用（240x320 → 480x640），不要做非整数缩放。

## 关键图

- `casing.png` / `casing_a.png`（240x320）：机身外壳，整屏底框
- `splashbg.png`（240x320）：标题画面
- `brick.png`（209x135）：砖块 + 道具 + 数字 + 爆炸的合集图集
- `item.png`（370x22）：道具条；`item1.png`（140x38）：道具说明
- `menuui.png`（190x225）：关卡选择；`chenggong/shibai.png`：过关/失败
- `racket.png`（90x38）球板、`ball.png`（59x12）球、`gunzi.png` 发射器
- `bjkuang_b.png`（90x89）：开场提示 / 结算页的外框。**只有上下两组「黑-白-黑」双线，
  中间 y=12..76 全是色键（紫色），所以横向拼两段就是一个 180 宽的空心框**，
  缩略图里容易当成一条横线漏掉

## 音频

`die fire hit_normal hit_racket hit_strong hit_wall item lose title win`，共 10 个。
采样率不在文件里，按 22050 解；若听起来偏高/偏低，用 `python tools/war_audio.py <file> --rate 16000` 之类重跑。

## 注意

代码里引用过但两个 pak 里都不存在的资源：`explosion_bricks`、`timeface`、`menu`、`ingameui`、
`Number`、`Characters1`、`4_1` —— 原版没做完或后期删掉了，重制时得自己补或找替代。