class_name EnemyAce
extends EnemyMineLayer
## 黒の敵（エース）。いちばん速く動き、高速弾を撃ち、弾をよけ、地雷も置く
## （地雷の使い方は黄の EnemyMineLayer と同じで、数値は data/enemy_black_stats.tres）。
## ・自機には近づきすぎず、stats.approach_distance_tiles マスの距離を保って、自機のまわりを回る
## ・自機が動く先を予測して撃つ。狙うのは、自機がいまの向き・速さのまま動いたときに弾が届く場所へ
##   向かう途中（stats.aim_lead_ratio。0.7 なら7割進んだ所）
## ・味方に当たりそうなときは撃たない。弾の通り道（砲口から、壁に当たって消える所まで）を、弾より
##   少し太い線で調べ、味方がいれば、線が空くまで待つ
## ・地雷（自分のも、ほかの敵のも）の爆風が届きそうな所には入らず、入っていたら先に離れる。
##   撃つと自分か味方が爆発に巻きこまれる地雷が弾の通り道にあるときも、撃たない

## 自機のまわりを回るとき、進む先がこのマス数ぶん空いているかを見て、ふさがっていれば逆回りにする
## （紫の enemy_hunter.gd と同じ回り方）。
const ORBIT_PROBE_TILES: float = 0.5
## 回っている間、自機との距離が approach_distance_tiles からこのマス数ずれたら、
## いっぱいまで内か外へ寄せる（ずれが小さい間は、ずれに合わせて少しだけ寄せる）。
const ORBIT_CORRECT_TILES: float = 1.0
## 先読みで見る時間の上限（秒）。遠くの自機を狙うときに、先を読みすぎないようにする。
const LEAD_MAX_SECONDS: float = 2.0
## 逆回りにしてからこの秒数がたつまでは、もう一度逆回りにはしない（せまい所で、毎フレーム向きを
## 変えてその場でふるえるのを防ぐ）。
const ORBIT_FLIP_MIN_SECONDS: float = 0.5
## 回れる所が無かったとき、この秒数だけ回るのをやめて、ふつうの巡回にまかせる。
const ORBIT_REST_SECONDS: float = 1.0
## 地雷から離れる向きを選ぶとき、まわりを何方向に分けて調べるか。
const ESCAPE_DIRECTION_COUNT: int = 16
## 地雷から離れる向きを選ぶとき、このマス数ぶん進んだ先で比べる。
const ESCAPE_PROBE_TILES: float = 1.0
## 地雷から離れる向きを選ぶとき、いま進んでいる向きに足す点（px）。
const ESCAPE_KEEP_BONUS: float = 8.0
## 地雷から離れる向きを選ぶとき、自機から遠ざかる向きに足す点（px）。自機が保つ距離より近いときだけ
## 足す（地雷をよけるうちに、自機へ近づきすぎないように）。
const ESCAPE_OUTWARD_BONUS: float = 24.0
## 地雷から離れる向きを選んだら、この秒数はその向きのまま進む（2つの地雷にはさまれた所で、
## 毎フレーム向きを選び直して抜け出せなくなるのを防ぐ）。
const ESCAPE_HOLD_SECONDS: float = 0.3
## 弾の通り道に味方や地雷がないかを調べるとき、弾の太さに足す幅（px）。弾が飛んでいる間に
## 味方が少し動いても当たらないように、マスの半分ぶん太くする。
const FIRE_LINE_MARGIN: float = Constants.TILE_SIZE * 0.5

## 自機のまわりを回る向き（+1 か -1）。回っていないとき（近づいている間）は 0。
var _orbit_sign: float = 0.0
## 最後に逆回りにしてからの秒数。
var _flip_age: float = INF
## 回るのをやめている残りの秒数。
var _orbit_rest: float = 0.0
## いま地雷から離れている向きと、その向きのまま進む残りの秒数。
var _escape_direction: Vector2 = Vector2.ZERO
var _escape_hold: float = 0.0
## いま、先読みした場所を狙っているか。false なら、Enemy と同じく自機のいまの場所を狙う。
var _is_leading: bool = false
var _ally_query: PhysicsShapeQueryParameters2D = null


## いま、先読みした場所を狙っているか（確認用の表示に使う）。
func is_leading() -> bool:
	return _is_leading and _has_direct_aim


## 自機がいまの向き・速さのまま動いたとき、弾が届くころにいる場所へ向かう途中の点。
## 自機が止まっていれば、いまの場所になる。
func get_lead_point() -> Vector2:
	var to_target: Vector2 = target.global_position - global_position
	var target_velocity: Vector2 = target.velocity
	# 「自機が t 秒後にいる場所までの距離」=「弾が t 秒で進む距離」になる t を解く（2次方程式）。
	var a: float = target_velocity.length_squared() - stats.bullet_speed * stats.bullet_speed
	if a >= 0.0:
		# 自機のほうが弾より速い。追いつけないので、先読みしない。
		return target.global_position
	var b: float = 2.0 * to_target.dot(target_velocity)
	var c: float = to_target.length_squared()
	var seconds: float = (-b - sqrt(b * b - 4.0 * a * c)) / (2.0 * a)
	seconds = clampf(seconds, 0.0, LEAD_MAX_SECONDS)
	return target.global_position + target_velocity * seconds * stats.aim_lead_ratio


## まっすぐ撃てるかを調べ直す。先読みした場所まで弾が届くなら、そこを狙う。
## 届かない（途中に壁や味方がある）なら、Enemy と同じく、自機のいまの場所へ撃てるかを調べる。
func _recalculate_direct_aim() -> void:
	_is_leading = false
	if stats.aim_lead_ratio > 0.0 and not target.velocity.is_zero_approx() \
			and _is_clear_to(get_lead_point()):
		_is_leading = true
		_has_direct_aim = true
		return
	super()


func _get_desired_aim_angle() -> float:
	if _is_leading and _has_direct_aim:
		return (get_lead_point() - global_position).angle()
	return super()


## 撃つ直前の確かめ。先読みで狙っているときは、いまの砲台の向きで、先読みした場所まで弾が届くかを見る
## （Enemy は「自機に当たるか」を見るが、先読みでは、いまの自機のいない所を狙っているため）。
func _confirm_shot() -> bool:
	if not (_is_leading and _has_direct_aim):
		return super()
	var shoot_dir: Vector2 = Vector2.from_angle(_turret.global_rotation - _aim_error_rad)
	return _is_clear_to(
			global_position + shoot_dir * global_position.distance_to(get_lead_point()))


## point まで、弾が何にも当たらずに届くか（弾の太さの円でなぞる）。自機に当たるのはよい。
func _is_clear_to(point: Vector2) -> bool:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var mask: int = Constants.LAYER_WALL | Constants.LAYER_PLAYER | Constants.LAYER_ENEMY
	var muzzle_distance: float = global_position.distance_to(_muzzle.global_position)
	var distance: float = global_position.distance_to(point)
	if distance <= muzzle_distance:
		return false
	var dir: Vector2 = (point - global_position) / distance
	var muzzle_position: Vector2 = global_position + dir * muzzle_distance
	# 戦車の中心から砲口までに障害物がある向きは撃てない。
	var muzzle_query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			global_position, muzzle_position, mask, [get_rid()])
	var muzzle_hit: Dictionary = space.intersect_ray(muzzle_query)
	if not muzzle_hit.is_empty():
		return (muzzle_hit["collider"] as Object) == target
	var hit: Dictionary = _cast_bullet(space, muzzle_position, dir, mask, [get_rid()])
	if hit.is_empty() or (hit["collider"] as Object) == target:
		return true
	# 最初に当たるのが、狙う場所より奥ならよい。
	return muzzle_position.distance_to(hit["center"] as Vector2) >= distance - muzzle_distance


## 狙いがついても、弾の通り道に味方がいる間は撃たない（むやみに撃って味方を倒さない）。
## 通り道に地雷があって、爆発すると自分か味方が巻きこまれるときも撃たない。
## 狙いはそのままにして、線が空くのを待つ。
func _process_fire() -> void:
	var dir: Vector2 = Vector2.from_angle(_turret.global_rotation)
	var reach: float = _get_fire_reach(dir)
	if _is_ally_in_line_of_fire(dir, reach) or _is_risky_mine_in_line_of_fire(dir, reach):
		_state = State.AIM
		return
	super()


## 砲口から dir へ撃った弾が、壁に当たって消える所までの長さ（px）。
## 黒の弾は反射しないので、最初の壁までだけを調べればよい。
func _get_fire_reach(dir: Vector2) -> float:
	var wall_hit: Dictionary = _cast_bullet(get_world_2d().direct_space_state,
			_muzzle.global_position, dir, Constants.LAYER_WALL, [])
	if wall_hit.is_empty():
		return RICOCHET_CAST_LENGTH
	return _muzzle.global_position.distance_to(wall_hit["center"] as Vector2)


## dir へ撃つと、味方に当たりそうか。砲口から reach の長さまでを、弾より FIRE_LINE_MARGIN だけ
## 太い円でなぞり、味方の戦車があれば true。
## 自機の後ろにいる味方も数える（先読みで撃つ弾は、外れて自機の後ろへ飛んでいくことがあるため）。
func _is_ally_in_line_of_fire(dir: Vector2, reach: float) -> bool:
	if _ally_query == null:
		var circle: CircleShape2D = CircleShape2D.new()
		circle.radius = Bullet.RADIUS + FIRE_LINE_MARGIN
		_ally_query = PhysicsShapeQueryParameters2D.new()
		_ally_query.shape = circle
		_ally_query.collision_mask = Constants.LAYER_ENEMY
		_ally_query.exclude = [get_rid()]
	_ally_query.transform = Transform2D(0.0, _muzzle.global_position)
	_ally_query.motion = dir * reach
	var fractions: PackedFloat32Array = get_world_2d().direct_space_state.cast_motion(_ally_query)
	return fractions.size() >= 2 and fractions[1] < 1.0


## dir へ撃つと、弾が地雷に当たり、その爆風が自分か味方に届きそうか
## （置いたばかりの自分の地雷ごしに撃って、自分が爆発に巻きこまれるのを防ぐ）。
## 砲口が地雷に重なっていても見つけられるように、戦車の中心からの線で調べる。
func _is_risky_mine_in_line_of_fire(dir: Vector2, reach: float) -> bool:
	var muzzle_distance: float = global_position.distance_to(_muzzle.global_position)
	for node: Node in get_tree().get_nodes_in_group(Mine.GROUP):
		var mine: Mine = node as Mine
		if mine == null or mine.is_queued_for_deletion():
			continue
		var offset: Vector2 = mine.global_position - global_position
		var along: float = offset.dot(dir)
		if along < 0.0 or along > muzzle_distance + reach:
			continue
		if absf(offset.dot(dir.orthogonal())) > Mine.RADIUS + Bullet.RADIUS + FIRE_LINE_MARGIN:
			continue
		if offset.length() < MINE_AVOID_DISTANCE or _is_ally_near(mine.global_position):
			return true
	return false


## 砲台をいつも自機へ向けるが、地雷を撃つのに砲台を使っている間は、そちらを優先する。
func _track_target(delta: float) -> void:
	if not _is_turret_busy():
		super(delta)


## 地雷の爆風が届きそうな所では、地雷を置かない（地雷にはさまれて動けなくなるのを防ぐ）。
func _can_place_mine_here() -> bool:
	return super() and not _is_in_mine_zone(_get_enemy_mines(), global_position)


## 道を探すのは近づいている間だけ。次に保つ距離まで来たら、回る向きを選び直す。
func _find_path(my_cell: Vector2i, destination: Vector2i) -> Array[Vector2i]:
	_orbit_sign = 0.0
	return super(my_cell, destination)


## 保つ距離（approach_distance_tiles マス）まで来たら、その距離のまま自機のまわりを回る。
## 地雷の爆風が届きそうな所にいる間は、回るより先に、地雷から離れる。
## 進む先がふさがっているか、進む先に地雷があれば逆回りにする。
func _hold_distance_step(delta: float) -> bool:
	if is_instance_valid(_breach_mine):
		# 赤い壁を壊す地雷を置いたところ。黄と同じ動きで、爆風の外まで下がる。
		return false
	_flip_age += delta
	var direction: Vector2 = Vector2.ZERO
	var mines: Array[Mine] = _get_enemy_mines()
	if _is_in_mine_zone(mines, global_position):
		_escape_hold -= delta
		if _escape_hold <= 0.0 or _escape_direction.is_zero_approx() or test_move(
				global_transform, _escape_direction * float(Constants.TILE_SIZE) * ORBIT_PROBE_TILES):
			_escape_direction = _get_mine_escape_direction(mines)
			_escape_hold = ESCAPE_HOLD_SECONDS
		direction = _escape_direction
		if direction.is_zero_approx():
			# 逃げ場が無い。動くと地雷へ近づくだけなので、その場で待つ。
			move_tank(Vector2.ZERO, delta)
			return true
	else:
		_escape_hold = 0.0
		if _orbit_rest > 0.0:
			_orbit_rest -= delta
			return false
		direction = _get_orbit_step_direction()
		if direction.is_zero_approx():
			# 回れる所が無い。しばらくは、ふつうの巡回にまかせる（その場でふるえないように）。
			_orbit_rest = ORBIT_REST_SECONDS
			return false
	# マスの中心から外れて動くので、あとで巡回に戻るときは、まず中心へ戻らせる。
	_off_grid = true
	_patrol_direction = direction
	move_tank(direction, delta)
	return true


## 自機のまわりを回る向き。いまの回り方がふさがっていれば、逆回りにする。
## どちら回りもふさがっているときと、逆回りにしたばかりなのにまたふさがったとき
## （せまい所にはさまれている）は Vector2.ZERO。
func _get_orbit_step_direction() -> Vector2:
	var to_target: Vector2 = target.global_position - global_position
	var distance: float = to_target.length()
	if is_zero_approx(distance):
		return Vector2.ZERO
	var toward: Vector2 = to_target / distance
	if is_zero_approx(_orbit_sign):
		_orbit_sign = _choose_orbit_sign(toward)
	var direction: Vector2 = _orbit_direction(toward, distance)
	if not _is_orbit_blocked(direction):
		return direction
	if _flip_age < ORBIT_FLIP_MIN_SECONDS:
		return Vector2.ZERO
	_orbit_sign = -_orbit_sign
	_flip_age = 0.0
	direction = _orbit_direction(toward, distance)
	if _is_orbit_blocked(direction):
		return Vector2.ZERO
	return direction


## 敵の地雷（自分のも、ほかの敵のも）の爆風が届きそうな所にいるか。
func _is_in_mine_zone(mines: Array[Mine], point: Vector2) -> bool:
	return _nearest_mine_distance(mines, point) < MINE_AVOID_DISTANCE


## mines のうち、point にいちばん近いものまでの距離（px）。無ければ INF。
func _nearest_mine_distance(mines: Array[Mine], point: Vector2) -> float:
	var nearest: float = INF
	for mine: Mine in mines:
		nearest = minf(nearest, mine.global_position.distance_to(point))
	return nearest


## 地雷から離れる向き。まわりの ESCAPE_DIRECTION_COUNT 方向のうち、進めて、進んだ先がいまより
## 地雷から遠くなる向きの中から、いちばん遠くなる向きを選ぶ（2つの地雷にはさまれていても、
## 横へ抜けられる）。そういう向きが無ければ Vector2.ZERO。
func _get_mine_escape_direction(mines: Array[Mine]) -> Vector2:
	var probe: float = float(Constants.TILE_SIZE) * ESCAPE_PROBE_TILES
	var current: float = _nearest_mine_distance(mines, global_position)
	var to_target: Vector2 = target.global_position - global_position
	var outward_bonus: float = 0.0
	if to_target.length() < stats.approach_distance_tiles * float(Constants.TILE_SIZE):
		outward_bonus = ESCAPE_OUTWARD_BONUS
	var best: Vector2 = Vector2.ZERO
	var best_score: float = -INF
	for index: int in ESCAPE_DIRECTION_COUNT:
		var direction: Vector2 = Vector2.from_angle(TAU * float(index) / float(ESCAPE_DIRECTION_COUNT))
		var ahead: float = _nearest_mine_distance(mines, global_position + direction * probe)
		# いまより地雷へ近づく向きは、ほかの点がよくても選ばない。
		if ahead <= current or test_move(global_transform, direction * probe):
			continue
		# 同じくらい遠ざかれるなら、いま進んでいる向きと、自機から遠ざかる向きを選ぶ。
		var score: float = (ahead + ESCAPE_KEEP_BONUS * direction.dot(_patrol_direction)
				- outward_bonus * direction.dot(to_target.normalized()))
		if score > best_score:
			best_score = score
			best = direction
	return best


## 自機が置いたもの以外の地雷。
func _get_enemy_mines() -> Array[Mine]:
	var mines: Array[Mine] = []
	for node: Node in get_tree().get_nodes_in_group(Mine.GROUP):
		var mine: Mine = node as Mine
		if mine != null and not mine.is_queued_for_deletion() \
				and mine.placer_id != target.get_instance_id():
			mines.append(mine)
	return mines


## direction へ進めないか。壁・穴・ほかの戦車があるとき、進む先の道の上に地雷があるとき、
## 進む先が敵の地雷の爆風の届きそうな所のとき（回っているうちに、前に置いた地雷のそばへ
## 戻ってきて、爆発に巻きこまれるのを防ぐ）。
func _is_orbit_blocked(direction: Vector2) -> bool:
	var step: Vector2 = direction * float(Constants.TILE_SIZE) * ORBIT_PROBE_TILES
	if test_move(global_transform, step) or _own_mine_distance(direction) < MINE_AVOID_DISTANCE:
		return true
	return _is_in_mine_zone(_get_enemy_mines(), global_position + step)


## 回る向き（自機への向きと直角）に、距離のずれを直す分（自機へ寄る・離れる）を足した向き。
func _orbit_direction(toward: Vector2, distance: float) -> Vector2:
	var error_tiles: float = distance / float(Constants.TILE_SIZE) - stats.approach_distance_tiles
	var correction: float = clampf(error_tiles / ORBIT_CORRECT_TILES, -1.0, 1.0)
	return (toward.orthogonal() * _orbit_sign + toward * correction).normalized()


## 回り始める向きを選ぶ。ほかの黒がいれば、いちばん近い黒から離れる向き。いなければ、でたらめに選ぶ。
func _choose_orbit_sign(toward: Vector2) -> float:
	var nearest: EnemyAce = null
	for node: Node in get_tree().get_nodes_in_group(Tank.GROUP):
		var ace: EnemyAce = node as EnemyAce
		if ace == null or ace == self or ace.is_queued_for_deletion():
			continue
		if nearest == null or global_position.distance_squared_to(ace.global_position) \
				< global_position.distance_squared_to(nearest.global_position):
			nearest = ace
	if nearest == null:
		return 1.0 if randf() < 0.5 else -1.0
	var away: Vector2 = global_position - nearest.global_position
	return 1.0 if toward.orthogonal().dot(away) >= 0.0 else -1.0
