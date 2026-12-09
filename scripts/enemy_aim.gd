class_name EnemyAim
extends EnemyPatrol
## 敵の戦車の土台（狙いの部分）。0.25 秒ごとに、跳ね返りも含めて自機に当たる線を探し、
## 「ねらい撃ち率」のくじを引く。撃つ直前の確かめ（当たるか・よけきれない味方に当たらないか）もここにある。
## 弾の道のりの計算は RicochetTracer、当たる線の選び方（味方のそばを通らない線を先に選ぶ）は FireLineChoice。
## 敵のスクリプトは、長くなりすぎないように、土台から順に4つに分けてある:
## Tank → EnemyPath（道をたどる・下がる）→ EnemyPatrol（その場のまわりの巡回）
## → EnemyAim（当たる線さがし・ねらい撃ち率）→ Enemy（状態の切りかえ・回避）。
## 敵はみな Enemy（か、それを継ぐ紫・赤・黄・黒）として使う。

## 反射計算で飛ばすレイの角度刻み（度）と本数（360度 ÷ 2度 = 180本）。
const RICOCHET_ANGLE_STEP_DEG: float = 2.0
const RICOCHET_RAY_COUNT: int = 180
## レイキャストで見つけた角度のうち、弾の太さで確かめ直す数の上限（道のりが短い順）。
const RICOCHET_MAX_VERIFY: int = 24
## 弾の太さで確かめ直すときに試す、角度のずらし方（度）。細い線で当たる角度と、太さのある弾で
## 当たる角度は少しずれる。2回跳ね返る線は幅がせまく、2度きざみの線では通りすぎてしまうことが
## あるので、だめなら近くの角度も試す。
const RICOCHET_VERIFY_OFFSETS_DEG: Array[float] = [0.0, 0.5, -0.5, 1.0, -1.0]
## 反射計算を行う間隔（秒）。
const RICOCHET_UPDATE_INTERVAL: float = 0.25
## 撃つ直前に当たらなかったとき、砲台の向きのまわりを調べ直す範囲（度）と刻み（度）。
## 動きながら狙うと 0.25 秒の間に数ピクセルずれるので、そのずれを直せるくらいの範囲にする。
const RICOCHET_REFINE_RANGE_DEG: float = 3.0
const RICOCHET_REFINE_STEP_DEG: float = 0.25
## 弾の道のりをなぞるとき、1区間ぶんに飛ばす長さ（RicochetTracer と同じ値。黒が弾の届く長さを
## 測るのに使うので、ここにも名前を置く）。
const RICOCHET_CAST_LENGTH: float = RicochetTracer.CAST_LENGTH

## 難易度によるねらい撃ち率の倍率（仕様書 4-5。ふつうは 1.0）。World が敵を置くときに入れる。
var aim_fire_rate_scale: float = 1.0

var _ricochet_timer: float = 0.0
var _has_ricochet_aim: bool = false
var _ricochet_aim_angle: float = 0.0
## 自機へまっすぐ撃てる（弾の太さでも当たる）か。true の間は、反射の角度ではなく、
## いまの自機の位置から毎フレーム計算した角度で狙う（動きながらでも狙いが古くならない）。
var _has_direct_aim: bool = false
## ねらい撃ち率のくじに当たっていて、いま狙って撃ってよいか（率は get_aim_fire_rate()）。
## 1発撃つか、当たる線がなくなると false に戻り、次はまたくじを引く。
var _aim_approved: bool = false
var _aim_error_rad: float = 0.0
var _tracer: RicochetTracer = RicochetTracer.new()
## 当たる線さがしと、味方のそばを通らない線の選び方（黄緑から上の色）。
var _line_choice: FireLineChoice = FireLineChoice.new()


func _has_aim_target() -> bool:
	if stats.use_ricochet_aim:
		return (_aim_approved and (_has_ricochet_aim or _has_direct_aim)
				and is_instance_valid(target) and not target.is_queued_for_deletion())
	return _can_see_target()


func _get_desired_aim_angle() -> float:
	if stats.use_ricochet_aim and not _has_direct_aim:
		return _ricochet_aim_angle
	return (target.global_position - global_position).angle()


func _roll_aim_error() -> void:
	if stats.aim_error_deg <= 0.0:
		_aim_error_rad = 0.0
	else:
		_aim_error_rad = deg_to_rad(randf_range(-stats.aim_error_deg, stats.aim_error_deg))


## 0.25 秒ごとに壁反射の照準を計算し直す。
func _update_ricochet_aim(delta: float) -> void:
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		_has_ricochet_aim = false
		_has_direct_aim = false
		_aim_approved = false
		return
	_ricochet_timer -= delta
	if _ricochet_timer > 0.0:
		return
	_ricochet_timer = RICOCHET_UPDATE_INTERVAL
	_recalculate_ricochet_aim()
	_recalculate_direct_aim()
	_roll_aim_fire()


## いまのねらい撃ち率（0〜1）。性能データの値は「ふつう」の値なので、難易度の倍率を掛け、
## 1（100%）を超えた分は 1 にする（仕様書 4-5・7章。例: 灰 30% は、むずかしいで 45%）。
func get_aim_fire_rate() -> float:
	return clampf(stats.aim_fire_rate * aim_fire_rate_scale, 0.0, 1.0)


## ねらい撃ち率のくじ（0.25 秒ごとの判定のたびに1回）。当たる線があって撃てる場面でだけ引き、
## 当たったら狙い始める。外れたら、次の判定まで狙わない（撃てる場面でも撃たないことがある）。
## 撃てない間（弾が残っている・間隔の途中・じゅんびタイム）は引かない。引いておくと、
## 撃てるようになった瞬間に必ず撃つことになり、率を下げても撃つ回数が変わらないため。
func _roll_aim_fire() -> void:
	if not (_has_ricochet_aim or _has_direct_aim):
		_aim_approved = false
	elif not _aim_approved and can_fire():
		_aim_approved = randf() < get_aim_fire_rate()


## 自機へまっすぐ撃てるか（弾の太さの円でなぞって、途中に壁や味方がないか）を調べ直す。
## 黄緑から上の色は、味方のそばを通るまっすぐの線より、そばを通らない跳ね返りの線を使う
## （跳ね返りの線を先に調べてある。FireLineChoice.accept_direct）。
func _recalculate_direct_aim() -> void:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var angle: float = (target.global_position - global_position).angle()
	var muzzle_distance: float = global_position.distance_to(_muzzle.global_position)
	_has_direct_aim = _trace_ricochet_path(space, angle, muzzle_distance, 0, true) >= 0.0
	if _has_direct_aim and FireLineChoice.is_guarded(stats):
		_has_direct_aim = _line_choice.accept_direct(self, _tracer, space, angle, muzzle_distance)


## 自機に当たる線のうち道のりが短いものを選ぶ（細い線で 360 度を探し、短い順に弾の太さで確かめる）。
## 黄緑から上の色は、味方のそばを通らない線を先に選ぶ。くわしくは FireLineChoice.find_ricochet。
func _recalculate_ricochet_aim() -> void:
	var muzzle_distance: float = global_position.distance_to(_muzzle.global_position)
	_line_choice.find_ricochet(self, _tracer, get_world_2d().direct_space_state, _trace_ricochet_path,
			muzzle_distance, _has_ricochet_aim, _ricochet_aim_angle)
	_has_ricochet_aim = _line_choice.has_line
	if _has_ricochet_aim:
		_ricochet_aim_angle = _line_choice.angle


## 撃つ直前に、弾の通り道（壁で跳ね返って消える所まで。自機の後ろも数える）のそばに、よけきれない味方
## （動けない敵や、近すぎてよけるのが間に合わない敵）がいないかを調べ、いれば撃たない
## （FireLineGuard.is_helpless_ally_near_path）。動ける味方は自分でよけるので数えない。
## 狙いはそのままにして、線が空くのを待つ。それ以外は Tank と同じ。線は 0.25 秒ごとの線さがし
## （FireLineChoice）で先に選んであるので、ここは、その間に味方が入ってきたときの最後の止め役。
## 調べるのは、味方を撃たないようにする色（stats.avoid_ally_fire）だけ。灰・茶・青・黄は調べずに撃つ。
func try_fire() -> bool:
	if not can_fire():
		return false
	if stats.avoid_ally_fire:
		var muzzle_distance: float = global_position.distance_to(_muzzle.global_position)
		var path: PackedVector2Array = FireLineGuard.get_bullet_path(self, _tracer,
				get_world_2d().direct_space_state, _turret.global_rotation, muzzle_distance,
				stats.max_bounces)
		if FireLineGuard.is_helpless_ally_near_path(self, path, muzzle_distance, stats.bullet_speed):
			return false
	return super()


## いまの砲台の向き（わざとずらした分は除く）に撃つと、弾が自機に当たるか（弾の太さで調べる）。
func _confirm_shot() -> bool:
	var angle: float = _turret.global_rotation - _aim_error_rad
	var muzzle_distance: float = global_position.distance_to(_muzzle.global_position)
	return _trace_ricochet_path(get_world_2d().direct_space_state, angle,
			muzzle_distance, stats.max_bounces, true) >= 0.0


## いまの砲台の向きのまわり（±RICOCHET_REFINE_RANGE_DEG）を細かく調べ、当たる角度があれば
## それを反射の狙いにする。無ければ狙いを失い、次の計算（0.25秒ごと）まで巡回に戻る。
func _refine_ricochet_aim() -> void:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var base_angle: float = _turret.global_rotation - _aim_error_rad
	var muzzle_distance: float = global_position.distance_to(_muzzle.global_position)
	var steps: int = int(RICOCHET_REFINE_RANGE_DEG / RICOCHET_REFINE_STEP_DEG)
	for i: int in range(1, steps + 1):
		for sign_value: float in [1.0, -1.0]:
			var angle: float = base_angle + sign_value * deg_to_rad(float(i) * RICOCHET_REFINE_STEP_DEG)
			if _trace_ricochet_path(space, angle, muzzle_distance, stats.max_bounces, true) >= 0.0:
				_ricochet_aim_angle = angle
				_has_ricochet_aim = true
				_has_direct_aim = false
				return
	_has_ricochet_aim = false
	_has_direct_aim = false


## 自分と相手の中心を結ぶ線の上に壁がなければ「見える」。
func _can_see_target() -> bool:
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		return false
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			global_position, target.global_position, Constants.LAYER_WALL)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## 1 本の角度について最大 max_bounces 回まで壁反射をたどり、自機に当たれば総距離を返す。
## 当たらなければ -1.0。計算は RicochetTracer にまかせる（くわしい説明もそちら）。
func _trace_ricochet_path(
		space: PhysicsDirectSpaceState2D,
		angle_rad: float,
		muzzle_distance: float,
		max_bounces: int,
		use_bullet_size: bool) -> float:
	return _tracer.trace(self, target, space, angle_rad, muzzle_distance, max_bounces, use_bullet_size)


## 弾と同じ大きさの円を origin から dir の向きへ飛ばし、最初に何かに当たるところを調べる。
## 戻り値の形は RicochetTracer.cast_bullet と同じ。
func _cast_bullet(
		space: PhysicsDirectSpaceState2D,
		origin: Vector2,
		dir: Vector2,
		mask: int,
		exclude: Array[RID]) -> Dictionary:
	return _tracer.cast_bullet(space, origin, dir, mask, exclude)
