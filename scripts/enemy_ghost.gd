class_name EnemyGhost
extends EnemyMineLayer
## 白の敵（ゴースト）。プレイが始まって stats.ghost_hide_delay 秒たつと姿が消え、キャタピラの跡だけが
## 床に残る。同時に撃てる弾を撃ち切った1発（2発まで撃てるので、2発目）を撃った瞬間に姿が出て、
## stats.ghost_reveal_seconds 秒たつとまた消える。1発目を撃っただけでは姿は出ない。
## 姿が見えない間も当たり判定は残るので、弾も地雷の爆風も当たる。
## ・動き方は茶と同じ「前進・後退のくじ」（数値は data/enemy_white_stats.tres）
## ・地雷の使い方は黄の EnemyMineLayer と同じ
## ・前進している間（攻め）は高いエンジン音、後退している間（守り）は低いエンジン音を鳴らす
##   （見えなくても、いまの状態が音で分かるように）
## ・味方に当たりそうな線では撃たない。当たる線を探すときに、弾の通り道のそばに味方がいる線を
##   はじめから外し、ほかの線（壁で跳ね返す線など）を選ぶ（調べ方は FireLineGuard）
## ・敵の地雷（自分のも、ほかの敵のも）の爆風が届きそうな所には入らず、入っていたら先に離れる
##   （離れる向きの選び方は MineAvoid。黒と同じ）。その中では次の地雷を置かない。
##   撃つと自分か味方が爆発に巻きこまれる地雷が弾の通り道にある線も、選ばない

## 姿が消えるときに、この秒数をかけて薄くする（出るときは、撃ち切った瞬間にすぐ出る）。
const FADE_SECONDS: float = 0.3
## 道を探すとき、敵の地雷のまわりで通らないことにする距離（px）。爆風が届きそうな所
## （MINE_AVOID_DISTANCE）のすぐ外を道が通ると、斜めに進むときに中へ入ってしまい、「離れる」と
## 「道へ戻る」をくり返すので、マスの 3/4 ぶんの余裕を足す。
const MINE_PATH_DISTANCE: float = MINE_AVOID_DISTANCE + Constants.TILE_SIZE * 0.75

## 姿が見えている残りの秒数。0 になったら消え始める。
var _visible_left: float = 0.0
var _engine_high: AudioStreamPlayer = null
var _engine_low: AudioStreamPlayer = null
## 撃つ直前の確かめで、自機には当たるのに、味方がそばにいるために使えなかった線があったか。
var _guard_blocked: bool = false
## 地雷の爆風が届きそうな所から離れる向きを決める。
var _mine_avoid: MineAvoid = MineAvoid.new()


func _ready() -> void:
	super()
	if stats == null:
		return
	_visible_left = stats.ghost_hide_delay
	# ふつうの走行音のかわりに、高い・低いエンジン音を鳴らす（鳴らす・止めるは Tank の走行音と同じ）。
	if _move_sfx != null:
		_move_sfx.queue_free()
	_engine_high = Sfx.create_loop_player(self, Sfx.WHITE_ENGINE_HIGH, stats.move_sound_volume_db)
	_engine_low = Sfx.create_loop_player(self, Sfx.WHITE_ENGINE_LOW, stats.move_sound_volume_db)
	_move_sfx = _engine_high


func _physics_process(delta: float) -> void:
	_update_engine_sound()
	_update_visibility(delta)
	super(delta)


## 同時に撃てる弾を撃ち切った1発を撃った瞬間に、姿を出す（自機を撃つときも、地雷を撃つときも同じ）。
## まだ撃てる弾が残っている1発では出さない（続けて撃つ間は、最後の1発まで場所が分からないように）。
func try_fire() -> bool:
	var fired: bool = super()
	if fired and _live_bullets >= stats.max_bullets:
		_visible_left = maxf(_visible_left, stats.ghost_reveal_seconds)
		modulate.a = 1.0
	return fired


## 茶と同じくじに、1つだけ足す。「味方のところへ下がる」が出ても、その味方が自機のほうにいる間は、
## 自機から離れるマスへ下がる（味方へ向かう途中で、自機のすぐ横を通りぬけてしまうため。
## 後退は「守り」なので、自機から離れる動きだけにする）。
func _update_move_decision(delta: float) -> void:
	super(delta)
	if not _is_retreating or not is_instance_valid(_retreat_ally) or not is_instance_valid(target):
		return
	var to_ally: Vector2 = _retreat_ally.global_position - global_position
	if to_ally.dot(target.global_position - global_position) <= 0.0:
		return
	_retreat_ally = null
	_retreat_cell = RetreatPlanner.find_away_cell(self, target, nav, _get_blocked_cells())
	_invalidate_path()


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
	if (FireLineGuard.is_ally_near_path(self, target, path, stats.bullet_speed)
			or FireLineGuard.is_risky_mine_near_path(self, target, path, MINE_AVOID_DISTANCE)):
		_guard_blocked = true
		return -1.0
	return distance


## 敵の地雷の爆風が届きそうな所にいる間は、道をたどるのも巡回もやめて、先に地雷から離れる
## （地雷を置いた直後も、ここで爆風の外へ出る）。
func _patrol_step(delta: float) -> void:
	var mines: Array[Mine] = _get_avoid_mines()
	# 赤い壁を壊す地雷を置いたところは、黄と同じ動きで、爆風の外まで下がってから撃つ。
	if (stats.move_speed <= 0.0 or is_instance_valid(_breach_mine)
			or not MineAvoid.is_in_zone(mines, global_position)):
		_mine_avoid.stop()
		super(delta)
		return
	# 前進・後退のくじの時間は、離れている間も進める。
	_update_move_decision(delta)
	var target_position: Vector2 = global_position
	if is_instance_valid(target):
		target_position = target.global_position
	var direction: Vector2 = _mine_avoid.update(self, mines, _patrol_direction, target_position,
			stats.approach_distance_tiles * float(Constants.TILE_SIZE), delta)
	# マスの中心から外れて動くので、あとで巡回に戻るときは、まず中心へ戻らせる。
	_off_grid = true
	if not direction.is_zero_approx():
		_patrol_direction = direction
	# 逃げ場が無いとき（向きが ZERO）は、動くと地雷へ近づくだけなので、その場で待つ。
	move_tank(direction, delta)
	_invalidate_path()


## 地雷の爆風が届きそうな所では、次の地雷を置かない（地雷にはさまれて動けなくなるのを防ぐ）。
func _can_place_mine_here() -> bool:
	return super() and not MineAvoid.is_in_zone(_get_avoid_mines(), global_position)


## 道探しでは、敵の地雷のまわりを、ふつうより広く（MINE_PATH_DISTANCE）通らないことにする。
func _get_blocked_cells() -> Array[Vector2i]:
	var blocked: Array[Vector2i] = super()
	var reach: int = ceili(MINE_PATH_DISTANCE / float(Constants.TILE_SIZE))
	for mine: Mine in _get_avoid_mines():
		var mine_cell: Vector2i = NavGrid.position_to_cell(mine.global_position)
		for dx: int in range(-reach, reach + 1):
			for dy: int in range(-reach, reach + 1):
				var cell: Vector2i = mine_cell + Vector2i(dx, dy)
				var distance: float = StageData.cell_to_position(cell).distance_to(mine.global_position)
				if distance <= MINE_PATH_DISTANCE and not blocked.has(cell):
					blocked.append(cell)
	return blocked


## よける地雷（自機が置いたもの以外）。自機がもういないときは、すべての地雷をよける。
func _get_avoid_mines() -> Array[Mine]:
	var player_id: int = target.get_instance_id() if is_instance_valid(target) else 0
	return MineAvoid.get_mines(self, player_id)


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


## いま姿が完全に消えているか（確認用の表示に使う）。
func is_hidden() -> bool:
	return is_zero_approx(modulate.a)


## いま低いエンジン音（守り）のほうを使っているか（確認用の表示に使う）。
func is_engine_low() -> bool:
	return _move_sfx == _engine_low


## 見えている時間を数え、0 になったら FADE_SECONDS かけて消す。
func _update_visibility(delta: float) -> void:
	if stats.ghost_hide_delay <= 0.0:
		return
	_visible_left = maxf(_visible_left - delta, 0.0)
	if _visible_left > 0.0:
		modulate.a = 1.0
	else:
		modulate.a = move_toward(modulate.a, 0.0, delta / FADE_SECONDS)


## 前進（攻め）か後退（守り）かに合わせて、鳴らすエンジン音を切りかえる。
func _update_engine_sound() -> void:
	var wanted: AudioStreamPlayer = _engine_low if _is_retreating else _engine_high
	if wanted == _move_sfx:
		return
	var was_playing: bool = _move_sfx.playing
	_move_sfx.stop()
	_move_sfx = wanted
	if was_playing:
		_move_sfx.play()
