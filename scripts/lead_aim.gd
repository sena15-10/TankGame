class_name LeadAim
extends RefCounted
## 自機が動く先を予測して、まっすぐ撃つときの狙い（赤 EnemyBerserker と、それを継ぐピンクが使う）。
## 計算は灰＋茶の EnemyGrayBrown.get_lead_point と同じ。予測の割合は stats.aim_lead_ratio
## （0.1 なら、弾が届くころに自機がいる場所へ向かう途中の1割の所を狙う）。

## 予測で見る時間の上限（秒）。遠くの自機を狙うときに、先を読みすぎないようにする（灰＋茶・黒と同じ値）。
const MAX_SECONDS: float = 2.0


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
