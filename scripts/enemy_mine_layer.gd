class_name EnemyMineLayer
extends Enemy
## 黄の敵（マインレイヤー）。巡回しながら、stats.mine_interval ごとに通った道へ地雷を置く。
## 自分の地雷の爆風が届く範囲には入らないように、前に自分の地雷があれば向きを変える。
## 撃ち方（反射も読んで狙う）は Enemy と同じ。

## 自分の地雷に近づかない距離（px）。爆風の半径に、余裕として1マスぶんを足す。
const MINE_AVOID_DISTANCE: float = Mine.BLAST_RADIUS + Constants.TILE_SIZE
## 進む先の「道の上」と数える、横のずれの上限（px）。戦車の幅の半分より少し広くする。
const LANE_HALF_WIDTH: float = Constants.TILE_SIZE * 0.75
## 地雷を置くのは、進む先にこの距離ぶんの逃げ道があるときだけ（置いた直後に爆風から出られるように）。
const ESCAPE_DISTANCE: float = MINE_AVOID_DISTANCE
## 地雷を置く間隔は、stats.mine_interval のこの倍率の範囲でばらつかせる。
const MINE_INTERVAL_MIN_RATIO: float = 0.5
const MINE_INTERVAL_MAX_RATIO: float = 1.5

var _mine_timer: float = 0.0


func _ready() -> void:
	super()
	_reset_mine_timer()


## Enemy の巡回に、「自分の地雷をよける」と「地雷を置く」を足す。
func _patrol_step(delta: float) -> void:
	if stats.move_speed > 0.0 and not _patrol_direction.is_zero_approx():
		_steer_away_from_mines()
	super(delta)
	if _is_destroyed or stats.mine_interval <= 0.0:
		return
	_mine_timer -= delta
	if _mine_timer <= 0.0 and _can_place_mine_here() and try_place_mine():
		_reset_mine_timer()


func _reset_mine_timer() -> void:
	_mine_timer = stats.mine_interval * randf_range(
			MINE_INTERVAL_MIN_RATIO, MINE_INTERVAL_MAX_RATIO)


## 進む先に自分の地雷があれば、地雷からいちばん遠ざかれる向きへ変える。
## 横へ曲がるのはマスの中心の近くにいるときだけ（通路からはみ出さないため。Enemy と同じ）。
func _steer_away_from_mines() -> void:
	var ahead: float = _own_mine_distance(_patrol_direction)
	if ahead >= MINE_AVOID_DISTANCE:
		return
	var tile: float = float(Constants.TILE_SIZE)
	var cell_center: Vector2 = (global_position / tile).floor() * tile + Vector2(tile, tile) * 0.5
	var can_turn_sideways: bool = global_position.distance_to(cell_center) <= CELL_SNAP_LIMIT
	var options: Array[Vector2] = [
		_patrol_direction.orthogonal(), -_patrol_direction.orthogonal(), -_patrol_direction,
	]
	var best_direction: Vector2 = _patrol_direction
	var best_distance: float = ahead
	for option: Vector2 in options:
		var is_sideways: bool = option != -_patrol_direction
		if is_sideways and (not can_turn_sideways
				or test_move(Transform2D(0.0, cell_center), option * tile)):
			continue
		var distance: float = _own_mine_distance(option)
		if distance > best_distance:
			best_distance = distance
			best_direction = option
	if best_direction == _patrol_direction:
		return
	if best_direction != -_patrol_direction:
		global_position = cell_center
	_patrol_direction = best_direction
	_reset_turn_timer()


## direction の向きの道の上にある自分の地雷のうち、いちばん近いものまでの距離（px）。無ければ INF。
## 真横と後ろの地雷は数えない（置いた直後に、足元の地雷から離れられるように）。
func _own_mine_distance(direction: Vector2) -> float:
	var nearest: float = INF
	for mine: Mine in _get_own_mines():
		var offset: Vector2 = mine.global_position - global_position
		var along: float = offset.dot(direction)
		if along > 0.0 and absf(offset.dot(direction.orthogonal())) <= LANE_HALF_WIDTH:
			nearest = minf(nearest, along)
	return nearest


func _get_own_mines() -> Array[Mine]:
	var mines: Array[Mine] = []
	for node: Node in get_tree().get_nodes_in_group(Mine.GROUP):
		var mine: Mine = node as Mine
		if mine != null and not mine.is_queued_for_deletion() and mine.placer_id == get_instance_id():
			mines.append(mine)
	return mines


## いま地雷を置いてよいか。進む先に逃げ道があり、味方が爆風の範囲にいないときだけ置く
## （自機のそばには置いてよい。地雷は、自機が近づくと爆発する）。
func _can_place_mine_here() -> bool:
	if get_mines_available() <= 0:
		return false
	if test_move(global_transform, _patrol_direction * ESCAPE_DISTANCE):
		return false
	for node: Node in get_tree().get_nodes_in_group(Tank.GROUP):
		var tank: Tank = node as Tank
		if tank == null or tank == self or tank == target or tank.is_queued_for_deletion():
			continue
		if tank.global_position.distance_to(global_position) < MINE_AVOID_DISTANCE:
			return false
	return true
