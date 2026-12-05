class_name Enemy
extends Tank
## 敵の戦車。状態遷移で動く: 巡回・待機 → 照準 → 射撃。自機を見失うと巡回・待機に戻る。
## 飛んでくる弾が当たりそうなとき、回避率（stats.dodge_rate）のくじに当たると「回避」に移ってよける。
## 灰・茶・黄緑・水色などの違いは、stats（data/ の .tres）の数値だけで決まる。
## stats.use_ricochet_aim が true の敵は、壁での反射を計算して、壁の向こうの自機も狙う。
## stats.patrol_while_ricochet_aim も true の敵（茶・青・黄）は、狙っている間も止まらずに動き続け、
## 砲台だけを相手へ向けて、動きながら撃つ。
## stats.track_target_while_patrol が true の敵（青）は、当たる線がない間も砲台を自機へ向け続ける。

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
## 反射計算で飛ばすレイの角度刻み（度）と本数（360度 ÷ 2度 = 180本）。
const RICOCHET_ANGLE_STEP_DEG: float = 2.0
const RICOCHET_RAY_COUNT: int = 180
## 反射の道のりをなぞるとき、1区間ぶんに飛ばす長さ（ステージの対角線より長くする）。
const RICOCHET_CAST_LENGTH: float = 1000.0
## 1区間を何回に分けて調べるか（2回で、およそ 0.02 ピクセルの精度になる）。
const RICOCHET_CAST_STEPS: int = 2
## レイキャストで見つけた角度のうち、弾の太さで確かめ直す数の上限（道のりが短い順）。
const RICOCHET_MAX_VERIFY: int = 24
## 弾の太さで確かめ直すときに試す、角度のずらし方（度）。細い線で当たる角度と、太さのある弾で
## 当たる角度は少しずれる。2回跳ね返る線は幅がせまく、2度きざみの線では通りすぎてしまうことが
## あるので、だめなら近くの角度も試す。
const RICOCHET_VERIFY_OFFSETS_DEG: Array[float] = [0.0, 0.5, -0.5, 1.0, -1.0]
## 当たった相手を調べるときに、食い込ませる深さ。
const RICOCHET_CAST_MARGIN: float = 0.5
## 反射計算を行う間隔（秒）。
const RICOCHET_UPDATE_INTERVAL: float = 0.25
## 撃つ直前に当たらなかったとき、砲台の向きのまわりを調べ直す範囲（度）と刻み（度）。
## 動きながら狙うと 0.25 秒の間に数ピクセルずれるので、そのずれを直せるくらいの範囲にする。
const RICOCHET_REFINE_RANGE_DEG: float = 3.0
const RICOCHET_REFINE_STEP_DEG: float = 0.25
## 跳ね返った自分の弾との余裕。戦車の半径と弾の半径に足す距離（px）と、
## 向きを変えてずれる分の見込み（秒。この時間に動ける距離を足す）。
const SELF_MARGIN: float = 6.0
const SELF_CLEARANCE_SECONDS: float = 0.4
## 弾が戻るまでに曲がって動いてしまう分の見込み（動ける距離に掛ける倍率）。
const SELF_TURN_RATIO: float = 0.5
## 反射点から壁の法線方向へ少し離す距離（同じ壁に再ヒットしないため）。
const RICOCHET_BOUNCE_OFFSET: float = 0.5
## 巡回の向きを決めるときに、壁までの距離を調べる長さ。
const PATROL_PROBE_LENGTH: float = 2000.0
const PROBE_DIRECTIONS: Array[Vector2] = [
	Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP,
]
## 向きを変えるのは、マスの中心からこの距離以内にいるときだけ（通路からはみ出さないため）。
const CELL_SNAP_LIMIT: float = 2.0
## 気まぐれに向きを変える間隔は、stats.patrol_turn_interval のこの倍率の範囲でばらつかせる。
const TURN_INTERVAL_MIN_RATIO: float = 0.5
const TURN_INTERVAL_MAX_RATIO: float = 1.5

## 道を探し直す間隔（秒）。マスを1つ進むたびにも探し直す。
const PATH_UPDATE_INTERVAL: float = 0.5
## 次のマスの中心に、この距離（px）まで来たら「着いた」とみなす（1フレームに進む距離より大きくする）。
const PATH_ARRIVE_DISTANCE: float = 2.0
## 十分近いとき、進む向きと自機の方向の内積（cos）がこれより大きければ「自機へ向かっている」とみなす。
const NEAR_TOWARD_DOT: float = 0.3
## 近づくのをやめたあと、approach_distance_tiles よりこのマス数だけ離れたら、また近づき始める。
const APPROACH_RESUME_TILES: float = 2.0
## 味方のところへ下がるとき、味方までこのマス数まで近づいたら「着いた」とみなす（味方に体当たりしない）。
const RETREAT_ALLY_TILES: float = 2.0
## 下がる先にする味方は、自機から見て、自分よりこのマス数以上遠くにいる味方だけにする
## （RETREAT_ALLY_TILES 手前で止まっても、自機から 2 マスは離れられるように）。
const RETREAT_ALLY_MIN_GAIN_TILES: float = 4.0
## 斜めに進むとき、道の何マス先までを「まっすぐ行けるか」調べるか。
const DIAGONAL_LOOKAHEAD_CELLS: int = 12
## まっすぐ行けるかを調べるときの、戦車の大きさ（中心から上下左右の長さ。px）。
## マスの半分より少しだけ小さくして、マスの中心にいるときに、となりのマスにはみ出さないようにする。
const WALK_HALF_SIZE: float = Constants.TILE_SIZE * 0.5 - 0.5
## 地雷のまわりで通らないことにする距離（px）。爆風の半径に、マスの半分を足す。
const MINE_DANGER_DISTANCE: float = Mine.BLAST_RADIUS + Constants.TILE_SIZE * 0.5

## ねらう相手（自機）。いなくなったら巡回・待機に戻る。
var target: Tank = null
## 道探し（World が渡す）。無ければ自機へは近づかず、その場のまわりを巡回するだけ。
var nav: NavGrid = null

var _state: State = State.PATROL
var _patrol_direction: Vector2 = Vector2.ZERO
var _ricochet_timer: float = 0.0
var _has_ricochet_aim: bool = false
var _ricochet_aim_angle: float = 0.0
## 自機へまっすぐ撃てる（弾の太さでも当たる）か。true の間は、反射の角度ではなく、
## いまの自機の位置から毎フレーム計算した角度で狙う（動きながらでも狙いが古くならない）。
var _has_direct_aim: bool = false
## ねらい撃ち率のくじに当たっていて、いま狙って撃ってよいか（stats.aim_fire_rate を見る）。
## 1発撃つか、当たる線がなくなると false に戻り、次はまたくじを引く。
var _aim_approved: bool = false
var _aim_error_rad: float = 0.0
var _turn_timer: float = 0.0
var _cast_query: PhysicsShapeQueryParameters2D = null
var _watch: TurretWatch = TurretWatch.new()
var _dodge: BulletDodge = BulletDodge.new()
var _dodge_direction: Vector2 = Vector2.ZERO
## マスの中心を結ぶ線から外れているか（よけた後など）。巡回に戻る前に、いまのマスの中心へ戻る。
var _off_grid: bool = false
## じゅんびタイムの残り（秒）。この間は動いたり狙ったりはするが、弾は撃たない（hold_fire で入れる）。
var _hold_fire_left: float = 0.0
## 自機へ近づく道（マスの列。先頭はいま自分がいるマス）。空なら道をたどっていない。
var _path: Array[Vector2i] = []
## _path のうち、いま中心へ向かっているマスの番号。
var _path_index: int = 0
## 自機の近くまで来て、近づくのをやめているところか（_is_near_enough を見る）。
var _holding_distance: bool = false
var _path_timer: float = 0.0
## 最後に道を探したときの「通らないマス」（斜めに進めるかを調べるときにも使う）。
var _blocked_cells: Array[Vector2i] = []
## 次の動きを決めるくじ（前進か後退か）を引くまでの残り時間（秒）。
var _decision_timer: float = 0.0
## いま「後退」の動きをしているか（stats.retreat_chance のくじで決まる）。false なら前進（自機へ近づく）。
var _is_retreating: bool = false
## 下がる先。味方がいれば、その味方（_retreat_ally）のところ。いなければ、自機から離れるマス。
var _retreat_ally: Tank = null
var _retreat_cell: Vector2i = Vector2i.ZERO
## 下がる先に着いたか。着いたら、次のくじまで、その場のまわりを巡回する。
var _has_retreated: bool = false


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


## Tank の move_tank に、「よけ終わった弾が通り過ぎるまでは、その弾の通り道へ入らない」を足す。
func move_tank(direction: Vector2, delta: float) -> void:
	super(_dodge.limit_move(self, direction), delta)


## 回避率のくじ（BulletDodge）を見て、よけ始める・よけ終わる。動かない敵と、回避率 0 の敵はよけない。
func _update_dodge() -> void:
	if stats.dodge_rate <= 0.0 or stats.move_speed <= 0.0:
		return
	_dodge_direction = _dodge.update(self, stats.dodge_rate)
	if not _dodge_direction.is_zero_approx():
		_state = State.EVADE
	elif _state == State.EVADE:
		# 当たらない所までよけた。止まって待たずに巡回へ戻る（弾が通り過ぎるまでは、move_tank が
		# 弾の通り道へ入る動きだけを止める）。マスの中心から外れているので、まず中心へ戻る。
		_state = State.PATROL
		_off_grid = true
		_invalidate_path()


## 回避の1フレームぶん。弾の進む向きと直角の方向へ動く。
## 壁などにぶつかったら、それ以上はよけられないので、よけるのをやめる。
func _process_evade(delta: float) -> void:
	move_tank(_dodge_direction, delta)
	if not _is_destroyed and get_slide_collision_count() > 0:
		_dodge.give_up()


## seconds 秒のあいだ弾を撃たない（ステージ開始直後のじゅんびタイム）。
func hold_fire(seconds: float) -> void:
	_hold_fire_left = maxf(_hold_fire_left, seconds)


## じゅんびタイムの間は撃てない。それ以外は Tank と同じ（間隔・同時弾数）。
func can_fire() -> bool:
	return _hold_fire_left <= 0.0 and super()


## いま「後退」の動きをしているか（確認用の表示に使う）。
func is_retreating() -> bool:
	return _is_retreating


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


## 巡回の1フレームぶん。move_speed が 0 の敵は動かない。
## 自機へ近づく敵（stats.approach_distance_tiles > 0）は、まず道探しの道をたどる。
## 道が無いか、もう十分近いときは、その場のまわりを巡回する:
## stats.patrol_turn_interval が 0 なら、まっすぐ進み、壁（またはほかの戦車）に当たったら
## 向きを反対にして往復する。0 より大きければ、ときどき横へ曲がり、壁に当たったときも
## 空いている横の向きへ曲がる（どちらもふさがっていれば引き返す）。
func _patrol_step(delta: float) -> void:
	if stats.move_speed <= 0.0:
		return
	_update_move_decision(delta)
	var path_direction: Vector2 = _follow_path(delta)
	if not path_direction.is_zero_approx():
		# 上下左右に進む敵は、まずいまのマスの中心へ戻ってから道をたどるので、もう外れていない。
		# 斜めに進む敵は、マスの中心を結ぶ線から外れて進む。
		_off_grid = stats.move_diagonally
		_patrol_direction = path_direction
		move_tank(path_direction, delta)
		return
	if _is_near_enough() and _hold_distance_step(delta):
		return
	if _off_grid and _recenter_step(delta):
		return
	if _patrol_direction.is_zero_approx():
		_patrol_direction = _choose_patrol_direction()
	else:
		# 道をたどっていたときの斜めの向きが残っていることがある。その場の巡回は上下左右だけで動く
		# （斜めのままだと、横へ曲がれずに壁ぎわで向きを反対にし続けて、動けなくなるため）。
		_patrol_direction = _axis_direction(_patrol_direction)
	var wanders: bool = stats.patrol_turn_interval > 0.0
	if wanders:
		_turn_timer -= delta
		if _turn_timer <= 0.0 and _try_turn_sideways():
			_reset_turn_timer()
	# もう十分近いときは、自機のほうへは進まない（体当たりはしない）。横か後ろへ向きを変える。
	if _is_near_enough() and _patrol_direction.dot(
			(target.global_position - global_position).normalized()) > NEAR_TOWARD_DOT:
		if not _try_turn_sideways():
			_patrol_direction = -_patrol_direction
	move_tank(_patrol_direction, delta)
	if _is_destroyed or get_slide_collision_count() == 0:
		return
	if wanders and _try_turn_sideways():
		_reset_turn_timer()
	else:
		_patrol_direction = -_patrol_direction


## 自機の近くまで来て、近づくのをやめている間の1フレームぶん。ここで動かしたら true を返す。
## ふつうの敵は何もせず（false）、その場のまわりを巡回する。紫が上書きして、自機のまわりを回る。
func _hold_distance_step(_delta: float) -> bool:
	return false


## 次の動きを決めるくじ。stats.move_decision_min〜max 秒ごとに引き、stats.retreat_chance の確率で
## 「後退」、それ以外は「前進」にする（茶は 2〜4 秒ごとに 前進75%・後退25%）。
## 後退が出たら、下がる先（味方か、自機から離れるマス）をここで決める。
func _update_move_decision(delta: float) -> void:
	if stats.retreat_chance <= 0.0:
		return
	_decision_timer -= delta
	if _decision_timer > 0.0:
		return
	_decision_timer = randf_range(stats.move_decision_min, stats.move_decision_max)
	_is_retreating = (nav != null and is_instance_valid(target)
			and not target.is_queued_for_deletion() and randf() < stats.retreat_chance)
	_has_retreated = false
	_retreat_ally = null
	if _is_retreating:
		_retreat_ally = RetreatPlanner.find_ally(
				self, target, RETREAT_ALLY_MIN_GAIN_TILES * float(Constants.TILE_SIZE))
		if _retreat_ally == null:
			_retreat_cell = RetreatPlanner.find_away_cell(self, target, nav, _get_blocked_cells())
	_invalidate_path()


## 下がる先に着いたか。味方のところへ下がるときは、味方の近くまで来たら（または味方が
## いなくなったら）着いたことにする。いちど着いたら、次のくじまで「着いた」ままにする。
func _has_reached_retreat() -> bool:
	if _has_retreated:
		return true
	if _retreat_ally != null:
		_has_retreated = (not is_instance_valid(_retreat_ally) or _retreat_ally.is_queued_for_deletion()
				or global_position.distance_to(_retreat_ally.global_position)
				<= RETREAT_ALLY_TILES * float(Constants.TILE_SIZE))
	else:
		_has_retreated = NavGrid.position_to_cell(global_position) == _retreat_cell \
				and not _off_grid_from(_retreat_cell)
	return _has_retreated


## cell の中心から外れているか（着いたかどうかを、マスの中心で決めるため）。
func _off_grid_from(cell: Vector2i) -> bool:
	return global_position.distance_to(StageData.cell_to_position(cell)) > PATH_ARRIVE_DISTANCE


## マスの中心から外れているとき、いまのマスの中心へ戻る1フレームぶん。まだ戻る途中なら true。
## その場のまわりの巡回は、マスの中心を結ぶ線の上を進む作り（曲がるのは中心でだけ）なので、
## 外れたままだと曲がれなくなる。
func _recenter_step(delta: float) -> bool:
	var center: Vector2 = StageData.cell_to_position(NavGrid.position_to_cell(global_position))
	var to_center: Vector2 = center - global_position
	if to_center.length() <= PATH_ARRIVE_DISTANCE:
		global_position = center
		_off_grid = false
		return false
	move_tank(to_center.normalized(), delta)
	return true


## 自機へ近づく道（後退のときは、下がる先への道）をたどり、いま進むべき向き（上下左右のどれか）を返す。
## 道をたどらないとき（道探しが無い・十分近い・下がる先に着いた・道が無い・赤い壁の手前）は Vector2.ZERO。
func _follow_path(delta: float) -> Vector2:
	if nav == null or stats.approach_distance_tiles <= 0.0 \
			or not is_instance_valid(target) or target.is_queued_for_deletion():
		_path.clear()
		return Vector2.ZERO
	var destination: Vector2i = NavGrid.position_to_cell(target.global_position)
	if _is_retreating:
		if _has_reached_retreat():
			_path.clear()
			return Vector2.ZERO
		destination = _retreat_cell
		if _retreat_ally != null:
			destination = NavGrid.position_to_cell(_retreat_ally.global_position)
	elif _is_near_enough():
		_path.clear()
		return Vector2.ZERO
	var my_cell: Vector2i = NavGrid.position_to_cell(global_position)
	_path_timer -= delta
	if _path_timer <= 0.0 or _path.is_empty():
		_path_timer = PATH_UPDATE_INTERVAL
		_blocked_cells = _get_blocked_cells()
		_path = _find_path(my_cell, destination)
		_path_index = _skip_ahead(_first_path_index())
		if _is_retreating and _path.is_empty():
			# 下がる先への道がふさがった。あきらめて、次のくじまでその場のまわりを巡回する。
			_has_retreated = true
	if _path_index >= _path.size():
		_path.clear()
		return Vector2.ZERO
	var goal_cell: Vector2i = _path[_path_index]
	if nav.is_breakable(goal_cell):
		# 赤い壁の手前（いまのマスの中心にいる）。壊せる敵は、ここで地雷を置くなどする。進みはしない。
		_breach_wall_ahead(_axis_direction(StageData.cell_to_position(goal_cell) - global_position))
		return Vector2.ZERO
	var to_goal: Vector2 = StageData.cell_to_position(goal_cell) - global_position
	if to_goal.length() <= PATH_ARRIVE_DISTANCE:
		# マスの中心に着いた。ずれがたまらないように中心へそろえ、次のマスへ向く
		# （曲がるのはマスの中心でだけ。角で曲がると壁に引っかかるため）。
		global_position = StageData.cell_to_position(goal_cell)
		_path_index += 1
		if _path_index >= _path.size():
			_path.clear()
			return Vector2.ZERO
		_path_index = _skip_ahead(_path_index)
		goal_cell = _path[_path_index]
		if nav.is_breakable(goal_cell):
			_breach_wall_ahead(_axis_direction(StageData.cell_to_position(goal_cell) - global_position))
			return Vector2.ZERO
		to_goal = StageData.cell_to_position(goal_cell) - global_position
	if stats.move_diagonally:
		return to_goal.normalized()
	return _axis_direction(to_goal)


## 斜めにも進む敵（stats.move_diagonally）のために、道の先のマスのうち、いまの場所からまっすぐ
## 歩いて行けるいちばん遠いマスの番号を返す（そこへ斜めに向かう）。見つからなければ index のまま。
func _skip_ahead(index: int) -> int:
	if not stats.move_diagonally:
		return index
	var last: int = mini(_path.size() - 1, index + DIAGONAL_LOOKAHEAD_CELLS)
	for candidate: int in range(last, index, -1):
		if nav.can_walk_straight(global_position, StageData.cell_to_position(_path[candidate]),
				WALK_HALF_SIZE, _blocked_cells, float(Constants.TILE_SIZE)):
			return candidate
	return index


## my_cell から destination までの道を探す（通らないマスは _blocked_cells）。
## 紫（EnemyHunter）が上書きして、ほかの紫と別の道を選ぶ。
func _find_path(my_cell: Vector2i, destination: Vector2i) -> Array[Vector2i]:
	return nav.find_path(my_cell, destination, _blocked_cells, _can_breach_walls())


## これから通る道（マスの列。いま向かっているマスから先）。道をたどっていなければ空。
func get_route() -> Array[Vector2i]:
	return _path.slice(_path_index)


## 新しい道で、最初にどのマスの中心へ向かうか。いまのマスの中心と次のマスの中心の間に
## いれば次のマスへ（引き返さないため）、そうでなければ、まずいまのマスの中心へ向かう。
func _first_path_index() -> int:
	if _path.size() < 2:
		return 0
	var here: Vector2 = StageData.cell_to_position(_path[0])
	var next: Vector2 = StageData.cell_to_position(_path[1])
	var closest: Vector2 = Geometry2D.get_closest_point_to_segment(global_position, here, next)
	return 1 if closest.distance_to(global_position) <= PATH_ARRIVE_DISTANCE else 0


## 自機へ近づく敵が、もう十分近い（stats.approach_distance_tiles マス以内）か。
## いちど近づいたら、APPROACH_RESUME_TILES マスぶん離れるまでは「近い」ままにする
## （境目で「近づく・離れる」を毎フレームくり返して、その場で震えないようにするため）。
func _is_near_enough() -> bool:
	if stats.approach_distance_tiles <= 0.0 or not is_instance_valid(target) \
			or target.is_queued_for_deletion():
		_holding_distance = false
		return false
	var distance_tiles: float = global_position.distance_to(target.global_position) \
			/ float(Constants.TILE_SIZE)
	if distance_tiles <= stats.approach_distance_tiles:
		_holding_distance = true
	elif distance_tiles > stats.approach_distance_tiles + APPROACH_RESUME_TILES:
		_holding_distance = false
	return _holding_distance


## offset の大きいほうの軸に沿った、上下左右の向き（戦車はマスの中心どうしを結ぶ線の上を進む）。
func _axis_direction(offset: Vector2) -> Vector2:
	if absf(offset.x) >= absf(offset.y):
		return Vector2(signf(offset.x), 0.0)
	return Vector2(0.0, signf(offset.y))


## 道探しのときに通らないことにするマス: ほかの戦車（自機は除く）のマスと、地雷のまわり。
func _get_blocked_cells() -> Array[Vector2i]:
	var blocked: Array[Vector2i] = []
	for node: Node in get_tree().get_nodes_in_group(Tank.GROUP):
		var tank: Tank = node as Tank
		if tank == null or tank == self or tank == target or tank.is_queued_for_deletion():
			continue
		blocked.append(NavGrid.position_to_cell(tank.global_position))
	var tile: float = float(Constants.TILE_SIZE)
	var reach: int = ceili(MINE_DANGER_DISTANCE / tile)
	for node: Node in get_tree().get_nodes_in_group(Mine.GROUP):
		var mine: Mine = node as Mine
		if mine == null or mine.is_queued_for_deletion():
			continue
		var mine_cell: Vector2i = NavGrid.position_to_cell(mine.global_position)
		for dx: int in range(-reach, reach + 1):
			for dy: int in range(-reach, reach + 1):
				var cell: Vector2i = mine_cell + Vector2i(dx, dy)
				if StageData.cell_to_position(cell).distance_to(mine.global_position) <= MINE_DANGER_DISTANCE:
					blocked.append(cell)
	return blocked


## 赤い壁を地雷で壊して通る敵か（自分で地雷を置く敵だけ）。
func _can_breach_walls() -> bool:
	return stats.max_mines > 0 and stats.mine_interval > 0.0


## 道の次のマスが赤い壁だったときに呼ばれる。wall_direction は壁のある向き。
## 壊せる敵（黄）が上書きして、地雷を置くなどする。ふつうの敵は何もしない。
func _breach_wall_ahead(_wall_direction: Vector2) -> void:
	pass


## 巡回の間、砲台をほかの用事（黄が壁を壊す地雷を撃つなど）に使っているか。
## true の間は見張りで砲台を動かさない。ふつうの敵は使わない。
func _is_turret_busy() -> bool:
	return false


## 道を次のフレームで探し直させる（地雷を置いた直後など、通れるマスが変わったとき）。
func _invalidate_path() -> void:
	_path_timer = 0.0


## 左右どちらか、1マス先まで空いている向きへ曲がる。曲がれたら true。
## マスの中心の近くにいるときだけ曲がり、曲がるときに中心へそろえる。
func _try_turn_sideways() -> bool:
	var tile: float = float(Constants.TILE_SIZE)
	var cell_center: Vector2 = (global_position / tile).floor() * tile + Vector2(tile, tile) * 0.5
	if global_position.distance_to(cell_center) > CELL_SNAP_LIMIT:
		return false
	var options: Array[Vector2] = [_patrol_direction.orthogonal(), -_patrol_direction.orthogonal()]
	options.shuffle()
	for option: Vector2 in options:
		if not test_move(Transform2D(0.0, cell_center), option * tile):
			global_position = cell_center
			_patrol_direction = option
			return true
	return false


func _reset_turn_timer() -> void:
	_turn_timer = stats.patrol_turn_interval * randf_range(
			TURN_INTERVAL_MIN_RATIO, TURN_INTERVAL_MAX_RATIO)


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


## ねらい撃ち率のくじ（0.25 秒ごとの判定のたびに1回）。当たる線があって撃てる場面でだけ引き、
## 当たったら狙い始める。外れたら、次の判定まで狙わない（撃てる場面でも撃たないことがある）。
## 撃てない間（弾が残っている・間隔の途中・じゅんびタイム）は引かない。引いておくと、
## 撃てるようになった瞬間に必ず撃つことになり、率を下げても撃つ回数が変わらないため。
func _roll_aim_fire() -> void:
	if not (_has_ricochet_aim or _has_direct_aim):
		_aim_approved = false
	elif not _aim_approved and can_fire():
		_aim_approved = randf() < stats.aim_fire_rate


## 自機へまっすぐ撃てるか（弾の太さの円でなぞって、途中に壁や味方がないか）を調べ直す。
func _recalculate_direct_aim() -> void:
	var angle: float = (target.global_position - global_position).angle()
	var muzzle_distance: float = global_position.distance_to(_muzzle.global_position)
	_has_direct_aim = _trace_ricochet_path(
			get_world_2d().direct_space_state, angle, muzzle_distance, 0, true) >= 0.0


## 砲口から 360 度を 2 度刻み（180 本）でレイキャストを飛ばして壁での反射をなぞり、
## 自機に当たる角度のうち道のりが一番短いものを選ぶ。
## レイキャストは細い線なので、実際の弾（太さがある）が壁の角に引っかかる道のりも
## 「当たる」と読んでしまう。そこで、道のりが短い順に、弾と同じ太さの円でなぞり直して
## 確かめ、最初に合格した角度を使う（だめなら、その近くの角度も試す）。
func _recalculate_ricochet_aim() -> void:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var muzzle_distance: float = global_position.distance_to(_muzzle.global_position)

	# x に道のりの長さ、y に角度を入れる（sort() は x の小さい順に並べる）。
	var candidates: Array[Vector2] = []
	for i: int in RICOCHET_RAY_COUNT:
		var angle_rad: float = deg_to_rad(float(i) * RICOCHET_ANGLE_STEP_DEG)
		var distance: float = _trace_ricochet_path(
				space, angle_rad, muzzle_distance, stats.max_bounces, false)
		if distance >= 0.0:
			candidates.append(Vector2(distance, angle_rad))
	candidates.sort()

	_has_ricochet_aim = false
	for index: int in mini(candidates.size(), RICOCHET_MAX_VERIFY):
		for offset_deg: float in RICOCHET_VERIFY_OFFSETS_DEG:
			var angle_rad: float = candidates[index].y + deg_to_rad(offset_deg)
			if _trace_ricochet_path(
					space, angle_rad, muzzle_distance, stats.max_bounces, true) >= 0.0:
				_has_ricochet_aim = true
				_ricochet_aim_angle = angle_rad
				return


## 1 本の角度について最大 max_bounces 回まで壁反射をたどり、自機に当たれば総距離を返す。
## 途中でほかの敵や自分自身に当たる場合、または自機に届かない場合は -1.0 を返す。
## use_bullet_size が false なら細い線（レイキャスト）で、true なら弾と同じ太さの円でなぞる。
func _trace_ricochet_path(
		space: PhysicsDirectSpaceState2D,
		angle_rad: float,
		muzzle_distance: float,
		max_bounces: int,
		use_bullet_size: bool) -> float:
	var dir: Vector2 = Vector2.from_angle(angle_rad)
	var mask: int = Constants.LAYER_WALL | Constants.LAYER_PLAYER | Constants.LAYER_ENEMY
	var muzzle_pos: Vector2 = global_position + dir * muzzle_distance

	# 戦車の中心から砲口までに障害物がある向きは撃てないので除外する。
	var muzzle_query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			global_position, muzzle_pos, mask, [get_rid()])
	var muzzle_hit: Dictionary = space.intersect_ray(muzzle_query)
	if not muzzle_hit.is_empty():
		if (muzzle_hit["collider"] as Object) == target:
			return global_position.distance_to(muzzle_hit["position"] as Vector2)
		return -1.0

	var origin: Vector2 = muzzle_pos
	var total_distance: float = muzzle_distance
	for bounce: int in max_bounces + 1:
		var exclude: Array[RID] = []
		if bounce == 0:
			exclude.append(get_rid())
		var hit: Dictionary
		if use_bullet_size:
			hit = _cast_bullet(space, origin, dir, mask, exclude)
		else:
			hit = _cast_ray(space, origin, dir, mask, exclude)
		if hit.is_empty():
			return -1.0
		var center: Vector2 = hit["center"] as Vector2
		total_distance += origin.distance_to(center)
		# 反射したあとの道のりが自分のそばを通る角度は使わない。動きながら撃つと、撃った後に
		# 自分が動いて、跳ね返ってきた自分の弾に当たることがあるため。
		if bounce > 0 and _passes_near_self(origin, center, total_distance):
			return -1.0
		var collider: Object = hit["collider"] as Object
		if collider == target:
			return total_distance
		# 途中で自分自身やほかの敵に当たる角度は使わない。
		if collider is Tank:
			return -1.0
		if bounce >= max_bounces:
			return -1.0
		var normal: Vector2 = _snap_normal_to_axis(hit["normal"] as Vector2)
		if normal.is_zero_approx():
			return -1.0
		dir = dir.bounce(normal).normalized()
		origin = center + normal * RICOCHET_BOUNCE_OFFSET
	return -1.0


## 弾の道のり a→b（b に着くまでの道のりの長さが arrive_distance）が、自分のそばを通るか。
## 2つの見込みのどちらかで近ければ「通る」とする:
## ・今の速さのまま進んだとき、弾が b に着くまでに自分が通る線（余裕は SELF_CLEARANCE_SECONDS ぶん）
## ・どの向きへ曲がってもよいとして、弾が b に着くまでに動ける距離の SELF_TURN_RATIO 倍の円
func _passes_near_self(a: Vector2, b: Vector2, arrive_distance: float) -> bool:
	var travel_time: float = arrive_distance / maxf(stats.bullet_speed, 1.0)
	var base: float = float(Constants.TILE_SIZE) * 0.5 + Bullet.RADIUS + SELF_MARGIN
	var future: Vector2 = global_position + velocity * travel_time
	var points: PackedVector2Array = Geometry2D.get_closest_points_between_segments(
			a, b, global_position, future)
	if points[0].distance_to(points[1]) < base + stats.move_speed * SELF_CLEARANCE_SECONDS:
		return true
	var closest: Vector2 = Geometry2D.get_closest_point_to_segment(global_position, a, b)
	return closest.distance_to(global_position) < base + stats.move_speed * travel_time * SELF_TURN_RATIO


## 細い線（レイキャスト）を origin から dir の向きへ飛ばす。戻り値の形は _cast_bullet と同じ。
func _cast_ray(
		space: PhysicsDirectSpaceState2D,
		origin: Vector2,
		dir: Vector2,
		mask: int,
		exclude: Array[RID]) -> Dictionary:
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			origin, origin + dir * RICOCHET_CAST_LENGTH, mask, exclude)
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return {}
	return {
		"center": hit["position"] as Vector2,
		"normal": hit["normal"] as Vector2,
		"collider": hit["collider"] as Object,
	}


## 弾と同じ大きさの円を origin から dir の向きへ飛ばし、最初に何かに当たるところを調べる。
## 当たれば { "center": 当たる直前の円の中心, "normal": 当たった面の法線,
## "collider": 当たった相手 } を返す。何にも当たらなければ空の Dictionary を返す。
func _cast_bullet(
		space: PhysicsDirectSpaceState2D,
		origin: Vector2,
		dir: Vector2,
		mask: int,
		exclude: Array[RID]) -> Dictionary:
	if _cast_query == null:
		var circle: CircleShape2D = CircleShape2D.new()
		circle.radius = Bullet.RADIUS
		_cast_query = PhysicsShapeQueryParameters2D.new()
		_cast_query.shape = circle
	_cast_query.collision_mask = mask
	_cast_query.exclude = exclude

	# cast_motion の細かさは「飛ばす長さの 1/256」ほどなので、
	# 1回目で大まかな場所を見つけ、その区間だけをもう一度調べて精度を上げる。
	var start: Vector2 = origin
	var length: float = RICOCHET_CAST_LENGTH
	var safe_center: Vector2 = origin
	var unsafe_center: Vector2 = origin
	for step: int in RICOCHET_CAST_STEPS:
		_cast_query.transform = Transform2D(0.0, start)
		_cast_query.motion = dir * length
		var fractions: PackedFloat32Array = space.cast_motion(_cast_query)
		if fractions.size() < 2 or fractions[1] >= 1.0:
			if step == 0:
				return {}
			break
		safe_center = start + dir * (length * fractions[0])
		unsafe_center = start + dir * (length * fractions[1])
		start = safe_center
		length = safe_center.distance_to(unsafe_center) + RICOCHET_CAST_MARGIN

	# 当たった相手と法線は、少しだけ食い込ませた位置で調べる。
	_cast_query.transform = Transform2D(0.0, unsafe_center + dir * RICOCHET_CAST_MARGIN)
	_cast_query.motion = Vector2.ZERO
	var rest: Dictionary = space.get_rest_info(_cast_query)
	if rest.is_empty():
		return {}
	return {
		"center": safe_center,
		"normal": rest["normal"] as Vector2,
		"collider": instance_from_id(rest["collider_id"] as int),
	}


func _snap_normal_to_axis(normal: Vector2) -> Vector2:
	if absf(normal.y) < Bullet.AXIS_SNAP_THRESHOLD:
		return Vector2(signf(normal.x), 0.0)
	if absf(normal.x) < Bullet.AXIS_SNAP_THRESHOLD:
		return Vector2(0.0, signf(normal.y))
	return normal


## 自分と相手の中心を結ぶ線の上に壁がなければ「見える」。
func _can_see_target() -> bool:
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		return false
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			global_position, target.global_position, Constants.LAYER_WALL)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## 上下左右のうち、壁か穴までいちばん遠い向きを巡回の最初の向きにする
## （穴も戦車は通れないので、進める長さを測るときは壁と同じに数える）。
func _choose_patrol_direction() -> Vector2:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var best_direction: Vector2 = PROBE_DIRECTIONS[0]
	var best_distance: float = -1.0
	for probe: Vector2 in PROBE_DIRECTIONS:
		var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
				global_position, global_position + probe * PATROL_PROBE_LENGTH,
				Constants.LAYER_WALL | Constants.LAYER_HOLE)
		var hit: Dictionary = space.intersect_ray(query)
		var distance: float = PATROL_PROBE_LENGTH
		if not hit.is_empty():
			distance = global_position.distance_to(hit["position"] as Vector2)
		if distance > best_distance:
			best_distance = distance
			best_direction = probe
	return best_direction
