class_name Tank
extends CharacterBody2D
## 自機と敵に共通する戦車の土台。車体（Body）と砲台（Turret）は別々に回る。
## 戦車そのもの（このノード）は回さないので、当たり判定の形は向きで変わらない。

## 車体が進む方向へ向き直る速さ（度/秒）。
const BODY_TURN_SPEED_DEG: float = 720.0
const TURRET_DARKEN: float = 0.25
const BARREL_DARKEN: float = 0.45

@export var stats: TankStats

@onready var _body: Node2D = $Body
@onready var _hull: Polygon2D = $Body/Hull
@onready var _turret: Node2D = $Turret
@onready var _barrel: Polygon2D = $Turret/Barrel
@onready var _dome: Polygon2D = $Turret/Dome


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
