class_name EnemyPath
extends Tank
## 敵の戦車の土台（道をたどる部分）。道探しの道をたどって自機へ近づく動きと、「後退」のくじ
## （味方のところか、自機から離れるマスへ下がる）を受け持つ。
## 敵のスクリプトは、長くなりすぎないように、土台から順に4つに分けてある:
## Tank → EnemyPath（道をたどる・下がる）→ EnemyPatrol（その場のまわりの巡回）
## → EnemyAim（当たる線さがし・ねらい撃ち率）→ Enemy（状態の切りかえ・回避）。
## 敵はみな Enemy（か、それを継ぐ紫・赤・黄・黒）として使う。

## 道を探し直す間隔（秒）。マスを1つ進むたびにも探し直す。
const PATH_UPDATE_INTERVAL: float = 0.5
## 次のマスの中心に、この距離（px）まで来たら「着いた」とみなす（1フレームに進む距離より大きくする）。
const PATH_ARRIVE_DISTANCE: float = 2.0
## 近づくのをやめたあと、approach_distance_tiles よりこのマス数だけ離れたら、また近づき始める。
const APPROACH_RESUME_TILES: float = 2.0
## 味方のところへ下がるとき、味方までこのマス数まで近づいたら「着いた」とみなす（味方に体当たりしない）。
const RETREAT_ALLY_TILES: float = 2.0
## 下がる先にする味方は、自機から見て、自分よりこのマス数以上遠くにいる味方だけにする
## （RETREAT_ALLY_TILES 手前で止まっても、自機から 2 マスは離れられるように）。
const RETREAT_ALLY_MIN_GAIN_TILES: float = 4.0
## 斜めに進むとき、道の何マス先までを「まっすぐ行けるか」調べるか。
const DIAGONAL_LOOKAHEAD_CELLS: int = 12
## まっすぐ行けるかを調べるときの、戦車の大きさ（中心から上下左右の長さ。px）。
## マスの半分より少しだけ小さくして、マスの中心にいるときに、となりのマスにはみ出さないようにする。
const WALK_HALF_SIZE: float = Constants.TILE_SIZE * 0.5 - 0.5
## 地雷のまわりで通らないことにする距離（px）。爆風の半径に、マスの半分を足す。
const MINE_DANGER_DISTANCE: float = Mine.BLAST_RADIUS + Constants.TILE_SIZE * 0.5

## ねらう相手（自機）。いなくなったら巡回・待機に戻る。
var target: Tank = null
## 道探し（World が渡す）。無ければ自機へは近づかず、その場のまわりを巡回するだけ。
var nav: NavGrid = null

## 自機へ近づく道（マスの列。先頭はいま自分がいるマス）。空なら道をたどっていない。
var _path: Array[Vector2i] = []
## _path のうち、いま中心へ向かっているマスの番号。
var _path_index: int = 0
## 自機の近くまで来て、近づくのをやめているところか（_is_near_enough を見る）。
var _holding_distance: bool = false
var _path_timer: float = 0.0
## 最後に道を探したときの「通らないマス」（斜めに進めるかを調べるときにも使う）。
var _blocked_cells: Array[Vector2i] = []
## 次の動きを決めるくじ（前進か後退か）を引くまでの残り時間（秒）。
var _decision_timer: float = 0.0
## いま「後退」の動きをしているか（stats.retreat_chance のくじで決まる）。false なら前進（自機へ近づく）。
var _is_retreating: bool = false
## 下がる先。味方がいれば、その味方（_retreat_ally）のところ。いなければ、自機から離れるマス。
var _retreat_ally: Tank = null
var _retreat_cell: Vector2i = Vector2i.ZERO
## 下がる先に着いたか。着いたら、次のくじまで、その場のまわりを巡回する。
var _has_retreated: bool = false


## いま「後退」の動きをしているか（確認用の表示に使う）。
func is_retreating() -> bool:
	return _is_retreating


## これから通る道（マスの列。いま向かっているマスから先）。道をたどっていなければ空。
func get_route() -> Array[Vector2i]:
	return _path.slice(_path_index)


## 自機へ近づく道（後退のときは、下がる先への道）をたどり、いま進むべき向き（上下左右のどれか）を返す。
## 道をたどらないとき（道探しが無い・十分近い・下がる先に着いた・道が無い・赤い壁の手前）は Vector2.ZERO。
func _follow_path(delta: float) -> Vector2:
	if nav == null or stats.approach_distance_tiles <= 0.0 \
			or not is_instance_valid(target) or target.is_queued_for_deletion():
		_path.clear()
		return Vector2.ZERO
	var destination: Vector2i = NavGrid.position_to_cell(target.global_position)
	if _is_retreating:
		if _has_reached_retreat():
			_path.clear()
			return Vector2.ZERO
		destination = _retreat_cell
		if _retreat_ally != null:
			destination = NavGrid.position_to_cell(_retreat_ally.global_position)
	elif _is_near_enough():
		_path.clear()
		return Vector2.ZERO
	var my_cell: Vector2i = NavGrid.position_to_cell(global_position)
	_path_timer -= delta
	if _path_timer <= 0.0 or _path.is_empty():
		_path_timer = PATH_UPDATE_INTERVAL
		_blocked_cells = _get_blocked_cells()
		_path = _find_path(my_cell, destination)
		_path_index = _skip_ahead(_first_path_index())
		if _is_retreating and _path.is_empty():
			# 下がる先への道がふさがった。あきらめて、次のくじまでその場のまわりを巡回する。
			_has_retreated = true
	if _path_index >= _path.size():
		_path.clear()
		return Vector2.ZERO
	var goal_cell: Vector2i = _path[_path_index]
	if nav.is_breakable(goal_cell):
		# 赤い壁の手前（いまのマスの中心にいる）。壊せる敵は、ここで地雷を置くなどする。進みはしない。
		_breach_wall_ahead(_axis_direction(StageData.cell_to_position(goal_cell) - global_position))
		return Vector2.ZERO
	var to_goal: Vector2 = StageData.cell_to_position(goal_cell) - global_position
	if to_goal.length() <= PATH_ARRIVE_DISTANCE:
		# マスの中心に着いた。ずれがたまらないように中心へそろえ、次のマスへ向く
		# （曲がるのはマスの中心でだけ。角で曲がると壁に引っかかるため）。
		global_position = StageData.cell_to_position(goal_cell)
		_path_index += 1
		if _path_index >= _path.size():
			_path.clear()
			return Vector2.ZERO
		_path_index = _skip_ahead(_path_index)
		goal_cell = _path[_path_index]
		if nav.is_breakable(goal_cell):
			_breach_wall_ahead(_axis_direction(StageData.cell_to_position(goal_cell) - global_position))
			return Vector2.ZERO
		to_goal = StageData.cell_to_position(goal_cell) - global_position
	if stats.move_diagonally:
		return to_goal.normalized()
	return _axis_direction(to_goal)


## 斜めにも進む敵（stats.move_diagonally）のために、道の先のマスのうち、いまの場所からまっすぐ
## 歩いて行けるいちばん遠いマスの番号を返す（そこへ斜めに向かう）。見つからなければ index のまま。
func _skip_ahead(index: int) -> int:
	if not stats.move_diagonally:
		return index
	var last: int = mini(_path.size() - 1, index + DIAGONAL_LOOKAHEAD_CELLS)
	for candidate: int in range(last, index, -1):
		if nav.can_walk_straight(global_position, StageData.cell_to_position(_path[candidate]),
				WALK_HALF_SIZE, _blocked_cells, float(Constants.TILE_SIZE)):
			return candidate
	return index


## my_cell から destination までの道を探す（通らないマスは _blocked_cells）。
## 紫（EnemyHunter）が上書きして、ほかの紫と別の道を選ぶ。
func _find_path(my_cell: Vector2i, destination: Vector2i) -> Array[Vector2i]:
	return nav.find_path(my_cell, destination, _blocked_cells, _can_breach_walls())


## 新しい道で、最初にどのマスの中心へ向かうか。いまのマスの中心と次のマスの中心の間に
## いれば次のマスへ（引き返さないため）、そうでなければ、まずいまのマスの中心へ向かう。
func _first_path_index() -> int:
	if _path.size() < 2:
		return 0
	var here: Vector2 = StageData.cell_to_position(_path[0])
	var next: Vector2 = StageData.cell_to_position(_path[1])
	var closest: Vector2 = Geometry2D.get_closest_point_to_segment(global_position, here, next)
	return 1 if closest.distance_to(global_position) <= PATH_ARRIVE_DISTANCE else 0


## 自機へ近づく敵が、もう十分近い（stats.approach_distance_tiles マス以内）か。
## いちど近づいたら、APPROACH_RESUME_TILES マスぶん離れるまでは「近い」ままにする
## （境目で「近づく・離れる」を毎フレームくり返して、その場で震えないようにするため）。
func _is_near_enough() -> bool:
	if stats.approach_distance_tiles <= 0.0 or not is_instance_valid(target) \
			or target.is_queued_for_deletion():
		_holding_distance = false
		return false
	var distance_tiles: float = global_position.distance_to(target.global_position) \
			/ float(Constants.TILE_SIZE)
	if distance_tiles <= stats.approach_distance_tiles:
		_holding_distance = true
	elif distance_tiles > stats.approach_distance_tiles + APPROACH_RESUME_TILES:
		_holding_distance = false
	return _holding_distance


## offset の大きいほうの軸に沿った、上下左右の向き（戦車はマスの中心どうしを結ぶ線の上を進む）。
func _axis_direction(offset: Vector2) -> Vector2:
	if absf(offset.x) >= absf(offset.y):
		return Vector2(signf(offset.x), 0.0)
	return Vector2(0.0, signf(offset.y))


## 道探しのときに通らないことにするマス: ほかの戦車（自機は除く）のマスと、地雷のまわり。
## 地雷をよけない色（stats.avoid_mines が false。ピンク）は、地雷のまわりを数えない。
func _get_blocked_cells() -> Array[Vector2i]:
	var blocked: Array[Vector2i] = []
	for node: Node in get_tree().get_nodes_in_group(Tank.GROUP):
		var tank: Tank = node as Tank
		if tank == null or tank == self or tank == target or tank.is_queued_for_deletion():
			continue
		blocked.append(NavGrid.position_to_cell(tank.global_position))
	if not stats.avoid_mines:
		return blocked
	var tile: float = float(Constants.TILE_SIZE)
	var reach: int = ceili(MINE_DANGER_DISTANCE / tile)
	for node: Node in get_tree().get_nodes_in_group(Mine.GROUP):
		var mine: Mine = node as Mine
		if mine == null or mine.is_queued_for_deletion():
			continue
		var mine_cell: Vector2i = NavGrid.position_to_cell(mine.global_position)
		for dx: int in range(-reach, reach + 1):
			for dy: int in range(-reach, reach + 1):
				var cell: Vector2i = mine_cell + Vector2i(dx, dy)
				if StageData.cell_to_position(cell).distance_to(mine.global_position) <= MINE_DANGER_DISTANCE:
					blocked.append(cell)
	return blocked


## 赤い壁を地雷で壊して通る敵か（自分で地雷を置く敵だけ）。
func _can_breach_walls() -> bool:
	return stats.max_mines > 0 and stats.mine_interval > 0.0


## 道の次のマスが赤い壁だったときに呼ばれる。wall_direction は壁のある向き。
## 壊せる敵（黄）が上書きして、地雷を置くなどする。ふつうの敵は何もしない。
func _breach_wall_ahead(_wall_direction: Vector2) -> void:
	pass


## 道を次のフレームで探し直させる（地雷を置いた直後など、通れるマスが変わったとき）。
func _invalidate_path() -> void:
	_path_timer = 0.0


## 次の動きを決めるくじ。stats.move_decision_min〜max 秒ごとに引き、stats.retreat_chance の確率で
## 「後退」、それ以外は「前進」にする（茶は 2〜4 秒ごとに 前進75%・後退25%）。
## 後退が出たら、下がる先（味方か、自機から離れるマス）をここで決める。
func _update_move_decision(delta: float) -> void:
	if stats.retreat_chance <= 0.0:
		return
	_decision_timer -= delta
	if _decision_timer > 0.0:
		return
	_decision_timer = randf_range(stats.move_decision_min, stats.move_decision_max)
	_is_retreating = (nav != null and is_instance_valid(target)
			and not target.is_queued_for_deletion() and randf() < stats.retreat_chance)
	_has_retreated = false
	_retreat_ally = null
	if _is_retreating:
		_retreat_ally = RetreatPlanner.find_ally(
				self, target, RETREAT_ALLY_MIN_GAIN_TILES * float(Constants.TILE_SIZE))
		if _retreat_ally == null:
			_retreat_cell = RetreatPlanner.find_away_cell(self, target, nav, _get_blocked_cells())
	_invalidate_path()


## 下がる先に着いたか。味方のところへ下がるときは、味方の近くまで来たら（または味方が
## いなくなったら）着いたことにする。いちど着いたら、次のくじまで「着いた」ままにする。
func _has_reached_retreat() -> bool:
	if _has_retreated:
		return true
	if _retreat_ally != null:
		_has_retreated = (not is_instance_valid(_retreat_ally) or _retreat_ally.is_queued_for_deletion()
				or global_position.distance_to(_retreat_ally.global_position)
				<= RETREAT_ALLY_TILES * float(Constants.TILE_SIZE))
	else:
		_has_retreated = NavGrid.position_to_cell(global_position) == _retreat_cell \
				and not _off_grid_from(_retreat_cell)
	return _has_retreated


## cell の中心から外れているか（着いたかどうかを、マスの中心で決めるため）。
func _off_grid_from(cell: Vector2i) -> bool:
	return global_position.distance_to(StageData.cell_to_position(cell)) > PATH_ARRIVE_DISTANCE
