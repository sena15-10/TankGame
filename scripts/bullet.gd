class_name Bullet
extends CharacterBody2D
## 弾。まっすぐ飛び、壁で決まった回数（ふつうは1回）だけ反射し、その次に壁に当たると消える。
## 速さと反射できる回数は、撃った戦車の stats（bullet_speed と max_bounces）で決まる。
## 撃った本人をふくむすべての戦車に当たり（設定で、自機の弾だけ自分と味方を通りぬけるようにできる）、弾どうしが当たると両方消える。
## 地雷に当たると、地雷を爆発させて消える。
## すり抜けを防ぐため、移動は move_and_collide() で行う。
## 通常弾より速い弾（高速弾）は、見分けられるように青白く細長くし、後ろにロケットの炎を描く。
## 自機の弾には、撃った人の色の目印（BulletAura）が付く。敵の弾には付かない。

## 下の3つは、Wi-Fi で相手の画面に同じ弾を見せるための知らせ（NetBattleHost が聞く。1台で遊ぶときは、だれも聞かない）。
## 壁で跳ね返った（position と direction は、跳ね返った場所と、そのあとの向きになっている）。
signal bounced
## 反射の回数を使い切って壁に当たった。
signal burst(hit_position: Vector2, wall_normal: Vector2)
## 弾どうしがぶつかった（ぶつかりに行った側の弾だけが出す）。
signal cancelled(hit_position: Vector2)

## 通常弾の速度（px/秒）。仕様の 4.8 マス/秒 × 32 = 約154。setup で指定しなかったときの値。
const SPEED: float = 154.0
const RADIUS: float = 5.0
## この速さ（px/秒）より速い弾を「高速弾」として、見た目と発射音を変える（8.0 マス/秒 × 32）。
## 黄緑の反射弾（5.0 マス/秒）は通常弾より少し速いだけなので、高速弾には数えない。
const FAST_MIN_SPEED: float = 256.0
## 壁で反射できる回数（setup で指定しなかったときの値）。
const MAX_BOUNCES: int = 1
## 1フレームの中で処理する衝突の上限（角で続けて当たる場合のため）。
const MAX_COLLISIONS_PER_FRAME: int = 4
## 法線の小さい方の成分がこれ未満なら、まっすぐな面に当たったとみなす（約3度）。
const AXIS_SNAP_THRESHOLD: float = 0.05
const GROUP: StringName = &"bullets"
const BULLET_EXPLOSION_SCENE: PackedScene = preload("res://scenes/bullet_explosion.tscn")
## 高速弾の画像に掛ける色（青白）と、進む向きに引きのばす倍率。
const FAST_TINT: Color = Color(0.62, 0.86, 1.0)
const FAST_LENGTH_SCALE: float = 1.35
## 炎の長さ（px）と、ゆらめいて伸び縮みする幅（px）、付け根の太さ（px）。
const FLAME_LENGTH: float = 13.0
const FLAME_FLICKER: float = 4.0
const FLAME_WIDTH: float = 5.5
## 炎の付け根を、画像の後ろの端からどれだけ内側に入れるか（すき間が見えないようにする）。
const FLAME_OVERLAP: float = 2.0
## 炎がゆらめく速さ（ラジアン/秒）。速さのちがう2つの波を重ねて、単調に見えないようにする。
const FLAME_FLICKER_SPEEDS: Vector2 = Vector2(38.0, 61.0)
## 炎は外側から順に3枚重ねる。x は長さ、y は太さの倍率（外側を 1 とする）。
const FLAME_LAYER_SCALES: Array[Vector2] = [
	Vector2(1.0, 1.0), Vector2(0.68, 0.62), Vector2(0.36, 0.32),
]
## 外側はオレンジ、中は黄色、芯は白に近い色にする。
const FLAME_LAYER_COLORS: Array[Color] = [
	Color(1.0, 0.45, 0.10, 0.85), Color(1.0, 0.80, 0.25, 0.95), Color(1.0, 0.98, 0.88),
]
## 炎のいちばん太いところの位置（付け根から先までを 1 とする）と、付け根に対する太さの倍率。
const FLAME_BULGE_POSITION: float = 0.35
const FLAME_BULGE_WIDTH: float = 1.2

## 設定の「自分と味方の弾」（仕様書 4-1）。true（はじめの値）なら、自機の弾は自分にも味方にも当たる。false なら通りぬける。
## 敵の弾・地雷の爆発・弾どうしの相殺は、どちらでも変わらない。GameSettings.apply() が入れる。
static var hits_allies: bool = true

var direction: Vector2 = Vector2.RIGHT
## 敵が撃った弾か（自機の弾なら false）。敵は、敵の弾（自分の弾もふくむ）を、自機の弾とは別の率でよける
## （TankStats.enemy_bullet_dodge_rate）。撃った戦車が、ツリーに入れる前に設定する。
var from_enemy: bool = false
## 撃った戦車の instance id（0 なら分からない）。Wi-Fi で、だれの弾かを相手の画面に伝えるのに使う。
var shooter_id: int = 0
## 撃った自機の色。弾に、この色の目印を付ける（BulletAura。仕様書 5-2）。透明（はじめの値）なら付けない（敵の弾）。
## どちらも、撃った戦車が、ツリーに入れる前に入れる（Tank.mark_own_bullet）。
var aura_color: Color = Color.TRANSPARENT
## 下の4つは「強化あり」のパーツの効き目（PowerUpPlayer が、ツリーに入れる前に入れる。仕様書 4-8）。
## 弾の半径。
var radius: float = RADIUS
## 撃った本人を通りぬけるか。
var passes_shooter: bool = false
## 敵の弾とぶつかっても消えずにすむ、残りの回数。
var bullet_passes: int = 0
## 敵の戦車と敵の弾を、つらぬいて進むか。
var pierces: bool = false
var _speed: float = SPEED
var _bounces_left: int = MAX_BOUNCES
var _flame_time: float = 0.0
## 弾の中心から、画像の後ろの端までの長さ（px）。
var _tail_offset: float = 0.0
## いま、自機たちを通りぬけるようにしてあるか。
var _passes_allies: bool = false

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
	circle.radius = radius
	_match_ally_rule()
	($CollisionShape2D as CollisionShape2D).shape = circle
	_sprite.rotation = direction.angle()
	_sprite.scale *= radius / RADIUS
	if passes_shooter:
		var shooter: Tank = instance_from_id(shooter_id) as Tank
		if shooter != null:
			add_collision_exception_with(shooter)
	if is_fast():
		_sprite.modulate = FAST_TINT
		_sprite.scale.x *= FAST_LENGTH_SCALE
		# 弾ごとにゆらめきの始まりをずらして、並んだ弾の炎がそろって動かないようにする。
		_flame_time = randf() * TAU
	else:
		# 炎を描かない弾は、毎フレーム描き直す必要がない。
		set_process(false)
	_tail_offset = float(_sprite.texture.get_width()) * _sprite.scale.x * 0.5
	# 自機の弾には、撃った人の色の目印を付ける（画像の大きさが決まったあとに付ける。高速弾は長いため）。
	if aura_color.a > 0.0:
		BulletAura.attach(self, _sprite, aura_color)


## shooter の弾が通りぬける戦車（自分と味方）。敵の弾のときと、設定が「当たる」のときは空。
static func passed_tanks(shooter: Tank) -> Array[RID]:
	var rids: Array[RID] = []
	if hits_allies or (shooter.collision_layer & Constants.LAYER_PLAYER) == 0:
		return rids
	for node: Node in shooter.get_tree().get_nodes_in_group(Tank.GROUP):
		var tank: Tank = node as Tank
		if tank != null and (tank.collision_layer & Constants.LAYER_PLAYER) != 0:
			rids.append(tank.get_rid())
	return rids


## 自機の弾を、いまの設定に合わせる。一時停止の設定で変えたら、もう飛んでいる弾もすぐ変わるよう、毎回くらべる。
## 当たり判定の除外は両方の向きに効くので、自機のほうから弾にぶつかったとき（move_tank）も通りぬける。
func _match_ally_rule() -> void:
	if from_enemy or _passes_allies != hits_allies:
		return
	_passes_allies = not hits_allies
	for node: Node in get_tree().get_nodes_in_group(Tank.GROUP):
		var tank: Tank = node as Tank
		if tank == null or (tank.collision_layer & Constants.LAYER_PLAYER) == 0:
			continue
		if _passes_allies or _passes_own(tank):
			add_collision_exception_with(tank)
		else:
			remove_collision_exception_with(tank)


## この弾が tank を通りぬけるか（設定が「当たらない」で、自機の弾が自機たちに向かうとき）。
## 設定を変えた直後は、弾の側の除外（_match_ally_rule）がまだ入っていないコマがあるので、戦車の側（Tank.move_tank）でも見る。
func passes(tank: Tank) -> bool:
	if _passes_own(tank):
		return true
	return not hits_allies and not from_enemy and (tank.collision_layer & Constants.LAYER_PLAYER) != 0


func _passes_own(tank: Tank) -> bool:
	return passes_shooter and tank.get_instance_id() == shooter_id


## other とぶつかっても、この弾は消えないか（自機の弾と敵の弾のときだけ）。
func _survives_bullet(other: Bullet) -> bool:
	return from_enemy != other.from_enemy and (pierces or bullet_passes > 0)


## 戦車 tank に当たったあとも、消えずに進むか（つらぬくのは敵の戦車だけ）。
func pierces_tank(tank: Tank) -> bool:
	return pierces and (tank.collision_layer & Constants.LAYER_ENEMY) != 0


## other とぶつかったあとの、この弾。消えないときは、同じ弾に続けてぶつからないようにして true を返す。
func _end_or_pass(survives: bool, other: Bullet) -> bool:
	if not survives:
		queue_free()
		return false
	if not pierces:
		bullet_passes -= 1
	add_collision_exception_with(other)
	return true


## 通常弾より速い弾（高速弾）か。
func is_fast() -> bool:
	return _speed > FAST_MIN_SPEED


## 弾の速さ（px/秒）。黄の敵が、弾の来る場所に地雷を置かないようにするのに使う。
func get_speed() -> float:
	return _speed


## あと何回、壁で跳ね返れるか。
func get_bounces_left() -> int:
	return _bounces_left


func _process(delta: float) -> void:
	_flame_time += delta
	queue_redraw()


## 高速弾の後ろに、ゆらめく炎を描く（このノードの絵は画像より先に描かれるので、炎は画像の下になる。目印よりは上）。
func _draw() -> void:
	if not is_fast():
		return
	# このノード自体は回さないので、描く向きだけを弾の進む向きに合わせる（+x が前）。
	draw_set_transform(Vector2.ZERO, direction.angle())
	var flicker: float = (sin(_flame_time * FLAME_FLICKER_SPEEDS.x)
			+ sin(_flame_time * FLAME_FLICKER_SPEEDS.y)) * 0.5
	var length: float = FLAME_LENGTH + FLAME_FLICKER * flicker
	var base_x: float = -_tail_offset + FLAME_OVERLAP
	for index: int in FLAME_LAYER_SCALES.size():
		var layer_scale: Vector2 = FLAME_LAYER_SCALES[index]
		_draw_flame(base_x, length * layer_scale.x, FLAME_WIDTH * layer_scale.y,
				FLAME_LAYER_COLORS[index])


## 付け根（base_x）から後ろへ、先のとがったしずく形の炎を1枚描く。
func _draw_flame(base_x: float, length: float, width: float, color: Color) -> void:
	var half_width: float = width * 0.5
	var bulge_x: float = base_x - length * FLAME_BULGE_POSITION
	var bulge_half_width: float = half_width * FLAME_BULGE_WIDTH
	draw_colored_polygon(PackedVector2Array([
		Vector2(base_x, -half_width),
		Vector2(bulge_x, -bulge_half_width),
		Vector2(base_x - length, 0.0),
		Vector2(bulge_x, bulge_half_width),
		Vector2(base_x, half_width),
	]), color)


func _physics_process(delta: float) -> void:
	# ほかの弾や爆風で消えることが決まっても、queue_free() はコマの終わりまで消さないので、同じコマの中で
	# 動く番が来ることがある。そのまま進むと、相殺したはずの弾が戦車を倒してしまうので、ここで止める。
	if is_queued_for_deletion():
		return
	_match_ally_rule()
	# 高速弾でも move_and_collide() が進む道のりを全部調べるので、薄い壁をすり抜けない。
	var motion: Vector2 = direction * _speed * delta
	for i: int in MAX_COLLISIONS_PER_FRAME:
		var collision: KinematicCollision2D = move_and_collide(motion)
		if collision == null:
			return
		var collider: Object = collision.get_collider()
		if collider is Tank:
			var tank: Tank = collider as Tank
			tank.take_hit()
			if not pierces_tank(tank):
				queue_free()
				return
			# 倒した戦車はコマの終わりまで残るので、同じ戦車にもう一度当たらないようにする。
			add_collision_exception_with(tank)
			motion = collision.get_remainder()
			continue
		if collider is Mine:
			(collider as Mine).explode()
			queue_free()
			return
		if collider is Bullet:
			Vfx.spawn_bullet_cancel(get_parent(), collision.get_position())
			Sfx.play(self, Sfx.BULLET_HIT, 2.0, 0.06)
			cancelled.emit(collision.get_position())
			# どちらが残るかを先に決めてから、両方に反映する。
			var other: Bullet = collider as Bullet
			var survives: bool = _survives_bullet(other)
			other._end_or_pass(other._survives_bullet(self), self)
			if not _end_or_pass(survives, other):
				return
			motion = collision.get_remainder()
			continue
		# ここから下は壁に当たった場合。
		var wall_normal: Vector2 = _snap_to_axis(collision.get_normal())
		if _bounces_left <= 0:
			_spawn_wall_explosion(collision.get_position(), wall_normal)
			burst.emit(collision.get_position(), wall_normal)
			queue_free()
			return
		_bounces_left -= 1
		_turn_to(direction.bounce(wall_normal), collision.get_position(), wall_normal)
		bounced.emit()
		# このフレームで進み残した分を、反射後の向きで進める。
		motion = collision.get_remainder().bounce(wall_normal)


## 跳ね返りの音と火花を出して、向きを変える。
func _turn_to(new_direction: Vector2, hit_position: Vector2, wall_normal: Vector2) -> void:
	Sfx.play(self, Sfx.RICOCHET, 2.0, 0.08)
	Vfx.spawn_ricochet_spark(get_parent(), hit_position, wall_normal)
	direction = new_direction
	_sprite.rotation = direction.angle()


## 反射できる回数をすべて使い切って壁に当たった場所に、小爆発エフェクトを出す。
func _spawn_wall_explosion(hit_position: Vector2, wall_normal: Vector2) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var effect: BulletExplosion = BULLET_EXPLOSION_SCENE.instantiate() as BulletExplosion
	effect.setup(hit_position, wall_normal)
	parent_node.add_child(effect)


## 法線がほぼ上下左右を向いているときは、ぴったりその向きにそろえる
## （物理演算のわずかな誤差で反射角がぶれないようにするため）。
## 壁の角に当たったとき（ななめの法線）は、そのままの法線で反射する。
func _snap_to_axis(normal: Vector2) -> Vector2:
	if absf(normal.y) < AXIS_SNAP_THRESHOLD:
		return Vector2(signf(normal.x), 0.0)
	if absf(normal.x) < AXIS_SNAP_THRESHOLD:
		return Vector2(0.0, signf(normal.y))
	return normal
