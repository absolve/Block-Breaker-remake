class_name LevelData
extends RefCounted

## 原版关卡表（b.bin）的运行时视图。
##
## 数据由 tools/level_dump.py --json 导出到 res://assets/data/levels.json，
## 51 关，每关 12 列 × 26 行（原版文件行数是容量，内容一般只占前 13~16 行）。
##
## 网格几何来自原版反汇编（docs/code-analysis.md 3.4 / 3.6）：
##   格子 19 × 10 像素，索引 y * 12 + x，原点 (0, 0)
##   格心 = (x * 19 + 9.5, y * 10 + 5)   —— 原版是 8.8 定点，0x980 = 9.5<<8、0x500 = 5<<8
##   砖墙整体占 (0,0)-(228,200)，底线在 y = 240（挡板在那附近）
##
## 砖块类型 0x00..0x09 对应 brick.bin 里的哪一帧还没对上，
## 所以这里只保留原始类型号，绘制层等映射确定后再接。

const DEFAULT_PATH := "res://assets/data/levels.json"

const COLS := 12
const ROWS := 26
const CELL_SIZE := Vector2(19, 10)
const CELL_CENTER_OFFSET := Vector2(9.5, 5.0)
const ORIGIN := Vector2.ZERO

const EMPTY := "."

var cols := COLS
var rows := ROWS
var levels: Array = []          ## [{"index": int, "bricks": int, "grid": [String], "layer2": [String]}]


## 读 levels.json。失败返回 null 并 push_error，调用方自己决定怎么兜。
static func load_file(path := DEFAULT_PATH) -> LevelData:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("LevelData: 打不开 %s" % path)
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("LevelData: %s 不是合法 JSON" % path)
		return null

	var data := LevelData.new()
	data.cols = int(parsed.get("cols", COLS))
	data.rows = int(parsed.get("rows", ROWS))
	data.levels = parsed.get("levels", [])
	if data.levels.is_empty():
		push_error("LevelData: %s 里没有关卡" % path)
		return null
	return data


func count() -> int:
	return levels.size()


func level_count() -> int:
	return levels.size()


## 第 index 关的砖块层，26 行 × 12 字符，'.' 为空。
func grid(index: int) -> Array:
	if index < 0 or index >= levels.size():
		return []
	return levels[index].get("grid", [])


## 第二层（原版 +0xCA0 数组）。多数关卡整层为空。
func layer2(index: int) -> Array:
	if index < 0 or index >= levels.size():
		return []
	return levels[index].get("layer2", [])


## 砖块类型号，空返回 -1。
func brick_at(index: int, x: int, y: int) -> int:
	var rows_data := grid(index)
	if y < 0 or y >= rows_data.size():
		return -1
	var row: String = rows_data[y]
	if x < 0 or x >= row.length():
		return -1
	var ch := row[x]
	if ch == EMPTY:
		return -1
	return ch.hex_to_int()


## 该关所有砖块：[{cell: Vector2i, type: int}]，cell 是 (x, y)。
func bricks(index: int) -> Array:
	var out := []
	var rows_data := grid(index)
	for y in rows_data.size():
		var row: String = rows_data[y]
		for x in row.length():
			if row[x] != EMPTY:
				out.append({"cell": Vector2i(x, y), "type": row[x].hex_to_int()})
	return out


## 格子左上角（原版像素坐标，未乘视口缩放）。
static func cell_rect(x: int, y: int) -> Rect2:
	return Rect2(ORIGIN + Vector2(x * CELL_SIZE.x, y * CELL_SIZE.y), CELL_SIZE)


## 格心（原版像素坐标）。
static func cell_center(x: int, y: int) -> Vector2:
	return ORIGIN + Vector2(x, y) * CELL_SIZE + CELL_CENTER_OFFSET