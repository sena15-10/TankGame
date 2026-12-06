class_name EnemyGrayBrown
extends Enemy
## 灰＋茶の敵（パトロール・トーチカ）。茶と同じ仕組みで動き（数値は data/enemy_graybrown_stats.tres）、
## 当たる線があれば必ず撃ち（ねらい撃ち率 100%）、飛んでくる弾もよくよける（回避率 80%）。
## ほかの敵とちがう所は3つ:
## ・味方に当たりそうな線では撃たない。当たる線を探すときに、弾の通り道のそばに味方がいる線を
##   はじめから外し、ほかの線（壁で跳ね返す線など）を選ぶ（調べ方は白と同じ FireLineGuard）
## ・車体を2色に塗り分ける（前半分は stats.body_color の灰、後ろ半分は rear_color の茶）
## ・まっすぐ撃つときは、自機が動く先を少し予測して撃つ（stats.aim_lead_ratio。0.3 なら、
##   弾が届くころに自機がいる場所までの3割進んだ所）。計算は黒の EnemyAce と同じ。
##   壁で跳ね返す線では予測しない（黒と同じ）

## 予測で見る時間の上限（秒）。遠くの自機を狙うときに、先を読みすぎないようにする（黒と同じ値）。
const LEAD_MAX_SECONDS: float = 2.0

## 車体の後ろ半分の色（茶）。前半分と砲台は stats.body_color（灰）。
@export var rear_color: Color = Color(0.58, 0.36, 0.18)

## 撃つ直前の確かめで、自機には当たるのに、味方がそばにいるために使えなかった線があったか。
var _guard_blocked: bool = false
## いま、予測した場所を狙っているか。false なら、自機のいまの場所（か、跳ね返す線）を狙う。
var _is_leading: bool = false

@onready var _rear_sprite: Sprite2D = $Body/RearSprite


func _ready() -> void:
	super()
	_rear_sprite.modulate = rear_color


## 自機に当たる線でも、弾の通り道のそばに味方がいるなら「当たらない」ことにする
## （当たる線さがしも、撃つ直前の確かめも、ここを通る。味方のそばを通らない線だけが残る）。
## 細い線で大まかに探す段階（use_bullet_size が false）では調べない（数が多いため）。
func _trace_ricochet_path(
		space: PhysicsDirectSpaceState2D,
		angle_rad: float,
		muzzle_distance: float,
		max_bounces: int,
		use_bullet_size: bool) -> float:
	var distance: float = super(space, angle_rad, muzzle_distance, max_bounces, use_bullet_size)
	if distance < 0.0 or not use_bullet_size:
		return distance
	# まっすぐ撃てるかを調べるとき（max_bounces が 0）も、外れた弾は壁で跳ね返るので、
	# 通り道は、弾がじっさいに跳ね返る回数ぶんを調べる。
	var path: PackedVector2Array = FireLineGuard.get_bullet_path(
			self, _tracer, space, angle_rad, muzzle_distance, stats.max_bounces)
	if FireLineGuard.is_ally_near_path(self, target, path, stats.bullet_speed):
		_guard_blocked = true
		return -1.0
	return distance


## いま、予測した場所を狙っているか（確認用の表示に使う）。
func is_leading() -> bool:
	return _is_leading and _has_direct_aim


## 自機がいまの向き・速さのまま動いたとき、弾が届くころにいる場所へ向かう途中の点
## （黒の EnemyAce.get_lead_point と同じ計算）。自機が止まっていれば、いまの場所になる。
func get_lead_point() -> Vector2:
	var to_target: Vector2 = target.global_position - global_position
	var target_velocity: Vector2 = target.velocity
	# 「自機が t 秒後にいる場所までの距離」=「弾が t 秒で進む距離」になる t を解く（2次方程式）。
	var a: float = target_velocity.length_squared() - stats.bullet_speed * stats.bullet_speed
	if a >= 0.0:
		# 自機のほうが弾より速い。追いつけないので、予測しない。
		return target.global_position
	var b: float = 2.0 * to_target.dot(target_velocity)
	var c: float = to_target.length_squared()
	var seconds: float = (-b - sqrt(b * b - 4.0 * a * c)) / (2.0 * a)
	seconds = clampf(seconds, 0.0, LEAD_MAX_SECONDS)
	return target.global_position + target_velocity * seconds * stats.aim_lead_ratio


## まっすぐ撃てるなら、予測した場所まで弾が届くか（壁や味方にさえぎられないか）も調べ、
## 届けばそこを狙う。届かなければ、これまでどおり自機のいまの場所を狙う。
func _recalculate_direct_aim() -> void:
	super()
	_is_leading = (_has_direct_aim and stats.aim_lead_ratio > 0.0
			and not target.velocity.is_zero_approx()
			and _is_lead_line_clear((get_lead_point() - global_position).angle()))


func _get_desired_aim_angle() -> float:
	if _is_leading and _has_direct_aim:
		return (get_lead_point() - global_position).angle()
	return super()


## 予測で狙っているときは、いまの自機のいない所を狙っているので、「自機に当たるか」ではなく、
## 予測した場所まで弾が届くかを確かめる。
func _confirm_shot() -> bool:
	_guard_blocked = false
	if _is_leading and _has_direct_aim:
		return _is_lead_line_clear(_turret.global_rotation - _aim_error_rad)
	return super()


## angle_rad の向きへ撃った弾が、予測した場所まで何にも当たらずに届き（自機に当たるのはよい）、
## 通り道のそばに味方がいないか。
func _is_lead_line_clear(angle_rad: float) -> bool:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var muzzle_distance: float = global_position.distance_to(_muzzle.global_position)
	var lead_distance: float = global_position.distance_to(get_lead_point())
	if lead_distance <= muzzle_distance:
		return false
	var dir: Vector2 = Vector2.from_angle(angle_rad)
	var muzzle_position: Vector2 = global_position + dir * muzzle_distance
	var mask: int = Constants.LAYER_WALL | Constants.LAYER_PLAYER | Constants.LAYER_ENEMY
	# 戦車の中心から砲口までに障害物がある向きは撃てない（自機なら当たるのでよい）。
	var muzzle_query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			global_position, muzzle_position, mask, [get_rid()])
	var muzzle_hit: Dictionary = space.intersect_ray(muzzle_query)
	if not muzzle_hit.is_empty() and (muzzle_hit["collider"] as Object) != target:
		return false
	var hit: Dictionary = _cast_bullet(space, muzzle_position, dir, mask, [get_rid()])
	# 最初に当たるのが自機か、予測した場所より奥ならよい。
	if not (hit.is_empty() or (hit["collider"] as Object) == target
			or muzzle_position.distance_to(hit["center"] as Vector2) >= lead_distance - muzzle_distance):
		return false
	# 予測が外れた弾は、その先で壁に跳ね返るので、通り道は跳ね返る回数ぶんを調べる。
	var path: PackedVector2Array = FireLineGuard.get_bullet_path(
			self, _tracer, space, angle_rad, muzzle_distance, stats.max_bounces)
	return not FireLineGuard.is_ally_near_path(self, target, path, stats.bullet_speed)


## 撃つ直前に、味方が線のそばへ入ってきて撃てなかったときは、次の判定（0.25 秒ごと）を待たずに、
## その場で別の線を探し直す（見つかれば、狙いをつけたまま砲台を向け直して撃つ）。
func _refine_ricochet_aim() -> void:
	super()
	if _guard_blocked and not (_has_ricochet_aim or _has_direct_aim):
		_recalculate_ricochet_aim()
		_recalculate_direct_aim()
