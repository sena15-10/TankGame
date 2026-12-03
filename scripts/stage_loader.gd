class_name StageLoader
extends RefCounted
## ステージのテキストファイルを読み、検証して StageData にする。
## 形式が正しくないときは push_error でエラーを出し、null を返す。

const SYMBOL_WALL: String = "#"
const SYMBOL_BREAKABLE_WALL: String = "x"
const SYMBOL_FLOOR: String = "."
const SYMBOL_PLAYER: String = "P"
const SYMBOL_GRAY: String = "g"
const SYMBOL_BROWN: String = "b"
const STAGE_PATH_FORMAT: String = "res://stages/stage_%02d.txt"


static func stage_path(stage_number: int) -> String:
	return STAGE_PATH_FORMAT % stage_number


static func load_stage(path: String) -> StageData:
	if not FileAccess.file_exists(path):
		push_error("ステージファイルが見つかりません: %s" % path)
		return null
	var text: String = FileAccess.get_file_as_string(path)
	return parse(text, path)


## source_name はエラーメッセージに出す名前（ふつうはファイルのパス）。
static func parse(text: String, source_name: String) -> StageData:
	var lines: PackedStringArray = text.replace("\r", "").split("\n")
	while not lines.is_empty() and lines[lines.size() - 1].is_empty():
		lines.remove_at(lines.size() - 1)

	if lines.size() != Constants.STAGE_ROWS:
		push_error("%s: 行数が %d 行です（%d 行必要）" % [
				source_name, lines.size(), Constants.STAGE_ROWS])
		return null

	var data: StageData = StageData.new()
	var player_count: int = 0
	for row: int in Constants.STAGE_ROWS:
		var line: String = lines[row]
		if line.length() != Constants.STAGE_COLS:
			push_error("%s: %d 行目が %d 文字です（%d 文字必要）" % [
					source_name, row + 1, line.length(), Constants.STAGE_COLS])
			return null
		for col: int in Constants.STAGE_COLS:
			var symbol: String = line[col]
			var cell: Vector2i = Vector2i(col, row)
			var on_border: bool = (row == 0 or row == Constants.STAGE_ROWS - 1
					or col == 0 or col == Constants.STAGE_COLS - 1)
			if on_border and symbol != SYMBOL_WALL:
				push_error("%s: %d 行目 %d 文字目が壁ではありません（外周はすべて壁にする）" % [
						source_name, row + 1, col + 1])
				return null
			match symbol:
				SYMBOL_WALL:
					data.wall_cells.append(cell)
				SYMBOL_BREAKABLE_WALL:
					data.breakable_cells.append(cell)
				SYMBOL_FLOOR:
					pass
				SYMBOL_PLAYER:
					data.player_cell = cell
					player_count += 1
				SYMBOL_GRAY:
					data.gray_cells.append(cell)
				SYMBOL_BROWN:
					data.brown_cells.append(cell)
				_:
					push_error("%s: %d 行目 %d 文字目に使えない記号 '%s' があります" % [
							source_name, row + 1, col + 1, symbol])
					return null

	if player_count != 1:
		push_error("%s: P（自機のスタート位置）が %d 個あります（1個必要）" % [
				source_name, player_count])
		return null
	return data
