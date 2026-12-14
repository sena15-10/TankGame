class_name StageEdit
extends RefCounted
## ステージメイク（仕様書 8-2）で、ステージに部品を置く・消すときの決まり。
## 編集中のステージは、本編と同じ StageData で持つ（あとでそのまま遊んだり、保存したりできるように）。
## 決まり:
## ・1マスに置けるのは1つだけ。壁・赤い壁・穴は、上から置くと置きかわる
## ・スタート位置は番号ごとに1つ。同じ番号をもう一度置くと、前の場所から移る
## ・スタート位置は、壁や穴で上書きされない（壁をドラッグして、うっかり消さないように）。消すのは erase だけ
## ・スタート位置を壁や穴のマスに置くと、そこは床になる（戦車は床にしか置けないため）
## ・敵も1マスに1台で、スタート位置と同じマスには置けない。壁や穴で上書きされず、壁や穴のマスに置くと床になる
## ・敵のいるマスに別の色を置くと、色だけが置きかわる（台数は増えない）
## ・敵は上限の台数まで（上限は呼ぶ側が決める。進み具合で変えられるように）
## ・まわり（外周）の木の壁は変えられない。外周が開いていると、戦車や弾が画面の外へ出てしまうため
##   （本編のステージを読むときの決まりと同じ。scripts/stage_loader.gd）
##
## StageData.player_starts は、編集中はいつも4つぶん持ち、まだ置いていない番号は NO_CELL にしておく。

## 置ける部品。START_1〜START_4 は、1P〜4P のスタート位置。
enum Part { WALL, BREAKABLE, HOLE, START_1, START_2, START_3, START_4 }

## 「まだ置いていない」スタート位置。
const NO_CELL: Vector2i = StageLoader.INVALID_CELL
const START_PARTS: Array[Part] = [Part.START_1, Part.START_2, Part.START_3, Part.START_4]
## 新しいステージの 1P のスタート位置（本編のほとんどの地形と同じ場所）。
const DEFAULT_START: Vector2i = Vector2i(2, 8)
## 置ける敵の台数の上限。はじめは仕様書 8-2 の 8 台。MAX_ENEMIES_FULL は、本編でいちばん敵の多い面（40面）と
## 同じ台数で、本編を進めると使えるようにする上限（切りかえは、あとの手順で作る）。
const MAX_ENEMIES: int = 8
const MAX_ENEMIES_FULL: int = 12
## 「敵がいない」ときの種類の名前。
const NO_ENEMY: String = ""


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


## まわり（外周）のマスなら true。
static func is_border(cell: Vector2i) -> bool:
	return (cell.x == 0 or cell.x == Constants.STAGE_COLS - 1
			or cell.y == 0 or cell.y == Constants.STAGE_ROWS - 1)


## 置いたり消したりできるマス（ステージの中で、外周ではないマス）なら true。
static func can_edit(cell: Vector2i) -> bool:
	return is_inside(cell) and not is_border(cell)


## cell に part を置く。ステージが変わったら true（同じものがもうあるときや、置けないときは false）。
static func place(data: StageData, part: Part, cell: Vector2i) -> bool:
	if not can_edit(cell):
		return false
	var start_index: int = START_PARTS.find(part)
	if start_index >= 0:
		if data.player_starts[start_index] == cell:
			return false
		# ほかの番号のスタート位置や、敵があるマスには置かない（1マスに1つだけ）。
		if data.player_starts.has(cell) or data.enemy_cells.has(cell):
			return false
		_clear_terrain(data, cell)
		_set_start(data, start_index, cell)
		return true
	# スタート位置と敵は、壁や穴で上書きしない。
	if data.player_starts.has(cell) or data.enemy_cells.has(cell):
		return false
	var cells: Array[Vector2i] = _terrain_cells(data, part)
	if cells.has(cell):
		return false
	_clear_terrain(data, cell)
	cells.append(cell)
	return true


## cell に type（"gray" など）の敵を置く。ステージが変わったら true。
## 敵が limit 台いるときは、新しい敵は置けない（色の置きかえはできる）。
static func place_enemy(data: StageData, type: String, cell: Vector2i, limit: int) -> bool:
	if not can_edit(cell) or not Constants.ENEMY_LABELS.has(type) or data.player_starts.has(cell):
		return false
	var index: int = data.enemy_cells.find(cell)
	if index >= 0:
		if data.enemy_types[index] == type:
			return false
		data.enemy_types[index] = type
		return true
	if data.enemy_cells.size() >= limit:
		return false
	_clear_terrain(data, cell)
	data.enemy_types.append(type)
	data.enemy_cells.append(cell)
	return true


## cell にいる敵の種類。いなければ NO_ENEMY。
static func enemy_at(data: StageData, cell: Vector2i) -> String:
	var index: int = data.enemy_cells.find(cell)
	return data.enemy_types[index] if index >= 0 else NO_ENEMY


## cell にあるもの（壁・赤い壁・穴・スタート位置・敵）を消す。何か消したら true。
static func erase(data: StageData, cell: Vector2i) -> bool:
	if not can_edit(cell):
		return false
	if data.enemy_cells.has(cell):
		data.remove_enemies_at([cell] as Array[Vector2i])
		return true
	var start_index: int = data.player_starts.find(cell)
	if start_index >= 0:
		_set_start(data, start_index, NO_CELL)
		return true
	return _clear_terrain(data, cell)


## rect の中のマス（外周はのぞく）にあるものを、全部消す。何か消したら true。
## 「消す」を選んで四角くドラッグしたときに使う（例: 左上の 5×5 マスを、一度に床にもどす）。
static func erase_rect(data: StageData, rect: Rect2i) -> bool:
	var changed: bool = false
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			# erase は、消せたときだけ true を返す。「or」の右に置くと、左が true のとき呼ばれないので、先に呼ぶ。
			var done: bool = erase(data, Vector2i(x, y))
			changed = done or changed
	return changed


## 置いた壁・赤い壁・穴・敵・2P〜4P のスタート位置を全部消して、まっさらにする（「全部消す」のボタン）。
## 残すもの: まわりの木の壁（変えられないため）、1P のスタート位置（遊ぶにも保存するにも要るため）、
## 床と壁の見た目（置いた物ではなく、ステージの設定なので）。何か消したら true。
static func clear_all(data: StageData) -> bool:
	var changed: bool = not data.breakable_cells.is_empty() or not data.hole_cells.is_empty() \
			or not data.enemy_cells.is_empty()
	data.breakable_cells.clear()
	data.hole_cells.clear()
	data.enemy_types.clear()
	data.enemy_cells.clear()
	for index: int in range(data.wall_cells.size() - 1, -1, -1):
		if not is_border(data.wall_cells[index]):
			data.wall_cells.remove_at(index)
			changed = true
	for index: int in range(1, data.player_starts.size()):
		if data.player_starts[index] != NO_CELL:
			_set_start(data, index, NO_CELL)
			changed = true
	return changed


## 遊ぶ用の写しを作る（テストプレイで赤い壁が壊れても、編集中のステージは変わらないように）。
## 本編の World は「置いていないスタート位置」を知らないので、置いてあるものだけを、番号の順に入れる。
static func make_play_data(data: StageData) -> StageData:
	var copy: StageData = StageData.new()
	copy.wall_cells = data.wall_cells.duplicate()
	copy.breakable_cells = data.breakable_cells.duplicate()
	copy.hole_cells = data.hole_cells.duplicate()
	copy.enemy_types = data.enemy_types.duplicate()
	copy.enemy_cells = data.enemy_cells.duplicate()
	copy.player_cell = data.player_cell
	copy.floor_area = data.floor_area
	copy.wall_style = data.wall_style
	for cell: Vector2i in data.player_starts:
		if cell != NO_CELL:
			copy.player_starts.append(cell)
	return copy


## cell にある部品（壁・赤い壁・穴・スタート位置）。何もない（床や、敵だけのマス）なら -1。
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
