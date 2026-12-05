class_name FireLineGuard
extends RefCounted
## 撃つ前に、弾の通り道のそばに、味方や、爆発すると巻きこまれる地雷がないかを調べる
## （白の EnemyGhost が使う）。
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


## path のそば（弾より MARGIN だけ太い線）に、味方の戦車がいるか。tank（撃つ本人）と
## target（自機）は数えない。
static func is_ally_near_path(tank: Tank, target: Tank, path: PackedVector2Array) -> bool:
	var limit: float = TANK_HALF_SIZE + Bullet.RADIUS + MARGIN
	for node: Node in tank.get_tree().get_nodes_in_group(Tank.GROUP):
		var ally: Tank = node as Tank
		if ally == null or ally == tank or ally == target or ally.is_queued_for_deletion():
			continue
		if _distance_to_path(ally.global_position, path) < limit:
			return true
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
