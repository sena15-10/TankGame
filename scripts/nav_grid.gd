class_name NavGrid
extends RefCounted
## マス目の上で道を探す（Godot の AStarGrid2D を使う）。敵が自機へ近づくときの道に使う。
## 木の壁と穴は通れない。赤い壁は、ふだんは通れないが、「地雷で壊して通る」敵のためには
## 遠回りの重い道として数える（赤い壁の手前まで来たら、その敵が地雷を置いて壊す）。
## 1面に1つ作り、World が敵に渡す。赤い壁が壊れたら set_breakable(cell, false) で道を開ける。

## 赤い壁のマスを通る道の重さ（ふつうの床の何倍に数えるか）。
## この倍率ぶんまでの遠回りなら、壁を壊さずに回り込む。
const BREAKABLE_WEIGHT: float = 3.0
## 戦車どうしは斜めにすれ違えないので、道は上下左右だけにする。
const DIAGONAL_MODE: AStarGrid2D.DiagonalMode = AStarGrid2D.DIAGONAL_MODE_NEVER
## まっすぐ歩けるかを調べるとき、線の上を何 px おきに調べるか（壁のすき間より細かくする）。
const WALK_CHECK_STEP: float = 4.0

var _grid: AStarGrid2D = AStarGrid2D.new()
var _breakable: Dictionary[Vector2i, bool] = {}


## StageData から道を作る。
func build(data: StageData) -> void:
	_grid.region = Rect2i(0, 0, Constants.STAGE_COLS, Constants.STAGE_ROWS)
	_grid.cell_size = Vector2(Constants.TILE_SIZE, Constants.TILE_SIZE)
	_grid.diagonal_mode = DIAGONAL_MODE
	_grid.update()
	for cell: Vector2i in data.wall_cells:
		_grid.set_point_solid(cell, true)
	for cell: Vector2i in data.hole_cells:
		_grid.set_point_solid(cell, true)
	_breakable.clear()
	for cell: Vector2i in data.breakable_cells:
		set_breakable(cell, true)


## 赤い壁のマスを登録する（present が false なら、壊れたので床にする）。
func set_breakable(cell: Vector2i, present: bool) -> void:
	if not _grid.is_in_boundsv(cell):
		return
	if present:
		_breakable[cell] = true
	else:
		_breakable.erase(cell)
	_grid.set_point_solid(cell, present)


func is_breakable(cell: Vector2i) -> bool:
	return _breakable.has(cell)


## 戦車が通れるマス（壁・穴・赤い壁でない）か。
func is_open(cell: Vector2i) -> bool:
	return _grid.is_in_boundsv(cell) and not _grid.is_point_solid(cell)


## from_cell から to_cell までの道（マスの列。先頭は from_cell）。届かなければ空。
## blocked は、このときだけ通れないことにするマス（ほかの戦車や地雷のまわり）。
## through_breakable が true なら、赤い壁のマスも重い道として通れることにする。
func find_path(from_cell: Vector2i, to_cell: Vector2i, blocked: Array[Vector2i],
		through_breakable: bool) -> Array[Vector2i]:
	if not _grid.is_in_boundsv(from_cell) or not _grid.is_in_boundsv(to_cell):
		return []
	# 一時的な設定は、調べ終わったら必ず元に戻す（次に調べる敵に影響しないように）。
	var changed_solid: Array[Vector2i] = []
	for cell: Vector2i in blocked:
		if cell != from_cell and cell != to_cell and _grid.is_in_boundsv(cell) \
				and not _grid.is_point_solid(cell):
			_grid.set_point_solid(cell, true)
			changed_solid.append(cell)
	if through_breakable:
		for cell: Vector2i in _breakable:
			_grid.set_point_solid(cell, false)
			_grid.set_point_weight_scale(cell, BREAKABLE_WEIGHT)
	# 自分の足元が通れないことになっていても（地雷のそばなど）、そこから出られるようにする。
	var start_was_solid: bool = _grid.is_point_solid(from_cell)
	_grid.set_point_solid(from_cell, false)

	var path: Array[Vector2i] = _grid.get_id_path(from_cell, to_cell)

	_grid.set_point_solid(from_cell, start_was_solid)
	if through_breakable:
		for cell: Vector2i in _breakable:
			_grid.set_point_weight_scale(cell, 1.0)
			_grid.set_point_solid(cell, true)
	for cell: Vector2i in changed_solid:
		_grid.set_point_solid(cell, false)
	return path


## from から to まで、戦車がまっすぐ（斜めでも）歩けるか。戦車を、中心から上下左右に half_size（px）の
## 四角とみなして、線の上を少しずつ動かし、四隅がどれも通れるマスの上にあるかを調べる。
## blocked のマス（ほかの戦車や地雷のまわり）も通れないことにする。ただし、歩き始めの
## skip_blocked_distance（px）までは blocked を見ない（いま自分が地雷のそばにいても動き出せるように）。
func can_walk_straight(from: Vector2, to: Vector2, half_size: float,
		blocked: Array[Vector2i], skip_blocked_distance: float) -> bool:
	var length: float = from.distance_to(to)
	var steps: int = maxi(ceili(length / WALK_CHECK_STEP), 1)
	for step: int in range(steps + 1):
		var walked: float = length * float(step) / float(steps)
		var point: Vector2 = from.lerp(to, float(step) / float(steps))
		for corner: Vector2 in [Vector2(-1.0, -1.0), Vector2(1.0, -1.0),
				Vector2(-1.0, 1.0), Vector2(1.0, 1.0)]:
			var cell: Vector2i = position_to_cell(point + corner * half_size)
			if not is_open(cell):
				return false
			if walked > skip_blocked_distance and blocked.has(cell):
				return false
	return true


## position（ピクセル）のあるマス。
static func position_to_cell(position: Vector2) -> Vector2i:
	return Vector2i((position / float(Constants.TILE_SIZE)).floor())
