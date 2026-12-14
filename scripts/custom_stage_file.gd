class_name CustomStageFile
extends RefCounted
## ステージメイクで作ったステージ（自作ステージ）を、1つのテキストファイルの中身（文字）にする・文字から読む。
## 形（メモ帳で開いて直せるように、本編の地形ファイルと同じ記号の地図を使う）:
##   name=ステージの名前
##   ##########################   ← 地図 18 行（# 木の壁、~ 赤い壁、= 穴、. 床、P 1P のスタート位置）
##   ...
##   start 2 2 12                 ← 2P〜4P のスタート位置（start 番号 x y）。置いていない番号は書かない
##   enemy gray 20 7              ← 敵（enemy 色 x y）
##   floor tatami                 ← 床（floor 名前）。木の板の床のときは書かない（前に保存したファイルと同じ形のままにするため）
##   wall dark                    ← 壁（wall 名前。normal か dark）。床と別に壁を選んだときだけ書く
##                                   （書いていなければ床に合わせる。コンクリートの床なら黒い壁）
## 空の行は読みとばす。読めないところがあったら、何行目が・なぜ読めないかを error に入れて、data は null にする
## （友達からもらったファイルが壊れていても、ゲームが止まらないように。push_error は使わない）。

## 読んだ結果。読めたら data と stage_name が入り、読めなかったら error が入る。
class Parsed:
	extends RefCounted
	var data: StageData = null
	var stage_name: String = ""
	var error: String = ""


const BOM: String = "\uFEFF"
const NAME_PREFIX: String = "name="
const START_WORD: String = "start"
const ENEMY_WORD: String = "enemy"
const FLOOR_WORD: String = "floor"
const WALL_WORD: String = "wall"
## floor は「floor 名前」、wall は「wall 名前」で、どちらも 2 つに区切られる。
const FLOOR_LINE_PARTS: int = 2
## 名前の長さの上限（文字）。一覧の1行に収まる長さ。
const MAX_NAME_LENGTH: int = 20
## 2P〜4P の番号（1P は地図の P で書く）。
const FIRST_EXTRA_START: int = 2
## start は「start 番号 x y」、enemy は「enemy 色 x y」で、どちらも 4 つに区切られる。
const LINE_PARTS: int = 4


## data と名前を、ファイルの中身（文字）にする。
static func to_text(data: StageData, stage_name: String) -> String:
	var lines: PackedStringArray = PackedStringArray([NAME_PREFIX + stage_name])
	for row: int in Constants.STAGE_ROWS:
		var line: String = ""
		for col: int in Constants.STAGE_COLS:
			line += _symbol_at(data, Vector2i(col, row))
		lines.append(line)
	for index: int in range(1, data.player_starts.size()):
		var cell: Vector2i = data.player_starts[index]
		if cell != StageEdit.NO_CELL:
			lines.append("%s %d %d %d" % [START_WORD, index + 1, cell.x, cell.y])
	for index: int in data.enemy_cells.size():
		var cell: Vector2i = data.enemy_cells[index]
		lines.append("%s %s %d %d" % [ENEMY_WORD, data.enemy_types[index], cell.x, cell.y])
	# 木の板（はじめの床）は書かない。書かなければ、床を選べる前のゲームでも、このファイルを読める。
	if data.floor_area > 0 and data.floor_area < FloorPainter.FLOOR_KEYS.size():
		lines.append("%s %s" % [FLOOR_WORD, FloorPainter.FLOOR_KEYS[data.floor_area]])
	# 壁は、床と別に選んだときだけ書く（選んでいないファイルは、前と同じ形のまま）。
	if data.wall_style >= 0 and data.wall_style < WallDarkStyle.WALL_STYLE_KEYS.size():
		lines.append("%s %s" % [WALL_WORD, WallDarkStyle.WALL_STYLE_KEYS[data.wall_style]])
	return "\n".join(lines) + "\n"


## ファイルの中身（文字）を読む。編集画面でそのまま使えるよう、player_starts は 4 つぶん持たせる。
static func parse(text: String) -> Parsed:
	var result: Parsed = Parsed.new()
	# メモ帳などで保存すると、先頭に BOM（見えない印）や、行の終わりに \r がつくことがあるので取りのぞく。
	var lines: PackedStringArray = text.trim_prefix(BOM).replace("\r", "").split("\n")
	# 1 行目（空の行は読みとばす）は名前。
	var index: int = _skip_empty(lines, 0)
	if index >= lines.size() or not lines[index].begins_with(NAME_PREFIX):
		result.error = "1 行目に「%s名前」がありません" % NAME_PREFIX
		return result
	var stage_name: String = lines[index].substr(NAME_PREFIX.length()).strip_edges()
	if stage_name.is_empty() or stage_name.length() > MAX_NAME_LENGTH:
		result.error = "%d 行目: 名前は 1〜%d 文字にしてください" % [index + 1, MAX_NAME_LENGTH]
		return result
	var data: StageData = StageData.new()
	for player: int in StageEdit.START_PARTS.size():
		data.player_starts.append(StageEdit.NO_CELL)
	var map_start: int = index + 1
	if map_start + Constants.STAGE_ROWS > lines.size():
		result.error = "地図が %d 行ありません（%d 行必要）" % [Constants.STAGE_ROWS, Constants.STAGE_ROWS]
		return result
	result.error = _read_map(lines, map_start, data)
	if result.error.is_empty():
		result.error = _read_items(lines, map_start + Constants.STAGE_ROWS, data)
	if result.error.is_empty():
		result.data = data
		result.stage_name = stage_name
	return result


## 地図の 18 行を読む。読めなければ理由を返す。
static func _read_map(lines: PackedStringArray, first: int, data: StageData) -> String:
	var players: int = 0
	for row: int in Constants.STAGE_ROWS:
		var line: String = lines[first + row]
		var line_number: int = first + row + 1
		if line.length() != Constants.STAGE_COLS:
			return "%d 行目が %d 文字です（%d 文字必要）" % [line_number, line.length(), Constants.STAGE_COLS]
		for col: int in Constants.STAGE_COLS:
			var cell: Vector2i = Vector2i(col, row)
			var symbol: String = line[col]
			# 外周が開いていると戦車や弾が画面の外へ出てしまうので、木の壁だけを許す（本編の地形ファイルと同じ）。
			if StageEdit.is_border(cell) and symbol != StageLoader.SYMBOL_WALL:
				return "%d 行目 %d 文字目: まわりは # にしてください" % [line_number, col + 1]
			match symbol:
				StageLoader.SYMBOL_WALL:
					data.wall_cells.append(cell)
				StageLoader.SYMBOL_BREAKABLE_WALL:
					data.breakable_cells.append(cell)
				StageLoader.SYMBOL_HOLE:
					data.hole_cells.append(cell)
				StageLoader.SYMBOL_FLOOR:
					pass
				StageLoader.SYMBOL_PLAYER:
					data.player_cell = cell
					data.player_starts[0] = cell
					players += 1
				_:
					return "%d 行目 %d 文字目: 使えない記号「%s」があります" % [line_number, col + 1, symbol]
	if players != 1:
		return "地図に P（1P のスタート位置）が %d 個あります（1 個必要）" % players
	return ""


## 地図のあとの行（2P〜4P のスタート位置と敵）を読む。読めなければ理由を返す。
static func _read_items(lines: PackedStringArray, first: int, data: StageData) -> String:
	for index: int in range(first, lines.size()):
		var line: String = lines[index].strip_edges()
		if line.is_empty():
			continue
		var parts: PackedStringArray = line.split(" ", false)
		var line_number: int = index + 1
		if parts.size() == FLOOR_LINE_PARTS and parts[0] == FLOOR_WORD:
			var floor_area: int = FloorPainter.FLOOR_KEYS.find(parts[1])
			if floor_area < 0:
				return "%d 行目: 床「%s」はありません（%s のどれかにしてください）" % [
						line_number, parts[1], "・".join(FloorPainter.FLOOR_KEYS)]
			data.floor_area = floor_area
			continue
		if parts.size() == FLOOR_LINE_PARTS and parts[0] == WALL_WORD:
			var wall_style: int = WallDarkStyle.WALL_STYLE_KEYS.find(parts[1])
			if wall_style < 0:
				return "%d 行目: 壁「%s」はありません（%s のどれかにしてください）" % [
						line_number, parts[1], "・".join(WallDarkStyle.WALL_STYLE_KEYS)]
			data.wall_style = wall_style
			continue
		if parts.size() != LINE_PARTS or not parts[2].is_valid_int() or not parts[3].is_valid_int():
			return "%d 行目が読めません（「%s 番号 x y」か「%s 色 x y」にしてください）" % [
					line_number, START_WORD, ENEMY_WORD]
		var cell: Vector2i = Vector2i(parts[2].to_int(), parts[3].to_int())
		if not StageEdit.can_edit(cell) or not data.is_floor(cell):
			return "%d 行目: (%d, %d) は床ではありません" % [line_number, cell.x, cell.y]
		if data.player_starts.has(cell) or data.enemy_cells.has(cell):
			return "%d 行目: (%d, %d) には、もうほかのものがあります" % [line_number, cell.x, cell.y]
		var problem: String = ""
		match parts[0]:
			START_WORD:
				problem = _add_start(parts[1], cell, data)
			ENEMY_WORD:
				problem = _add_enemy(parts[1], cell, data)
			_:
				problem = "「%s」は使えません" % parts[0]
		if not problem.is_empty():
			return "%d 行目: %s" % [line_number, problem]
	return ""


static func _add_start(number_text: String, cell: Vector2i, data: StageData) -> String:
	var number: int = number_text.to_int() if number_text.is_valid_int() else 0
	if number < FIRST_EXTRA_START or number > StageEdit.START_PARTS.size():
		return "スタート位置の番号は %d〜%d にしてください" % [FIRST_EXTRA_START, StageEdit.START_PARTS.size()]
	if data.player_starts[number - 1] != StageEdit.NO_CELL:
		return "%dP のスタート位置が 2 つあります" % number
	data.player_starts[number - 1] = cell
	return ""


static func _add_enemy(type: String, cell: Vector2i, data: StageData) -> String:
	if not Constants.ENEMY_LABELS.has(type):
		return "敵の色「%s」はありません" % type
	# もらったステージは、まだ解放していない上限でも開けるよう、いちばん上の上限まで読む。
	if data.enemy_cells.size() >= StageEdit.MAX_ENEMIES_FULL:
		return "敵は %d 台までです" % StageEdit.MAX_ENEMIES_FULL
	data.enemy_types.append(type)
	data.enemy_cells.append(cell)
	return ""


static func _symbol_at(data: StageData, cell: Vector2i) -> String:
	if cell == data.player_cell and data.player_starts.has(cell):
		return StageLoader.SYMBOL_PLAYER
	if data.wall_cells.has(cell):
		return StageLoader.SYMBOL_WALL
	if data.breakable_cells.has(cell):
		return StageLoader.SYMBOL_BREAKABLE_WALL
	if data.hole_cells.has(cell):
		return StageLoader.SYMBOL_HOLE
	return StageLoader.SYMBOL_FLOOR


static func _skip_empty(lines: PackedStringArray, from: int) -> int:
	var index: int = from
	while index < lines.size() and lines[index].strip_edges().is_empty():
		index += 1
	return index
