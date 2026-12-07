class_name BulletPathAvoid
extends RefCounted
## 敵が、敵の弾（自分の弾もふくむ）の通り道へ、自分から入らないための判定。
## 撃つ前の確かめ（FireLineGuard）は撃つ瞬間の味方しか見ないので、撃ったあとで味方が巡回や追いかけで
## 通り道へ入ってくると防げない（横から弾にぶつかることもある）。そこで、動くたびに調べる。
## 「通り道」は、弾がこのまま進むと BulletDodge.LOOKAHEAD_SECONDS 秒以内に通る所（弾のすぐ後ろもふくむ）
## のうち、弾の線から、よけ終わりの幅（BulletDodge と同じ）より近い所。ここで弾の線へ近づく動きは、
## 弾の進む向きと平行な分だけを残す（通り道の横をすべる。まっすぐ向かう動きなら、ほぼ止まる）。
## 弾の線から離れる動き（よける動き）は止めない。
## いま別の弾の当たる線の上にいるときは、その弾より先に来る弾の通り道だけをさける（先に来る弾を
## よけて逃げる動きを、あとから来る弾の通り道でじゃましないため）。
## 自機の弾には使わない（自機の弾をよけるかは、回避率のくじで決める仕様のため）。
## Enemy が move_tank の中で limit() を呼ぶ。

## 近づく動きを直したあと、ほかの弾の通り道にも入らないかを調べ直す回数。これで直しきれなければ止まる。
const MAX_PASSES: int = 3
## 弾の線へ「近づく」とみなす、距離の減り方の下限（px）。小数の誤差で、平行な動きを止めないため。
const CLOSER_EPSILON: float = 0.01


## direction（長さ1以下）の動きを、敵の弾の通り道へ入らない動きに直して返す。
static func limit(tank: Tank, direction: Vector2) -> Vector2:
	if direction.is_zero_approx() or tank.stats.move_speed <= 0.0:
		return direction
	var step: float = tank.stats.move_speed * BulletDodge.STEP_LOOKAHEAD_SECONDS
	var urgent: float = _most_urgent_time(tank)
	var result: Vector2 = direction
	for i: int in MAX_PASSES:
		var bullet: Bullet = _find_entered(tank, tank.global_position + result * step, urgent)
		if bullet == null:
			return result
		result = bullet.direction * result.dot(bullet.direction)
		if result.is_zero_approx():
			return Vector2.ZERO
	return Vector2.ZERO


## tank が next へ動くと、通り道へ入る（弾の線へ近づく）敵の弾。なければ null。
## urgent 秒より後に来る弾は数えない。
static func _find_entered(tank: Tank, next: Vector2, urgent: float) -> Bullet:
	var width: float = BulletDodge.TANK_RADIUS + Bullet.RADIUS + BulletDodge.SAFE_MARGIN
	for node: Node in tank.get_tree().get_nodes_in_group(Bullet.GROUP):
		var bullet: Bullet = node as Bullet
		if bullet == null or not bullet.from_enemy or bullet.is_queued_for_deletion():
			continue
		var next_distance: float = _lane_distance(bullet, next)
		if next_distance >= width or _arrival_time(bullet, next) >= urgent:
			continue
		if next_distance > _lane_distance(bullet, tank.global_position) - CLOSER_EPSILON:
			continue
		if _is_open(tank, bullet, next):
			return bullet
	return null


## いま当たる線の上にいる弾（自機の弾もふくむ）のうち、いちばん早く来る弾が来るまでの秒数。
## どの弾の線の上にもいなければ INF。
static func _most_urgent_time(tank: Tank) -> float:
	var hit_width: float = BulletDodge.TANK_RADIUS + Bullet.RADIUS + BulletDodge.HIT_MARGIN
	var urgent: float = INF
	for node: Node in tank.get_tree().get_nodes_in_group(Bullet.GROUP):
		var bullet: Bullet = node as Bullet
		if bullet == null or bullet.is_queued_for_deletion():
			continue
		if _lane_distance(bullet, tank.global_position) < hit_width \
				and _is_open(tank, bullet, tank.global_position):
			urgent = minf(urgent, _arrival_time(bullet, tank.global_position))
	return urgent


## point から bullet の線までの距離（px）。point が通り道の長さの外（弾の後ろ、または
## LOOKAHEAD_SECONDS 秒より先）なら INF。弾の真横（体が重なる近さ）は、弾の後ろでも数える。
static func _lane_distance(bullet: Bullet, point: Vector2) -> float:
	var offset: Vector2 = point - bullet.global_position
	var along: float = offset.dot(bullet.direction)
	var reach: float = bullet.get_speed() * BulletDodge.LOOKAHEAD_SECONDS + BulletDodge.TANK_RADIUS
	if along < -(BulletDodge.TANK_RADIUS + Bullet.RADIUS) or along > reach:
		return INF
	return absf(offset.dot(bullet.direction.orthogonal()))


## bullet が point の横まで来るまでの秒数（もう横を過ぎていれば 0）。
static func _arrival_time(bullet: Bullet, point: Vector2) -> float:
	return maxf((point - bullet.global_position).dot(bullet.direction), 0.0) / bullet.get_speed()


## bullet が point の横まで、壁に当たらずに来るか（壁があれば、そこで跳ね返るか消える）。
static func _is_open(tank: Tank, bullet: Bullet, point: Vector2) -> bool:
	var along: float = (point - bullet.global_position).dot(bullet.direction)
	if along <= 0.0:
		return true
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			bullet.global_position, bullet.global_position + bullet.direction * along,
			Constants.LAYER_WALL)
	return tank.get_world_2d().direct_space_state.intersect_ray(query).is_empty()
