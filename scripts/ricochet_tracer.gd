class_name RicochetTracer
extends RefCounted
## 弾の道のりをなぞる計算。砲口から撃った弾が、壁で跳ね返りながらどこへ飛び、相手に当たるかを調べる。
## 敵（EnemyAim）が1台につき1つ持ち、当たる線さがしと、撃つ直前の確かめに使う。

## 反射の道のりをなぞるとき、1区間ぶんに飛ばす長さ（ステージの対角線より長くする）。
const CAST_LENGTH: float = 1000.0
## 1区間を何回に分けて調べるか（2回で、およそ 0.02 ピクセルの精度になる）。
const CAST_STEPS: int = 2
## 当たった相手を調べるときに、食い込ませる深さ。
const CAST_MARGIN: float = 0.5
## 跳ね返った自分の弾との余裕。戦車の半径と弾の半径に足す距離（px）と、
## 向きを変えてずれる分の見込み（秒。この時間に動ける距離を足す）。
const SELF_MARGIN: float = 6.0
const SELF_CLEARANCE_SECONDS: float = 0.4
## 弾が戻るまでに曲がって動いてしまう分の見込み（動ける距離に掛ける倍率）。
const SELF_TURN_RATIO: float = 0.5
## 反射点から壁の法線方向へ少し離す距離（同じ壁に再ヒットしないため）。
const BOUNCE_OFFSET: float = 0.5

## なぞる弾の半径。
var bullet_radius: float = Bullet.RADIUS
var _cast_query: PhysicsShapeQueryParameters2D = null
## 直前の trace で自機に当たったとき、それまでに壁で跳ね返った回数（0 ならまっすぐの線）。
## ピンクが「跳ね返る線を先に選ぶ」ために見る。当たらなかったときは変えない。
var last_bounces: int = 0


## 1 本の角度について最大 max_bounces 回まで壁反射をたどり、自機に当たれば総距離を返す。
## tank は撃つ戦車、target はねらう相手（自機）。
## 途中でほかの敵や自分自身に当たる場合、または自機に届かない場合は -1.0 を返す。
## use_bullet_size が false なら細い線（レイキャスト）で、true なら弾と同じ太さの円でなぞる。
func trace(
		tank: Tank,
		target: Tank,
		space: PhysicsDirectSpaceState2D,
		angle_rad: float,
		muzzle_distance: float,
		max_bounces: int,
		use_bullet_size: bool) -> float:
	var dir: Vector2 = Vector2.from_angle(angle_rad)
	var mask: int = Constants.LAYER_WALL | Constants.LAYER_PLAYER | Constants.LAYER_ENEMY
	var muzzle_pos: Vector2 = tank.global_position + dir * muzzle_distance

	# 戦車の中心から砲口までに障害物がある向きは撃てないので除外する。
	var muzzle_query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			tank.global_position, muzzle_pos, mask, [tank.get_rid()])
	var muzzle_hit: Dictionary = space.intersect_ray(muzzle_query)
	if not muzzle_hit.is_empty():
		if (muzzle_hit["collider"] as Object) == target:
			last_bounces = 0
			return tank.global_position.distance_to(muzzle_hit["position"] as Vector2)
		return -1.0

	var origin: Vector2 = muzzle_pos
	var total_distance: float = muzzle_distance
	for bounce: int in max_bounces + 1:
		var exclude: Array[RID] = []
		if bounce == 0:
			exclude.append(tank.get_rid())
		var hit: Dictionary
		if use_bullet_size:
			hit = cast_bullet(space, origin, dir, mask, exclude)
		else:
			hit = _cast_ray(space, origin, dir, mask, exclude)
		if hit.is_empty():
			return -1.0
		var center: Vector2 = hit["center"] as Vector2
		total_distance += origin.distance_to(center)
		# 反射したあとの道のりが自分のそばを通る角度は使わない。動きながら撃つと、撃った後に
		# 自分が動いて、跳ね返ってきた自分の弾に当たることがあるため。
		if bounce > 0 and _passes_near_self(tank, origin, center, total_distance):
			return -1.0
		var collider: Object = hit["collider"] as Object
		if collider == target:
			last_bounces = bounce
			return total_distance
		# 途中で自分自身やほかの敵に当たる角度は使わない。
		if collider is Tank:
			return -1.0
		if bounce >= max_bounces:
			return -1.0
		var normal: Vector2 = _snap_normal_to_axis(hit["normal"] as Vector2)
		if normal.is_zero_approx():
			return -1.0
		dir = dir.bounce(normal).normalized()
		origin = center + normal * BOUNCE_OFFSET
	return -1.0


## 弾と同じ大きさの円を origin から dir の向きへ飛ばし、最初に何かに当たるところを調べる。
## 当たれば { "center": 当たる直前の円の中心, "normal": 当たった面の法線,
## "collider": 当たった相手 } を返す。何にも当たらなければ空の Dictionary を返す。
func cast_bullet(
		space: PhysicsDirectSpaceState2D,
		origin: Vector2,
		dir: Vector2,
		mask: int,
		exclude: Array[RID]) -> Dictionary:
	if _cast_query == null:
		var circle: CircleShape2D = CircleShape2D.new()
		circle.radius = bullet_radius
		_cast_query = PhysicsShapeQueryParameters2D.new()
		_cast_query.shape = circle
	_cast_query.collision_mask = mask
	_cast_query.exclude = exclude

	# cast_motion の細かさは「飛ばす長さの 1/256」ほどなので、
	# 1回目で大まかな場所を見つけ、その区間だけをもう一度調べて精度を上げる。
	var start: Vector2 = origin
	var length: float = CAST_LENGTH
	var safe_center: Vector2 = origin
	var unsafe_center: Vector2 = origin
	for step: int in CAST_STEPS:
		_cast_query.transform = Transform2D(0.0, start)
		_cast_query.motion = dir * length
		var fractions: PackedFloat32Array = space.cast_motion(_cast_query)
		if fractions.size() < 2 or fractions[1] >= 1.0:
			if step == 0:
				return {}
			break
		safe_center = start + dir * (length * fractions[0])
		unsafe_center = start + dir * (length * fractions[1])
		start = safe_center
		length = safe_center.distance_to(unsafe_center) + CAST_MARGIN

	# 当たった相手と法線は、少しだけ食い込ませた位置で調べる。
	_cast_query.transform = Transform2D(0.0, unsafe_center + dir * CAST_MARGIN)
	_cast_query.motion = Vector2.ZERO
	var rest: Dictionary = space.get_rest_info(_cast_query)
	if rest.is_empty():
		return {}
	return {
		"center": safe_center,
		"normal": rest["normal"] as Vector2,
		"collider": instance_from_id(rest["collider_id"] as int),
	}


## 弾の道のり a→b（b に着くまでの道のりの長さが arrive_distance）が、自分のそばを通るか。
## 2つの見込みのどちらかで近ければ「通る」とする:
## ・今の速さのまま進んだとき、弾が b に着くまでに自分が通る線（余裕は SELF_CLEARANCE_SECONDS ぶん）
## ・どの向きへ曲がってもよいとして、弾が b に着くまでに動ける距離の SELF_TURN_RATIO 倍の円
func _passes_near_self(tank: Tank, a: Vector2, b: Vector2, arrive_distance: float) -> bool:
	var travel_time: float = arrive_distance / maxf(tank.stats.bullet_speed, 1.0)
	var base: float = float(Constants.TILE_SIZE) * 0.5 + Bullet.RADIUS + SELF_MARGIN
	var future: Vector2 = tank.global_position + tank.velocity * travel_time
	var points: PackedVector2Array = Geometry2D.get_closest_points_between_segments(
			a, b, tank.global_position, future)
	if points[0].distance_to(points[1]) < base + tank.stats.move_speed * SELF_CLEARANCE_SECONDS:
		return true
	var closest: Vector2 = Geometry2D.get_closest_point_to_segment(tank.global_position, a, b)
	return closest.distance_to(tank.global_position) < base + tank.stats.move_speed * travel_time * SELF_TURN_RATIO


## 細い線（レイキャスト）を origin から dir の向きへ飛ばす。戻り値の形は cast_bullet と同じ。
func _cast_ray(
		space: PhysicsDirectSpaceState2D,
		origin: Vector2,
		dir: Vector2,
		mask: int,
		exclude: Array[RID]) -> Dictionary:
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			origin, origin + dir * CAST_LENGTH, mask, exclude)
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return {}
	return {
		"center": hit["position"] as Vector2,
		"normal": hit["normal"] as Vector2,
		"collider": hit["collider"] as Object,
	}


func _snap_normal_to_axis(normal: Vector2) -> Vector2:
	if absf(normal.y) < Bullet.AXIS_SNAP_THRESHOLD:
		return Vector2(signf(normal.x), 0.0)
	if absf(normal.x) < Bullet.AXIS_SNAP_THRESHOLD:
		return Vector2(0.0, signf(normal.y))
	return normal
