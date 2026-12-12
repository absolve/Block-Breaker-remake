extends Node

## 界面语言（autoload 名 `I18n`）。
##
## 文案表在 `lang/lang.csv`（表头 `keys,en,zh`）。CSV 导入时 Godot 会按列生成
## `lang/lang.en.translation` / `lang/lang.zh.translation`，工程设置里登记过那两份，
## 所以运行期只做两件事：切 `TranslationServer` 的 locale、发 `languageChanged`
## 让当前页面重刷一遍字。
##
## 做法照 `Dingoo-Snake-remake` 的同名 autoload，差别只有一处：
## 语言存在本作原有的 `block_breaker.cfg`（`Save.lang`）里，不再单开 settings.cfg，
## 免得存档散成两个文件。

signal languageChanged(lang: String)

const LANGS: Array[String] = ["zh", "en"]
const LANG_NAMES = {"zh": "中文", "en": "English"}
const DEFAULT_LANG = "zh"


var currentLang: String = DEFAULT_LANG


func _ready() -> void:
	# 只应用存档里的语言，不回写：启动时没必要动存档。
	# `--lang=en` 是给截图 / 对拍用的临时覆盖，同样不写盘（同 Shot 那套钩子）。
	var l: String = Save.lang
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			l = a.get_slice("=", 1)
	setLang(l, false)


## 切语言。`persist = true` 时同步写进存档；语言真的变了才发信号。
func setLang(lang: String, persist := true) -> void:
	var l: String = normalize(lang)
	var changed: bool = l != currentLang
	currentLang = l
	TranslationServer.set_locale(l)
	if persist:
		Save.lang = l
		Save.saveToDisk()
	if changed:
		languageChanged.emit(l)


## 在 LANGS 里往后轮一个（菜单里左右键用）。
func toggleLang() -> void:
	setLang(LANGS[(LANGS.find(currentLang) + 1) % LANGS.size()])


## 当前语言的名字（"中文" / "English"），菜单里直接显示。
func langName() -> String:
	return LANG_NAMES.get(currentLang, currentLang)


## 取一条翻译：`t("menu.start")`；带参数写 `t("game.result.score", [score])`。
## 表里没有的 key 原样返回，方便边加界面边补表。
func t(key: String, args: Array = []) -> String:
	var s: String = TranslationServer.translate(key)
	if s == "" or s == key:
		s = key
	if args.is_empty():
		return s
	return s % args


## `zh_CN` / `en_US` 这类都收成两个字母；不认识的回默认语言。
func normalize(lang: String) -> String:
	var l := lang.to_lower()
	for code in LANGS:
		if l.begins_with(code):
			return code
	return DEFAULT_LANG
