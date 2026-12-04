class_name TurretWatch
extends RefCounted
## 敵の砲台の「見張り」（自機に当たる線がない間に、砲台をきょろきょろ動かす）。仕様書 7章の表のとおり:
## ・灰: でたらめな角度を選んで回し、着いたら少し止まって、また次の角度を選ぶ（stats.watch_sweep_deg が 0）
## ・茶: 進む向きの左右 stats.watch_sweep_deg 度の範囲を往復する
## 見た目だけの動きで、跳ね返りの線は砲台の向きに関係なく、まわり 360 度を探している
## （Enemy の反射照準）。線が見つかれば、見張りをやめて狙う。

## 往復の端に「着いた」とみなす角度の差（ラジアン）。
const ARRIVE_ANGLE: float = 0.01

var _goal_angle: float = 0.0
var _has_goal: bool = false
var _pause_left: float = 0.0
## 往復の、いま向かっている側（1.0 で左、-1.0 で右）。
var _sweep_side: float = 1.0


## 1フレームぶん砲台を動かす。forward は車体の進む向き（止まっているときは ZERO でよい）。
func update(tank: Tank, forward: Vector2, delta: float) -> void:
	var stats: TankStats = tank.stats
	if stats.watch_turn_speed_deg <= 0.0:
		return
	if stats.watch_sweep_deg > 0.0 and not forward.is_zero_approx():
		_update_sweep(tank, forward, delta)
	else:
		_update_random(tank, delta)


## 進む向きを中心に、左右へ往復する。
func _update_sweep(tank: Tank, forward: Vector2, delta: float) -> void:
	var goal: float = forward.angle() + deg_to_rad(tank.stats.watch_sweep_deg) * _sweep_side
	var remaining: float = tank.turn_turret_to_angle_at(goal, tank.stats.watch_turn_speed_deg, delta)
	if remaining <= ARRIVE_ANGLE:
		_sweep_side = -_sweep_side


## でたらめな角度へ回し、着いたら少し止まる。
func _update_random(tank: Tank, delta: float) -> void:
	if _pause_left > 0.0:
		_pause_left -= delta
		return
	if not _has_goal:
		_goal_angle = randf() * TAU
		_has_goal = true
	var remaining: float = tank.turn_turret_to_angle_at(
			_goal_angle, tank.stats.watch_turn_speed_deg, delta)
	if remaining <= ARRIVE_ANGLE:
		_has_goal = false
		_pause_left = randf_range(tank.stats.watch_pause_min, tank.stats.watch_pause_max)
