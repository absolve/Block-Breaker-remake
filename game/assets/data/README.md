# data —— 原版表数据（不入库）

这里的 `.bin` 是原版 pak 里的表数据，直接从 `.app` 解出来的原始格式，**不提交到仓库**
（`.gitignore` 里是 `game/assets/data/*.bin`）。

想重新生成，在仓库根跑：

```powershell
powershell -ExecutionPolicy Bypass -File tools\extract_all.ps1
```

跑完会自动把 pak 里的 `.bin` 拷到本目录。手写一份也行：

```powershell
python tools\dingoo_app.py unpack "oldgame\Block Breaker (English).app" --out extracted
Copy-Item extracted\res\pak_0x250000\*.bin game\assets\data\ -Force
```

## 文件

| 文件 | 推测用途 |
| --- | --- |
| `b.bin` | 最大的一份（38KB），疑似关卡布局 |
| `brick.bin` | 砖块图集切分表（6 条记录，`[type, w, h, ?]` 形式） |
| `ball.bin` | 球的帧/尺寸 |
| `racket.bin` | 球板的分段尺寸 |
| `item.bin` | 道具条图集 |
| `basefont.bin` | 字模参数 |
| `str.bin` | 文字：开头一段 u16 疑似每字符宽度，后面位打包文本，**未解码** |
| `failed.bin` / `sucessful.bin` | 失败/过关界面参数 |

## 约定

这些是**中间产物**。真正进工程的是解析后的文本资源，格式定为 JSON 或 `.tres`
（例如 `atlas.json`、`levels.json`、`strings.json`），到那时把 `.bin` 全部删掉也不影响工程运行。
字段含义见 `../../../tools/README.md`。