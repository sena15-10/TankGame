class_name Bullet
extends CharacterBody2D
## 弾。まっすぐ飛び、壁で1回だけ反射し、2回目に壁に当たると消える。
## すり抜けを防ぐため、移動は move_and_collide() で行う。

const SPEED: float = 192.0
const RADIUS: float = 3.0
## 壁で反射できる回数。
const MAX_BOUNCES: int = 1
## 1フレームの中で処理する衝突の上限（角で続けて当たる場合のため）。
const MAX_COLLISIONS_PER_FRAME: int = 4
const GROUP: StringName = &"bullets"
const FILL_COLOR: Color = Color(0.98, 0.98, 0.92)
const OUTLINE_COLOR: Color = Color(0.1, 0.1, 0.1)
const OUTLINE_WIDTH: float = 1.0

var direction: Vector2 = Vector2.RIGHT
var _bounces_left: int = MAX_BOUNCES


## シーンツリーに入れる前に呼ぶ。shoot_direction は長さ1にそろえる。
func setup(start_position: Vector2, shoot_direction: Vector2) -> void:
	position = start_position
	direction = shoot_direction.normalized()


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = Constants.LAYER_BULLET
	collision_mask = Constants.LAYER_WALL
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = RADIUS
	($CollisionShape2D as CollisionShape2D).shape = circle


func _physics_process(delta: float) -> void:
	var motion: Vector2 = direction * SPEED * delta
	for i: int in MAX_COLLISIONS_PER_FRAME:
		var collision: KinematicCollision2D = move_and_collide(motion)
		if collision == null:
			return
		if _bounces_left <= 0:
			queue_free()
			return
		_bounces_left -= 1
		var normal: Vector2 = _snap_to_axis(collision.get_normal())
		direction = direction.bounce(normal)
		# このフレームで進み残した分を、反射後の向きで進める。
		motion = collision.get_remainder().bounce(normal)


## 反射に使う法線を上下左右のどれかにそろえる。壁はマス目に沿っているので、
## 物理演算のわずかな誤差や、壁の角への当たりで反射角がぶれないようにする。
## 弾が向かっていく側の面だけを候補にし、両方が候補なら法線の大きい方を選ぶ。
func _snap_to_axis(normal: Vector2) -> Vector2:
	var x_faces_bullet: bool = direction.x * normal.x < 0.0
	var y_faces_bullet: bool = direction.y * normal.y < 0.0
	if x_faces_bullet and (not y_faces_bullet or absf(normal.x) >= absf(normal.y)):
		return Vector2(signf(normal.x), 0.0)
	if y_faces_bullet:
		return Vector2(0.0, signf(normal.y))
	return normal


func _draw() -> void:
	draw_circle(Vector2.ZERO, RADIUS, OUTLINE_COLOR)
	draw_circle(Vector2.ZERO, RADIUS - OUTLINE_WIDTH, FILL_COLOR)
