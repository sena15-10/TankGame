class_name Bullet
extends CharacterBody2D
## 弾。まっすぐ飛び、壁で1回だけ反射し、2回目に壁に当たると消える。
## 撃った本人をふくむすべての戦車に当たり、弾どうしが当たると両方消える。
## 地雷に当たると、地雷を爆発させて消える。
## すり抜けを防ぐため、移動は move_and_collide() で行う。

const SPEED: float = 192.0
const RADIUS: float = 5.0
## 壁で反射できる回数。
const MAX_BOUNCES: int = 1
## 1フレームの中で処理する衝突の上限（角で続けて当たる場合のため）。
const MAX_COLLISIONS_PER_FRAME: int = 4
## 法線の小さい方の成分がこれ未満なら、まっすぐな面に当たったとみなす（約3度）。
const AXIS_SNAP_THRESHOLD: float = 0.05
const GROUP: StringName = &"bullets"
const FILL_COLOR: Color = Color(0.98, 0.98, 0.92)
const OUTLINE_COLOR: Color = Color(0.1, 0.1, 0.1)
const OUTLINE_WIDTH: float = 1.5

var direction: Vector2 = Vector2.RIGHT
var _bounces_left: int = MAX_BOUNCES


## シーンツリーに入れる前に呼ぶ。shoot_direction は長さ1にそろえる。
func setup(start_position: Vector2, shoot_direction: Vector2) -> void:
	position = start_position
	direction = shoot_direction.normalized()


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = Constants.LAYER_BULLET
	collision_mask = (Constants.LAYER_WALL | Constants.LAYER_PLAYER
			| Constants.LAYER_ENEMY | Constants.LAYER_BULLET | Constants.LAYER_MINE)
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = RADIUS
	($CollisionShape2D as CollisionShape2D).shape = circle


func _physics_process(delta: float) -> void:
	var motion: Vector2 = direction * SPEED * delta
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
			(collider as Bullet).queue_free()
			queue_free()
			return
		# ここから下は壁に当たった場合。
		if _bounces_left <= 0:
			queue_free()
			return
		_bounces_left -= 1
		var normal: Vector2 = _snap_to_axis(collision.get_normal())
		direction = direction.bounce(normal)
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


func _draw() -> void:
	draw_circle(Vector2.ZERO, RADIUS, OUTLINE_COLOR)
	draw_circle(Vector2.ZERO, RADIUS - OUTLINE_WIDTH, FILL_COLOR)
