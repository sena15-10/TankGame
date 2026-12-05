class_name EnemyHunter
extends Enemy
## 紫の敵（ハンター）。自機より速く動き、道探しで壁を回りこんで自機を追いかける
## （追いかけ方・撃ち方・弾のよけ方は Enemy と同じで、数値は data/enemy_purple_stats.tres）。
## 2台以上いるときは、ほかの紫が通る道をよけて別の道から回りこみ、挟み撃ちにする。

## ほかの紫の道から、このマス数以内のマスをよける。道のマスだけをよけると、広い場所では
## すぐとなりを並んで進むだけになり、挟み撃ちにならないため。
const PINCER_AVOID_TILES: int = 2
## 自機のまわりと、自分のまわりのこのマス数は、ほかの紫の道の近くでも通ってよい
## （最後はみんな自機のそばに集まる。出発するときは、ほかの紫のそばから離れられるようにする）。
const PINCER_FREE_TILES: int = 3
## 別の道が、いちばん近い道のこの倍率より長いときは、回りこまずに近い道を行く
## （遠回りしすぎて、いつまでも着かないのを防ぐ）。
const PINCER_MAX_RATIO: float = 2.5
## 自機のまわりを回るとき、進む先がこのマス数ぶん空いているかを見て、ふさがっていれば逆回りにする。
const ORBIT_PROBE_TILES: float = 0.5
## 回っている間、自機との距離が approach_distance_tiles からこのマス数ずれたら、
## いっぱいまで内か外へ寄せる（ずれが小さい間は、ずれに合わせて少しだけ寄せる）。
const ORBIT_CORRECT_TILES: float = 1.0

## 自機のまわりを回る向き（+1 か -1）。回っていないとき（追いかけている間）は 0。
var _orbit_sign: float = 0.0


## 道を探す。先に、ほかの紫がこれから通るマスを「通れない」ことにして探し、
## 見つかれば（遠回りすぎなければ）その道を使う。無ければ、ふつうの近い道にする。
func _find_path(my_cell: Vector2i, destination: Vector2i) -> Array[Vector2i]:
	# 道を探すのは追いかけている間だけ。次に自機の近くへ着いたら、回る向きを選び直す。
	_orbit_sign = 0.0
	var shortest: Array[Vector2i] = super(my_cell, destination)
	var others: Array[Vector2i] = _get_other_hunter_cells(my_cell, destination)
	if shortest.is_empty() or others.is_empty():
		return shortest
	var blocked: Array[Vector2i] = _blocked_cells.duplicate()
	blocked.append_array(others)
	var detour: Array[Vector2i] = nav.find_path(my_cell, destination, blocked, _can_breach_walls())
	if detour.is_empty() or float(detour.size()) > float(shortest.size()) * PINCER_MAX_RATIO:
		return shortest
	return detour


## 自機の近く（approach_distance_tiles マス）まで来たら、止まったりでたらめに巡回したりせず、
## 距離を保ったまま自機のまわりを回る（でたらめに巡回すると、速いのですぐ離れてしまい、
## 追いかけ直して行ったり来たりになるため）。進む先がふさがっていれば逆回りにする。
func _hold_distance_step(delta: float) -> bool:
	var to_target: Vector2 = target.global_position - global_position
	var distance: float = to_target.length()
	if is_zero_approx(distance):
		return false
	var toward: Vector2 = to_target / distance
	if is_zero_approx(_orbit_sign):
		_orbit_sign = _choose_orbit_sign(toward)
	var probe: float = float(Constants.TILE_SIZE) * ORBIT_PROBE_TILES
	var direction: Vector2 = _orbit_direction(toward, distance)
	if test_move(global_transform, direction * probe):
		_orbit_sign = -_orbit_sign
		direction = _orbit_direction(toward, distance)
		if test_move(global_transform, direction * probe):
			# どちら回りもふさがっている。ふつうの巡回にまかせる。
			return false
	# マスの中心から外れて動くので、あとで巡回に戻るときは、まず中心へ戻らせる。
	_off_grid = true
	_patrol_direction = direction
	move_tank(direction, delta)
	return true


## 回る向き（自機への向きと直角）に、距離のずれを直す分（自機へ寄る・離れる）を足した向き。
func _orbit_direction(toward: Vector2, distance: float) -> Vector2:
	var tile: float = float(Constants.TILE_SIZE)
	var error_tiles: float = distance / tile - stats.approach_distance_tiles
	var correction: float = clampf(error_tiles / ORBIT_CORRECT_TILES, -1.0, 1.0)
	return (toward.orthogonal() * _orbit_sign + toward * correction).normalized()


## 回り始める向きを選ぶ。ほかの紫がいれば、いちばん近い紫から離れる向き（挟み撃ちの形になる）。
## いなければ、でたらめに選ぶ。
func _choose_orbit_sign(toward: Vector2) -> float:
	var nearest: EnemyHunter = null
	for node: Node in get_tree().get_nodes_in_group(Tank.GROUP):
		var hunter: EnemyHunter = node as EnemyHunter
		if hunter == null or hunter == self or hunter.is_queued_for_deletion():
			continue
		if nearest == null or global_position.distance_squared_to(hunter.global_position) 				< global_position.distance_squared_to(nearest.global_position):
			nearest = hunter
	if nearest == null:
		return 1.0 if randf() < 0.5 else -1.0
	var away: Vector2 = global_position - nearest.global_position
	return 1.0 if toward.orthogonal().dot(away) >= 0.0 else -1.0


## ほかの紫がこれから通るマスと、そのまわり。道をゆずり合って決まらなくならないように、
## 自分より先に作られた紫（インスタンスIDが小さい）の道だけをよける。
## 自分のまわりと、自機のまわりのマスは入れない。
func _get_other_hunter_cells(my_cell: Vector2i, destination: Vector2i) -> Array[Vector2i]:
	var marked: Dictionary[Vector2i, bool] = {}
	for node: Node in get_tree().get_nodes_in_group(Tank.GROUP):
		var hunter: EnemyHunter = node as EnemyHunter
		if hunter == null or hunter == self or hunter.is_queued_for_deletion() \
				or hunter.get_instance_id() > get_instance_id():
			continue
		for route_cell: Vector2i in hunter.get_route():
			for dx: int in range(-PINCER_AVOID_TILES, PINCER_AVOID_TILES + 1):
				for dy: int in range(-PINCER_AVOID_TILES, PINCER_AVOID_TILES + 1):
					var cell: Vector2i = route_cell + Vector2i(dx, dy)
					if _cell_distance(cell, destination) > PINCER_FREE_TILES 							and _cell_distance(cell, my_cell) > PINCER_FREE_TILES:
						marked[cell] = true
	var cells: Array[Vector2i] = []
	cells.assign(marked.keys())
	return cells


## 2つのマスの間の距離（マス数。縦と横の大きいほう）。
func _cell_distance(a: Vector2i, b: Vector2i) -> int:
	var offset: Vector2i = (a - b).abs()
	return maxi(offset.x, offset.y)
