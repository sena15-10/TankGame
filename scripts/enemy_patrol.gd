class_name EnemyPatrol
extends EnemyPath
## 敵の戦車の土台（巡回の部分）。道をたどらないとき（道が無い・もう十分近い）に、その場のまわりを
## 巡回する動きを受け持つ。巡回は、マスの中心を結ぶ線の上を上下左右に進む。
## 敵のスクリプトは、長くなりすぎないように、土台から順に4つに分けてある:
## Tank → EnemyPath（道をたどる・下がる）→ EnemyPatrol（その場のまわりの巡回）
## → EnemyAim（当たる線さがし・ねらい撃ち率）→ Enemy（状態の切りかえ・回避）。
## 敵はみな Enemy（か、それを継ぐ紫・赤・黄・黒）として使う。

## 巡回の向きを決めるときに、壁までの距離を調べる長さ。
const PATROL_PROBE_LENGTH: float = 2000.0
const PROBE_DIRECTIONS: Array[Vector2] = [
	Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP,
]
## 向きを変えるのは、マスの中心からこの距離以内にいるときだけ（通路からはみ出さないため）。
const CELL_SNAP_LIMIT: float = 2.0
## 気まぐれに向きを変える間隔は、stats.patrol_turn_interval のこの倍率の範囲でばらつかせる。
const TURN_INTERVAL_MIN_RATIO: float = 0.5
const TURN_INTERVAL_MAX_RATIO: float = 1.5
## 十分近いとき、進む向きと自機の方向の内積（cos）がこれより大きければ「自機へ向かっている」とみなす。
const NEAR_TOWARD_DOT: float = 0.3

var _patrol_direction: Vector2 = Vector2.ZERO
var _turn_timer: float = 0.0
## マスの中心を結ぶ線から外れているか（よけた後など）。巡回に戻る前に、いまのマスの中心へ戻る。
var _off_grid: bool = false


## 巡回の1フレームぶん。move_speed が 0 の敵は動かない。
## 自機へ近づく敵（stats.approach_distance_tiles > 0）は、まず道探しの道をたどる。
## 道が無いか、もう十分近いときは、その場のまわりを巡回する:
## stats.patrol_turn_interval が 0 なら、まっすぐ進み、壁（またはほかの戦車）に当たったら
## 向きを反対にして往復する。0 より大きければ、ときどき横へ曲がり、壁に当たったときも
## 空いている横の向きへ曲がる（どちらもふさがっていれば引き返す）。
func _patrol_step(delta: float) -> void:
	if stats.move_speed <= 0.0:
		return
	_update_move_decision(delta)
	var path_direction: Vector2 = _follow_path(delta)
	if not path_direction.is_zero_approx():
		# 上下左右に進む敵は、まずいまのマスの中心へ戻ってから道をたどるので、もう外れていない。
		# 斜めに進む敵は、マスの中心を結ぶ線から外れて進む。
		_off_grid = stats.move_diagonally
		_patrol_direction = path_direction
		move_tank(path_direction, delta)
		return
	if _is_near_enough() and _hold_distance_step(delta):
		return
	if _off_grid and _recenter_step(delta):
		return
	if _patrol_direction.is_zero_approx():
		_patrol_direction = _choose_patrol_direction()
	else:
		# 道をたどっていたときの斜めの向きが残っていることがある。その場の巡回は上下左右だけで動く
		# （斜めのままだと、横へ曲がれずに壁ぎわで向きを反対にし続けて、動けなくなるため）。
		_patrol_direction = _axis_direction(_patrol_direction)
	var wanders: bool = stats.patrol_turn_interval > 0.0
	if wanders:
		_turn_timer -= delta
		if _turn_timer <= 0.0 and _try_turn_sideways():
			_reset_turn_timer()
	# もう十分近いときは、自機のほうへは進まない（体当たりはしない）。横か後ろへ向きを変える。
	if _is_near_enough() and _patrol_direction.dot(
			(target.global_position - global_position).normalized()) > NEAR_TOWARD_DOT:
		if not _try_turn_sideways():
			_patrol_direction = -_patrol_direction
	move_tank(_patrol_direction, delta)
	if _is_destroyed or get_slide_collision_count() == 0:
		return
	if wanders and _try_turn_sideways():
		_reset_turn_timer()
	else:
		_patrol_direction = -_patrol_direction


## 自機の近くまで来て、近づくのをやめている間の1フレームぶん。ここで動かしたら true を返す。
## ふつうの敵は何もせず（false）、その場のまわりを巡回する。紫が上書きして、自機のまわりを回る。
func _hold_distance_step(_delta: float) -> bool:
	return false


## マスの中心から外れているとき、いまのマスの中心へ戻る1フレームぶん。まだ戻る途中なら true。
## その場のまわりの巡回は、マスの中心を結ぶ線の上を進む作り（曲がるのは中心でだけ）なので、
## 外れたままだと曲がれなくなる。
func _recenter_step(delta: float) -> bool:
	var center: Vector2 = StageData.cell_to_position(NavGrid.position_to_cell(global_position))
	var to_center: Vector2 = center - global_position
	if to_center.length() <= PATH_ARRIVE_DISTANCE:
		global_position = center
		_off_grid = false
		return false
	move_tank(to_center.normalized(), delta)
	return true


## 左右どちらか、1マス先まで空いている向きへ曲がる。曲がれたら true。
## マスの中心の近くにいるときだけ曲がり、曲がるときに中心へそろえる。
func _try_turn_sideways() -> bool:
	var tile: float = float(Constants.TILE_SIZE)
	var cell_center: Vector2 = (global_position / tile).floor() * tile + Vector2(tile, tile) * 0.5
	if global_position.distance_to(cell_center) > CELL_SNAP_LIMIT:
		return false
	var options: Array[Vector2] = [_patrol_direction.orthogonal(), -_patrol_direction.orthogonal()]
	options.shuffle()
	for option: Vector2 in options:
		if not test_move(Transform2D(0.0, cell_center), option * tile):
			global_position = cell_center
			_patrol_direction = option
			return true
	return false


func _reset_turn_timer() -> void:
	_turn_timer = stats.patrol_turn_interval * randf_range(
			TURN_INTERVAL_MIN_RATIO, TURN_INTERVAL_MAX_RATIO)


## 上下左右のうち、壁か穴までいちばん遠い向きを巡回の最初の向きにする
## （穴も戦車は通れないので、進める長さを測るときは壁と同じに数える）。
func _choose_patrol_direction() -> Vector2:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var best_direction: Vector2 = PROBE_DIRECTIONS[0]
	var best_distance: float = -1.0
	for probe: Vector2 in PROBE_DIRECTIONS:
		var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
				global_position, global_position + probe * PATROL_PROBE_LENGTH,
				Constants.LAYER_WALL | Constants.LAYER_HOLE)
		var hit: Dictionary = space.intersect_ray(query)
		var distance: float = PATROL_PROBE_LENGTH
		if not hit.is_empty():
			distance = global_position.distance_to(hit["position"] as Vector2)
		if distance > best_distance:
			best_distance = distance
			best_direction = probe
	return best_direction
