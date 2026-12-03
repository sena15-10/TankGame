class_name Enemy
extends Tank
## 敵の戦車。状態遷移で動く: 巡回・待機 → 照準 → 射撃。自機を見失うと巡回・待機に戻る。
## 灰・茶・緑・水色などの違いは、stats（data/ の .tres）の数値だけで決まる。

enum State {
	PATROL,  ## 巡回・待機。move_speed が 0 ならその場で待つ。
	AIM,  ## 止まって砲台を自機（または反射角）へ向ける。
	FIRE,  ## 弾を撃つ（撃ったらすぐ照準に戻る）。
}

## 砲台とねらいの方向の差がこの角度以内になったら撃つ（通常照準）。
const FIRE_ANGLE_TOLERANCE_DEG: float = 5.0
## 反射照準で撃つときの許容角度（反射弾がずれないように厳しめにする）。
const RICOCHET_FIRE_ANGLE_TOLERANCE_DEG: float = 1.0
## 反射計算で飛ばすレイの角度刻み（度）と本数（360度 ÷ 2度 = 180本）。
const RICOCHET_ANGLE_STEP_DEG: float = 2.0
const RICOCHET_RAY_COUNT: int = 180
## 反射レイ1区間ぶんの長さ。
const RICOCHET_RAY_LENGTH: float = 2000.0
## 反射計算を行う間隔（秒）。
const RICOCHET_UPDATE_INTERVAL: float = 0.25
## 反射点から壁の法線方向へ少し離す距離（同じ壁に再ヒットしないため）。
const RICOCHET_BOUNCE_OFFSET: float = 0.5
## 巡回の向きを決めるときに、壁までの距離を調べる長さ。
const PATROL_PROBE_LENGTH: float = 2000.0
const PROBE_DIRECTIONS: Array[Vector2] = [
	Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP,
]

## ねらう相手（自機）。いなくなったら巡回・待機に戻る。
var target: Tank = null

var _state: State = State.PATROL
var _patrol_direction: Vector2 = Vector2.ZERO
var _ricochet_timer: float = 0.0
var _has_ricochet_aim: bool = false
var _ricochet_aim_angle: float = 0.0
var _aim_error_rad: float = 0.0


func _ready() -> void:
	super()
	collision_layer = Constants.LAYER_ENEMY
	collision_mask = (Constants.LAYER_WALL | Constants.LAYER_PLAYER
			| Constants.LAYER_ENEMY | Constants.LAYER_BULLET)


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
		_roll_aim_error()
		_state = State.AIM
		return
	if stats.move_speed <= 0.0:
		return
	if _patrol_direction.is_zero_approx():
		_patrol_direction = _choose_patrol_direction()
	move_tank(_patrol_direction, delta)
	# 壁（またはほかの戦車）に当たったら、向きを反対にして往復する。
	if not _is_destroyed and get_slide_collision_count() > 0:
		_patrol_direction = -_patrol_direction


func _process_aim(delta: float) -> void:
	if not _has_aim_target():
		_state = State.PATROL
		return
	var desired_angle: float = _get_desired_aim_angle() + _aim_error_rad
	var remaining: float = turn_turret_to_angle(desired_angle, delta)
	var tolerance_deg: float = (RICOCHET_FIRE_ANGLE_TOLERANCE_DEG
			if stats.use_ricochet_aim else FIRE_ANGLE_TOLERANCE_DEG)
	if remaining <= deg_to_rad(tolerance_deg) and can_fire():
		_state = State.FIRE


func _process_fire() -> void:
	try_fire()
	_roll_aim_error()
	_state = State.AIM


func _has_aim_target() -> bool:
	if stats.use_ricochet_aim:
		return (_has_ricochet_aim and is_instance_valid(target)
				and not target.is_queued_for_deletion())
	return _can_see_target()


func _get_desired_aim_angle() -> float:
	if stats.use_ricochet_aim:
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
		return
	_ricochet_timer -= delta
	if _ricochet_timer > 0.0:
		return
	_ricochet_timer = RICOCHET_UPDATE_INTERVAL
	_recalculate_ricochet_aim()


## 砲口から 360 度を 2 度刻み（180 本）でレイキャストを飛ばし、
## 自機に当たる角度のうち道のりが一番短いものを選ぶ。
func _recalculate_ricochet_aim() -> void:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var muzzle_distance: float = global_position.distance_to(_muzzle.global_position)
	var best_distance: float = INF
	var best_angle: float = 0.0
	var found: bool = false

	for i: int in RICOCHET_RAY_COUNT:
		var angle_rad: float = deg_to_rad(float(i) * RICOCHET_ANGLE_STEP_DEG)
		var distance: float = _trace_ricochet_ray(
				space, angle_rad, muzzle_distance, stats.max_bounces)
		if distance >= 0.0 and distance < best_distance:
			best_distance = distance
			best_angle = angle_rad
			found = true

	_has_ricochet_aim = found
	if found:
		_ricochet_aim_angle = best_angle


## 1 本の角度について最大 max_bounces 回まで壁反射をたどり、自機に当たれば総距離を返す。
## 途中でほかの敵や自分自身に当たる場合、または自機に届かない場合は -1.0 を返す。
func _trace_ricochet_ray(
		space: PhysicsDirectSpaceState2D,
		angle_rad: float,
		muzzle_distance: float,
		max_bounces: int) -> float:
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
		var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
				origin, origin + dir * RICOCHET_RAY_LENGTH, mask, exclude)
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			return -1.0
		var hit_pos: Vector2 = hit["position"] as Vector2
		total_distance += origin.distance_to(hit_pos)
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
		origin = hit_pos + normal * RICOCHET_BOUNCE_OFFSET
	return -1.0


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


## 上下左右のうち、壁までいちばん遠い向きを巡回の最初の向きにする。
func _choose_patrol_direction() -> Vector2:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var best_direction: Vector2 = PROBE_DIRECTIONS[0]
	var best_distance: float = -1.0
	for probe: Vector2 in PROBE_DIRECTIONS:
		var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
				global_position, global_position + probe * PATROL_PROBE_LENGTH,
				Constants.LAYER_WALL)
		var hit: Dictionary = space.intersect_ray(query)
		var distance: float = PATROL_PROBE_LENGTH
		if not hit.is_empty():
			distance = global_position.distance_to(hit["position"] as Vector2)
		if distance > best_distance:
			best_distance = distance
			best_direction = probe
	return best_direction
