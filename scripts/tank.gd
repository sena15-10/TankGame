class_name Tank
extends CharacterBody2D
## 自機と敵に共通する戦車の土台。車体（Body）と砲台（Turret）は別々に回る。
## 戦車そのもの（このノード）は回さないので、当たり判定の形は向きで変わらない。

## 車体が進む方向へ向き直る速さ（度/秒）。
const BODY_TURN_SPEED_DEG: float = 720.0
const TURRET_DARKEN: float = 0.25
const BARREL_DARKEN: float = 0.45
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")

@export var stats: TankStats

var _live_bullets: int = 0
var _fire_cooldown: float = 0.0

@onready var _body: Node2D = $Body
@onready var _hull: Polygon2D = $Body/Hull
@onready var _turret: Node2D = $Turret
@onready var _barrel: Polygon2D = $Turret/Barrel
@onready var _dome: Polygon2D = $Turret/Dome
@onready var _muzzle: Marker2D = $Turret/Muzzle


func _ready() -> void:
	if stats == null:
		push_error("%s: stats（TankStats）が設定されていません" % name)
		set_physics_process(false)
		return
	_hull.color = stats.body_color
	_dome.color = stats.body_color.darkened(TURRET_DARKEN)
	_barrel.color = stats.body_color.darkened(BARREL_DARKEN)


## direction（長さ1以下）の向きへ stats.move_speed で動かす。壁では止まる・すべる。
func move_tank(direction: Vector2, delta: float) -> void:
	velocity = direction * stats.move_speed
	if not direction.is_zero_approx():
		_body.rotation = rotate_toward(
				_body.rotation, direction.angle(), deg_to_rad(BODY_TURN_SPEED_DEG) * delta)
	move_and_slide()


## 砲台を target_position（グローバル座標）の方向へすぐに向ける。
func aim_turret_at(target_position: Vector2) -> void:
	var to_target: Vector2 = target_position - global_position
	if to_target.is_zero_approx():
		return
	_turret.global_rotation = to_target.angle()


## 射撃の間隔を数える。毎フレーム（_physics_process から）呼ぶ。
func update_fire_cooldown(delta: float) -> void:
	_fire_cooldown = maxf(_fire_cooldown - delta, 0.0)


## いま撃てるか（間隔・同時弾数・砲身の先が壁に埋まっていないか）。
func can_fire() -> bool:
	# 小数の誤差で1フレーム余分に待たないよう、ほぼ0なら撃てることにする。
	if not is_zero_approx(_fire_cooldown) or _live_bullets >= stats.max_bullets:
		return false
	return not _is_muzzle_blocked()


## 撃てるなら砲身の先端から弾を1発出す。撃てたら true。
func try_fire() -> bool:
	if not can_fire():
		return false
	var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
	bullet.setup(_muzzle.global_position, Vector2.from_angle(_turret.global_rotation))
	bullet.tree_exited.connect(_on_bullet_removed)
	get_parent().add_child(bullet)
	_live_bullets += 1
	_fire_cooldown = stats.fire_interval
	return true


## 戦車の中心から砲身の先（弾の半径ぶん先）までの間に壁があるか。
## 壁に砲身を突っ込んだまま撃つと、弾が壁の中に出てしまうため。
func _is_muzzle_blocked() -> bool:
	var tip: Vector2 = _muzzle.global_position \
			+ Vector2.from_angle(_turret.global_rotation) * Bullet.RADIUS
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			global_position, tip, Constants.LAYER_WALL)
	var hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(query)
	return not hit.is_empty()


func _on_bullet_removed() -> void:
	_live_bullets = maxi(_live_bullets - 1, 0)
