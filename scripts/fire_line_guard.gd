class_name FireLineGuard
extends RefCounted
## 撃つ前に、弾の通り道のそばに、味方や、爆発すると巻きこまれる地雷がないかを調べる
## （白の EnemyGhost と、橙の EnemyShotgun が使う）。
## よけきれない味方がいるかどうか（is_helpless_ally_near_path）は、味方を撃たないようにする色
## （TankStats.avoid_ally_fire。灰・茶・青・黄のほか）が撃つ直前に調べる（EnemyAim.try_fire）。
## 当たる線を選ぶときの味方への危なさ（FireLineChoice.rate）も、ここの調べ方を使う。
## 通り道は、戦車の中心から砲口を通り、壁で跳ね返りながら、最後に壁に当たって消える所までの折れ線。
## 自機に当たって止まる所より先も数える（自機がよけると、弾はその先まで飛ぶため）。

## 通り道のそばとみなす幅（px）。弾の太さに足す。黒の EnemyAce.FIRE_LINE_MARGIN と同じで、
## 弾が飛んでいる間に味方が少し動いても当たらないように、マスの半分ぶん太くする。
const MARGIN: float = Constants.TILE_SIZE * 0.5
## 戦車の体の、中心からの大きさ（px）。マスの半分とみなす（実物より少しだけ大きい）。
const TANK_HALF_SIZE: float = Constants.TILE_SIZE * 0.5


## tank が angle_rad の向きへ撃った弾の通り道（折れ線の点の列。先頭は tank の中心）。
## max_bounces 回まで壁で跳ね返り、次に壁に当たる所（壁が無ければ、調べる長さの先）で終わる。
## 壁に当たる所は、tracer を使って、弾と同じ太さの円で調べる。
static func get_bullet_path(
		tank: Tank,
		tracer: RicochetTracer,
		space: PhysicsDirectSpaceState2D,
		angle_rad: float,
		muzzle_distance: float,
		max_bounces: int) -> PackedVector2Array:
	var dir: Vector2 = Vector2.from_angle(angle_rad)
	var origin: Vector2 = tank.global_position + dir * muzzle_distance
	var path: PackedVector2Array = [tank.global_position]
	for bounce: int in max_bounces + 1:
		var hit: Dictionary = tracer.cast_bullet(space, origin, dir, Constants.LAYER_WALL, [])
		if hit.is_empty():
			path.append(origin + dir * RicochetTracer.CAST_LENGTH)
			return path
		var center: Vector2 = hit["center"] as Vector2
		path.append(center)
		var normal: Vector2 = _snap_normal_to_axis(hit["normal"] as Vector2)
		if normal.is_zero_approx():
			return path
		dir = dir.bounce(normal).normalized()
		origin = center + normal * RicochetTracer.BOUNCE_OFFSET
	return path


## path のそば（弾より MARGIN だけ太い線）に、味方の戦車がいるか、弾が飛んでいる間に入ってきそうか。
## tank（撃つ本人）と target（自機）は数えない。bullet_speed は弾の速さ（px/秒）。
static func is_ally_near_path(
		tank: Tank, target: Tank, path: PackedVector2Array, bullet_speed: float) -> bool:
	var limit: float = TANK_HALF_SIZE + Bullet.RADIUS + MARGIN
	for node: Node in tank.get_tree().get_nodes_in_group(Tank.GROUP):
		var ally: Tank = node as Tank
		if ally == null or ally == tank or ally == target or ally.is_queued_for_deletion():
			continue
		if _distance_to_path(ally.global_position, path) < limit:
			return true
		if _will_meet_bullet(ally, path, bullet_speed, limit):
			return true
	return false


## path を飛ぶ弾（速さ bullet_speed）が、よけきれない味方に当たりそうか。path の先頭は撃つ本人の中心で、
## 弾は muzzle_distance だけ先の砲口から飛び始める。tank（撃つ本人）と、敵でない戦車（自機）は数えない
## （撃つ本人は、跳ね返ってきた自分の弾を自分でよける）。
## 通り道のそばにいる味方に、その区間を飛んでくる弾をよけきれるかをたずね（Tank.can_dodge_bullet_line）、
## よけきれない味方（動けない敵や、近すぎて間に合わない敵）が1台でもいれば true。
## 動ける味方は自分でよけるので、そのそばを通る線でも撃ってよい。
static func is_helpless_ally_near_path(
		tank: Tank, path: PackedVector2Array, muzzle_distance: float, bullet_speed: float) -> bool:
	var limit: float = TANK_HALF_SIZE + Bullet.RADIUS + MARGIN
	for node: Node in tank.get_tree().get_nodes_in_group(Tank.GROUP):
		var ally: Tank = node as Tank
		if (ally == null or ally == tank or ally.is_queued_for_deletion()
				or (ally.collision_layer & tank.collision_layer) == 0):
			continue
		for index: int in path.size() - 1:
			var start: Vector2 = path[index]
			var length: float = start.distance_to(path[index + 1])
			if is_zero_approx(length):
				continue
			var dir: Vector2 = (path[index + 1] - start) / length
			if index == 0:
				# 弾は戦車の中心ではなく、砲口から飛び始める。
				start += dir * muzzle_distance
				length -= muzzle_distance
			if length <= 0.0:
				continue
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
					ally.global_position, start, start + dir * length)
			if closest.distance_to(ally.global_position) >= limit:
				continue
			if not ally.can_dodge_bullet_line(start, dir, length, bullet_speed):
				return true
	return false


## ally がいまの向き・速さのまま動いたとき、path を飛ぶ弾と limit（px）より近くですれちがうか
## （撃ったあとに、動いている味方が弾の通り道へ入ってくるのを防ぐ）。白・灰＋茶・橙は秒数を区切らない。
static func _will_meet_bullet(
		ally: Tank, path: PackedVector2Array, bullet_speed: float, limit: float) -> bool:
	return will_meet_bullet_within(ally, path, bullet_speed, limit, INF)


## _will_meet_bullet を、撃ってから max_seconds 秒の間だけ調べるもの（FireLineChoice が使う。
## 先の長い予測は、巡回の曲がり角で外れやすく、使える線を減らしすぎるため）。
## 区間ごとに、弾と ally がどちらもまっすぐ動くとして、いちばん近づく時刻の距離を調べる。
static func will_meet_bullet_within(ally: Tank, path: PackedVector2Array, bullet_speed: float,
		limit: float, max_seconds: float) -> bool:
	if ally.velocity.is_zero_approx() or bullet_speed <= 0.0:
		return false
	var elapsed: float = 0.0
	for index: int in path.size() - 1:
		if elapsed >= max_seconds:
			break
		var length: float = path[index].distance_to(path[index + 1])
		if is_zero_approx(length):
			continue
		var seconds: float = length / bullet_speed
		# ally から見た、弾の場所（区間の始め）と、弾の速度。
		var offset: Vector2 = path[index] - (ally.global_position + ally.velocity * elapsed)
		var relative: Vector2 = (path[index + 1] - path[index]) / seconds - ally.velocity
		var nearest_time: float = 0.0
		if not relative.is_zero_approx():
			nearest_time = clampf(-offset.dot(relative) / relative.length_squared(), 0.0,
					minf(seconds, max_seconds - elapsed))
		if (offset + relative * nearest_time).length() < limit:
			return true
		elapsed += seconds
	return false


## path のそばに地雷があり、撃つとその爆風に、tank（撃つ本人）か味方が巻きこまれそうか
## （置いたばかりの自分の地雷ごしに撃って、自分が爆発に巻きこまれるのを防ぐ）。
## 地雷から danger（px）以内に戦車がいれば「巻きこまれそう」とみなす。target（自機）は数えない
## （自機だけが巻きこまれる地雷は、撃ってよい）。だれが置いた地雷でも調べる。
static func is_risky_mine_near_path(
		tank: Tank, target: Tank, path: PackedVector2Array, danger: float) -> bool:
	var limit: float = Mine.RADIUS + Bullet.RADIUS + MARGIN
	for node: Node in tank.get_tree().get_nodes_in_group(Mine.GROUP):
		var mine: Mine = node as Mine
		if mine == null or mine.is_queued_for_deletion():
			continue
		if _distance_to_path(mine.global_position, path) >= limit:
			continue
		for other_node: Node in tank.get_tree().get_nodes_in_group(Tank.GROUP):
			var other: Tank = other_node as Tank
			if other == null or other == target or other.is_queued_for_deletion():
				continue
			if other.global_position.distance_to(mine.global_position) < danger:
				return true
	return false


## ally が、敵の弾をよけて、通り道にも入らないように動く味方か（Enemy.move_tank の BulletPathAvoid）。
## そういう味方は撃ったあとに通り道へ入ってこないので、FireLineChoice は先読みしない。
## 茶・青・黄も、黄緑から上の色の弾の通り道へは入らないが、ここでは数えない（弾のいまの向きの道しか
## 見ないので、跳ね返ったあとの道へは、跳ね返るまで入ってしまう。よけもしないので、先読みを続ける）。
static func stays_out_of_enemy_bullets(ally: Tank) -> bool:
	var s: TankStats = ally.stats
	return (ally is Enemy and s != null and s.move_speed > 0.0
			and s.enemy_bullet_dodge_rate > 0.0 and s.enemy_bullet_dodge_speed_scale > 0.0)


## path（先頭は撃つ戦車の中心）のうち、弾がじっさいに飛ぶ所（先頭の区間は砲口から）の折れ線。
## is_helpless_ally_near_path と同じ区切り方にする（中心から測ると、となりのマスの味方が、
## どの向きに撃っても「そば」や「入ってきそう」になってしまうため）。
static func flying_path(path: PackedVector2Array, muzzle_distance: float) -> PackedVector2Array:
	var flying: PackedVector2Array = path.duplicate()
	if flying.size() >= 2:
		var first_length: float = flying[0].distance_to(flying[1])
		if first_length <= muzzle_distance:
			flying.remove_at(0)
		else:
			flying[0] += (flying[1] - flying[0]) / first_length * muzzle_distance
	return flying


## point から path（折れ線）までの、いちばん近い距離（px）。FireLineChoice が使う。
static func distance_to_path(point: Vector2, path: PackedVector2Array) -> float:
	return _distance_to_path(point, path)


## point から path（折れ線）までの、いちばん近い距離（px）。
static func _distance_to_path(point: Vector2, path: PackedVector2Array) -> float:
	var nearest: float = INF
	for index: int in path.size() - 1:
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
				point, path[index], path[index + 1])
		nearest = minf(nearest, closest.distance_to(point))
	return nearest


## 壁の面の向きを、上下左右にそろえる（弾の跳ね返り方と同じにするため。Bullet と同じ決まり）。
static func _snap_normal_to_axis(normal: Vector2) -> Vector2:
	if absf(normal.y) < Bullet.AXIS_SNAP_THRESHOLD:
		return Vector2(signf(normal.x), 0.0)
	if absf(normal.x) < Bullet.AXIS_SNAP_THRESHOLD:
		return Vector2(0.0, signf(normal.y))
	return normal
