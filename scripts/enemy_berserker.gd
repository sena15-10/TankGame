class_name EnemyBerserker
extends Enemy
## 赤の敵（バーサーカー）。「トン・トン・トン・トン」と一定のリズムで撃ち、少し休んで、また撃つ
## （狙い方・近づき方は Enemy と同じで、数値は data/enemy_red_stats.tres）。
## 1拍は stats.fire_interval 秒。stats.rhythm_shots 発を1拍ごとに撃ち、stats.rhythm_rest_beats 拍
## 休むまでが1周。1周を始めるときに「ねらい撃ち率」のくじを引き、始めたら最後まで撃ち切る。
## 動きは、休みに入るたびにくじで決める: 近づく・その場に止まる・少し下がる。

enum Move {
	ADVANCE,  ## 自機へ近づく（approach_distance_tiles マスまで。着いたら止まる）。
	STAY,  ## その場に止まる。
	BACK,  ## 自機から離れる向きへ少し下がる（stats.rhythm_back_tiles マス動いたら止まる）。
}

## いまの1周で、まだ撃っていない弾の数。0 なら撃っている途中ではない。
var _shots_left: int = 0
## 次に1周を始めるくじを引けるまでの残り時間（秒）。休みの間と、くじに外れた次の拍までを数える。
var _rest_left: float = 0.0
var _move: Move = Move.ADVANCE
## 次に動きのくじを引くまでの残り時間（秒）。
var _move_left: float = 0.0
## 「少し下がる」を始めた場所。ここから stats.rhythm_back_tiles マス動いたら止まる。
var _back_start: Vector2 = Vector2.ZERO


func _physics_process(delta: float) -> void:
	_update_rhythm(delta)
	super(delta)


## いまの1周で、まだ撃っていない弾の数（確認用の表示に使う）。
func get_shots_left() -> int:
	return _shots_left


## いまの動きの名前（確認用の表示に使う）。
func get_move_name() -> String:
	return Move.keys()[_move]


## リズムの1フレームぶん。撃っている途中でなければ、1周を始めるかのくじを引く。
## 撃っている途中で当たる線がなくなったら、最後に狙った向き（いまの砲台の向き）へ撃ち切る。
func _update_rhythm(delta: float) -> void:
	_rest_left = maxf(_rest_left - delta, 0.0)
	if _is_destroyed or not is_instance_valid(target) or target.is_queued_for_deletion():
		_shots_left = 0
		return
	if _shots_left > 0:
		if not (_has_ricochet_aim or _has_direct_aim) and can_fire():
			_fire_rhythm_shot()
		return
	if not (_has_ricochet_aim or _has_direct_aim):
		_aim_approved = false
		return
	# 1周ぶんの弾を全部出せるときだけ始める（途中で同時弾数がいっぱいになると、リズムがくずれるため）。
	if _rest_left > 0.0 or _hold_fire_left > 0.0 \
			or _live_bullets + stats.rhythm_shots > stats.max_bullets:
		return
	if randf() < stats.aim_fire_rate:
		_shots_left = stats.rhythm_shots
		_aim_approved = true
	else:
		# 外れたら、次の拍でまた引く。
		_rest_left = stats.fire_interval


## くじは _update_rhythm が拍に合わせて引くので、Enemy の 0.25 秒ごとのくじは引かない。
func _roll_aim_fire() -> void:
	pass


## 狙いがついたときの1発。Enemy と同じく撃ち、1周の残りを数える。
func _process_fire() -> void:
	_fire_rhythm_shot()
	_roll_aim_error()
	_state = State.AIM


## 1発撃って、1周の残りを数える。撃ち切ったら休みに入り、次の1周の動きをくじで決める。
func _fire_rhythm_shot() -> void:
	# 砲身の先に味方が入ってきたときは撃たない（砲身が重なると、その場で命中させてしまうため）。
	var obstacle: Object = _find_muzzle_obstacle()
	if (obstacle is Tank and obstacle != target) or not try_fire():
		return
	_shots_left = maxi(_shots_left - 1, 0)
	# 撃っている途中は、くじを引き直さずに次の弾も狙う。
	_aim_approved = _shots_left > 0
	if _shots_left == 0:
		# 最後の弾の1拍に、休みの拍を足す。
		_rest_left = stats.fire_interval * float(1 + stats.rhythm_rest_beats)
		_decide_move()


## 動きのくじを引く時間を数える。休みに入ったとき（_fire_rhythm_shot）のほか、撃っていない間も
## 1周ぶんの時間ごとに引く（自機が見えない間も、動きが毎回変わるように）。
func _update_move_decision(delta: float) -> void:
	_move_left -= delta
	if _move_left <= 0.0:
		_decide_move()


## 次の1周の動きを決める。stats.rhythm_advance_chance の確率で近づき、外れたら
## stats.rhythm_back_chance の確率で少し下がり、それも外れたらその場に止まる。
func _decide_move() -> void:
	_move_left = stats.fire_interval * float(stats.rhythm_shots + stats.rhythm_rest_beats)
	_is_retreating = false
	_has_retreated = false
	_retreat_ally = null
	if randf() < stats.rhythm_advance_chance:
		_move = Move.ADVANCE
	elif nav != null and is_instance_valid(target) and not target.is_queued_for_deletion() \
			and randf() < stats.rhythm_back_chance:
		_move = Move.BACK
		_is_retreating = true
		_back_start = global_position
		_retreat_cell = RetreatPlanner.find_away_cell(self, target, nav, _get_blocked_cells())
	else:
		_move = Move.STAY
	_invalidate_path()


## 止まる動きのとき（止まる・下がり終わった）は、その場から動かない。それ以外は Enemy と同じ。
func _patrol_step(delta: float) -> void:
	if _move == Move.BACK and global_position.distance_to(_back_start) 			>= stats.rhythm_back_tiles * float(Constants.TILE_SIZE):
		# もう十分下がった。次のくじまで、ここで止まる。
		_move = Move.STAY
		_is_retreating = false
	if _move == Move.STAY or (_move == Move.BACK and _has_reached_retreat()):
		_update_move_decision(delta)
		move_tank(Vector2.ZERO, delta)
		return
	super(delta)


## 自機の近くまで来たら、それ以上は近づかずに止まる（突進はしない。まわりを巡回もしない）。
func _hold_distance_step(delta: float) -> bool:
	move_tank(Vector2.ZERO, delta)
	return true


## 狙いがついたら、同じフレームのうちに撃つ（Enemy は次のフレームで撃つので、そのままだと
## 1拍が1フレームぶん長くなり、リズムが少しずつ遅れるため）。
func _process_aim(delta: float) -> void:
	super(delta)
	if _state == State.FIRE and not _is_destroyed:
		_process_fire()
