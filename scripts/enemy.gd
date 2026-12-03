class_name Enemy
extends Tank
## 敵の戦車。状態遷移で動く: 巡回・待機 → 照準 → 射撃。自機を見失うと巡回・待機に戻る。
## 灰（動かない）と茶（往復する）の違いは、stats（data/ の .tres）の数値だけで決まる。

enum State {
	PATROL,  ## 巡回・待機。move_speed が 0 ならその場で待つ。
	AIM,  ## 止まって砲台を自機へ向ける。
	FIRE,  ## 弾を撃つ（撃ったらすぐ照準に戻る）。
}

## 砲台と自機の方向の差がこの角度以内になったら撃つ。
const FIRE_ANGLE_TOLERANCE_DEG: float = 5.0
## 巡回の向きを決めるときに、壁までの距離を調べる長さ。
const PATROL_PROBE_LENGTH: float = 2000.0
const PROBE_DIRECTIONS: Array[Vector2] = [
	Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP,
]

## ねらう相手（自機）。いなくなったら巡回・待機に戻る。
var target: Tank = null

var _state: State = State.PATROL
var _patrol_direction: Vector2 = Vector2.ZERO


func _ready() -> void:
	super()
	collision_layer = Constants.LAYER_ENEMY
	collision_mask = (Constants.LAYER_WALL | Constants.LAYER_PLAYER
			| Constants.LAYER_ENEMY | Constants.LAYER_BULLET)


func _physics_process(delta: float) -> void:
	update_fire_cooldown(delta)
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
	if _can_see_target():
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
	if not _can_see_target():
		_state = State.PATROL
		return
	var remaining: float = turn_turret_toward(target.global_position, delta)
	if remaining <= deg_to_rad(FIRE_ANGLE_TOLERANCE_DEG) and can_fire():
		_state = State.FIRE


func _process_fire() -> void:
	try_fire()
	_state = State.AIM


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
