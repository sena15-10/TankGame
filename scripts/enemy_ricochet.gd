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
## ・自機が動く先を予測して狙う（stats.aim_lead_ratio）。まっすぐ撃つときは赤と同じ狙い方、跳ね返りで
##   撃つときは、跳ね返った先で自機が動いていく所を狙う（どちらも計算は LeadAim）
## ・砲台の上に白い輪を描く（仕様書 6-3 の見分けの印。2P の桃色の自機と見分けるため）
## 弱点は地雷（stats.avoid_mines が false）。地雷と爆風をよけず、道を探すときも地雷のまわりを通る。
## 地雷に当たって止まる弾（地雷を撃つ弾）には、回避のくじを引かない（BulletDodge.stops_at_mines）。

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
## 跳ね返りで撃つときの、先読みした向き（ラジアン）。先読みしないときは NAN。
var _ricochet_lead_angle: float = NAN


func _ready() -> void:
	super()
	_dodge.stops_at_mines = not stats.avoid_mines
	_add_ring()


## いま「前進」のくじに当たっているか（確認用の表示に使う）。
func is_advancing() -> bool:
	return _is_advancing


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


## 赤と同じ決め方で、保つ距離を _keep_tiles() にする。保つ距離の幅より近いときは、離れる向きだけへ進む
## （赤は近づく向きだけを止めるが、それだと前進のくじのあと、近い所に残ってしまう。仕様書 6-2 の
## 「前には出ずに後ろから撃つ」「前進のときだけ4マスまで詰める」に合わせて、幅の中へ戻る）。
## 前進のくじのときは、保つ距離が near_limit_tiles になるので、それより近ければ離れる。
func _is_allowed(direction: Vector2, toward: Vector2, tiles: float) -> bool:
	var heading: float = direction.dot(toward)
	if tiles > _keep_tiles() + KEEP_BAND_TILES:
		return heading > -NEAR_TOWARD_DOT
	if tiles < stats.near_limit_tiles or tiles < _keep_tiles() - KEEP_BAND_TILES:
		return heading < -NEAR_TOWARD_DOT
	return true


## 跳ね返る線を探すときは、跳ね返らずに当たる線（まっすぐの線）を数えない。
## まっすぐの線は、このあとの _recalculate_direct_aim で別に調べる。
func _recalculate_ricochet_aim() -> void:
	_require_bounce = true
	super()
	_require_bounce = false
	_update_ricochet_lead()


## 跳ね返りで撃つときに、先読みした向きで狙っているか（確認用の表示にも使う）。
func is_ricochet_leading() -> bool:
	return not is_nan(_ricochet_lead_angle) and _has_ricochet_aim and not _has_direct_aim


## 跳ね返る線が見つかったら、自機が動く先へ当たる向きも求めておく（LeadAim.find_ricochet_angle）。
## 自機が止まっているときと、予測した場所まで届く線がないときは、ふつうに自機を狙う。
func _update_ricochet_lead() -> void:
	_ricochet_lead_angle = NAN
	if _has_ricochet_aim and stats.aim_lead_ratio > 0.0 and not target.velocity.is_zero_approx():
		_ricochet_lead_angle = LeadAim.find_ricochet_angle(self, target, _tracer,
				global_position.distance_to(_muzzle.global_position), _ricochet_aim_angle)


func _get_desired_aim_angle() -> float:
	if is_ricochet_leading():
		return _ricochet_lead_angle
	return super()


## 先読みした向きで狙っているときは、自機のいない所を狙っているので、跳ね返ったあと予測した場所まで
## 届くかを確かめる（EnemyAim の確かめは、自機のいまの場所に当たるかを見るため）。
func _confirm_shot() -> bool:
	if is_ricochet_leading():
		return LeadAim.is_ricochet_line_clear(self, target, _tracer,
				global_position.distance_to(_muzzle.global_position), _turret.global_rotation - _aim_error_rad)
	return super()


## 撃つ直前の確かめに外れたら、自機のいまの場所に当たる角度を近くで探し直し、そこから先読みの向きも
## 求め直す（先読みの向きは 0.25 秒ごとの線さがしで求めるので、自機が速く動くと、撃つころには古くなる。
## 求め直さないと、狙い直したあとは先読みしないで撃つことになる）。
func _refine_ricochet_aim() -> void:
	super()
	_update_ricochet_lead()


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
## まっすぐ撃つときの予測（stats.aim_lead_ratio）は、赤（EnemyBerserker）の狙い方をそのまま使う。
func _recalculate_direct_aim() -> void:
	super()
	if _has_ricochet_aim and _line_choice.rank == FireLineChoice.Rank.CLEAN:
		_has_direct_aim = false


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
