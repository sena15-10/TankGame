class_name EnemyBerserkerMove
extends Enemy
## 赤の敵（バーサーカー）の動き方。これを継ぐ EnemyBerserker が、リズムで撃つほうを受け持つ
## （1つのスクリプトが 200 行の目安を超えたので、「動き方」と「撃ち方」の2つに分けた）。
## 自機には詰め寄らず、stats.approach_distance_tiles マスくらいの距離を保って、そのまわりを
## でたらめに巡回する。止まって撃つ1周の間（_is_standing が true の間）は、その場から動かず、
## 飛んでくる弾もよけない。いつ止まるかは、撃つほう（EnemyBerserker）が1周ごとのくじで決める。

## 保つ距離（stats.approach_distance_tiles）の前後このマス数の間は、どの向きへも進んでよい。
## それより遠くへ出たら、自機から離れる向きには進まない。それより近ければ、自機へ向かう向きには
## 進まない（でたらめに巡回するだけだと、速いのですぐ遠くへ出てしまい、追いかけ直して
## 行ったり来たりになるため、この幅の中にとどまるようにする）。
const KEEP_BAND_TILES: float = 1.0
## 保つ距離よりこのマス数より近くに自機がいたら（自機のほうから寄ってきたら）、離れる向きだけへ進む。
const KEEP_RETREAT_TILES: float = 2.0

## いまの1周を、止まって撃っているか。決めるのは撃つほう（EnemyBerserker）で、1周を始めるときの
## くじで決め、撃ち切ると false に戻す。見るのは動き方（巡回と回避）なので、こちらに置く
## （継いだ側に置くと、土台のこちらからは見えないため）。
var _is_standing: bool = false


## いまの1周を、止まって撃っているか（確認用の表示に使う）。
func is_standing() -> bool:
	return _is_standing


## 止まって撃つ1周の間は、回避のくじも引かず、よけない（止まったら撃ち切るまで動かないので、
## 止まって撃っている赤は狙い目になる）。それ以外は Enemy と同じ。
func _update_dodge() -> void:
	if _is_standing:
		return
	super()


## 止まって撃つ1周の間は、その場から動かない。それ以外は Enemy と同じ（遠ければ近づき、
## 保つ距離まで来たら、そのまわりを巡回する）。
func _patrol_step(delta: float) -> void:
	if _is_standing:
		move_tank(Vector2.ZERO, delta)
		return
	super(delta)


## 保つ距離まで来ている間の巡回。上下左右にでたらめに動くが、進む向きは、保つ距離の幅の中に
## とどまる向きだけにする（_is_allowed）。向きを変えるのはマスの中心でだけ（マスの中心を結ぶ線の
## 上を進むので、通路からはみ出さない）。
func _hold_distance_step(delta: float) -> bool:
	if _off_grid:
		# よけた後などで、マスの中心から外れている。まず Enemy が中心へ戻す。
		return false
	var toward: Vector2 = (target.global_position - global_position).normalized()
	var tiles: float = global_position.distance_to(target.global_position) / float(Constants.TILE_SIZE)
	# 道をたどっていたときの斜めの向きが残っていることがある。巡回は上下左右だけで動く。
	_patrol_direction = _axis_direction(_patrol_direction if not _patrol_direction.is_zero_approx()
			else -toward)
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
		if not direction.is_equal_approx(_patrol_direction) \
				and not test_move(Transform2D(0.0, cell_center), direction * tile):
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
