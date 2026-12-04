class_name Bullet
extends CharacterBody2D
## 弾。まっすぐ飛び、壁で決まった回数（ふつうは1回）だけ反射し、その次に壁に当たると消える。
## 速さと反射できる回数は、撃った戦車の stats（bullet_speed と max_bounces）で決まる。
## 撃った本人をふくむすべての戦車に当たり、弾どうしが当たると両方消える。
## 地雷に当たると、地雷を爆発させて消える。
## すり抜けを防ぐため、移動は move_and_collide() で行う。

## 通常弾の速度（px/秒）。仕様の 4.8 マス/秒 × 32 = 約154。setup で指定しなかったときの値。
const SPEED: float = 154.0
const RADIUS: float = 5.0
## 壁で反射できる回数（setup で指定しなかったときの値）。
const MAX_BOUNCES: int = 1
## 1フレームの中で処理する衝突の上限（角で続けて当たる場合のため）。
const MAX_COLLISIONS_PER_FRAME: int = 4
## 法線の小さい方の成分がこれ未満なら、まっすぐな面に当たったとみなす（約3度）。
const AXIS_SNAP_THRESHOLD: float = 0.05
const GROUP: StringName = &"bullets"

var direction: Vector2 = Vector2.RIGHT
var _speed: float = SPEED
var _bounces_left: int = MAX_BOUNCES

@onready var _sprite: Sprite2D = $Sprite2D


## シーンツリーに入れる前に呼ぶ。shoot_direction は長さ1にそろえる。
func setup(start_position: Vector2, shoot_direction: Vector2,
		max_bounces: int = MAX_BOUNCES, speed: float = SPEED) -> void:
	position = start_position
	direction = shoot_direction.normalized()
	_bounces_left = max_bounces
	_speed = speed


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = Constants.LAYER_BULLET
	collision_mask = (Constants.LAYER_WALL | Constants.LAYER_PLAYER
			| Constants.LAYER_ENEMY | Constants.LAYER_BULLET | Constants.LAYER_MINE)
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = RADIUS
	($CollisionShape2D as CollisionShape2D).shape = circle
	_sprite.rotation = direction.angle()


func _physics_process(delta: float) -> void:
	# 高速弾でも move_and_collide() が進む道のりを全部調べるので、薄い壁をすり抜けない。
	var motion: Vector2 = direction * _speed * delta
	for i: int in MAX_COLLISIONS_PER_FRAME:
		var collision: KinematicCollision2D = move_and_collide(motion)
		if collision == null:
			return
		var collider: Object = collision.get_collider()
		if collider is Tank:
			(collider as Tank).take_hit()
			queue_free()
			return
		if collider is Mine:
			(collider as Mine).explode()
			queue_free()
			return
		if collider is Bullet:
			Vfx.spawn_bullet_cancel(get_parent(), collision.get_position())
			Sfx.play(self, Sfx.BULLET_HIT, 2.0, 0.06)
			(collider as Bullet).queue_free()
			queue_free()
			return
		# ここから下は壁に当たった場合。
		if _bounces_left <= 0:
			queue_free()
			return
		_bounces_left -= 1
		Sfx.play(self, Sfx.RICOCHET, 2.0, 0.08)
		var normal: Vector2 = _snap_to_axis(collision.get_normal())
		Vfx.spawn_ricochet_spark(get_parent(), collision.get_position(), normal)
		direction = direction.bounce(normal)
		_sprite.rotation = direction.angle()
		# このフレームで進み残した分を、反射後の向きで進める。
		motion = collision.get_remainder().bounce(normal)


## 法線がほぼ上下左右を向いているときは、ぴったりその向きにそろえる
## （物理演算のわずかな誤差で反射角がぶれないようにするため）。
## 壁の角に当たったとき（ななめの法線）は、そのままの法線で反射する。
func _snap_to_axis(normal: Vector2) -> Vector2:
	if absf(normal.y) < AXIS_SNAP_THRESHOLD:
		return Vector2(signf(normal.x), 0.0)
	if absf(normal.x) < AXIS_SNAP_THRESHOLD:
		return Vector2(0.0, signf(normal.y))
	return normal
