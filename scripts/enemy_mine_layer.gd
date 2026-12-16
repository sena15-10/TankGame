class_name EnemyMineLayer
extends Enemy
## 黄の敵（マインレイヤー）。道探しで自機へ近づきながら、stats.mine_interval ごとに通った道へ
## 地雷を置く（自機の近くでは置く間隔を短くする）。撃ち方（反射も読んで狙う）は Enemy と同じ。
## 道が赤い壁でふさがれていれば、壁の手前に地雷を置いて下がり、爆風が届かない所から
## その地雷を撃って爆発させ、壁を壊して進む。
## 自分の地雷の爆風が届く範囲には入らないように、前に自分の地雷があれば向きを変える。
## 自機が地雷の爆風の届く所にいて、その地雷へまっすぐ撃てるときは、地雷を撃って爆発させ、
## 爆風で自機を倒そうとする（地雷は、自機がすぐそばまで来ないと自分では爆発しないため）。

## 自分の地雷に近づかない距離（px）。爆風の半径に、余裕として1マスぶんを足す。
const MINE_AVOID_DISTANCE: float = Mine.BLAST_RADIUS + Constants.TILE_SIZE
## 進む先の「道の上」と数える、横のずれの上限（px）。戦車の幅の半分より少し広くする。
const LANE_HALF_WIDTH: float = Constants.TILE_SIZE * 0.75
## 地雷を置くのは、進む先にこの距離ぶんの逃げ道があるときだけ（置いた直後に爆風から出られるように）。
const ESCAPE_DISTANCE: float = MINE_AVOID_DISTANCE
## 地雷を置く間隔は、stats.mine_interval のこの倍率の範囲でばらつかせる。
const MINE_INTERVAL_MIN_RATIO: float = 0.5
const MINE_INTERVAL_MAX_RATIO: float = 1.5
## 自機がこの距離（マス）以内にいるときは、地雷を置く間隔を NEAR_PLAYER_MINE_RATE 倍の速さで数える
## （自機の行く先に地雷をまいて追いつめるため）。
const NEAR_PLAYER_MINE_TILES: float = 6.0
const NEAR_PLAYER_MINE_RATE: float = 2.0
## 壁を壊す地雷を撃つとき、砲台と地雷の方向の差がこの角度（度）以内なら撃つ。
const DETONATE_ANGLE_TOLERANCE_DEG: float = 2.0
## 地雷を置く前に、飛んでいる弾が来ないかを何秒先まで見るか。
const BULLET_LOOKAHEAD_SECONDS: float = 1.5

## 自機を爆風に巻きこむために撃つ地雷は、自機がこの距離（px）以内にいる地雷だけにする。
## 爆風の半径に少し足した値（爆風は戦車の体の端にかかれば当たるので、中心はもう少し遠くてよい）。
const ATTACK_TARGET_DISTANCE: float = Mine.BLAST_RADIUS + 8.0
## 自機を巻きこむ地雷を撃つとき、弾が届いたときの自分と地雷の距離が、これ（px）以上になるようにする。
## 弾が飛んでいる間に自分が地雷へ近づいても、爆風（戦車の体の端まで届く）に入らない距離。
const ATTACK_SAFE_DISTANCE: float = MINE_AVOID_DISTANCE

var _mine_timer: float = 0.0
## 自機を爆風に巻きこむために、いま撃とうとしている地雷。無ければ null。
var _attack_mine: Mine = null
## 赤い壁を壊すために置いた地雷。爆風が届かない所まで下がってから撃つ。
var _breach_mine: Mine = null


func _ready() -> void:
	super()
	_reset_mine_timer()


## Enemy の巡回に、「自分の地雷をよける」と「地雷を置く」を足す。
## 歩きながら置かない色（stats.mine_interval が 0。金）も、壁を壊す地雷と、自機のそばの地雷は撃つ。
func _patrol_step(delta: float) -> void:
	if stats.move_speed > 0.0 and not _patrol_direction.is_zero_approx():
		_steer_away_from_mines()
	super(delta)
	if _is_destroyed or (stats.mine_interval <= 0.0 and stats.max_mines <= 0):
		return
	_try_detonate_breach_mine(delta)
	_try_attack_with_mine(delta)
	if stats.mine_interval <= 0.0:
		return
	var rate: float = 1.0
	if is_instance_valid(target) and global_position.distance_to(target.global_position) \
			<= NEAR_PLAYER_MINE_TILES * float(Constants.TILE_SIZE):
		rate = NEAR_PLAYER_MINE_RATE
	_mine_timer -= delta * rate
	if _mine_timer <= 0.0 and _can_place_mine_here() and try_place_mine():
		_reset_mine_timer()
		# 置いた地雷のまわりは通らないので、道を探し直す。
		_invalidate_path()


## 赤い壁を壊して通るのは、地雷が残っているときだけ（無ければ回り込む道を探す）。
func _can_breach_walls() -> bool:
	return super() and get_mines_available() > 0


## 壁を壊す地雷を置いた直後は、道をたどらずに（巡回の動きで）爆風の外まで下がる。
func _follow_path(delta: float) -> Vector2:
	if is_instance_valid(_breach_mine) and global_position.distance_to(
			_breach_mine.global_position) < MINE_AVOID_DISTANCE:
		return Vector2.ZERO
	return super(delta)


## 道の次のマスが赤い壁。壁の手前（いまのマス）に地雷を置き、来た向きへ下がり始める。
func _breach_wall_ahead(wall_direction: Vector2) -> void:
	if is_instance_valid(_breach_mine) or get_mines_available() <= 0:
		return
	if _own_mine_distance_from(global_position) < Mine.BLAST_RADIUS or _is_ally_near(global_position):
		return
	if not try_place_mine():
		return
	for mine: Mine in _get_own_mines():
		if mine.global_position.distance_to(global_position) < 1.0:
			_breach_mine = mine
	_patrol_direction = -wall_direction
	_reset_turn_timer()
	_reset_mine_timer()
	_invalidate_path()


## 壁を壊す地雷が残っている間と、自機のそばの地雷を撃とうとしている間は、
## 砲台をその地雷を撃つのに使うので、見張りはしない。
func _is_turret_busy() -> bool:
	return is_instance_valid(_breach_mine) or is_instance_valid(_attack_mine)


## 壁を壊す地雷から爆風が届かない所まで離れたら、砲台を地雷へ向けて撃ち、爆発させる。
## 自機を狙っている間（照準・射撃）は、そちらを優先する。
func _try_detonate_breach_mine(delta: float) -> void:
	if not is_instance_valid(_breach_mine) or _breach_mine.is_queued_for_deletion():
		_breach_mine = null
		return
	if _state != State.PATROL:
		return
	var mine_position: Vector2 = _breach_mine.global_position
	if global_position.distance_to(mine_position) < MINE_AVOID_DISTANCE or _is_ally_near(mine_position):
		return
	_shoot_at_mine(_breach_mine, delta)


## 自機が爆風の届く所にいる地雷を探し、あれば砲台を向けて撃ち、爆発させる。
## 壁を壊す地雷があるときと、自機を狙っている間（照準・射撃）は、そちらを優先する。
func _try_attack_with_mine(delta: float) -> void:
	_attack_mine = null
	if _state != State.PATROL or is_instance_valid(_breach_mine):
		return
	_attack_mine = _find_attack_mine()
	if _attack_mine != null:
		_shoot_at_mine(_attack_mine, delta)


## 撃てば自機を爆風に巻きこめる地雷のうち、自分にいちばん近いもの。無ければ null。
## だれが置いた地雷でもよい（自機が置いた地雷でも、自機がそばにいれば撃つ）。
## 自分や味方が爆風に入る地雷と、途中に壁や戦車があってまっすぐ撃てない地雷は選ばない。
func _find_attack_mine() -> Mine:
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		return null
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var best: Mine = null
	var best_distance: float = INF
	for node: Node in get_tree().get_nodes_in_group(Mine.GROUP):
		var mine: Mine = node as Mine
		if mine == null or mine.is_queued_for_deletion():
			continue
		var mine_position: Vector2 = mine.global_position
		var distance: float = global_position.distance_to(mine_position)
		# 弾が地雷に届くまでの間に、自分が地雷へまっすぐ近づいたとしても安全な距離があるか。
		var approach: float = stats.move_speed * distance / maxf(stats.bullet_speed, 1.0)
		if distance >= best_distance or distance - approach < ATTACK_SAFE_DISTANCE:
			continue
		if mine_position.distance_to(target.global_position) > ATTACK_TARGET_DISTANCE \
				or _is_ally_near(mine_position):
			continue
		var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
				global_position, mine_position,
				Constants.LAYER_WALL | Constants.LAYER_PLAYER | Constants.LAYER_ENEMY, [get_rid()])
		if not space.intersect_ray(query).is_empty():
			continue
		best = mine
		best_distance = distance
	return best


## 砲台を mine へ向け、向いたら撃つ。弾が最初に当たるのが、その地雷のときだけ撃つ。
func _shoot_at_mine(mine: Mine, delta: float) -> void:
	var remaining: float = turn_turret_toward(mine.global_position, delta)
	if remaining > deg_to_rad(DETONATE_ANGLE_TOLERANCE_DEG) or not can_fire():
		return
	# 途中に壁や戦車があれば撃たない（弾が跳ね返って自分や味方に当たらないように）。
	var shoot_dir: Vector2 = Vector2.from_angle(_turret.global_rotation)
	var hit: Dictionary = _cast_bullet(get_world_2d().direct_space_state, _muzzle.global_position,
			shoot_dir, Constants.LAYER_WALL | Constants.LAYER_PLAYER | Constants.LAYER_ENEMY
			| Constants.LAYER_MINE, [get_rid()])
	if not hit.is_empty() and (hit["collider"] as Object) == mine:
		try_fire()


## 自分の地雷のうち、point にいちばん近いものまでの距離（px）。無ければ INF。
func _own_mine_distance_from(point: Vector2) -> float:
	var nearest: float = INF
	for mine: Mine in _get_own_mines():
		nearest = minf(nearest, mine.global_position.distance_to(point))
	return nearest


## point から MINE_AVOID_DISTANCE 以内に、味方の戦車（自分と自機は除く）がいるか。
func _is_ally_near(point: Vector2) -> bool:
	for node: Node in get_tree().get_nodes_in_group(Tank.GROUP):
		var tank: Tank = node as Tank
		if tank == null or tank == self or tank == target or tank.is_queued_for_deletion():
			continue
		if tank.global_position.distance_to(point) < MINE_AVOID_DISTANCE:
			return true
	return false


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


## direction の向きの道の上にある地雷のうち、いちばん近いものまでの距離（px）。無ければ INF。
## 自分の地雷だけでなく、ほかの黄の地雷もよける（どちらも爆風に巻き込まれるため）。
## 真横と後ろの地雷は数えない（置いた直後に、足元の地雷から離れられるように）。
func _own_mine_distance(direction: Vector2) -> float:
	var nearest: float = INF
	for node: Node in get_tree().get_nodes_in_group(Mine.GROUP):
		var mine: Mine = node as Mine
		if mine == null or mine.is_queued_for_deletion():
			continue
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
	return not _is_ally_near(global_position) and not _is_bullet_coming(global_position)


## これから BULLET_LOOKAHEAD_SECONDS 秒の間に、弾が point の爆風の範囲を通りそうか。
## 弾が地雷に当たるとすぐ爆発するので、置いた直後に自分が巻き込まれないようにする。
func _is_bullet_coming(point: Vector2) -> bool:
	for node: Node in get_tree().get_nodes_in_group(Bullet.GROUP):
		var bullet: Bullet = node as Bullet
		if bullet == null or bullet.is_queued_for_deletion():
			continue
		var reach: Vector2 = bullet.global_position \
				+ bullet.direction * bullet.get_speed() * BULLET_LOOKAHEAD_SECONDS
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
				point, bullet.global_position, reach)
		if closest.distance_to(point) < MINE_AVOID_DISTANCE:
			return true
	return false


## よける地雷（自機が置いたもの以外）。自機がもういないときは、すべての地雷をよける
## （自機が撃破されたあとも、巡回しながら地雷は置くので、いなくなった自機を見ないようにする）。
## 黄は使わない（よけない）。黒・白・金が使う。
func _get_avoid_mines() -> Array[Mine]:
	var player_id: int = target.get_instance_id() if is_instance_valid(target) else 0
	return MineAvoid.get_mines(self, player_id)
