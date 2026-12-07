class_name StageLoader
extends RefCounted
## ステージファイル（stages/stage_XX.json）と、そこに書かれた地形ファイル
## （stages/terrains/*.txt）を読み、検証して StageData にする。形式は stages/README.txt が正。
## 正しくないときは push_error でエラーを出し、null を返す。

const SYMBOL_WALL: String = "#"
## 赤い壁（地雷の爆風で壊れる壁）。
const SYMBOL_BREAKABLE_WALL: String = "~"
const SYMBOL_HOLE: String = "="
const SYMBOL_FLOOR: String = "."
const SYMBOL_PLAYER: String = "P"
const STAGE_PATH_FORMAT: String = "res://stages/stage_%02d.json"
const TERRAIN_PATH_FORMAT: String = "res://stages/terrains/%s.txt"
## ステージファイルの enemies のうち、その難易度の配置が書いていない面で使う配置（ふつう。仕様書 8章）。
const ENEMY_SET_KEY: String = Difficulty.KEY_NORMAL
const MAX_PLAYERS: int = 4
## マスとして読めなかったときに返す値。
const INVALID_CELL: Vector2i = Vector2i(-1, -1)


static func stage_path(stage_number: int) -> String:
	return STAGE_PATH_FORMAT % stage_number


static func terrain_path(terrain_name: String) -> String:
	return TERRAIN_PATH_FORMAT % terrain_name


## stage_01.json から続き番号で並んでいる面の数を返す（面を足してもコードを直さずに済むように数える）。
static func count_stages() -> int:
	var count: int = 0
	while FileAccess.file_exists(stage_path(count + 1)):
		count += 1
	return count


## ステージファイルを読み、地形・自機・敵がそろった StageData を返す。敵は、難易度 difficulty の配置を読む。
static func load_stage(path: String, difficulty: Difficulty.Level = Difficulty.Level.NORMAL) -> StageData:
	var stage_json: Dictionary = _read_json(path)
	if stage_json.is_empty():
		return null
	var terrain_value: Variant = stage_json.get("terrain")
	if not (terrain_value is String) or not (terrain_value as String).is_valid_filename():
		push_error("%s: \"terrain\"（地形ファイルの名前）が正しくありません" % path)
		return null
	var stage_value: Variant = stage_json.get("stage")
	if not _is_whole_number(stage_value):
		push_error("%s: \"stage\"（面の番号）が整数ではありません" % path)
		return null

	var terrain_name: String = terrain_value
	var data: StageData = load_terrain(terrain_path(terrain_name))
	if data == null:
		return null
	data.terrain_name = terrain_name
	var stage_number: float = stage_value
	data.stage_number = roundi(stage_number)
	if not _read_player_starts(stage_json.get("player_starts"), data, path):
		return null
	if not _read_enemies(stage_json.get("enemies"), difficulty, data, path):
		return null
	return data


## 地形ファイルだけを読む（敵はいない）。
static func load_terrain(path: String) -> StageData:
	if not FileAccess.file_exists(path):
		push_error("地形ファイルが見つかりません: %s" % path)
		return null
	return parse(FileAccess.get_file_as_string(path), path)


## 地形のテキストを読む。source_name はエラーメッセージに出す名前（ふつうはファイルのパス）。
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
			# 外周が開いていると戦車や弾が画面の外へ出てしまうので、木の壁だけを許す。
			if on_border and symbol != SYMBOL_WALL:
				push_error("%s: %d 行目 %d 文字目が壁ではありません（外周はすべて # にする）" % [
						source_name, row + 1, col + 1])
				return null
			match symbol:
				SYMBOL_WALL:
					data.wall_cells.append(cell)
				SYMBOL_BREAKABLE_WALL:
					data.breakable_cells.append(cell)
				SYMBOL_HOLE:
					data.hole_cells.append(cell)
				SYMBOL_FLOOR:
					pass
				SYMBOL_PLAYER:
					data.player_cell = cell
					player_count += 1
				_:
					push_error("%s: %d 行目 %d 文字目に使えない記号 '%s' があります" % [
							source_name, row + 1, col + 1, symbol])
					return null

	if player_count != 1:
		push_error("%s: P（1Pのスタート位置）が %d 個あります（1個必要）" % [
				source_name, player_count])
		return null
	return data


## JSON のファイルを読んで辞書で返す。読めないときはエラーを出し、空の辞書を返す。
static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("ステージファイルが見つかりません: %s" % path)
		return {}
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		push_error("%s: %d 行目が JSON として読めません（%s）" % [
				path, json.get_error_line() + 1, json.get_error_message()])
		return {}
	var root: Dictionary = json.data if json.data is Dictionary else {}
	if root.is_empty():
		push_error("%s: 中身が { } で囲んだデータではないか、空です" % path)
	return root


## player_starts を読む。1番目（1P）は地形ファイルの P と同じでなければならない。
static func _read_player_starts(value: Variant, data: StageData, path: String) -> bool:
	var entries: Array = value if value is Array else []
	if entries.is_empty() or entries.size() > MAX_PLAYERS:
		push_error("%s: \"player_starts\" は [x, y] を 1〜%d 個並べてください" % [path, MAX_PLAYERS])
		return false
	for index: int in entries.size():
		var pair: Array = entries[index] if entries[index] is Array else []
		var cell: Vector2i = _to_cell(pair[0], pair[1]) if pair.size() == 2 else INVALID_CELL
		if cell == INVALID_CELL or not data.is_floor(cell) or data.player_starts.has(cell):
			push_error("%s: player_starts の %d 番目が、床の上の [x, y] ではないか、重なっています" % [
					path, index + 1])
			return false
		if index == 0 and cell != data.player_cell:
			push_error("%s: 1Pの位置 (%d, %d) が、地形ファイルの P (%d, %d) と違います" % [
					path, cell.x, cell.y, data.player_cell.x, data.player_cell.y])
			return false
		data.player_starts.append(cell)
	return true


## enemies の中の、難易度 difficulty の配置を読む。その難易度の配置が書いていない面は、ふつうの配置
## （ENEMY_SET_KEY）を使う（仕様書 8章。今のステージファイルには、ふつうの配置しか書いていないため）。
static func _read_enemies(value: Variant, difficulty: Difficulty.Level, data: StageData,
		path: String) -> bool:
	var sets: Dictionary = value if value is Dictionary else {}
	var set_key: String = Difficulty.KEYS.get(difficulty, ENEMY_SET_KEY)
	if not sets.has(set_key):
		set_key = ENEMY_SET_KEY
	var entries_value: Variant = sets.get(set_key)
	if not (entries_value is Array):
		push_error("%s: \"enemies\" の中に \"%s\"（敵の配置）が [ ] の並びで書いてありません" % [
				path, set_key])
		return false
	var entries: Array = entries_value
	for index: int in entries.size():
		var enemy: Dictionary = entries[index] if entries[index] is Dictionary else {}
		var type_value: Variant = enemy.get("type")
		if not (type_value is String) or not Constants.ENEMY_LABELS.has(type_value):
			push_error("%s: 敵の %d 番目の type「%s」は使えない名前です" % [
					path, index + 1, str(type_value)])
			return false
		var cell: Vector2i = _to_cell(enemy.get("x"), enemy.get("y"))
		if (cell == INVALID_CELL or not data.is_floor(cell)
				or data.player_starts.has(cell) or data.enemy_cells.has(cell)):
			push_error("%s: 敵の %d 番目の位置が、床の上ではないか、ほかの戦車と重なっています" % [
					path, index + 1])
			return false
		var type: String = type_value
		data.enemy_types.append(type)
		data.enemy_cells.append(cell)
	return true


## JSON の数値は float で読み込まれるので、整数に直してマスにする。
## 整数でない・ステージの外のときは INVALID_CELL を返す。
static func _to_cell(x_value: Variant, y_value: Variant) -> Vector2i:
	if not (_is_whole_number(x_value) and _is_whole_number(y_value)):
		return INVALID_CELL
	var x: float = x_value
	var y: float = y_value
	var cell: Vector2i = Vector2i(roundi(x), roundi(y))
	if (cell.x < 0 or cell.x >= Constants.STAGE_COLS
			or cell.y < 0 or cell.y >= Constants.STAGE_ROWS):
		return INVALID_CELL
	return cell


static func _is_whole_number(value: Variant) -> bool:
	if not (value is float or value is int):
		return false
	var number: float = value
	return is_equal_approx(number, roundf(number))
