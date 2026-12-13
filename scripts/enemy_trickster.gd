class_name EnemyTrickster
extends EnemyMineLayer
## 金の敵（トリックスター（仮））。必ず跳ね返りで撃つ引き撃ち（仕様書 6-2。数値は data/enemy_gold_stats.tres）。
## ・自機へ stats.approach_distance_tiles（6）マスまで近づく。2〜4 秒ごとのくじで、後退
##   （stats.retreat_chance）のときは味方のところへ下がる（茶と同じ。EnemyPath）
## ・自機のほうから stats.near_limit_tiles（4）マスより近くへ寄ってきたら、撃ちながら下がる（引き撃ち）。
##   下がる向きは、自機から離れる向き（斜めもふくむ）のうち、空いている向きからでたらめに選ぶ
## ・跳ね返る線だけで撃つ。まっすぐの線は、当たる線さがしでも、撃つ直前の確かめでも数えない
##   （金の正面に出ると撃たれにくい、という攻略のヒントのため）。先読みはしない
## ・砲台は、当たる線がない間も自機のほうへ向けておく（stats.track_target_while_patrol。青・黒と同じ）
## ・車体のまわりに黒いふちどりを描く（仕様書 6-3 の見分けの印。3P の金色の自機と見分けるため）
## 弱点は同士討ち（敵の弾をよける率 stats.enemy_bullet_dodge_rate が 90%）。
## 地雷の使い方（赤い壁を壊す・自機のそばの地雷を撃つ）と、地雷をよける動きは、次の作業で足す
## （それまでは stats.max_mines を 0 にして、地雷を使わない）。

## 下がる向きの候補（上下左右と斜め）。
const BACK_DIRECTIONS: Array[Vector2] = [
	Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP,
	Vector2(1.0, 1.0) / sqrt(2.0), Vector2(1.0, -1.0) / sqrt(2.0),
	Vector2(-1.0, 1.0) / sqrt(2.0), Vector2(-1.0, -1.0) / sqrt(2.0),
]
## 下がる向きが空いているかを、このマス数ぶん先まで見る（戦車の半分くらい。せまい通路でも選べるように）。
const BACK_PROBE_TILES: float = 0.5
## near_limit_tiles より近くて下がり始めたら、そこからこのマス数ぶん離れるまで下がり続ける
## （境目で「下がる・止まる」を毎フレームくり返して、その場でふるえないようにするため）。
const BACK_RESUME_TILES: float = 0.5
## 車体の黒いふちどり。車体の画像を黒くぬった写しを、この倍率で車体の下に重ねる
## （明るい縁取り TankDecoration と同じ大きさにして、その上にかぶせる）。
const OUTLINE_NODE_NAME: String = "GoldOutline"
const OUTLINE_COLOR: Color = Color(0.0, 0.0, 0.0, 1.0)

## いま、自機に寄られて下がっているところか。
var _is_backing: bool = false
## 下がっている向き。まだ選んでいなければ ZERO。
var _back_direction: Vector2 = Vector2.ZERO


func _ready() -> void:
	super()
	if stats == null:
		return
	_add_outline()


## いま、自機に寄られて下がっているところか（確認用の表示に使う）。
func is_backing() -> bool:
	return _is_backing


## まっすぐの線では撃たない（跳ね返る線だけを使う）。
func _recalculate_direct_aim() -> void:
	_has_direct_aim = false


## 跳ね返らずに当たる線（まっすぐの線）は「当たらない」ことにする。当たる線さがし・撃つ直前の確かめ・
## 狙いの細かい直し（EnemyAim）が、みなここを通るので、まっすぐの線で撃つことはない。
func _trace_ricochet_path(
		space: PhysicsDirectSpaceState2D,
		angle_rad: float,
		muzzle_distance: float,
		max_bounces: int,
		use_bullet_size: bool) -> float:
	var distance: float = super(space, angle_rad, muzzle_distance, max_bounces, use_bullet_size)
	if distance >= 0.0 and _tracer.last_bounces == 0:
		return -1.0
	return distance


## 自機の近くまで来ている間の1フレームぶん。自機に寄られていれば下がる（動かしたら true）。
## 寄られていなければ、ふつうの巡回にまかせる（自機のほうへは進まない。EnemyPatrol）。
func _hold_distance_step(delta: float) -> bool:
	var tiles: float = global_position.distance_to(target.global_position) / float(Constants.TILE_SIZE)
	if tiles < stats.near_limit_tiles:
		_is_backing = true
	elif tiles >= stats.near_limit_tiles + BACK_RESUME_TILES:
		_is_backing = false
	if not _is_backing:
		_back_direction = Vector2.ZERO
		return false
	var away: Vector2 = (global_position - target.global_position).normalized()
	if not _is_back_direction_ok(_back_direction, away):
		_back_direction = _pick_back_direction(away)
		if _back_direction.is_zero_approx():
			# 下がれる向きが無い（すみに追いつめられた）。ふつうの巡回で横へ逃げる。
			return false
	# 斜めにも進むので、マスの中心を結ぶ線から外れる。あとで巡回に戻るときは、まず中心へ戻らせる。
	_off_grid = true
	_patrol_direction = _back_direction
	move_tank(_back_direction, delta)
	if not _is_destroyed and get_slide_collision_count() > 0:
		# 壁かほかの戦車に当たった。次のフレームで向きを選び直す。
		_back_direction = Vector2.ZERO
	return true


## direction が、自機から離れる向きで、少し先まで空いているか。
func _is_back_direction_ok(direction: Vector2, away: Vector2) -> bool:
	if direction.is_zero_approx() or direction.dot(away) <= NEAR_TOWARD_DOT:
		return false
	return not test_move(global_transform, direction * float(Constants.TILE_SIZE) * BACK_PROBE_TILES)


## 自機から離れる向き（斜めもふくむ）のうち、空いている向きをでたらめに1つ選ぶ。無ければ ZERO。
func _pick_back_direction(away: Vector2) -> Vector2:
	var options: Array[Vector2] = []
	for direction: Vector2 in BACK_DIRECTIONS:
		if _is_back_direction_ok(direction, away):
			options.append(direction)
	if options.is_empty():
		return Vector2.ZERO
	return options.pick_random()


## 車体の画像を黒くぬった写しを、車体の下（Body の最初の子）に置く。車体と一緒に回る。
func _add_outline() -> void:
	var outline: Sprite2D = Sprite2D.new()
	outline.name = OUTLINE_NODE_NAME
	outline.texture = _body_sprite.texture
	outline.scale = _body_sprite.scale * TankDecoration.OUTLINE_SCALE
	outline.modulate = OUTLINE_COLOR
	outline.material = TankDecoration._get_silhouette_material()
	_body.add_child(outline)
	_body.move_child(outline, 0)
