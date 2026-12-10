class_name StageEdit
extends RefCounted
## ステージメイク（仕様書 8-2）で、ステージに部品を置く・消すときの決まり。
## 編集中のステージは、本編と同じ StageData で持つ（あとでそのまま遊んだり、保存したりできるように）。
## 決まり:
## ・1マスに置けるのは1つだけ。壁・赤い壁・穴は、上から置くと置きかわる
## ・スタート位置は番号ごとに1つ。同じ番号をもう一度置くと、前の場所から移る
## ・スタート位置は、壁や穴で上書きされない（壁をドラッグして、うっかり消さないように）。消すのは erase だけ
## ・スタート位置を壁や穴のマスに置くと、そこは床になる（戦車は床にしか置けないため）
##
## StageData.player_starts は、編集中はいつも4つぶん持ち、まだ置いていない番号は NO_CELL にしておく。

## 置ける部品。START_1〜START_4 は、1P〜4P のスタート位置。
enum Part { WALL, BREAKABLE, HOLE, START_1, START_2, START_3, START_4 }

## 「まだ置いていない」スタート位置。
const NO_CELL: Vector2i = StageLoader.INVALID_CELL
const START_PARTS: Array[Part] = [Part.START_1, Part.START_2, Part.START_3, Part.START_4]
## 新しいステージの 1P のスタート位置（本編のほとんどの地形と同じ場所）。
const DEFAULT_START: Vector2i = Vector2i(2, 8)


## 新しいステージ: まわりを木の壁で囲み、1P のスタート位置だけを置く。
static func make_new() -> StageData:
	var data: StageData = StageData.new()
	for col: int in Constants.STAGE_COLS:
		data.wall_cells.append(Vector2i(col, 0))
		data.wall_cells.append(Vector2i(col, Constants.STAGE_ROWS - 1))
	for row: int in range(1, Constants.STAGE_ROWS - 1):
		data.wall_cells.append(Vector2i(0, row))
		data.wall_cells.append(Vector2i(Constants.STAGE_COLS - 1, row))
	for index: int in START_PARTS.size():
		data.player_starts.append(NO_CELL)
	_set_start(data, 0, DEFAULT_START)
	return data


static func is_inside(cell: Vector2i) -> bool:
	return (cell.x >= 0 and cell.x < Constants.STAGE_COLS
			and cell.y >= 0 and cell.y < Constants.STAGE_ROWS)


## cell に part を置く。ステージが変わったら true（同じものがもうあるときや、置けないときは false）。
static func place(data: StageData, part: Part, cell: Vector2i) -> bool:
	if not is_inside(cell):
		return false
	var start_index: int = START_PARTS.find(part)
	if start_index >= 0:
		if data.player_starts[start_index] == cell:
			return false
		# ほかの番号のスタート位置があるマスには置かない（1マスに1つだけ）。
		if data.player_starts.has(cell):
			return false
		_clear_terrain(data, cell)
		_set_start(data, start_index, cell)
		return true
	# スタート位置は、壁や穴で上書きしない。
	if data.player_starts.has(cell):
		return false
	var cells: Array[Vector2i] = _terrain_cells(data, part)
	if cells.has(cell):
		return false
	_clear_terrain(data, cell)
	cells.append(cell)
	return true


## cell にあるもの（壁・赤い壁・穴・スタート位置）を消す。何か消したら true。
static func erase(data: StageData, cell: Vector2i) -> bool:
	var start_index: int = data.player_starts.find(cell)
	if start_index >= 0:
		_set_start(data, start_index, NO_CELL)
		return true
	return _clear_terrain(data, cell)


## cell にある部品。何もない（床）なら -1。
static func part_at(data: StageData, cell: Vector2i) -> int:
	var start_index: int = data.player_starts.find(cell)
	if start_index >= 0:
		return START_PARTS[start_index]
	for part: Part in [Part.WALL, Part.BREAKABLE, Part.HOLE]:
		if _terrain_cells(data, part).has(cell):
			return part
	return -1


static func _terrain_cells(data: StageData, part: Part) -> Array[Vector2i]:
	match part:
		Part.BREAKABLE:
			return data.breakable_cells
		Part.HOLE:
			return data.hole_cells
	return data.wall_cells


## cell の壁・赤い壁・穴を消して床にする。何か消したら true。
static func _clear_terrain(data: StageData, cell: Vector2i) -> bool:
	var cleared: bool = false
	for cells: Array[Vector2i] in [data.wall_cells, data.breakable_cells, data.hole_cells]:
		if cells.has(cell):
			cells.erase(cell)
			cleared = true
	return cleared


## index 番目（0 が 1P）のスタート位置を cell にする。1P は、本編が読む player_cell も合わせる。
static func _set_start(data: StageData, index: int, cell: Vector2i) -> void:
	data.player_starts[index] = cell
	if index == 0:
		data.player_cell = cell
