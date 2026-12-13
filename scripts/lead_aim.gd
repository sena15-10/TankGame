class_name LeadAim
extends RefCounted
## 自機が動く先を予測して狙う計算。予測の割合は stats.aim_lead_ratio
## （0.1 なら、弾が届くころに自機がいる場所へ向かう途中の1割の所を狙う）。
## ・まっすぐ撃つとき: get_lead_point・is_line_clear（赤 EnemyBerserker と、それを継ぐピンク。
##   計算は灰＋茶の EnemyGrayBrown.get_lead_point と同じ）
## ・跳ね返りで撃つとき: find_ricochet_angle・is_ricochet_line_clear（ピンク・金。仕様書 6-2）

## 予測で見る時間の上限（秒）。遠くの自機を狙うときに、先を読みすぎないようにする（灰＋茶・黒と同じ値）。
const MAX_SECONDS: float = 2.0
## 跳ね返った弾が、予測した場所からこの距離（px）以内を通れば「届く」とみなす（弾の半径に少し足した値）。
const RICOCHET_REACH: float = Bullet.RADIUS + 4.0


## tank が target を狙うとき、target がいまの向き・速さのまま動いたとして、弾が届くころにいる場所へ
## 向かう途中の点。弾より速く動く相手は、いまの場所を返す。
static func get_lead_point(tank: Tank, target: Tank) -> Vector2:
	var to_target: Vector2 = target.global_position - tank.global_position
	var target_velocity: Vector2 = target.velocity
	var bullet_speed: float = tank.stats.bullet_speed
	var a: float = target_velocity.length_squared() - bullet_speed * bullet_speed
	if a >= 0.0:
		return target.global_position
	var b: float = 2.0 * to_target.dot(target_velocity)
	var c: float = to_target.length_squared()
	var seconds: float = clampf((-b - sqrt(b * b - 4.0 * a * c)) / (2.0 * a), 0.0, MAX_SECONDS)
	return target.global_position + target_velocity * seconds * tank.stats.aim_lead_ratio


## angle_rad の向きへ撃った弾が、lead_point まで壁や味方に当たらずに届くか（target に当たるのはよい）。
## muzzle_distance は戦車の中心から砲口までの距離、tracer は弾の大きさの円を飛ばすのに使う。
static func is_line_clear(tank: Tank, target: Tank, tracer: RicochetTracer, muzzle_distance: float,
		lead_point: Vector2, angle_rad: float) -> bool:
	var space: PhysicsDirectSpaceState2D = tank.get_world_2d().direct_space_state
	var lead_distance: float = tank.global_position.distance_to(lead_point)
	if lead_distance <= muzzle_distance:
		return false
	var dir: Vector2 = Vector2.from_angle(angle_rad)
	var muzzle_position: Vector2 = tank.global_position + dir * muzzle_distance
	var mask: int = Constants.LAYER_WALL | Constants.LAYER_PLAYER | Constants.LAYER_ENEMY
	var muzzle_query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			tank.global_position, muzzle_position, mask, [tank.get_rid()])
	var muzzle_hit: Dictionary = space.intersect_ray(muzzle_query)
	if not muzzle_hit.is_empty() and (muzzle_hit["collider"] as Object) != target:
		return false
	var hit: Dictionary = tracer.cast_bullet(space, muzzle_position, dir, mask, [tank.get_rid()])
	return (hit.is_empty() or (hit["collider"] as Object) == target
			or muzzle_position.distance_to(hit["center"] as Vector2) >= lead_distance - muzzle_distance)


## 跳ね返りで撃つ角度 angle_rad（自機に当たる線）から、自機が動く先へ当たる角度を求める。
## 跳ね返る壁を鏡と考え、予測した場所を壁の向こうへ映した点を狙う（壁が平らなら、同じ壁で跳ね返って
## 予測した場所を通る）。予測で見る時間は、跳ね返りをふくめた弾の道のりで決める。
## 予測した場所まで届かない（別の壁や戦車にさえぎられる）ときは NAN を返す。
static func find_ricochet_angle(tank: Tank, target: Tank, tracer: RicochetTracer, muzzle_distance: float,
		angle_rad: float) -> float:
	var space: PhysicsDirectSpaceState2D = tank.get_world_2d().direct_space_state
	var path: PackedVector2Array = FireLineGuard.get_bullet_path(tank, tracer, space, angle_rad, muzzle_distance, 1)
	if path.size() < 3:
		return NAN
	var bounce: Vector2 = path[1]
	var normal: Vector2 = ((path[2] - bounce).normalized() - (bounce - path[0]).normalized()).normalized()
	if normal.is_zero_approx():
		return NAN
	var lead_point: Vector2 = get_ricochet_lead_point(tank, target, bounce)
	var mirrored: Vector2 = lead_point - 2.0 * (lead_point - bounce).dot(normal) * normal
	var lead_angle: float = (mirrored - tank.global_position).angle()
	if not is_ricochet_line_clear(tank, target, tracer, muzzle_distance, lead_angle):
		return NAN
	return lead_angle


## 跳ね返りで撃つときの予測した場所。bounce は跳ね返る所（弾の中心）。
static func get_ricochet_lead_point(tank: Tank, target: Tank, bounce: Vector2) -> Vector2:
	var distance: float = tank.global_position.distance_to(bounce) + bounce.distance_to(target.global_position)
	var seconds: float = minf(distance / maxf(tank.stats.bullet_speed, 1.0), MAX_SECONDS)
	return target.global_position + target.velocity * seconds * tank.stats.aim_lead_ratio


## angle_rad の向きへ撃った弾が、1回跳ね返ったあと、予測した場所のそば（RICOCHET_REACH 以内）を通り、
## そこまでに target 以外の戦車に当たらないか。
static func is_ricochet_line_clear(tank: Tank, target: Tank, tracer: RicochetTracer, muzzle_distance: float,
		angle_rad: float) -> bool:
	var space: PhysicsDirectSpaceState2D = tank.get_world_2d().direct_space_state
	var path: PackedVector2Array = FireLineGuard.get_bullet_path(tank, tracer, space, angle_rad, muzzle_distance, 1)
	if path.size() < 3:
		return false
	var lead_point: Vector2 = get_ricochet_lead_point(tank, target, path[1])
	var closest: Vector2 = Geometry2D.get_closest_point_to_segment(lead_point, path[1], path[2])
	if closest.distance_to(lead_point) > RICOCHET_REACH:
		return false
	var muzzle: Vector2 = tank.global_position + Vector2.from_angle(angle_rad) * muzzle_distance
	return (_is_segment_clear(tank, target, space, muzzle, path[1])
			and _is_segment_clear(tank, target, space, path[1], closest))


## from から to まで弾の太さでなぞって、target 以外の戦車に当たらないか（壁は path で見てあるので数えない）。
static func _is_segment_clear(tank: Tank, target: Tank, space: PhysicsDirectSpaceState2D,
		from: Vector2, to: Vector2) -> bool:
	var shape: CircleShape2D = CircleShape2D.new()
	shape.radius = Bullet.RADIUS
	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, from)
	query.motion = to - from
	query.collision_mask = Constants.LAYER_PLAYER | Constants.LAYER_ENEMY
	query.exclude = [tank.get_rid(), target.get_rid()]
	return is_equal_approx(space.cast_motion(query)[0], 1.0)
