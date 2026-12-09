extends Node2D
## 黄緑から上の色の「当たる線の選び方」の確認用（味方が線の上にいる・来そうなときは、別の線で撃つか）。
## F6 で動かすと自動で調べ、画面の上と出力に OK／NG を出す（全部で約 6 秒）。撃つ敵は、ねらい撃ち率を 100% にしてある。
## 場面は画面の外に、たがいに離して置く（弾や線が、ほかの場面にとどかないように）:
## ・跳ね返し（黄緑・水色・赤）: 的のすぐ後ろに動けない味方、上に壁 → 壁で跳ね返す線だけで撃ち、味方に当てない
## ・紫と紫: 的の後ろによけられる紫、上に壁 → 跳ね返す線を先に使う。壁を消すと、まっすぐ撃つ
## ・待つ（黄緑）: 壁なし、的のすぐ後ろに動けない味方 → 撃たずに、まっすぐの線をねらったまま待つ。味方をどけると撃つ
## ・動く色（紫）: 同じ場面 → 狙いつづけずに巡回にもどる。味方をどけると撃つ
## ・歩いてくる味方（黄緑）: まっすぐの線へ歩いてくる味方がいる間は、まっすぐ撃たない（跳ね返す線を使う）
## ・となりを歩く味方（黄緑）: すぐ横のマスを味方がゆっくり歩いていても、反対側の的へは撃つ
## ・同じ選び方（灰・橙・黒・白）: 線の選び方を変える前と同じ線を選ぶか（前の選び方をここに写して比べる）
## ・重さ（16・17・20・28面）: 1回の線さがしで確かめる回数が上限をこえないか。かかった時間も出す（目安）

const STATS_PATH: String = "res://data/enemy_%s_stats.tres"
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const TILE: float = float(Constants.TILE_SIZE)
## 場面を置く場所（画面の外）。弾が飛ぶ長さ（1000 px）より離す。
const PROBE_ORIGIN: Vector2 = Vector2(400.0, 4000.0)
const PROBE_GAP: float = 3000.0
## 撃つ敵から的まで（8 マス右）、的から動けない味方まで（2 マス）、よけられる味方まで（4 マス）。
const TARGET_OFFSET: Vector2 = Vector2(8.0 * TILE, 0.0)
const BEHIND_OFFSET: Vector2 = Vector2(2.0 * TILE, 0.0)
const DODGER_OFFSET: Vector2 = Vector2(4.0 * TILE, 0.0)
## 跳ね返す壁（撃つ敵と的の上）。この形なら、跳ね返る線は、的の後ろの味方から 50 px ほど離れて通る。
const WALL_OFFSET: Vector2 = Vector2(4.0 * TILE, -5.5 * TILE)
const WALL_SIZE: Vector2 = Vector2(20.0 * TILE, TILE)
## 味方をどける距離（3 マス下）。
const ASIDE_OFFSET: Vector2 = Vector2(0.0, 3.0 * TILE)
## 歩いてくる味方: まっすぐの線の真ん中の 2 マス下から、上へ 4 マス歩いて止まる。
const WALKER_START: Vector2 = Vector2(4.0 * TILE, 2.0 * TILE)
const WALKER_VELOCITY: Vector2 = Vector2(0.0, -1.5 * TILE)
const WALKER_DISTANCE: float = 4.0 * TILE
## となりを歩く味方: 黄緑のすぐ右のマスを、上から下へ 1 マスだけゆっくり歩く（中心どうしは 37 px より近いまま）。
## 的は黄緑の左にあり、弾の通り道は味方から遠い。
const SIDE_TARGET_OFFSET: Vector2 = Vector2(-8.0 * TILE, 0.0)
const SIDE_WALKER_START: Vector2 = Vector2(TILE, -0.5 * TILE)
const SIDE_WALKER_VELOCITY: Vector2 = Vector2(0.0, 0.375 * TILE)
const SIDE_WALKER_DISTANCE: float = TILE
## 弾の通り道の「そば」の幅（FireLineGuard と同じ）。歩く味方がこれより下にいる間は、まっすぐ撃ってはいけない。
const NEAR_LIMIT: float = FireLineGuard.TANK_HALF_SIZE + Bullet.RADIUS + FireLineGuard.MARGIN
## 的への向きとの差がこの角度（度）以内の弾は、「まっすぐ撃った弾」と数える。
const DIRECT_TOLERANCE_DEG: float = 5.0
## 調べる時刻（秒）。MOVE で壁を消したり味方をどけたりし、FIRST で1回目、LAST で2回目を調べる。
const MOVE_SECONDS: float = 3.0
const FIRST_SECONDS: float = 4.0
const LAST_SECONDS: float = 5.5
## 味方をどけてから撃つまでの、ゆるす時間（秒）。黄緑はねらったまま待つので早い。紫は巡回から狙い直す。
const HOLD_SHOT_SECONDS: float = 1.5
## 動く色が「巡回」でいる割合の下限（狙う・撃つをくり返していないこと）。
const PATROL_RATIO: float = 0.9
## 重さの確認で、1台ごとに線さがしをくり返す回数。
const COST_REPEATS: int = 20
## 重さの確認で読みこむ面（黄緑や、跳ね返す線を選び分ける色が多い面）と、その間に敵が撃たないようにする秒数。
const COST_STAGES: Array[int] = [16, 17, 20, 28]
const COST_HOLD_SECONDS: float = 10.0
const FONT_SIZE: int = 13
const PANEL_HEIGHT: float = 120.0


## 弾が当たっても壊れない的（自機の代わり）。当たった回数を数える。
class DummyTarget:
	extends Tank

	var hits: int = 0

	func _ready() -> void:
		super()
		collision_layer = Constants.LAYER_PLAYER
		collision_mask = 0

	func take_hit() -> void:
		hits += 1


## 弾が当たっても壊れない味方（敵のなかま。ふつうの Tank なので、弾をよけられない）。当たった回数を数える。
class DummyAlly:
	extends Tank

	var hits: int = 0

	func _ready() -> void:
		super()
		collision_layer = Constants.LAYER_ENEMY
		collision_mask = 0

	func take_hit() -> void:
		hits += 1


## まっすぐ歩いて、決めた距離で止まる味方（速さを velocity に入れるので、撃つ敵の先読みに使われる）。
class WalkerAlly:
	extends DummyAlly

	var walk_velocity: Vector2 = Vector2.ZERO
	var walk_left: float = 0.0

	## 歩き始める。速さは置いたときから入れておく（最初の物理フレームより先に撃つ敵が線を調べても、
	## 歩いている味方として先読みされるように）。
	func start_walk(walk: Vector2, distance: float) -> void:
		walk_velocity = walk
		walk_left = distance
		velocity = walk

	func _physics_process(delta: float) -> void:
		if walk_left <= 0.0:
			velocity = Vector2.ZERO
			return
		velocity = walk_velocity
		var step: float = minf(walk_velocity.length() * delta, walk_left)
		position += walk_velocity.normalized() * step
		walk_left -= step


## 巡回で動かない敵（撃つ敵と、よけられる味方）。
class StillEnemy:
	extends Enemy

	func _patrol_step(_delta: float) -> void:
		pass


## 巡回で動かない赤（リズムで撃つ。下がる動きもしない）。
class StillRed:
	extends EnemyBerserker

	func _patrol_step(_delta: float) -> void:
		pass


## 1つの場面。撃った弾を数える。
class Probe:
	extends RefCounted

	var root: Node2D = null
	var shooter: Enemy = null
	var target: DummyTarget = null
	var ally: Tank = null
	var wall: StaticBody2D = null
	var shots: int = 0
	var direct_shots: int = 0
	## 最初の弾がまっすぐだったか（-1: まだ撃っていない、0: 跳ね返し、1: まっすぐ）。
	var first_direct: int = -1
	## mark() のあとで、最初に撃った・最初にまっすぐ撃った時刻（秒。-1 はまだ）。
	var shot_after: float = -1.0
	var direct_after: float = -1.0
	var mark_time: float = -1.0
	## 歩く味方が線のそばより下にいる間に、まっすぐ撃った弾の数。
	var direct_while_coming: int = 0
	## 味方が歩いている間に撃った弾の数（となりを歩く味方の場面）。
	var walking_shots: int = 0
	var frames: int = 0
	var patrol_frames: int = 0

	func mark(now: float) -> void:
		mark_time = now


var _label: RichTextLabel = null
var _elapsed: float = 0.0
## 時間で動く場面を置いた時刻（秒）。
var _start_time: float = INF
var _lines: Array[String] = []
var _all_ok: bool = true
var _done: bool = false
var _bank_lime: Probe = null
var _bank_cyan: Probe = null
var _bank_red: Probe = null
var _purple_pair: Probe = null
var _hold_lime: Probe = null
var _moving_purple: Probe = null
var _walker_lime: Probe = null
var _side_lime: Probe = null


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	add_child(hud)
	var panel: ColorRect = ColorRect.new()
	panel.color = Color(0.0, 0.0, 0.0, 0.6)
	panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.position = Vector2(8.0, 2.0)
	_label.size = panel.size - Vector2(16.0, 2.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)
	_run()


func _physics_process(delta: float) -> void:
	_elapsed += delta
	if _moving_purple != null and _elapsed - _start_time < MOVE_SECONDS:
		_moving_purple.frames += 1
		if _moving_purple.shooter.get_state_name() == "PATROL":
			_moving_purple.patrol_frames += 1


func _process(_delta: float) -> void:
	var head: String = "[color=yellow]確認中[/color]"
	if _done:
		head = "[color=lime]OK[/color]" if _all_ok else "[color=red]NG[/color]"
	_label.text = "当たる線の選び方の確認（黄緑から上は、味方のそばを通らない線を選ぶ） %s\n%s" % [
			head, "\n".join(_lines)]


func _run() -> void:
	# すぐ終わる確認を先にする（重さの確認は1フレームが長くなるので、時間で動く場面の前にすませる）。
	await _check_same_choice()
	await _check_cost()
	var lime: TankStats = _sure(load(STATS_PATH % "lime") as TankStats)
	var cyan: TankStats = _sure(load(STATS_PATH % "cyan") as TankStats)
	var purple: TankStats = _sure(load(STATS_PATH % "purple") as TankStats)
	var red: TankStats = _sure(load(STATS_PATH % "red") as TankStats)
	_bank_lime = _make_probe(0, StillEnemy, lime, true, BEHIND_OFFSET)
	_bank_cyan = _make_probe(1, StillEnemy, cyan, true, BEHIND_OFFSET)
	_bank_red = _make_probe(2, StillRed, red, true, BEHIND_OFFSET)
	_purple_pair = _make_probe(3, StillEnemy, purple, true, Vector2.ZERO)
	_purple_pair.ally = _spawn(StillEnemy, load(STATS_PATH % "purple") as TankStats,
			_purple_pair.target.position + DODGER_OFFSET, _purple_pair.root)
	_hold_lime = _make_probe(4, StillEnemy, lime, false, BEHIND_OFFSET)
	_moving_purple = _make_probe(5, StillEnemy, purple, false, BEHIND_OFFSET)
	_walker_lime = _make_probe(6, StillEnemy, lime, true, Vector2.ZERO)
	var walker: WalkerAlly = _spawn(WalkerAlly, load(STATS_PATH % "gray") as TankStats,
			_walker_lime.shooter.position + WALKER_START, _walker_lime.root) as WalkerAlly
	walker.start_walk(WALKER_VELOCITY, WALKER_DISTANCE)
	_walker_lime.ally = walker
	_side_lime = _make_probe(7, StillEnemy, lime, false, Vector2.ZERO)
	_side_lime.target.position = _side_lime.shooter.position + SIDE_TARGET_OFFSET
	var side_walker: WalkerAlly = _spawn(WalkerAlly, load(STATS_PATH % "gray") as TankStats,
			_side_lime.shooter.position + SIDE_WALKER_START, _side_lime.root) as WalkerAlly
	side_walker.start_walk(SIDE_WALKER_VELOCITY, SIDE_WALKER_DISTANCE)
	_side_lime.ally = side_walker
	_start_time = _elapsed

	await _wait_until(MOVE_SECONDS)
	var hold_turret: float = rad_to_deg(absf(angle_difference(
			_hold_lime.shooter._turret.global_rotation, _direct_angle(_hold_lime))))
	var hold_state: String = _hold_lime.shooter.get_state_name()
	_report("待つ（黄緑・壁なし・後ろに動けない味方）",
			_hold_lime.shots == 0 and hold_turret <= DIRECT_TOLERANCE_DEG
			and (hold_state == "AIM" or hold_state == "FIRE"),
			"撃った %d 発・砲台のずれ %.1f 度・状態 %s" % [_hold_lime.shots, hold_turret, hold_state])
	var ratio: float = float(_moving_purple.patrol_frames) / float(maxi(_moving_purple.frames, 1))
	_report("動く色（紫・壁なし・後ろに動けない味方）", _moving_purple.shots == 0 and ratio >= PATROL_RATIO,
			"撃った %d 発・巡回の割合 %d%%" % [_moving_purple.shots, roundi(ratio * 100.0)])
	_purple_pair.wall.queue_free()
	_purple_pair.mark(_elapsed)
	for probe: Probe in [_hold_lime, _moving_purple]:
		probe.ally.position += ASIDE_OFFSET
		probe.mark(_elapsed)

	await _wait_until(FIRST_SECONDS)
	for probe: Probe in [_bank_lime, _bank_cyan, _bank_red]:
		var ally: DummyAlly = probe.ally as DummyAlly
		var ok: bool = probe.shots > 0 and ally.hits == 0 and probe.target.hits > 0
		if probe != _bank_red:
			ok = ok and probe.direct_shots == 0  # 赤は撃つ前に動かないので、まっすぐの数は見ない
		_report("跳ね返し（%s）" % _color_name(probe), ok, "撃った %d 発（まっすぐ %d）・的に %d・味方に %d" % [
				probe.shots, probe.direct_shots, probe.target.hits, ally.hits])
	var walker_hits: int = (_walker_lime.ally as DummyAlly).hits
	_report("歩いてくる味方（黄緑）", _walker_lime.direct_while_coming == 0 and walker_hits == 0
			and _walker_lime.shots > 0,
			"撃った %d 発・来る間のまっすぐ %d・歩く味方に %d" % [
				_walker_lime.shots, _walker_lime.direct_while_coming, walker_hits])

	var side_hits: int = (_side_lime.ally as DummyAlly).hits
	_report("となりを歩く味方（黄緑）", _side_lime.walking_shots > 0 and side_hits == 0,
			"歩いている間に撃った %d 発・歩く味方に %d" % [_side_lime.walking_shots, side_hits])

	await _wait_until(LAST_SECONDS)
	_report("紫と紫（壁ありは跳ね返し、壁を消すとまっすぐ）",
			_purple_pair.first_direct == 0 and _purple_pair.direct_after >= 0.0,
			"最初の弾 %s・壁を消してからまっすぐ %s" % [
				["まだ", "跳ね返し", "まっすぐ"][_purple_pair.first_direct + 1],
				_seconds_text(_purple_pair.direct_after)])
	_report("待つ → 味方をどける（黄緑）",
			_hold_lime.shot_after >= 0.0 and _hold_lime.shot_after <= HOLD_SHOT_SECONDS,
			"どけてから撃つまで %s" % _seconds_text(_hold_lime.shot_after))
	_report("動く色 → 味方をどける（紫）", _moving_purple.shot_after >= 0.0,
			"どけてから撃つまで %s" % _seconds_text(_moving_purple.shot_after))
	_done = true
	print("当たる線の選び方の確認: %s（%s）" % ["OK" if _all_ok else "NG",
			" / ".join(_lines).replace("[color=lime]", "").replace("[color=red]", "").replace("[/color]", "")])


## 撃つ敵・的・味方（offset が 0 なら置かない）・壁（with_wall）の場面を作る。
func _make_probe(index: int, script: GDScript, stats: TankStats, with_wall: bool,
		ally_offset: Vector2) -> Probe:
	var probe: Probe = Probe.new()
	probe.root = Node2D.new()
	add_child(probe.root)
	var origin: Vector2 = PROBE_ORIGIN + Vector2(0.0, PROBE_GAP * float(index))
	if with_wall:
		probe.wall = _make_wall(origin + WALL_OFFSET, WALL_SIZE, probe.root)
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(DummyTarget)
	probe.target = node as DummyTarget
	probe.target.stats = PLAYER_STATS
	probe.target.position = origin + TARGET_OFFSET
	probe.root.add_child(probe.target)
	if ally_offset != Vector2.ZERO:
		probe.ally = _spawn(DummyAlly, load(STATS_PATH % "gray") as TankStats,
				probe.target.position + ally_offset, probe.root)
	probe.shooter = _spawn(script, stats, origin, probe.root) as Enemy
	probe.shooter.target = probe.target
	probe.root.child_entered_tree.connect(_on_probe_child_entered.bind(probe))
	return probe


func _on_probe_child_entered(node: Node, probe: Probe) -> void:
	var bullet: Bullet = node as Bullet
	if bullet == null:
		return
	var is_direct: bool = rad_to_deg(absf(angle_difference(
			bullet.direction.angle(), _direct_angle(probe)))) <= DIRECT_TOLERANCE_DEG
	probe.shots += 1
	if probe == _side_lime and (probe.ally as WalkerAlly).walk_left > 0.0:
		probe.walking_shots += 1
	if probe.first_direct < 0:
		probe.first_direct = 1 if is_direct else 0
	if probe.mark_time >= 0.0 and probe.shot_after < 0.0:
		probe.shot_after = _elapsed - probe.mark_time
	if not is_direct:
		return
	probe.direct_shots += 1
	if probe.mark_time >= 0.0 and probe.direct_after < 0.0:
		probe.direct_after = _elapsed - probe.mark_time
	if probe == _walker_lime and probe.ally.position.y - probe.shooter.position.y > -NEAR_LIMIT:
		probe.direct_while_coming += 1


## 線の選び方を変えていない色（灰・橙・黒）と、もっと厳しく味方をよける白が、前と同じ線を選ぶか。
## 5 とおりの置き方で、いまの _recalculate_ricochet_aim と、前の選び方（_old_pick）をくらべる。
func _check_same_choice() -> void:
	var kinds: Array[Array] = [["gray", Enemy], ["orange", EnemyShotgun], ["black", EnemyAce],
			["white", EnemyGhost]]
	var mismatches: int = 0
	var lines: int = 0
	var holders: Array[Node2D] = []
	var shooters: Array[EnemyAim] = []
	for k: int in kinds.size():
		for layout: int in 5:
			var holder: Node2D = Node2D.new()
			add_child(holder)
			holders.append(holder)
			var origin: Vector2 = Vector2(4000.0 + PROBE_GAP * float(layout), 4000.0 + PROBE_GAP * float(k))
			shooters.append(_make_layout(layout, origin, kinds[k][0] as String, kinds[k][1] as GDScript,
					holder))
	await get_tree().physics_frame
	await get_tree().physics_frame
	for shooter: EnemyAim in shooters:
		var old: Vector2 = _old_pick(shooter)
		shooter._recalculate_ricochet_aim()
		if old.x > 0.5:
			lines += 1
		if (old.x > 0.5) != shooter._has_ricochet_aim or (shooter._has_ricochet_aim
				and absf(angle_difference(old.y, shooter._ricochet_aim_angle)) > 0.000001):
			mismatches += 1
	for holder: Node2D in holders:
		holder.queue_free()
	_report("同じ選び方（灰・橙・黒・白、各 5 とおり）", mismatches == 0,
			"ちがった %d／%d 台（線があったのは %d 台）" % [mismatches, shooters.size(), lines])


## 置き方 layout の場面を作り、撃つ敵（動かさない）を返す。どれも、壁と、線のそばの味方がある。
func _make_layout(layout: int, origin: Vector2, color: String, script: GDScript, holder: Node2D) -> EnemyAim:
	var target_at: Array[Vector2] = [TARGET_OFFSET, TARGET_OFFSET, TARGET_OFFSET,
			Vector2(7.0 * TILE, 2.0 * TILE), TARGET_OFFSET]
	var ally_at: Array[Vector2] = [TARGET_OFFSET + BEHIND_OFFSET, Vector2(4.0 * TILE, -3.0 * TILE),
			TARGET_OFFSET + BEHIND_OFFSET, Vector2(3.0 * TILE, -2.5 * TILE), Vector2(6.0 * TILE, 1.25 * TILE)]
	if layout != 4:
		_make_wall(origin + WALL_OFFSET, WALL_SIZE, holder)
	if layout == 2:
		_make_wall(origin + Vector2(4.0 * TILE, 0.0), Vector2(TILE, 3.0 * TILE), holder)
	if layout == 3:
		_make_wall(origin + Vector2(4.0 * TILE, 5.5 * TILE), WALL_SIZE, holder)
	if layout == 4:
		_make_wall(origin + Vector2(15.0 * TILE, 0.0), Vector2(TILE, 12.0 * TILE), holder)
	var target: DummyTarget = _spawn(DummyTarget, PLAYER_STATS, origin + target_at[layout], holder) as DummyTarget
	_spawn(DummyAlly, load(STATS_PATH % "gray") as TankStats, origin + ally_at[layout], holder)
	var shooter: EnemyAim = _spawn(script, load(STATS_PATH % color) as TankStats, origin, holder) as EnemyAim
	shooter.set_physics_process(false)  # くらべる間に、動いたり撃ったりしないように
	shooter.target = target
	return shooter


## 線の選び方を変える前の EnemyAim._recalculate_ricochet_aim を、そのまま写したもの（x: 線があれば 1、y: 角度）。
func _old_pick(e: EnemyAim) -> Vector2:
	var space: PhysicsDirectSpaceState2D = e.get_world_2d().direct_space_state
	var muzzle_distance: float = e.global_position.distance_to(e._muzzle.global_position)
	var candidates: Array[Vector2] = []
	for i: int in EnemyAim.RICOCHET_RAY_COUNT:
		var angle_rad: float = deg_to_rad(float(i) * EnemyAim.RICOCHET_ANGLE_STEP_DEG)
		var distance: float = e._trace_ricochet_path(space, angle_rad, muzzle_distance, e.stats.max_bounces, false)
		if distance >= 0.0:
			candidates.append(Vector2(distance, angle_rad))
	candidates.sort()
	for index: int in mini(candidates.size(), EnemyAim.RICOCHET_MAX_VERIFY):
		for offset_deg: float in EnemyAim.RICOCHET_VERIFY_OFFSETS_DEG:
			var angle_rad: float = candidates[index].y + deg_to_rad(offset_deg)
			if e._trace_ricochet_path(space, angle_rad, muzzle_distance, e.stats.max_bounces, true) >= 0.0:
				return Vector2(1.0, angle_rad)
	return Vector2.ZERO


## 黄緑が多い面（16・17・20・28面）を読みこみ、跳ね返す線を選び分ける色の敵ごとに線さがしを何度もして、
## 確かめる回数と時間を測る。時間は目安として出すだけ（NG にはしない）。味方を撃たない調べをしない設定
## （avoid_ally_fire が false）ともくらべる。読みこんだ面は、測ったらすぐ消す（F6 では一瞬だけ見える）。
func _check_cost() -> void:
	var max_traces: int = 0
	var max_rated: int = 0
	var usec: Array[float] = [0.0, 0.0]
	var peak: Array[float] = [0.0, 0.0]
	var count: int = 0
	for stage: int in COST_STAGES:
		var world: World = World.new()
		add_child(world)
		world.build(StageLoader.load_stage(StageLoader.stage_path(stage)))
		world.hold_enemy_fire(COST_HOLD_SECONDS)
		await get_tree().physics_frame
		await get_tree().physics_frame
		for enemy: Enemy in world.get_enemies():
			if not FireLineChoice.is_guarded(enemy.stats):
				continue
			var on_stats: TankStats = enemy.stats
			var off_stats: TankStats = on_stats.duplicate() as TankStats
			off_stats.avoid_ally_fire = false
			count += COST_REPEATS
			for gate: int in 2:
				enemy.stats = on_stats if gate == 0 else off_stats
				for _repeat: int in COST_REPEATS:
					var start: int = Time.get_ticks_usec()
					enemy._recalculate_ricochet_aim()
					enemy._recalculate_direct_aim()
					var spent: float = float(Time.get_ticks_usec() - start)
					usec[gate] += spent
					peak[gate] = maxf(peak[gate], spent)
					if gate == 0:
						max_traces = maxi(max_traces, enemy._line_choice.last_trace_count)
						max_rated = maxi(max_rated, enemy._line_choice.last_rated_count)
			enemy.stats = on_stats
		world.queue_free()
		await get_tree().process_frame
	var trace_cap: int = EnemyAim.RICOCHET_MAX_VERIFY * EnemyAim.RICOCHET_VERIFY_OFFSETS_DEG.size() + 1
	var runs: float = float(maxi(count, 1))
	_report("重さ（16・17・20・28面）", count > 0 and max_traces <= trace_cap
			and max_rated <= FireLineChoice.MAX_RATED_LINES + 1,
			"確かめた回数 最大 %d（上限 %d）・危なさを調べた線 最大 %d（上限 %d）・1回の時間 平均 %.0f µs 最大 %.0f µs（調べない設定 平均 %.0f µs 最大 %.0f µs）" % [
				max_traces, trace_cap, max_rated, FireLineChoice.MAX_RATED_LINES + 1,
				usec[0] / runs, peak[0], usec[1] / runs, peak[1]])


## 時間で動く場面を置いてから seconds 秒（物理の時間）たつまで待つ（重い1フレームがあっても、
## 場面の時間と待ち時間がずれないように、タイマーではなく物理フレームで数える）。
func _wait_until(seconds: float) -> void:
	while _elapsed - _start_time < seconds:
		await get_tree().physics_frame


func _make_wall(at: Vector2, size: Vector2, parent: Node) -> StaticBody2D:
	var wall: StaticBody2D = StaticBody2D.new()
	wall.collision_layer = Constants.LAYER_WALL
	wall.collision_mask = 0
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = size
	var shape: CollisionShape2D = CollisionShape2D.new()
	shape.shape = rect
	wall.add_child(shape)
	wall.position = at
	parent.add_child(wall)
	return wall


func _spawn(script: GDScript, stats: TankStats, at: Vector2, parent: Node) -> Tank:
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(script)
	var tank: Tank = node as Tank
	tank.stats = stats
	tank.position = at
	parent.add_child(tank)
	return tank


## 撃つ敵のデータのコピー（ねらい撃ち率 100%。撃つかどうかの確率で、結果がぶれないように）。
func _sure(stats: TankStats) -> TankStats:
	var copy: TankStats = stats.duplicate() as TankStats
	copy.aim_fire_rate = 1.0
	return copy


func _direct_angle(probe: Probe) -> float:
	return (probe.target.global_position - probe.shooter.global_position).angle()


func _color_name(probe: Probe) -> String:
	if probe == _bank_lime:
		return "黄緑"
	return "水色" if probe == _bank_cyan else "赤"


func _seconds_text(seconds: float) -> String:
	return "撃たない" if seconds < 0.0 else "%.2f 秒" % seconds


func _report(title: String, ok: bool, detail: String) -> void:
	_all_ok = _all_ok and ok
	_lines.append("%s %s（%s）" % [title, "[color=lime]OK[/color]" if ok else "[color=red]NG[/color]", detail])
