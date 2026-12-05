class_name EnemyGrayBrown
extends Enemy
## 灰＋茶の敵（パトロール・トーチカ）。茶と同じ仕組みで動き（数値は data/enemy_graybrown_stats.tres）、
## 当たる線があれば必ず撃ち（ねらい撃ち率 100%）、飛んでくる弾もよくよける（回避率 80%）。
## ほかの敵とちがう所は2つ:
## ・味方に当たりそうな線では撃たない。当たる線を探すときに、弾の通り道のそばに味方がいる線を
##   はじめから外し、ほかの線（壁で跳ね返す線など）を選ぶ（調べ方は白と同じ FireLineGuard）
## ・車体を2色に塗り分ける（前半分は stats.body_color の灰、後ろ半分は rear_color の茶）

## 車体の後ろ半分の色（茶）。前半分と砲台は stats.body_color（灰）。
@export var rear_color: Color = Color(0.58, 0.36, 0.18)

## 撃つ直前の確かめで、自機には当たるのに、味方がそばにいるために使えなかった線があったか。
var _guard_blocked: bool = false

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


func _confirm_shot() -> bool:
	_guard_blocked = false
	return super()


## 撃つ直前に、味方が線のそばへ入ってきて撃てなかったときは、次の判定（0.25 秒ごと）を待たずに、
## その場で別の線を探し直す（見つかれば、狙いをつけたまま砲台を向け直して撃つ）。
func _refine_ricochet_aim() -> void:
	super()
	if _guard_blocked and not (_has_ricochet_aim or _has_direct_aim):
		_recalculate_ricochet_aim()
		_recalculate_direct_aim()
