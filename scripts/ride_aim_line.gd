class_name RideAimLine
extends AimLine
## スペシャルモードで「命中率の高い色」（白・黒・金など。RideTank.has_smart_aim）に乗ったときのエイム線。
## ふつうのエイム線（砲口からカーソルまで）の代わりに、いま撃った弾が通る道を、壁での跳ね返りの先まで点線で見せる。
## 例: 跳ね返り 1 回の白なら「砲口 → 壁 → 次の壁」の折れ線。跳ね返り 2 回の色なら、もう 1 回ぶん先まで。
## ・線は壁だけで折れる。戦車では止めない（透明な白の場所が、線の止まり方で分かってしまわないように。AimLine と同じ）
## ・穴は弾が通るので、線も通る
## ・設定画面の「エイム線」でオフにすると、ふつうのエイム線（カーソルまで）にもどる
## 道のりは物理の計算（弾と同じ太さの円を飛ばす）で調べるので、物理のフレームで調べて、描くときはその結果を使う。

## 設定画面の「エイム線」（跳ね返りの先まで見せるか）。GameSettings.apply が入れる。
static var guide_enabled: bool = true

## 砲身の先が壁に入っていないかを調べるための、戦車の中心。null なら調べない。
var tank: Tank = null
## 跳ね返りの先まで見せる色に乗っているか。false なら、ふつうのエイム線のまま。
var smart: bool = false
## 弾が跳ね返る回数（乗っている色の性能）。
var max_bounces: int = 0
## 弾の半径（「強化あり」では大きくなることがある）。はじめて線を出す前に入れる。
var bullet_radius: float = Bullet.RADIUS:
	set(value):
		bullet_radius = value
		_tracer.bullet_radius = value

## 弾が通る道の角（砲口・跳ね返る点・止まる点）。グローバル座標。
var _path: PackedVector2Array = PackedVector2Array()
var _tracer: RicochetTracer = RicochetTracer.new()


func _physics_process(_delta: float) -> void:
	_path = trace_path() if shows_guide() and visible else PackedVector2Array()


func _draw() -> void:
	if not shows_guide():
		super()
		return
	var size: Vector2 = Vector2(dot_size, dot_size)
	for dot: Vector2 in get_path_dots(_path):
		draw_rect(Rect2(to_local(dot) - size / 2.0, size), dot_color)


## いま、跳ね返りの先まで見せる線を出すか。
func shows_guide() -> bool:
	return smart and guide_enabled and muzzle != null


## 砲口から砲台の向きへ撃った弾が通る道の角を返す（砲口・跳ね返る点…・最後に壁へ当たる点）。
## 砲身の先が壁に入っていて撃てないときは、空を返す。
func trace_path() -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var origin: Vector2 = muzzle.global_position
	if tank != null:
		var blocked: Dictionary = space.intersect_ray(PhysicsRayQueryParameters2D.create(
				tank.global_position, origin, Constants.LAYER_WALL))
		if not blocked.is_empty():
			return points
	var dir: Vector2 = muzzle.global_transform.x.normalized()
	points.append(origin)
	for bounce: int in max_bounces + 1:
		var hit: Dictionary = _tracer.cast_bullet(space, origin, dir, Constants.LAYER_WALL, [])
		if hit.is_empty():
			break
		var center: Vector2 = hit["center"] as Vector2
		points.append(center)
		var normal: Vector2 = _snap_normal(hit["normal"] as Vector2)
		if normal.is_zero_approx():
			break
		dir = dir.bounce(normal).normalized()
		origin = center + normal * RicochetTracer.BOUNCE_OFFSET
	return points


## 道の角（corners）にそって、dot_spacing ごとに並べた点の中心を返す。角をまたいでも、間隔は変えない。
func get_path_dots(corners: PackedVector2Array) -> PackedVector2Array:
	var dots: PackedVector2Array = PackedVector2Array()
	if dot_spacing <= 0.0 or corners.size() < 2:
		return dots
	# 次の点までの、残りの距離。角で余った分を、次の区間へ持ちこす。
	var until_next: float = 0.0
	for index: int in corners.size() - 1:
		var from: Vector2 = corners[index]
		var length: float = from.distance_to(corners[index + 1])
		var direction: Vector2 = from.direction_to(corners[index + 1])
		var at: float = until_next
		while at <= length:
			dots.append(from + direction * at)
			at += dot_spacing
		until_next = at - length
	return dots


## 弾と同じ決まりで、ほぼ真横・真上の面の向きを、きっちり軸にそろえる（Bullet の跳ね返りと同じ道にするため）。
static func _snap_normal(normal: Vector2) -> Vector2:
	if absf(normal.y) < Bullet.AXIS_SNAP_THRESHOLD:
		return Vector2(signf(normal.x), 0.0)
	if absf(normal.x) < Bullet.AXIS_SNAP_THRESHOLD:
		return Vector2(0.0, signf(normal.y))
	return normal
