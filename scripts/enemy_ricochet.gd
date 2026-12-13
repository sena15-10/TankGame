class_name EnemyRicochet
extends EnemyBerserker
## ピンクの敵（リコシェ（仮））。跳ね返りで狙う遊撃手（仕様書 6-2。数値は data/enemy_pink_stats.tres）。
## 仕様書 6-4 のとおり、赤（EnemyBerserker）の距離の保ち方を使い、次のところを変える:
## ・リズム撃ちはしない。撃ち方は Enemy と同じ（0.25 秒ごとのねらい撃ち率のくじ）
## ・自機から stats.approach_distance_tiles（7）マスくらいを保つ。stats.near_limit_tiles（4）マスより
##   近くへ寄られたら離れる向きへ動く
## ・2〜4 秒ごとのくじで、後退（stats.retreat_chance）のほかに前進（stats.advance_chance）も出る。
##   前進のときは、次のくじまで near_limit_tiles マスまで詰めて前に出る
## ・まっすぐの線と跳ね返る線の両方で当たるときは、跳ね返る線を選ぶ（まっすぐの線しかないときは、まっすぐ撃つ）
## ・まっすぐ撃つときだけ、自機が動く先を少し予測する（stats.aim_lead_ratio。計算は灰＋茶と同じ）
## ・砲台の上に白い輪を描く（仕様書 6-3 の見分けの印。2P の桃色の自機と見分けるため）
## 弱点は地雷（stats.avoid_mines が false）。地雷と爆風をよけず、道を探すときも地雷のまわりを通る。
## 地雷に当たって止まる弾（地雷を撃つ弾）には、回避のくじを引かない（BulletDodge.stops_at_mines）。

## 予測で見る時間の上限（秒）。遠くの自機を狙うときに、先を読みすぎないようにする（灰＋茶・黒と同じ値）。
const LEAD_MAX_SECONDS: float = 2.0
## 砲台の上の白い輪の半径と太さ（px。砲台の大きさに合わせる前の値）と、輪を描く点の数。
const RING_RADIUS: float = 4.5
const RING_WIDTH: float = 1.5
const RING_POINTS: int = 16
const RING_COLOR: Color = Color(1.0, 1.0, 1.0, 0.95)
const RING_NODE_NAME: String = "Ring"

## いま「前進」のくじに当たっていて、near_limit_tiles マスまで詰めているところか。
var _is_advancing: bool = false
## 当たる線さがしで、跳ね返る線だけを数えているところか（まっすぐの線は、あとで別に調べる）。
var _require_bounce: bool = false
## いま、予測した場所を狙っているか。false なら、自機のいまの場所（か、跳ね返す線）を狙う。
var _is_leading: bool = false


func _ready() -> void:
	super()
	_dodge.stops_at_mines = not stats.avoid_mines
	_add_ring()


## いま「前進」のくじに当たっているか（確認用の表示に使う）。
func is_advancing() -> bool:
	return _is_advancing


## いま、予測した場所を狙っているか（確認用の表示に使う）。
func is_leading() -> bool:
	return _is_leading and _has_direct_aim


## 赤のリズム撃ちはしない。
func _update_rhythm(_delta: float) -> void:
	pass


## 撃ち方は Enemy と同じ（EnemyAim._roll_aim_fire と同じくじ。赤はくじを引かないので、ここで戻す）。
func _roll_aim_fire() -> void:
	if not (_has_ricochet_aim or _has_direct_aim):
		_aim_approved = false
	elif not _aim_approved and can_fire():
		_aim_approved = randf() < get_aim_fire_rate()


## 1発撃つ（Enemy と同じ。赤の1周を数える撃ち方は使わない）。
func _process_fire() -> void:
	# 砲身の先に味方が入ってきたときは撃たない（砲身が重なると、その場で命中させてしまうため）。
	var obstacle: Object = _find_muzzle_obstacle()
	if not (obstacle is Tank and obstacle != target) and try_fire():
		_aim_approved = false
	_roll_aim_error()
	_state = State.AIM


## 後退のくじ（EnemyPath）を引いた直後に、前進のくじも引く。後退が出なかったときだけ引き、
## 全体で stats.advance_chance になるように率を直す（例: 後退 25%・前進 20% なら、残り 75% の中で 20/75）。
func _update_move_decision(delta: float) -> void:
	var before: float = _decision_timer
	super(delta)
	# くじを引くと、残り時間が move_decision_min〜max に戻る（引かなければ delta だけ減る）。
	if _decision_timer <= before - delta + 0.0001 and before > 0.0:
		return
	var rest: float = 1.0 - stats.retreat_chance
	_is_advancing = (not _is_retreating and rest > 0.0
			and randf() < stats.advance_chance / rest)


## いま保とうとしている距離（マス）。前進のくじのときは near_limit_tiles、ふだんは approach_distance_tiles。
func _keep_tiles() -> float:
	return stats.near_limit_tiles if _is_advancing else stats.approach_distance_tiles


## EnemyPath と同じ決め方で、保つ距離だけを _keep_tiles() にする（前進のときに詰めるため）。
func _is_near_enough() -> bool:
	if stats.approach_distance_tiles <= 0.0 or not is_instance_valid(target) \
			or target.is_queued_for_deletion():
		_holding_distance = false
		return false
	var distance_tiles: float = global_position.distance_to(target.global_position) \
			/ float(Constants.TILE_SIZE)
	if distance_tiles <= _keep_tiles():
		_holding_distance = true
	elif distance_tiles > _keep_tiles() + APPROACH_RESUME_TILES:
		_holding_distance = false
	return _holding_distance


## 赤と同じ決め方で、保つ距離を _keep_tiles() に、離れる距離を near_limit_tiles にする。
func _is_allowed(direction: Vector2, toward: Vector2, tiles: float) -> bool:
	var heading: float = direction.dot(toward)
	if tiles > _keep_tiles() + KEEP_BAND_TILES:
		return heading > -NEAR_TOWARD_DOT
	if tiles < stats.near_limit_tiles:
		return heading < -NEAR_TOWARD_DOT
	if tiles < _keep_tiles() - KEEP_BAND_TILES:
		return heading < NEAR_TOWARD_DOT
	return true


## 跳ね返る線を探すときは、跳ね返らずに当たる線（まっすぐの線）を数えない。
## まっすぐの線は、このあとの _recalculate_direct_aim で別に調べる。
func _recalculate_ricochet_aim() -> void:
	_require_bounce = true
	super()
	_require_bounce = false


func _trace_ricochet_path(
		space: PhysicsDirectSpaceState2D,
		angle_rad: float,
		muzzle_distance: float,
		max_bounces: int,
		use_bullet_size: bool) -> float:
	var distance: float = super(space, angle_rad, muzzle_distance, max_bounces, use_bullet_size)
	if distance >= 0.0 and _require_bounce and _tracer.last_bounces == 0:
		return -1.0
	return distance


## まっすぐ撃てても、味方のそばを通らない跳ね返る線があれば、そちらで撃つ。
## まっすぐ撃つときは、予測した場所まで弾が届けば、そこを狙う（灰＋茶と同じ）。
func _recalculate_direct_aim() -> void:
	super()
	if _has_ricochet_aim and _line_choice.rank == FireLineChoice.Rank.CLEAN:
		_has_direct_aim = false
	_is_leading = (_has_direct_aim and stats.aim_lead_ratio > 0.0
			and not target.velocity.is_zero_approx()
			and _is_lead_line_clear((get_lead_point() - global_position).angle()))


func _get_desired_aim_angle() -> float:
	if _is_leading and _has_direct_aim:
		return (get_lead_point() - global_position).angle()
	return super()


## 予測で狙っているときは、自機のいない所を狙っているので、予測した場所まで弾が届くかを確かめる。
func _confirm_shot() -> bool:
	if _is_leading and _has_direct_aim:
		return _is_lead_line_clear(_turret.global_rotation - _aim_error_rad)
	return super()


## 自機がいまの向き・速さのまま動いたとき、弾が届くころにいる場所へ向かう途中の点
## （灰＋茶の EnemyGrayBrown.get_lead_point と同じ計算）。
func get_lead_point() -> Vector2:
	var to_target: Vector2 = target.global_position - global_position
	var target_velocity: Vector2 = target.velocity
	var a: float = target_velocity.length_squared() - stats.bullet_speed * stats.bullet_speed
	if a >= 0.0:
		return target.global_position
	var b: float = 2.0 * to_target.dot(target_velocity)
	var c: float = to_target.length_squared()
	var seconds: float = clampf((-b - sqrt(b * b - 4.0 * a * c)) / (2.0 * a), 0.0, LEAD_MAX_SECONDS)
	return target.global_position + target_velocity * seconds * stats.aim_lead_ratio


## angle_rad の向きへ撃った弾が、予測した場所まで壁や味方に当たらずに届くか（自機に当たるのはよい）。
func _is_lead_line_clear(angle_rad: float) -> bool:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var muzzle_distance: float = global_position.distance_to(_muzzle.global_position)
	var lead_distance: float = global_position.distance_to(get_lead_point())
	if lead_distance <= muzzle_distance:
		return false
	var dir: Vector2 = Vector2.from_angle(angle_rad)
	var muzzle_position: Vector2 = global_position + dir * muzzle_distance
	var mask: int = Constants.LAYER_WALL | Constants.LAYER_PLAYER | Constants.LAYER_ENEMY
	var muzzle_query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			global_position, muzzle_position, mask, [get_rid()])
	var muzzle_hit: Dictionary = space.intersect_ray(muzzle_query)
	if not muzzle_hit.is_empty() and (muzzle_hit["collider"] as Object) != target:
		return false
	var hit: Dictionary = _cast_bullet(space, muzzle_position, dir, mask, [get_rid()])
	return (hit.is_empty() or (hit["collider"] as Object) == target
			or muzzle_position.distance_to(hit["center"] as Vector2) >= lead_distance - muzzle_distance)


## 砲台の上に白い輪を描く（砲台の子にするので、砲台と一緒に動く）。
func _add_ring() -> void:
	var ring: Line2D = Line2D.new()
	ring.name = RING_NODE_NAME
	ring.width = RING_WIDTH
	ring.default_color = RING_COLOR
	ring.closed = true
	for index: int in RING_POINTS:
		ring.add_point(Vector2.from_angle(TAU * float(index) / float(RING_POINTS)) * RING_RADIUS)
	_turret.add_child(ring)
