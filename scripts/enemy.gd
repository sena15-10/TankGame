class_name Enemy
extends EnemyAim
## 敵の戦車。状態遷移で動く: 巡回・待機 → 照準 → 射撃。自機を見失うと巡回・待機に戻る。
## 飛んでくる弾が当たりそうなとき、回避率のくじに当たると「回避」に移ってよける。くじの率は、自機の弾なら
## stats.dodge_rate、敵の弾（自分の弾もふくむ）なら stats.enemy_bullet_dodge_rate（ふつうは必ずよける）。
## 敵の弾をよける敵は、敵の弾がこれから通る道へ、自分から入らない（BulletPathAvoid）。
## 灰・茶・黄緑・水色などの違いは、stats（data/ の .tres）の数値だけで決まる。
## stats.use_ricochet_aim が true の敵は、壁での反射を計算して、壁の向こうの自機も狙う。
## stats.patrol_while_ricochet_aim も true の敵（茶・青・黄）は、狙っている間も止まらずに動き続け、
## 砲台だけを相手へ向けて、動きながら撃つ。
## stats.track_target_while_patrol が true の敵（青）は、当たる線がない間も砲台を自機へ向け続ける。
## 敵のスクリプトは、長くなりすぎないように、土台から順に4つに分けてある:
## Tank → EnemyPath（道をたどる・下がる）→ EnemyPatrol（その場のまわりの巡回）
## → EnemyAim（当たる線さがし・ねらい撃ち率）→ Enemy（状態の切りかえ・回避）。
## 敵はみな Enemy（か、それを継ぐ紫・赤・黄・黒）として使う。

enum State {
	PATROL,  ## 巡回・待機。move_speed が 0 ならその場で待つ。
	AIM,  ## 砲台を自機（または反射角）へ向ける。ふつうは止まるが、設定によっては巡回を続ける。
	FIRE,  ## 弾を撃つ（撃ったらすぐ照準に戻る）。
	EVADE,  ## 回避。飛んでくる弾の進む向きと直角の方向へよける。安全になったら巡回・待機に戻る。
}

## 砲台とねらいの方向の差がこの角度以内になったら撃つ（通常照準）。
const FIRE_ANGLE_TOLERANCE_DEG: float = 5.0
## 反射照準で撃つときの許容角度（反射弾がずれないように厳しめにする）。
const RICOCHET_FIRE_ANGLE_TOLERANCE_DEG: float = 1.0

var _state: State = State.PATROL
var _watch: TurretWatch = TurretWatch.new()
var _dodge: BulletDodge = BulletDodge.new()
var _dodge_direction: Vector2 = Vector2.ZERO
## じゅんびタイムの残り（秒）。この間は動いたり狙ったりはするが、弾は撃たない（hold_fire で入れる）。
var _hold_fire_left: float = 0.0


func _ready() -> void:
	super()
	collision_layer = Constants.LAYER_ENEMY
	# 穴（LAYER_HOLE）もマスクに入れて、戦車が穴で止まるようにする。
	collision_mask = (Constants.LAYER_WALL | Constants.LAYER_PLAYER
			| Constants.LAYER_ENEMY | Constants.LAYER_BULLET | Constants.LAYER_HOLE)
	# 敵どうしで反射の計算が同じフレームに重ならないよう、最初のタイミングをずらす。
	_ricochet_timer = randf() * RICOCHET_UPDATE_INTERVAL
	_reset_turn_timer()


func _physics_process(delta: float) -> void:
	update_fire_cooldown(delta)
	_hold_fire_left = maxf(_hold_fire_left - delta, 0.0)
	if stats.use_ricochet_aim:
		_update_ricochet_aim(delta)
	_update_dodge()
	match _state:
		State.PATROL:
			_process_patrol(delta)
		State.AIM:
			_process_aim(delta)
		State.FIRE:
			_process_fire()
		State.EVADE:
			_process_evade(delta)


## Tank の move_tank に、弾の通り道へ入らない動きを足す。よけ終わった弾は、通り過ぎるまで
## （BulletDodge.limit_move）。敵の弾は、敵の弾をよける敵なら、いつでも（BulletPathAvoid）。
func move_tank(direction: Vector2, delta: float) -> void:
	var limited: Vector2 = _dodge.limit_move(self, direction)
	if stats.enemy_bullet_dodge_rate > 0.0 and stats.enemy_bullet_dodge_speed_scale > 0.0:
		limited = BulletPathAvoid.limit(self, limited)
	super(limited, delta)


## origin から direction へ length だけ飛ぶ敵の弾（速さ speed）を、よけきれるか（撃つ前の味方がたずねる）。
## 当たらない線なら true。動かない敵と、敵の弾をよけない設定の敵は、当たる線なら false。
func can_dodge_bullet_line(origin: Vector2, direction: Vector2, length: float, speed: float) -> bool:
	var dodge_speed: float = 0.0
	if stats.enemy_bullet_dodge_rate > 0.0:
		dodge_speed = stats.move_speed * stats.enemy_bullet_dodge_speed_scale
	return _dodge.can_escape(self, origin, direction, length, speed, dodge_speed)


## 回避率のくじ（BulletDodge）を見て、よけ始める・よけ終わる。動かない敵はよけない。
## 自機の弾と敵の弾で、別々の率を使う（どちらも、よける速さが 0 の弾はよけない）。
func _update_dodge() -> void:
	var player_bullet_rate: float = stats.dodge_rate if stats.dodge_speed_scale > 0.0 else 0.0
	var enemy_bullet_rate: float = (stats.enemy_bullet_dodge_rate
			if stats.enemy_bullet_dodge_speed_scale > 0.0 else 0.0)
	if stats.move_speed <= 0.0 or (player_bullet_rate <= 0.0 and enemy_bullet_rate <= 0.0):
		return
	_dodge_direction = _dodge.update(self, player_bullet_rate, enemy_bullet_rate)
	if not _dodge_direction.is_zero_approx():
		_state = State.EVADE
	elif _state == State.EVADE:
		# 当たらない所までよけた。止まって待たずに巡回へ戻る（弾が通り過ぎるまでは、move_tank が
		# 弾の通り道へ入る動きだけを止める）。マスの中心から外れているので、まず中心へ戻る。
		_state = State.PATROL
		_off_grid = true
		_invalidate_path()


## 回避の1フレームぶん。弾の進む向きと直角の方向へ動く。
## よける速さは色ごとに変えられる（自機の弾は stats.dodge_speed_scale。遅い色は、近くからの弾を
## よけきれない。敵の弾は stats.enemy_bullet_dodge_speed_scale）。
## 壁などにぶつかったら、それ以上はよけられないので、よけるのをやめる。
func _process_evade(delta: float) -> void:
	var speed_scale: float = (stats.enemy_bullet_dodge_speed_scale
			if _dodge.is_dodging_enemy_bullet() else stats.dodge_speed_scale)
	move_tank(_dodge_direction * speed_scale, delta)
	if not _is_destroyed and get_slide_collision_count() > 0:
		_dodge.give_up()


## seconds 秒のあいだ弾を撃たない（ステージ開始直後のじゅんびタイム）。
func hold_fire(seconds: float) -> void:
	_hold_fire_left = maxf(_hold_fire_left, seconds)


## じゅんびタイムの間は撃てない。それ以外は Tank と同じ（間隔・同時弾数）。
func can_fire() -> bool:
	return _hold_fire_left <= 0.0 and super()


## いまの状態の名前（確認用の表示に使う）。
func get_state_name() -> String:
	return State.keys()[_state]


func _process_patrol(delta: float) -> void:
	if _has_aim_target():
		# 「気づいた音」は鳴らさない。反射音とほぼ同じ音で、自機が動くたびに何度も鳴り、
		# 弾が反射していないのに反射音が聞こえるように感じられたため。
		stop_move_sound()
		_roll_aim_error()
		_state = State.AIM
		return
	_patrol_step(delta)
	if _is_destroyed:
		return
	if stats.track_target_while_patrol:
		_track_target(delta)
	elif not _is_turret_busy():
		# 当たる線がない間は、砲台をきょろきょろ動かして見張る（線は 360 度を探しているので、
		# 見つかればすぐ「照準」に移って、跳ね返りも使って狙う）。
		var forward: Vector2 = velocity.normalized() if velocity.length() > 1.0 else Vector2.ZERO
		_watch.update(self, forward, delta)


## 当たる線がなくても（壁の向こうでも）、砲台を自機のいる方向へ回しておく。
## 先に向けておくと、線が通ったときに砲台を回す時間がいらず、すぐに撃てる。
func _track_target(delta: float) -> void:
	if is_instance_valid(target) and not target.is_queued_for_deletion():
		turn_turret_toward(target.global_position, delta)


## 巡回の間、砲台をほかの用事（黄が壁を壊す地雷を撃つなど）に使っているか。
## true の間は見張りで砲台を動かさない。ふつうの敵は使わない。
func _is_turret_busy() -> bool:
	return false


func _process_aim(delta: float) -> void:
	if not _has_aim_target():
		_state = State.PATROL
		return
	var is_moving: bool = _should_patrol_while_aiming()
	if is_moving:
		_patrol_step(delta)
		if _is_destroyed:
			return
	var desired_angle: float = _get_desired_aim_angle() + _aim_error_rad
	var remaining: float = turn_turret_to_angle(desired_angle, delta)
	# 反射で狙うときは、反射弾がずれないように厳しめにする。
	var tolerance: float = deg_to_rad(RICOCHET_FIRE_ANGLE_TOLERANCE_DEG
			if stats.use_ricochet_aim and not _has_direct_aim else FIRE_ANGLE_TOLERANCE_DEG)
	if remaining > tolerance or not can_fire():
		return
	# 動いている間に狙いは古くなるので、撃つ直前に、いまの砲台の向きで本当に当たるかを確かめる。
	# 当たらなければ、近くの角度で当たるものを探して狙いを直し、砲台が向き直るのを待つ。
	if stats.use_ricochet_aim and not _confirm_shot():
		_refine_ricochet_aim()
		return
	_state = State.FIRE


## 狙っている間も止まらずに動き続けるか。
func _should_patrol_while_aiming() -> bool:
	return stats.patrol_while_ricochet_aim and stats.move_speed > 0.0


func _process_fire() -> void:
	# 砲身の先に味方が入ってきたときは撃たない（砲身が重なると、その場で命中させてしまうため）。
	var obstacle: Object = _find_muzzle_obstacle()
	if not (obstacle is Tank and obstacle != target) and try_fire():
		# 1発撃ったら、次の弾はまた「ねらい撃ち率」のくじに当たってから狙う。
		_aim_approved = false
	_roll_aim_error()
	_state = State.AIM
