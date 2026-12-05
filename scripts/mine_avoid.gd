class_name MineAvoid
extends RefCounted
## 敵が、敵の地雷（自分のも、ほかの敵のも）の爆発に巻きこまれないように動くための判定。
## 地雷から EnemyMineLayer.MINE_AVOID_DISTANCE 以内を「爆風が届きそうな所」とみなし、
## そこにいるときに、地雷から離れる向きを選ぶ。
## 自機が置いた地雷は数えない（自機が地雷で敵を倒せるように、仕様どおりにしておく）。
## 黒の EnemyAce が1台につき1つ持ち、爆風が届きそうな所にいる間、毎フレーム update() を呼ぶ。

## 離れる向きを選ぶとき、まわりを何方向に分けて調べるか。
const DIRECTION_COUNT: int = 16
## 離れる向きを選ぶとき、このマス数ぶん進んだ先で比べる。
const PROBE_TILES: float = 1.0
## 選んだ向きの先がこのマス数ぶん空いていなければ、向きを選び直す。
const BLOCK_PROBE_TILES: float = 0.5
## 離れる向きを選ぶとき、いま進んでいる向きに足す点（px）。
const KEEP_BONUS: float = 8.0
## 離れる向きを選ぶとき、自機から遠ざかる向きに足す点（px）。自機が保つ距離より近いときだけ
## 足す（地雷をよけるうちに、自機へ近づきすぎないように）。
const OUTWARD_BONUS: float = 24.0
## 離れる向きを選んだら、この秒数はその向きのまま進む（2つの地雷にはさまれた所で、
## 毎フレーム向きを選び直して抜け出せなくなるのを防ぐ）。
const HOLD_SECONDS: float = 0.3

## いま地雷から離れている向きと、その向きのまま進む残りの秒数。
var _direction: Vector2 = Vector2.ZERO
var _hold: float = 0.0


## 自機が置いたもの以外の地雷。player_id は自機の instance id（自機がもういなければ 0）。
static func get_mines(tank: Tank, player_id: int) -> Array[Mine]:
	var mines: Array[Mine] = []
	for node: Node in tank.get_tree().get_nodes_in_group(Mine.GROUP):
		var mine: Mine = node as Mine
		if mine != null and not mine.is_queued_for_deletion() and mine.placer_id != player_id:
			mines.append(mine)
	return mines


## point が、mines のどれかの爆風が届きそうな所か。
static func is_in_zone(mines: Array[Mine], point: Vector2) -> bool:
	return _nearest_distance(mines, point) < EnemyMineLayer.MINE_AVOID_DISTANCE


## 1フレームぶん。地雷から離れる向き（長さ1）を返す。逃げ場が無ければ Vector2.ZERO。
## moving_direction は tank がいま進んでいる向き、target_position は自機の場所、
## keep_distance は tank が自機との間に保つ距離（px）。
func update(
		tank: Tank,
		mines: Array[Mine],
		moving_direction: Vector2,
		target_position: Vector2,
		keep_distance: float,
		delta: float) -> Vector2:
	_hold -= delta
	if _hold <= 0.0 or _direction.is_zero_approx() or tank.test_move(
			tank.global_transform, _direction * float(Constants.TILE_SIZE) * BLOCK_PROBE_TILES):
		_direction = _choose_direction(tank, mines, moving_direction, target_position, keep_distance)
		_hold = HOLD_SECONDS
	return _direction


## 爆風が届きそうな所から出た。次に入ったときは、向きを選び直す。
func stop() -> void:
	_hold = 0.0


## mines のうち、point にいちばん近いものまでの距離（px）。無ければ INF。
static func _nearest_distance(mines: Array[Mine], point: Vector2) -> float:
	var nearest: float = INF
	for mine: Mine in mines:
		nearest = minf(nearest, mine.global_position.distance_to(point))
	return nearest


## 地雷から離れる向き。まわりの DIRECTION_COUNT 方向のうち、進めて、進んだ先がいまより
## 地雷から遠くなる向きの中から、いちばん遠くなる向きを選ぶ（2つの地雷にはさまれていても、
## 横へ抜けられる）。そういう向きが無ければ Vector2.ZERO。
func _choose_direction(
		tank: Tank,
		mines: Array[Mine],
		moving_direction: Vector2,
		target_position: Vector2,
		keep_distance: float) -> Vector2:
	var probe: float = float(Constants.TILE_SIZE) * PROBE_TILES
	var current: float = _nearest_distance(mines, tank.global_position)
	var to_target: Vector2 = target_position - tank.global_position
	var outward_bonus: float = 0.0
	if to_target.length() < keep_distance:
		outward_bonus = OUTWARD_BONUS
	var best: Vector2 = Vector2.ZERO
	var best_score: float = -INF
	for index: int in DIRECTION_COUNT:
		var direction: Vector2 = Vector2.from_angle(TAU * float(index) / float(DIRECTION_COUNT))
		var ahead: float = _nearest_distance(mines, tank.global_position + direction * probe)
		# いまより地雷へ近づく向きは、ほかの点がよくても選ばない。
		if ahead <= current or tank.test_move(tank.global_transform, direction * probe):
			continue
		# 同じくらい遠ざかれるなら、いま進んでいる向きと、自機から遠ざかる向きを選ぶ。
		var score: float = (ahead + KEEP_BONUS * direction.dot(moving_direction)
				- outward_bonus * direction.dot(to_target.normalized()))
		if score > best_score:
			best_score = score
			best = direction
	return best
