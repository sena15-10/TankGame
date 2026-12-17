class_name EnemyDarkred
extends EnemyAce
## ダークレッドの敵（エクストラステージ専用）。性能は data/enemy_darkred_stats.tres、決めたのは
## 「敵を作る」ページ（移動 1.5 倍・7 マスまで近づく・弾 11 マス/秒で 2 回跳ね返る・撃つ間隔 0.4 秒・
## 同時 3 発・地雷 2 個を 4 秒ごと・先読み 3 割・ねらい撃ち率 80%・回避率 70%・味方と自分の弾をよける率 25%）。
## ・動き方: 自機の射線（自機の砲台が向いている線）や、飛んでいる自機の弾の通り道に乗らず、壁で跳ね返して
##   撃ち返せる「安全な場所」を 0.25 秒ごとに選び直して、そこへ動く（選び方は SafeSpot）。
##   着いたら止まって、砲台を自機へ向けて撃つ。安全な場所が見つからないときは、黒（EnemyAce）と同じく
##   7 マスの距離を保って自機のまわりを回る
## ・安全な場所へ動く途中で、自機の弾の通り道へ入りそうになったら、止まらずに別の向きへ回りこむ
##   （自分から弾に当たりに行かないように。飛んできた弾をよけるかは、今までどおり回避率 70% のくじで決まる）
## ・撃ち方・地雷の置き方・地雷のよけ方は黒と同じ。先読みは、まっすぐ撃つときだけ効く（黒と同じ作り）
## ・見た目: まわりに黒いオーラ（DarkredAura）。黒の敵と見分けられるように、砲台のふちを明るい赤にする
## 残す弱点: 味方と自分の弾をよける率が 25% なので、2 回跳ね返って戻ってきた自分の弾に、たまに当たる。
## 例: 自機が右を向いて撃とうとすると、ダークレッドはその線の上から外れた物かげへ動き、
##     上の壁で2回跳ね返る弾で撃ち返してくる。

## 安全な場所を選び直す間隔（秒）。当たる線さがし（EnemyAim）と同じ間隔にした。
const SAFE_SPOT_INTERVAL: float = 0.25
## 弾の通り道へ入りそうなとき、行きたい向きから何度ずらした向きを試すか（近い向きから順に）。
const STEER_DEGREES: Array[float] = [45.0, -45.0, 90.0, -90.0, 135.0, -135.0, 180.0]
## 回りこむ先が空いているかを、このマス数ぶん先まで見る（戦車の半分くらい）。
const STEER_PROBE_TILES: float = 0.5
## 砲台のふち。砲台の画像を明るい赤でぬった写しを、この倍率で砲台の下に重ねる
## （明るい縁取り TankDecoration と同じ太さにして、その上にかぶせる）。
const RIM_NODE_NAME: String = "DarkredRim"
const RIM_COLOR: Color = Color(1.0, 0.22, 0.18, 1.0)

## 安全な場所を選ぶ。
var _safe_spot: SafeSpot = SafeSpot.new()
var _safe_timer: float = 0.0


func _ready() -> void:
	super()
	if stats == null:
		return
	# 敵どうしで計算が同じフレームに重ならないよう、最初のタイミングをずらす。
	_safe_timer = randf() * SAFE_SPOT_INTERVAL
	_add_rim()
	DarkredAura.attach(self)


## いま向かっている安全な場所（確認用の表示に使う）。無ければ SafeSpot.NO_CELL。
func get_safe_goal() -> Vector2i:
	return _safe_spot.goal if _is_retreating else SafeSpot.NO_CELL


## 自機の弾の通り道へ入りそうなら、入らない向きへ回りこむ。どの向きもだめなら、弾が通り過ぎるまで待つ。
## BulletPathAvoid は敵の弾だけを見るので、それだけでは、行き先へ急ぐ途中で自機の弾に自分から当たっていた。
## よけている間（EVADE）は、いま飛んでくる弾から逃げるほうを先にするので、向きを変えない。
func move_tank(direction: Vector2, delta: float) -> void:
	if direction.is_zero_approx() or _state == State.EVADE or not _enters_player_bullet_lane(direction):
		super(direction, delta)
		return
	var detour: Vector2 = _find_detour(direction)
	if not detour.is_zero_approx():
		# マスの中心から外れて動くので、あとで道に戻るときは、まず中心へ戻らせる。
		_off_grid = true
		_invalidate_path()
	super(detour, delta)


## direction に近い順に、自機の弾の通り道へ入らず、少し先まで空いていて、地雷の爆風の届きそうな所へも
## 入らない向きを探す。無ければ ZERO。もう爆風の届きそうな所にいるときは、地雷は見ない
## （どの向きもだめになって、爆風の中で止まってしまうため）。
func _find_detour(direction: Vector2) -> Vector2:
	var mines: Array[Mine] = _get_avoid_mines()
	var in_zone: bool = MineAvoid.is_in_zone(mines, global_position)
	for degrees: float in STEER_DEGREES:
		var other: Vector2 = direction.rotated(deg_to_rad(degrees))
		var step: Vector2 = other * float(Constants.TILE_SIZE) * STEER_PROBE_TILES
		if (not _enters_player_bullet_lane(other) and not test_move(global_transform, step)
				and (in_zone or not MineAvoid.is_in_zone(mines, global_position + step))):
			return other
	return Vector2.ZERO


## direction へ動くと、自機の弾がこれから通る所へ入る（弾の線へ近づく）か。
## 通り道の幅・長さの数え方は、敵の弾の通り道（BulletPathAvoid）と同じ。
func _enters_player_bullet_lane(direction: Vector2) -> bool:
	var next: Vector2 = (global_position
			+ direction * stats.move_speed * BulletDodge.STEP_LOOKAHEAD_SECONDS)
	var width: float = BulletDodge.TANK_RADIUS + Bullet.RADIUS + BulletDodge.SAFE_MARGIN
	for node: Node in get_tree().get_nodes_in_group(Bullet.GROUP):
		var bullet: Bullet = node as Bullet
		if bullet == null or bullet.from_enemy or bullet.is_queued_for_deletion():
			continue
		var next_distance: float = BulletPathAvoid._lane_distance(bullet, next)
		var now_distance: float = BulletPathAvoid._lane_distance(bullet, global_position)
		if next_distance >= width or next_distance > now_distance - BulletPathAvoid.CLOSER_EPSILON:
			continue
		if BulletPathAvoid._is_open(self, bullet, next):
			return true
	return false


## 「次の動きを決めるくじ」のかわりに、0.25 秒ごとに安全な場所を選び直す。
## 選んだ場所へは、茶の「後退」と同じしくみ（EnemyPath が下がる先への道をたどる）で動く。
## 見つからなければ「後退」をやめて、黒と同じく自機へ近づいて回る。
func _update_move_decision(delta: float) -> void:
	_safe_timer -= delta
	if _safe_timer > 0.0:
		return
	_safe_timer = SAFE_SPOT_INTERVAL
	if nav == null or not is_instance_valid(target) or target.is_queued_for_deletion():
		_is_retreating = false
		return
	var goal: Vector2i = _safe_spot.update(self, target, nav, _tracer, _get_blocked_cells(),
			_get_avoid_mines(), stats.approach_distance_tiles, stats.max_bounces)
	if goal == SafeSpot.NO_CELL:
		_is_retreating = false
		return
	if not _is_retreating or goal != _retreat_cell:
		_is_retreating = true
		_retreat_ally = null
		_retreat_cell = goal
		_has_retreated = false
		_invalidate_path()
	elif _has_retreated and (NavGrid.position_to_cell(global_position) != goal or _off_grid_from(goal)):
		# 弾をよけるなどして、着いた場所から押し出された。もう一度向かう。
		_has_retreated = false
		_invalidate_path()


## 安全な場所に着いたら、そこで止まって撃つ（砲台は自機へ向け続ける）。
## 地雷の爆風が届きそうな所と、壁を壊す地雷を置いたところは、黒と同じ動きにまかせる。
func _hold_distance_step(delta: float) -> bool:
	if (_is_retreating and _has_retreated and not is_instance_valid(_breach_mine)
			and not MineAvoid.is_in_zone(_get_avoid_mines(), global_position)):
		move_tank(Vector2.ZERO, delta)
		return true
	return super(delta)


## 砲台の画像を明るい赤でぬった写しを、砲台の下（Turret の最初の子）に置く。砲台と一緒に回る。
func _add_rim() -> void:
	var rim: Sprite2D = Sprite2D.new()
	rim.name = RIM_NODE_NAME
	rim.texture = _turret_sprite.texture
	rim.scale = _turret_sprite.scale * TankDecoration.OUTLINE_SCALE
	rim.modulate = RIM_COLOR
	rim.material = TankDecoration._get_silhouette_material()
	_turret.add_child(rim)
	_turret.move_child(rim, 0)
