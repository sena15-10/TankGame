class_name EnemyTrickster
extends EnemyMineLayer
## 金の敵（トリックスター（仮））。必ず跳ね返りで撃つ引き撃ち（仕様書 6-2。数値は data/enemy_gold_stats.tres）。
## ・自機へ stats.approach_distance_tiles（6）マスまで近づく。2〜4 秒ごとのくじで、後退
##   （stats.retreat_chance）のときは味方のところへ下がる（茶と同じ。EnemyPath）
## ・自機のほうから stats.near_limit_tiles（4）マスより近くへ寄ってきたら、撃ちながら下がる（引き撃ち）。
##   下がる向きは、自機から離れる向き（斜めもふくむ）のうち、空いている向きからでたらめに選ぶ
## ・跳ね返る線だけで撃つ。まっすぐの線は、当たる線さがしでも、撃つ直前の確かめでも数えない
##   （金の正面に出ると撃たれにくい、という攻略のヒントのため）
## ・跳ね返った先で、自機が動いていく所を stats.aim_lead_ratio（2割）だけ予測して狙う（計算は LeadAim）
## ・砲台は、当たる線がない間も自機のほうへ向けておく（stats.track_target_while_patrol。青・黒と同じ）
## ・車体のまわりに黒いふちどりを描く（仕様書 6-3 の見分けの印。3P の金色の自機と見分けるため）
## ・地雷は stats.max_mines（1）個までで、歩きながらは置かない（stats.mine_interval が 0）。
##   黄（EnemyMineLayer）の使い方のうち、赤い壁を壊す（壁の手前で止まって置く）と、自機が爆風の届く所に
##   いる地雷を撃って爆発させる、の2つだけをする
## ・敵の地雷（自分のも、ほかの敵のも）の爆風が届きそうな所には入らず、入っていたら先に離れる
##   （離れる向きの選び方は MineAvoid。黒・白と同じ）。撃つと自分か味方が爆発に巻きこまれる地雷が
##   弾の通り道にある線も選ばない（白と同じ）
## 弱点は同士討ち（敵の弾をよける率 stats.enemy_bullet_dodge_rate が 90%）。

## 下がる向きの候補（上下左右と斜め）。
const BACK_DIRECTIONS: Array[Vector2] = [
	Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP,
	Vector2(1.0, 1.0) / sqrt(2.0), Vector2(1.0, -1.0) / sqrt(2.0),
	Vector2(-1.0, 1.0) / sqrt(2.0), Vector2(-1.0, -1.0) / sqrt(2.0),
]
## 下がる向きが空いているかを、このマス数ぶん先まで見る（戦車の半分くらい。せまい通路でも選べるように）。
const BACK_PROBE_TILES: float = 0.5
## near_limit_tiles より近くて下がり始めたら、そこからこのマス数ぶん離れるまで下がり続ける
## （境目で「下がる・止まる」を毎フレームくり返して、その場でふるえないようにするため）。
const BACK_RESUME_TILES: float = 0.5
## 車体の黒いふちどり。車体の画像を黒くぬった写しを、この倍率で車体の下に重ねる
## （明るい縁取り TankDecoration と同じ大きさにして、その上にかぶせる）。
const OUTLINE_NODE_NAME: String = "GoldOutline"
const OUTLINE_COLOR: Color = Color(0.0, 0.0, 0.0, 1.0)

## いま、自機に寄られて下がっているところか。
var _is_backing: bool = false
## 下がっている向き。まだ選んでいなければ ZERO。
var _back_direction: Vector2 = Vector2.ZERO
## 地雷の爆風が届きそうな所から離れる向きを決める。
var _mine_avoid: MineAvoid = MineAvoid.new()
## 跳ね返りで撃つときの、先読みした向き（ラジアン）。先読みしないときは NAN。
var _ricochet_lead_angle: float = NAN


func _ready() -> void:
	super()
	if stats == null:
		return
	_add_outline()
	# 光沢のある金色と光の筋（黄の敵と見分けやすく、最後の敵らしく見せるため）。
	GoldShine.apply(_body_sprite, _turret_sprite)


## いま、自機に寄られて下がっているところか（確認用の表示に使う）。
func is_backing() -> bool:
	return _is_backing


## まっすぐの線では撃たない（跳ね返る線だけを使う）。
func _recalculate_direct_aim() -> void:
	_has_direct_aim = false


func _recalculate_ricochet_aim() -> void:
	super()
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


## 跳ね返らずに当たる線（まっすぐの線）は「当たらない」ことにする。当たる線さがし・撃つ直前の確かめ・
## 狙いの細かい直し（EnemyAim）が、みなここを通るので、まっすぐの線で撃つことはない。
func _trace_ricochet_path(
		space: PhysicsDirectSpaceState2D,
		angle_rad: float,
		muzzle_distance: float,
		max_bounces: int,
		use_bullet_size: bool) -> float:
	var distance: float = super(space, angle_rad, muzzle_distance, max_bounces, use_bullet_size)
	if distance >= 0.0 and _tracer.last_bounces == 0:
		return -1.0
	if distance < 0.0 or not use_bullet_size:
		# 細い線で大まかに探す段階では、地雷は調べない（数が多いため。白と同じ）。
		return distance
	var path: PackedVector2Array = FireLineGuard.get_bullet_path(
			self, _tracer, space, angle_rad, muzzle_distance, stats.max_bounces)
	if FireLineGuard.is_risky_mine_near_path(self, target, path, MINE_AVOID_DISTANCE):
		return -1.0
	return distance


## 赤い壁を壊して通るのは、地雷が残っているときだけ。金は歩きながら置かない（mine_interval が 0）が、
## 壁を壊すときは壁の手前で止まって置くので、mine_interval は見ない（EnemyPath は mine_interval も見る）。
func _can_breach_walls() -> bool:
	return stats.max_mines > 0 and get_mines_available() > 0


## 壁を壊す地雷や、自機のそばの地雷を撃とうとしている間は、砲台をそちらへ向けるので、自機へは向けない
## （向けると、地雷と自機の間を行ったり来たりして、地雷を撃てないため）。
func _track_target(delta: float) -> void:
	if _is_turret_busy():
		return
	super(delta)


## 敵の地雷の爆風が届きそうな所にいる間は、道をたどるのも巡回も下がるのもやめて、先に地雷から離れる
## （白の EnemyGhost と同じ）。赤い壁を壊す地雷を置いたところは、黄と同じ動きで、爆風の外まで下がる。
func _patrol_step(delta: float) -> void:
	var mines: Array[Mine] = _get_avoid_mines()
	if (stats.move_speed <= 0.0 or is_instance_valid(_breach_mine)
			or not MineAvoid.is_in_zone(mines, global_position)):
		_mine_avoid.stop()
		super(delta)
		return
	# 後退のくじの時間は、離れている間も進める。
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


## 道探しでは、敵の地雷のまわりを、ふつうより広く（白と同じ EnemyGhost.MINE_PATH_DISTANCE）通らないことにする。
func _get_blocked_cells() -> Array[Vector2i]:
	var blocked: Array[Vector2i] = super()
	var reach: int = ceili(EnemyGhost.MINE_PATH_DISTANCE / float(Constants.TILE_SIZE))
	for mine: Mine in _get_avoid_mines():
		var mine_cell: Vector2i = NavGrid.position_to_cell(mine.global_position)
		for dx: int in range(-reach, reach + 1):
			for dy: int in range(-reach, reach + 1):
				var cell: Vector2i = mine_cell + Vector2i(dx, dy)
				var distance: float = StageData.cell_to_position(cell).distance_to(mine.global_position)
				if distance <= EnemyGhost.MINE_PATH_DISTANCE and not blocked.has(cell):
					blocked.append(cell)
	return blocked


## よける地雷（自機が置いたもの以外）。自機がもういないときは、すべての地雷をよける。
func _get_avoid_mines() -> Array[Mine]:
	var player_id: int = target.get_instance_id() if is_instance_valid(target) else 0
	return MineAvoid.get_mines(self, player_id)


## 自機の近くまで来ている間の1フレームぶん。自機に寄られていれば下がる（動かしたら true）。
## 寄られていなければ、ふつうの巡回にまかせる（自機のほうへは進まない。EnemyPatrol）。
func _hold_distance_step(delta: float) -> bool:
	if is_instance_valid(_breach_mine):
		# 赤い壁を壊す地雷を置いたところ。黄と同じ動きで、爆風の外まで下がる。
		return false
	var tiles: float = global_position.distance_to(target.global_position) / float(Constants.TILE_SIZE)
	if tiles < stats.near_limit_tiles:
		_is_backing = true
	elif tiles >= stats.near_limit_tiles + BACK_RESUME_TILES:
		_is_backing = false
	if not _is_backing:
		_back_direction = Vector2.ZERO
		return false
	var away: Vector2 = (global_position - target.global_position).normalized()
	if not _is_back_direction_ok(_back_direction, away):
		_back_direction = _pick_back_direction(away)
		if _back_direction.is_zero_approx():
			# 下がれる向きが無い（すみに追いつめられた）。ふつうの巡回で横へ逃げる。
			return false
	# 斜めにも進むので、マスの中心を結ぶ線から外れる。あとで巡回に戻るときは、まず中心へ戻らせる。
	_off_grid = true
	_patrol_direction = _back_direction
	move_tank(_back_direction, delta)
	if not _is_destroyed and get_slide_collision_count() > 0:
		# 壁かほかの戦車に当たった。次のフレームで向きを選び直す。
		_back_direction = Vector2.ZERO
	return true


## direction が、自機から離れる向きで、少し先まで空いていて、その先が敵の地雷の爆風の届きそうな所でないか。
func _is_back_direction_ok(direction: Vector2, away: Vector2) -> bool:
	if direction.is_zero_approx() or direction.dot(away) <= NEAR_TOWARD_DOT:
		return false
	var step: Vector2 = direction * float(Constants.TILE_SIZE) * BACK_PROBE_TILES
	return not test_move(global_transform, step) \
			and not MineAvoid.is_in_zone(_get_avoid_mines(), global_position + step)


## 自機から離れる向き（斜めもふくむ）のうち、空いている向きをでたらめに1つ選ぶ。無ければ ZERO。
func _pick_back_direction(away: Vector2) -> Vector2:
	var options: Array[Vector2] = []
	for direction: Vector2 in BACK_DIRECTIONS:
		if _is_back_direction_ok(direction, away):
			options.append(direction)
	if options.is_empty():
		return Vector2.ZERO
	return options.pick_random()


## 車体の画像を黒くぬった写しを、車体の下（Body の最初の子）に置く。車体と一緒に回る。
func _add_outline() -> void:
	var outline: Sprite2D = Sprite2D.new()
	outline.name = OUTLINE_NODE_NAME
	outline.texture = _body_sprite.texture
	outline.scale = _body_sprite.scale * TankDecoration.OUTLINE_SCALE
	outline.modulate = OUTLINE_COLOR
	outline.material = TankDecoration._get_silhouette_material()
	_body.add_child(outline)
	_body.move_child(outline, 0)
