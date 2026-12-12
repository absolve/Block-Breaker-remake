# lang — 语言表（CSV + Godot 内置翻译）

做法照 `../Dingoo-Snake-remake/game/lang`：**一份 CSV，Godot 导入成 `.translation`，运行期交给 `TranslationServer`**。
改文案只改 CSV，不用碰代码。

## 文件

```
lang/
├─ lang.csv              语言表本体（表头 keys,en,zh）
├─ lang.en.translation   导入生成的英文翻译（别手改，.gitignore 已排除）
├─ lang.zh.translation   导入生成的中文翻译（同上）
└─ README.md             本说明
```

`lang.csv` 第一列是键名（点分层级，比如 `menu.start`），后面每列一种语言，
表头就是 locale 代码（`en` / `zh`）。带占位符的条目按 GDScript 的 `%` 格式化：
表里写 `分数 %d`，代码里 `I18n.t("game.result.score", [score])`。

CSV 里有逗号、引号的文案要用双引号包起来，内部引号写成两个（标准 CSV 规则）。
文件存成 UTF-8、不带 BOM。

## 工程里怎么登记

`project.godot` 的 `[internationalization]` 段：

```ini
[internationalization]

locale/translations=PackedStringArray("res://lang/lang.en.translation", "res://lang/lang.zh.translation")
locale/fallback="zh"
locale/test="zh"
```

CSV 第一次被 Godot 导入时会自动生成两个 `.translation`，路径必须和上面一致。
新克隆的仓库第一次打开工程会自动重跑导入；命令行下就是 `--headless --path game --import`。

## 代码里怎么用

```gdscript
I18n.t("menu.start")                 # 取当前语言文案
I18n.t("game.result.score", [score]) # 填 %d 占位符
I18n.langName()                      # 当前语言的自称（"中文" / "English"）
I18n.toggleLang()                    # 中 ⇄ 英
I18n.setLang("en")                   # 指定语言（TranslationServer.set_locale + 写存档 + 发信号）
I18n.languageChanged.connect(fn)     # 手动写文字的页面接这个信号重刷
```

语言存在**本作原有的** `user://block_breaker.cfg` 的 `[settings] lang`（`Save.lang`），
没有像参考工程那样另开 `settings.cfg`，免得存档散成两份。
`I18n.t()` 查不到就原样返回键名，一眼能看出漏翻；`locale/fallback="zh"` 保证英文缺条时回退中文。

菜单里切语言：光标停在 LANGUAGE 行按 ← →（或 SPACE），立即生效并存盘。
截图 / 对拍时可以用 `--lang=en` 临时覆盖，不写存档。

## 加一门语言

1. 在 `lang.csv` 末尾加一列，表头写 locale（比如 `jp`），逐行补译文
2. Godot 重新导入，生成 `lang.jp.translation`
3. 在 `project.godot` 的 `locale/translations` 里加上 `"res://lang/lang.jp.translation"`
4. 在 `autoload/i18n.gd` 的 `LANGS` / `LANG_NAMES` 里登记 `"jp"` / `"日本語"`

界面代码不用动，`toggleLang()` 会按 `LANGS` 顺序轮换。

## 文案键一览

| 键 | 用途 |
| --- | --- |
| `title.press` / `title.build` | 标题页「按 SPACE」、右下角版本标识 |
| `menu.start` / `continue` / `level` / `help` / `sound` / `language` / `quit` | 主菜单 7 项 |
| `menu.on` / `menu.off` | SOUND 行的开 / 关后缀 |
| `menu.hint.*` | 7 项各自底部那行说明 |
| `menu.volume` | SOUND 行的音量说明（`%d` = 当前档 0~10） |
| `menu.tip` | 主菜单底部按键提示 |
| `select.tip` | 选关页底部按键提示（`CHOOSE GATE` / `World n` 是原版贴图，不进表） |
| `game.prompt` | 待发射时挡板上方的按键提示 |
| `game.pause` | 暂停页标题 |
| `game.pause.*` / `game.pause.hint.*` | 暂停三项及其说明 |
| `game.result.*` | 结算页 `SCORE %d` / `STAGE %d` / 两个选项 / 按键提示 |
| `ending.title` / `stages` / `score` / `press` | 结局页四行（`%d`） |
| `help.tip` | 帮助页返回提示（正文是原版贴图 `bzwz.png`，整页不翻） |