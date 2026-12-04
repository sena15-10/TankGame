class_name Enemy
extends Tank
## 敵の戦車。状態遷移で動く: 巡回・待機 → 照準 → 射撃。自機を見失うと巡回・待機に戻る。
## 灰・茶・緑・水色などの違いは、stats（data/ の .tres）の数値だけで決まる。
## stats.use_ricochet_aim が true の敵は、壁での反射を計算して、壁の向こうの自機も狙う。
## stats.patrol_while_ricochet_aim も true の敵（茶・青・黄）は、狙っている間も止まらずに動き続け、
## 砲台だけを相手へ向けて、動きながら撃つ。
## stats.track_target_while_patrol が true の敵（青）は、当たる線がない間も砲台を自機へ向け続ける。

enum State {
	PATROL,  ## 巡回・待機。move_speed が 0 ならその場で待つ。
	AIM,  ## 砲台を自機（または反射角）へ向ける。ふつうは止まるが、設定によっては巡回を続ける。
	FIRE,  ## 弾を撃つ（撃ったらすぐ照準に戻る）。
}

## 砲台とねらいの方向の差がこの角度以内になったら撃つ（通常照準）。
const FIRE_ANGLE_TOLERANCE_DEG: float = 5.0
## 反射照準で撃つときの許容角度（反射弾がずれないように厳しめにする）。
const RICOCHET_FIRE_ANGLE_TOLERANCE_DEG: float = 1.0
## 反射計算で飛ばすレイの角度刻み（度）と本数（360度 ÷ 2度 = 180本）。
const RICOCHET_ANGLE_STEP_DEG: float = 2.0
const RICOCHET_RAY_COUNT: int = 180
## 反射の道のりをなぞるとき、1区間ぶんに飛ばす長さ（ステージの対角線より長くする）。
const RICOCHET_CAST_LENGTH: float = 1000.0
## 1区間を何回に分けて調べるか（2回で、およそ 0.02 ピクセルの精度になる）。
const RICOCHET_CAST_STEPS: int = 2
## レイキャストで見つけた角度のうち、弾の太さで確かめ直す数の上限（道のりが短い順）。
const RICOCHET_MAX_VERIFY: int = 24
## 当たった相手を調べるときに、食い込ませる深さ。
const RICOCHET_CAST_MARGIN: float = 0.5
## 反射計算を行う間隔（秒）。
const RICOCHET_UPDATE_INTERVAL: float = 0.25
## 撃つ直前に当たらなかったとき、砲台の向きのまわりを調べ直す範囲（度）と刻み（度）。
## 動きながら狙うと 0.25 秒の間に数ピクセルずれるので、そのずれを直せるくらいの範囲にする。
const RICOCHET_REFINE_RANGE_DEG: float = 3.0
const RICOCHET_REFINE_STEP_DEG: float = 0.25
## 跳ね返った自分の弾が戻ってくるまでに、自分が動いてしまう時間の見込み（秒）。
const SELF_CLEARANCE_SECONDS: float = 0.6
## 反射点から壁の法線方向へ少し離す距離（同じ壁に再ヒットしないため）。
const RICOCHET_BOUNCE_OFFSET: float = 0.5
## 巡回の向きを決めるときに、壁までの距離を調べる長さ。
const PATROL_PROBE_LENGTH: float = 2000.0
const PROBE_DIRECTIONS: Array[Vector2] = [
	Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP,
]
## 向きを変えるのは、マスの中心からこの距離以内にいるときだけ（通路からはみ出さないため）。
const CELL_SNAP_LIMIT: float = 2.0
## 気まぐれに向きを変える間隔は、stats.patrol_turn_interval のこの倍率の範囲でばらつかせる。
const TURN_INTERVAL_MIN_RATIO: float = 0.5
const TURN_INTERVAL_MAX_RATIO: float = 1.5

## ねらう相手（自機）。いなくなったら巡回・待機に戻る。
var target: Tank = null

var _state: State = State.PATROL
var _patrol_direction: Vector2 = Vector2.ZERO
var _ricochet_timer: float = 0.0
var _has_ricochet_aim: bool = false
var _ricochet_aim_angle: float = 0.0
## 自機へまっすぐ撃てる（弾の太さでも当たる）か。true の間は、反射の角度ではなく、
## いまの自機の位置から毎フレーム計算した角度で狙う（動きながらでも狙いが古くならない）。
var _has_direct_aim: bool = false
var _aim_error_rad: float = 0.0
var _turn_timer: float = 0.0
var _cast_query: PhysicsShapeQueryParameters2D = null


func _ready() -> void:
	super()
	collision_layer = Constants.LAYER_ENEMY
	# 穴（LAYER_HOLE）もマスクに入れて、戦車が穴で止まるようにする。
	collision_mask = (Constants.LAYER_WALL | Constants.LAYER_PLAYER
			| Constants.LAYER_ENEMY | Constants.LAYER_BULLET | Constants.LAYER_HOLE)
	# 敵どうしで反射の計算が同じフレームに重ならないよう、最初のタイミングをずらす。
	_ricochet_timer = randf() * RICOCHET_UPDATE_INTERVAL
	_reset_turn_timer()


func _physics_process(delta: float) -> void:
	update_fire_cooldown(delta)
	if stats.use_ricochet_aim:
		_update_ricochet_aim(delta)
	match _state:
		State.PATROL:
			_process_patrol(delta)
		State.AIM:
			_process_aim(delta)
		State.FIRE:
			_process_fire()


## いまの状態の名前（確認用の表示に使う）。
func get_state_name() -> String:
	return State.keys()[_state]


func _process_patrol(delta: float) -> void:
	if _has_aim_target():
		# 「気づいた音」は鳴らさない。反射音とほぼ同じ音で、自機が動くたびに何度も鳴り、
		# 弾が反射していないのに反射音が聞こえるように感じられたため。
		stop_move_sound()
		_roll_aim_error()
		_state = State.AIM
		return
	_patrol_step(delta)
	if stats.track_target_while_patrol and not _is_destroyed:
		_track_target(delta)


## 当たる線がなくても（壁の向こうでも）、砲台を自機のいる方向へ回しておく。
## 先に向けておくと、線が通ったときに砲台を回す時間がいらず、すぐに撃てる。
func _track_target(delta: float) -> void:
	if is_instance_valid(target) and not target.is_queued_for_deletion():
		turn_turret_toward(target.global_position, delta)


## 巡回の1フレームぶん。move_speed が 0 の敵は動かない。
## stats.patrol_turn_interval が 0 なら、まっすぐ進み、壁（またはほかの戦車）に当たったら
## 向きを反対にして往復する。0 より大きければ、ときどき横へ曲がり、壁に当たったときも
## 空いている横の向きへ曲がる（どちらもふさがっていれば引き返す）。
func _patrol_step(delta: float) -> void:
	if stats.move_speed <= 0.0:
		return
	if _patrol_direction.is_zero_approx():
		_patrol_direction = _choose_patrol_direction()
	var wanders: bool = stats.patrol_turn_interval > 0.0
	if wanders:
		_turn_timer -= delta
		if _turn_timer <= 0.0 and _try_turn_sideways():
			_reset_turn_timer()
	move_tank(_patrol_direction, delta)
	if _is_destroyed or get_slide_collision_count() == 0:
		return
	if wanders and _try_turn_sideways():
		_reset_turn_timer()
	else:
		_patrol_direction = -_patrol_direction


## 左右どちらか、1マス先まで空いている向きへ曲がる。曲がれたら true。
## マスの中心の近くにいるときだけ曲がり、曲がるときに中心へそろえる。
func _try_turn_sideways() -> bool:
	var tile: float = float(Constants.TILE_SIZE)
	var cell_center: Vector2 = (global_position / tile).floor() * tile + Vector2(tile, tile) * 0.5
	if global_position.distance_to(cell_center) > CELL_SNAP_LIMIT:
		return false
	var options: Array[Vector2] = [_patrol_direction.orthogonal(), -_patrol_direction.orthogonal()]
	options.shuffle()
	for option: Vector2 in options:
		if not test_move(Transform2D(0.0, cell_center), option * tile):
			global_position = cell_center
			_patrol_direction = option
			return true
	return false


func _reset_turn_timer() -> void:
	_turn_timer = stats.patrol_turn_interval * randf_range(
			TURN_INTERVAL_MIN_RATIO, TURN_INTERVAL_MAX_RATIO)


func _process_aim(delta: float) -> void:
	if not _has_aim_target():
		_state = State.PATROL
		return
	var is_moving: bool = _should_patrol_while_aiming()
	if is_moving:
		_patrol_step(delta)
		if _is_destroyed:
			return
	var desired_angle: float = _get_desired_aim_angle() + _aim_error_rad
	var remaining: float = turn_turret_to_angle(desired_angle, delta)
	# 反射で狙うときは、反射弾がずれないように厳しめにする。
	var tolerance: float = deg_to_rad(RICOCHET_FIRE_ANGLE_TOLERANCE_DEG
			if stats.use_ricochet_aim and not _has_direct_aim else FIRE_ANGLE_TOLERANCE_DEG)
	if remaining > tolerance or not can_fire():
		return
	# 動いている間に狙いは古くなるので、撃つ直前に、いまの砲台の向きで本当に当たるかを確かめる。
	# 当たらなければ、近くの角度で当たるものを探して狙いを直し、砲台が向き直るのを待つ。
	if stats.use_ricochet_aim and not _confirm_shot():
		_refine_ricochet_aim()
		return
	_state = State.FIRE


## いまの砲台の向き（わざとずらした分は除く）に撃つと、弾が自機に当たるか（弾の太さで調べる）。
func _confirm_shot() -> bool:
	var angle: float = _turret.global_rotation - _aim_error_rad
	var muzzle_distance: float = global_position.distance_to(_muzzle.global_position)
	return _trace_ricochet_path(get_world_2d().direct_space_state, angle,
			muzzle_distance, stats.max_bounces, true) >= 0.0


## いまの砲台の向きのまわり（±RICOCHET_REFINE_RANGE_DEG）を細かく調べ、当たる角度があれば
## それを反射の狙いにする。無ければ狙いを失い、次の計算（0.25秒ごと）まで巡回に戻る。
func _refine_ricochet_aim() -> void:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var base_angle: float = _turret.global_rotation - _aim_error_rad
	var muzzle_distance: float = global_position.distance_to(_muzzle.global_position)
	var steps: int = int(RICOCHET_REFINE_RANGE_DEG / RICOCHET_REFINE_STEP_DEG)
	for i: int in range(1, steps + 1):
		for sign_value: float in [1.0, -1.0]:
			var angle: float = base_angle + sign_value * deg_to_rad(float(i) * RICOCHET_REFINE_STEP_DEG)
			if _trace_ricochet_path(space, angle, muzzle_distance, stats.max_bounces, true) >= 0.0:
				_ricochet_aim_angle = angle
				_has_ricochet_aim = true
				_has_direct_aim = false
				return
	_has_ricochet_aim = false
	_has_direct_aim = false


## 狙っている間も止まらずに動き続けるか。
func _should_patrol_while_aiming() -> bool:
	return stats.patrol_while_ricochet_aim and stats.move_speed > 0.0


func _process_fire() -> void:
	try_fire()
	_roll_aim_error()
	_state = State.AIM


func _has_aim_target() -> bool:
	if stats.use_ricochet_aim:
		return ((_has_ricochet_aim or _has_direct_aim) and is_instance_valid(target)
				and not target.is_queued_for_deletion())
	return _can_see_target()


func _get_desired_aim_angle() -> float:
	if stats.use_ricochet_aim and not _has_direct_aim:
		return _ricochet_aim_angle
	return (target.global_position - global_position).angle()


func _roll_aim_error() -> void:
	if stats.aim_error_deg <= 0.0:
		_aim_error_rad = 0.0
	else:
		_aim_error_rad = deg_to_rad(randf_range(-stats.aim_error_deg, stats.aim_error_deg))


## 0.25 秒ごとに壁反射の照準を計算し直す。
func _update_ricochet_aim(delta: float) -> void:
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		_has_ricochet_aim = false
		_has_direct_aim = false
		return
	_ricochet_timer -= delta
	if _ricochet_timer > 0.0:
		return
	_ricochet_timer = RICOCHET_UPDATE_INTERVAL
	_recalculate_ricochet_aim()
	_recalculate_direct_aim()


## 自機へまっすぐ撃てるか（弾の太さの円でなぞって、途中に壁や味方がないか）を調べ直す。
func _recalculate_direct_aim() -> void:
	var angle: float = (target.global_position - global_position).angle()
	var muzzle_distance: float = global_position.distance_to(_muzzle.global_position)
	_has_direct_aim = _trace_ricochet_path(
			get_world_2d().direct_space_state, angle, muzzle_distance, 0, true) >= 0.0


## 砲口から 360 度を 2 度刻み（180 本）でレイキャストを飛ばして壁での反射をなぞり、
## 自機に当たる角度のうち道のりが一番短いものを選ぶ。
## レイキャストは細い線なので、実際の弾（太さがある）が壁の角に引っかかる道のりも
## 「当たる」と読んでしまう。そこで、道のりが短い順に、弾と同じ太さの円でなぞり直して
## 確かめ、最初に合格した角度を使う。
func _recalculate_ricochet_aim() -> void:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var muzzle_distance: float = global_position.distance_to(_muzzle.global_position)

	# x に道のりの長さ、y に角度を入れる（sort() は x の小さい順に並べる）。
	var candidates: Array[Vector2] = []
	for i: int in RICOCHET_RAY_COUNT:
		var angle_rad: float = deg_to_rad(float(i) * RICOCHET_ANGLE_STEP_DEG)
		var distance: float = _trace_ricochet_path(
				space, angle_rad, muzzle_distance, stats.max_bounces, false)
		if distance >= 0.0:
			candidates.append(Vector2(distance, angle_rad))
	candidates.sort()

	_has_ricochet_aim = false
	for index: int in mini(candidates.size(), RICOCHET_MAX_VERIFY):
		var angle_rad: float = candidates[index].y
		if _trace_ricochet_path(
				space, angle_rad, muzzle_distance, stats.max_bounces, true) >= 0.0:
			_has_ricochet_aim = true
			_ricochet_aim_angle = angle_rad
			return


## 1 本の角度について最大 max_bounces 回まで壁反射をたどり、自機に当たれば総距離を返す。
## 途中でほかの敵や自分自身に当たる場合、または自機に届かない場合は -1.0 を返す。
## use_bullet_size が false なら細い線（レイキャスト）で、true なら弾と同じ太さの円でなぞる。
func _trace_ricochet_path(
		space: PhysicsDirectSpaceState2D,
		angle_rad: float,
		muzzle_distance: float,
		max_bounces: int,
		use_bullet_size: bool) -> float:
	var dir: Vector2 = Vector2.from_angle(angle_rad)
	var mask: int = Constants.LAYER_WALL | Constants.LAYER_PLAYER | Constants.LAYER_ENEMY
	var muzzle_pos: Vector2 = global_position + dir * muzzle_distance

	# 戦車の中心から砲口までに障害物がある向きは撃てないので除外する。
	var muzzle_query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			global_position, muzzle_pos, mask, [get_rid()])
	var muzzle_hit: Dictionary = space.intersect_ray(muzzle_query)
	if not muzzle_hit.is_empty():
		if (muzzle_hit["collider"] as Object) == target:
			return global_position.distance_to(muzzle_hit["position"] as Vector2)
		return -1.0

	var origin: Vector2 = muzzle_pos
	var total_distance: float = muzzle_distance
	for bounce: int in max_bounces + 1:
		var exclude: Array[RID] = []
		if bounce == 0:
			exclude.append(get_rid())
		var hit: Dictionary
		if use_bullet_size:
			hit = _cast_bullet(space, origin, dir, mask, exclude)
		else:
			hit = _cast_ray(space, origin, dir, mask, exclude)
		if hit.is_empty():
			return -1.0
		var center: Vector2 = hit["center"] as Vector2
		total_distance += origin.distance_to(center)
		# 反射したあとの道のりが自分のそばを通る角度は使わない。動きながら撃つと、撃った後に
		# 自分が動いて、跳ね返ってきた自分の弾に当たることがあるため（動く速さぶんの余裕をとる）。
		if bounce > 0 and _segment_distance_to_self(origin, center) < _get_self_clearance():
			return -1.0
		var collider: Object = hit["collider"] as Object
		if collider == target:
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
		origin = center + normal * RICOCHET_BOUNCE_OFFSET
	return -1.0


## 自分の中心から、線分 a→b までのいちばん近い距離。
func _segment_distance_to_self(a: Vector2, b: Vector2) -> float:
	return global_position.distance_to(Geometry2D.get_closest_point_to_segment(global_position, a, b))


## 跳ね返った自分の弾から、これだけ離れていれば安全とみなす距離（px）。
## 戦車の半径と弾の半径に、SELF_CLEARANCE_SECONDS の間に動ける距離を足す。
func _get_self_clearance() -> float:
	return (float(Constants.TILE_SIZE) * 0.5 + Bullet.RADIUS
			+ stats.move_speed * SELF_CLEARANCE_SECONDS)


## 細い線（レイキャスト）を origin から dir の向きへ飛ばす。戻り値の形は _cast_bullet と同じ。
func _cast_ray(
		space: PhysicsDirectSpaceState2D,
		origin: Vector2,
		dir: Vector2,
		mask: int,
		exclude: Array[RID]) -> Dictionary:
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			origin, origin + dir * RICOCHET_CAST_LENGTH, mask, exclude)
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return {}
	return {
		"center": hit["position"] as Vector2,
		"normal": hit["normal"] as Vector2,
		"collider": hit["collider"] as Object,
	}


## 弾と同じ大きさの円を origin から dir の向きへ飛ばし、最初に何かに当たるところを調べる。
## 当たれば { "center": 当たる直前の円の中心, "normal": 当たった面の法線,
## "collider": 当たった相手 } を返す。何にも当たらなければ空の Dictionary を返す。
func _cast_bullet(
		space: PhysicsDirectSpaceState2D,
		origin: Vector2,
		dir: Vector2,
		mask: int,
		exclude: Array[RID]) -> Dictionary:
	if _cast_query == null:
		var circle: CircleShape2D = CircleShape2D.new()
		circle.radius = Bullet.RADIUS
		_cast_query = PhysicsShapeQueryParameters2D.new()
		_cast_query.shape = circle
	_cast_query.collision_mask = mask
	_cast_query.exclude = exclude

	# cast_motion の細かさは「飛ばす長さの 1/256」ほどなので、
	# 1回目で大まかな場所を見つけ、その区間だけをもう一度調べて精度を上げる。
	var start: Vector2 = origin
	var length: float = RICOCHET_CAST_LENGTH
	var safe_center: Vector2 = origin
	var unsafe_center: Vector2 = origin
	for step: int in RICOCHET_CAST_STEPS:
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
		length = safe_center.distance_to(unsafe_center) + RICOCHET_CAST_MARGIN

	# 当たった相手と法線は、少しだけ食い込ませた位置で調べる。
	_cast_query.transform = Transform2D(0.0, unsafe_center + dir * RICOCHET_CAST_MARGIN)
	_cast_query.motion = Vector2.ZERO
	var rest: Dictionary = space.get_rest_info(_cast_query)
	if rest.is_empty():
		return {}
	return {
		"center": safe_center,
		"normal": rest["normal"] as Vector2,
		"collider": instance_from_id(rest["collider_id"] as int),
	}


func _snap_normal_to_axis(normal: Vector2) -> Vector2:
	if absf(normal.y) < Bullet.AXIS_SNAP_THRESHOLD:
		return Vector2(signf(normal.x), 0.0)
	if absf(normal.x) < Bullet.AXIS_SNAP_THRESHOLD:
		return Vector2(0.0, signf(normal.y))
	return normal


## 自分と相手の中心を結ぶ線の上に壁がなければ「見える」。
func _can_see_target() -> bool:
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		return false
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			global_position, target.global_position, Constants.LAYER_WALL)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## 上下左右のうち、壁か穴までいちばん遠い向きを巡回の最初の向きにする
## （穴も戦車は通れないので、進める長さを測るときは壁と同じに数える）。
func _choose_patrol_direction() -> Vector2:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var best_direction: Vector2 = PROBE_DIRECTIONS[0]
	var best_distance: float = -1.0
	for probe: Vector2 in PROBE_DIRECTIONS:
		var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
				global_position, global_position + probe * PATROL_PROBE_LENGTH,
				Constants.LAYER_WALL | Constants.LAYER_HOLE)
		var hit: Dictionary = space.intersect_ray(query)
		var distance: float = PATROL_PROBE_LENGTH
		if not hit.is_empty():
			distance = global_position.distance_to(hit["position"] as Vector2)
		if distance > best_distance:
			best_distance = distance
			best_direction = probe
	return best_direction
