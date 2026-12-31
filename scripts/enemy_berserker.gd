class_name EnemyBerserker
extends Enemy
## 赤の敵（バーサーカー）。「トン・トン・トン・トン」と一定のリズムで撃ち、少し休んで、また撃つ
## （狙い方は Enemy と同じで、数値は data/enemy_red_stats.tres）。
## 1拍は stats.fire_interval 秒。stats.rhythm_shots 発を1拍ごとに撃ち、stats.rhythm_rest_beats 拍
## 休むまでが1周。1周を始めるときに「ねらい撃ち率」のくじを引き、始めたら最後までリズムを続ける
## （途中で当たる線がなくなった拍と、砲身の先が壁か味方にかかって撃てない拍は、撃たずに飛ばす）。
## 自機には詰め寄らず、stats.approach_distance_tiles マスくらいの距離を保って、そのまわりを
## でたらめに巡回しながら撃つ。1周を始めるときに stats.rhythm_stop_chance のくじに当たると、
## その1周だけは止まって撃つ。
## まっすぐ撃つときだけ、自機が動く先を stats.aim_lead_ratio の割合だけ予測して狙う（計算は LeadAim）。
## ふつうの赤は 0（予測しない）で、むずかしいの赤だけ 1割（仕様書 4-5）。

## 保つ距離（stats.approach_distance_tiles）の前後このマス数の間は、どの向きへも進んでよい。
## それより遠くへ出たら、自機から離れる向きには進まない。それより近ければ、自機へ向かう向きには
## 進まない（でたらめに巡回するだけだと、速いのですぐ遠くへ出てしまい、追いかけ直して
## 行ったり来たりになるため、この幅の中にとどまるようにする）。
const KEEP_BAND_TILES: float = 1.0
## 保つ距離よりこのマス数より近くに自機がいたら（自機のほうから寄ってきたら）、離れる向きだけへ進む。
const KEEP_RETREAT_TILES: float = 2.0

## いまの1周で、まだ撃っていない弾の数。0 なら撃っている途中ではない。
var _shots_left: int = 0
## 次に1周を始めるくじを引けるまでの残り時間（秒）。休みの間と、くじに外れた次の拍までを数える。
var _rest_left: float = 0.0
## いまの1周を、止まって撃っているか（1周を始めるときのくじで決まり、撃ち切ると false に戻る）。
var _is_standing: bool = false
## いま、予測した場所を狙っているか（まっすぐ撃てるときだけ）。false なら、Enemy と同じ狙い方。
var _is_leading: bool = false
## いまの1周で、跳ね返る線を先に選ぶか（「強化あり」の赤だけ。1周を始めるときのくじで決まる）。
var _prefers_bounce: bool = false
## いま、まっすぐの線を「当たらない」ことにしているか。跳ね返る線がなければ false にして、まっすぐ撃つ。
var _only_bounce: bool = false


func _physics_process(delta: float) -> void:
	_update_rhythm(delta)
	super(delta)


## いまの1周で、まだ撃っていない弾の数（確認用の表示に使う）。
func get_shots_left() -> int:
	return _shots_left


## いまの1周を、止まって撃っているか（確認用の表示に使う）。
func is_standing() -> bool:
	return _is_standing


## いま、予測した場所を狙っているか（確認用の表示に使う）。
func is_leading() -> bool:
	return _is_leading and _has_direct_aim


## 自機が動く先の、予測した場所（LeadAim）。
func get_lead_point() -> Vector2:
	return LeadAim.get_lead_point(self, target)


## いまの1周で、跳ね返る線を先に選んでいるか（確認用の表示に使う）。
func prefers_bounce() -> bool:
	return _prefers_bounce


## 跳ね返る線を先に選ぶ1周では、まず跳ね返る線だけを探し、なければ、いつもどおりに探す。
func _recalculate_ricochet_aim() -> void:
	_only_bounce = _prefers_bounce
	super()
	if _only_bounce and not _has_ricochet_aim:
		_only_bounce = false
		super()


## 跳ね返る線だけを使うときは、跳ね返らずに当たる線を「当たらない」ことにする（金の EnemyTrickster と同じ作り）。
## 当たる線さがし・まっすぐ撃てるかの調べ・撃つ直前の確かめが、みなここを通る。
func _trace_ricochet_path(
		space: PhysicsDirectSpaceState2D,
		angle_rad: float,
		muzzle_distance: float,
		max_bounces: int,
		use_bullet_size: bool) -> float:
	var distance: float = super(space, angle_rad, muzzle_distance, max_bounces, use_bullet_size)
	if _only_bounce and distance >= 0.0 and _tracer.last_bounces == 0:
		return -1.0
	return distance


## まっすぐ撃てるときは、予測した場所まで弾が届けば、そこを狙う。
func _recalculate_direct_aim() -> void:
	super()
	_is_leading = (_has_direct_aim and stats.aim_lead_ratio > 0.0
			and not target.velocity.is_zero_approx()
			and _is_lead_line_clear((get_lead_point() - global_position).angle()))


func _get_desired_aim_angle() -> float:
	if is_leading():
		return (get_lead_point() - global_position).angle()
	return super()


## 予測で狙っているときは、自機のいない所を狙っているので、予測した場所まで弾が届くかを確かめる。
func _confirm_shot() -> bool:
	if is_leading():
		return _is_lead_line_clear(_turret.global_rotation - _aim_error_rad)
	return super()


func _is_lead_line_clear(angle_rad: float) -> bool:
	return LeadAim.is_line_clear(self, target, _tracer,
			global_position.distance_to(_muzzle.global_position), get_lead_point(), angle_rad)


## リズムの1フレームぶん。撃っている途中でなければ、1周を始めるかのくじを引く。
## 撃っている途中で当たる線がなくなったら、その拍は撃たずに飛ばす（動きながら撃つので、
## 狙いのないまま撃つと、近くの壁で跳ね返った弾に自分で当たってしまうため）。
func _update_rhythm(delta: float) -> void:
	_rest_left = maxf(_rest_left - delta, 0.0)
	if _is_destroyed or not is_instance_valid(target) or target.is_queued_for_deletion():
		_shots_left = 0
		_is_standing = false
		_prefers_bounce = false
		_only_bounce = false
		return
	if _shots_left > 0:
		if not (_has_ricochet_aim or _has_direct_aim) and can_fire():
			_skip_rhythm_beat()
		return
	if not (_has_ricochet_aim or _has_direct_aim):
		_aim_approved = false
		return
	# 1周ぶんの弾を全部出せるときだけ始める（途中で同時弾数がいっぱいになると、リズムがくずれるため）。
	if _rest_left > 0.0 or _hold_fire_left > 0.0 \
			or _live_bullets + stats.rhythm_shots > stats.max_bullets:
		return
	if randf() < get_aim_fire_rate():
		_shots_left = stats.rhythm_shots
		_aim_approved = true
		# ふだんは動きながら撃つ。ときどき、この1周だけ止まって撃つ。
		_is_standing = randf() < stats.rhythm_stop_chance
		# ふだんの赤（確率 0）では、くじも線の探し直しもしない（本編の赤の動きを変えないため）。
		if stats.rhythm_bounce_chance > 0.0 and randf() < stats.rhythm_bounce_chance:
			_prefers_bounce = true
			_recalculate_ricochet_aim()
			_recalculate_direct_aim()
	else:
		# 外れたら、次の拍でまた引く。
		_rest_left = stats.fire_interval


## くじは _update_rhythm が拍に合わせて引くので、Enemy の 0.25 秒ごとのくじは引かない。
func _roll_aim_fire() -> void:
	pass


## 狙いがついたら、同じフレームのうちに撃つ（Enemy は次のフレームで撃つので、そのままだと
## 1拍が1フレームぶん長くなり、リズムが少しずつ遅れるため）。
func _process_aim(delta: float) -> void:
	super(delta)
	if _state == State.FIRE and not _is_destroyed:
		_process_fire()


## 狙いがついたときの1発。Enemy と同じく撃ち、1周の残りを数える。
func _process_fire() -> void:
	_fire_rhythm_shot()
	_roll_aim_error()
	_state = State.AIM


## 1発撃って、1周の残りを数える。砲身の先が壁か味方にかかっていて撃てない拍は、撃たずに飛ばす。
func _fire_rhythm_shot() -> void:
	# 砲身の先に味方が入ってきたときは撃たない（砲身が重なると、その場で命中させてしまうため）。
	var obstacle: Object = _find_muzzle_obstacle()
	if not (obstacle is Tank and obstacle != target) and try_fire():
		_count_rhythm_shot()
	elif can_fire():
		# 撃てるまで待つと、止まって撃つ1周では動かないので、砲身の先がふさがれたまま1周が終わらず、
		# その場で固まってしまう。当たる線さがし（cast_motion）は、砲身の先の円がはじめから重なって
		# いる壁を無視するので、砲身の先が壁に少しめりこんでいても「当たる線あり」と読むことがある。
		_skip_rhythm_beat()


## いまの拍を、撃たずに飛ばす。次の拍まで待たせるために、撃ったときと同じだけ間隔をあける。
func _skip_rhythm_beat() -> void:
	_fire_cooldown = stats.fire_interval
	_count_rhythm_shot()


## 1周の残りを1つ減らす（撃った拍と、飛ばした拍の両方で呼ぶ）。最後の拍が終わったら休みに入る。
func _count_rhythm_shot() -> void:
	_shots_left = maxi(_shots_left - 1, 0)
	# 撃っている途中は、くじを引き直さずに次の弾も狙う。
	_aim_approved = _shots_left > 0
	if _shots_left == 0:
		# 最後の弾の1拍に、休みの拍を足す。
		_rest_left = stats.fire_interval * float(1 + stats.rhythm_rest_beats)
		_is_standing = false
		_prefers_bounce = false
		_only_bounce = false


## 止まって撃つ1周の間は、その場から動かない。それ以外は Enemy と同じ（遠ければ近づき、
## 保つ距離まで来たら、そのまわりを巡回する）。
func _patrol_step(delta: float) -> void:
	if _is_standing:
		move_tank(Vector2.ZERO, delta)
		return
	super(delta)


## 保つ距離まで来ている間の巡回。上下左右にでたらめに動くが、進む向きは、保つ距離の幅の中に
## とどまる向きだけにする（_is_allowed）。向きを変えるのはマスの中心でだけ（マスの中心を結ぶ線の
## 上を進むので、通路からはみ出さない）。線から横に外れていたら、まずマスの中心へ戻る。
func _hold_distance_step(delta: float) -> bool:
	if _off_grid:
		# よけた後などで、マスの中心から外れている。まず Enemy が中心へ戻す。
		return false
	var toward: Vector2 = (target.global_position - global_position).normalized()
	var tiles: float = global_position.distance_to(target.global_position) / float(Constants.TILE_SIZE)
	# 道をたどっていたときの斜めの向きが残っていることがある。巡回は上下左右だけで動く。
	_patrol_direction = _axis_direction(_patrol_direction if not _patrol_direction.is_zero_approx()
			else -toward)
	var cell_center: Vector2 = StageData.cell_to_position(NavGrid.position_to_cell(global_position))
	if absf((global_position - cell_center).dot(_patrol_direction.orthogonal())) > CELL_SNAP_LIMIT:
		# ほかの戦車とぶつかったときの横すべり（move_and_slide）で、進む線から横に外れた。外れたまま
		# 進むと、どのマスの中心からも CELL_SNAP_LIMIT より離れたままなので向きを選び直せず
		# （_try_pick_direction）、自機のほうへ進み続けてしまう。_off_grid を true にして、
		# EnemyPatrol の _recenter_step にマスの中心へ戻させる（戻ったら、中心で向きを選び直せる）。
		_off_grid = true
		return false
	_turn_timer -= delta
	if _turn_timer <= 0.0 or not _is_allowed(_patrol_direction, toward, tiles):
		_try_pick_direction(toward, tiles)
	move_tank(_patrol_direction, delta)
	if not _is_destroyed and get_slide_collision_count() > 0:
		# 壁かほかの戦車に当たった。別の向きを選ぶ。選べなければ引き返す。
		if not _try_pick_direction(toward, tiles):
			_patrol_direction = -_patrol_direction
	return true


## direction へ進んでよいか。遠すぎるときは離れる向きが、近いときは自機へ向かう向きがだめ。
## 自機がすぐそばまで寄ってきたときは、離れる向きだけがよい。
func _is_allowed(direction: Vector2, toward: Vector2, tiles: float) -> bool:
	var heading: float = direction.dot(toward)
	if tiles > stats.approach_distance_tiles + KEEP_BAND_TILES:
		return heading > -NEAR_TOWARD_DOT
	if tiles < stats.approach_distance_tiles - KEEP_RETREAT_TILES:
		return heading < -NEAR_TOWARD_DOT
	if tiles < stats.approach_distance_tiles - KEEP_BAND_TILES:
		return heading < NEAR_TOWARD_DOT
	return true


## いまと違う向きを、でたらめに選ぶ。進んでよい向き（_is_allowed）で、1マス先まで空いている向きが
## 先。無ければ、空いている向きならどれでもよい。マスの中心の近くにいるときだけ選べる。選べたら true。
func _try_pick_direction(toward: Vector2, tiles: float) -> bool:
	var tile: float = float(Constants.TILE_SIZE)
	var cell_center: Vector2 = StageData.cell_to_position(NavGrid.position_to_cell(global_position))
	if global_position.distance_to(cell_center) > CELL_SNAP_LIMIT:
		return false
	var options: Array[Vector2] = []
	for direction: Vector2 in PROBE_DIRECTIONS:
		if not direction.is_equal_approx(_patrol_direction) 				and not test_move(Transform2D(0.0, cell_center), direction * tile):
			options.append(direction)
	options.shuffle()
	var chosen: Vector2 = Vector2.ZERO
	for option: Vector2 in options:
		if _is_allowed(option, toward, tiles):
			chosen = option
			break
	if chosen.is_zero_approx():
		if options.is_empty() or _is_allowed(_patrol_direction, toward, tiles):
			# ほかに良い向きが無い。いまの向きのまま進む（次に選ぶのは、次のマスの中心で）。
			_reset_turn_timer()
			return false
		chosen = options[0]
	global_position = cell_center
	_patrol_direction = chosen
	_reset_turn_timer()
	return true
