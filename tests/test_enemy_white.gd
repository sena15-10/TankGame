extends Node2D
## 白（ゴースト）の確認用。[1] 20面、R キーで同じ面をやり直す。
## 始まると、まず 30 秒かけて自動で調べる（自機の位置には当たっても壊れない的を置く）:
## ・性能: 自機の 0.9 倍で動く・同時に2発まで・撃つ間隔は 0.2 秒・弾は 4.8 マス/秒・
##   地雷は1台につき2個まで・ねらい撃ち率（ふつう）は 85%
## ・透明化: 画面の外で、始まって 3 秒たつと消える。1発目を撃っても消えたままで、
##   2発目（撃ち切った1発）を撃った瞬間に姿が出て、0.5 秒見えてからまた消える
## ・攻め守り: 画面の白（弾が当たっても壊れない）が、前進と後退を半々くらいでくり返し、
##   後退の間は低いエンジン音、前進の間は高いエンジン音を使う。的には 6 マスくらいまで近づき、
##   それより近くにはほとんどいない
## ・濃い跡: 画面の白が、濃い色のキャタピラの跡を残す
## ・回避率: 画面の外で、まっすぐ飛んでくる弾を、データの率（80%）でよける
## ・味方: 画面の外で、的のすぐ後ろに味方がいるとき、まっすぐは撃たず、その場で別の線
##   （上の壁で跳ね返す線）を選んで的に当てる。味方がいまは線から離れていても、弾が着くころに
##   線の上へ来る動きをしているときは、撃たない
## ・地雷: 画面の白が、置いてから時間のたった敵の地雷の爆風の円の中に、ほとんどいない。
##   画面の外で、自分のすぐ前に地雷がある間は撃たず、地雷が無くなったら撃つ
## 上の帯には OK・NG だけを出す。くわしい数字は、調べ終わったときに「出力」に1行で出す。
## 調べ終わったら、20面を本物の自機で遊べるようにする。

enum Check { WAITING, OK, NG }
## 透明化を測る白に撃たせる手順。消えるのを待つ → 1発目を撃った（次が撃てるまで待つ）
## → 2発目を撃った（また消えるまで測る）。
enum RevealStep { WAIT, FIRST, LAST }

## 柱がいくつかある広い地形。的（P）はまん中、白は四すみから出発する。
const STAGE_LINES: PackedStringArray = [
	"##########################",
	"#........................#",
	"#........................#",
	"#........................#",
	"#......##................#",
	"#......##................#",
	"#........................#",
	"#........................#",
	"#...........P............#",
	"#........................#",
	"#........................#",
	"#................##......#",
	"#................##......#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"##########################",
]
const WHITE_STATS: TankStats = preload("res://data/enemy_white_stats.tres")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const MINE_SCENE: PackedScene = preload("res://scenes/mine.tscn")
const WHITE_CELLS: Array[Vector2i] = [
	Vector2i(23, 2), Vector2i(23, 15), Vector2i(2, 2), Vector2i(2, 15),
]
const PLAY_STAGES: Dictionary[Key, int] = {KEY_1: 20}
const CHECK_SECONDS: float = 30.0
## 仕様書の値: 白は自機の 0.9 倍の速さ、同時に2発、通常弾 4.8 マス/秒、地雷2個。
const EXPECTED_SPEED_RATIO: float = 0.9
const SPEED_TOLERANCE: float = 0.02
const EXPECTED_MAX_BULLETS: int = 2
const EXPECTED_BULLET_TILES: float = 4.8
const BULLET_TOLERANCE_TILES: float = 0.05
const EXPECTED_MAX_MINES: int = 2
## ねらい撃ち率（ふつうの難易度の値）。白を強くする調整で、仕様書の 70% から 85% に上げた。
const EXPECTED_AIM_FIRE_RATE: float = 0.85
## 1発撃ってから次を撃てるまでの秒数。白を強くする調整で、仕様書の 0.5 秒（赤の1拍と同じ）から 0.2 秒に縮めた。
## この幅（秒）以内なら合っているとみなす。
const EXPECTED_FIRE_INTERVAL: float = 0.2
const FIRE_INTERVAL_TOLERANCE: float = 0.04
## 透明化: 始まってから消えきるまでの秒数（3 秒 + 薄くなる 0.3 秒）と、撃ってから「はっきり見えている」
## 秒数（0.5 秒）、消えきるまでの秒数（0.5 + 0.3 秒）。それぞれ、この幅（秒）以内なら合っているとみなす。
const EXPECTED_HIDE_SECONDS: float = 3.3
const EXPECTED_REVEAL_FULL_SECONDS: float = 0.5
const EXPECTED_REVEAL_SECONDS: float = 0.8
const GHOST_TOLERANCE_SECONDS: float = 0.07
## 透明化を測る白に、消えきってからこの秒数待って、次の1発目を撃たせる。
const REVEAL_REST_SECONDS: float = 0.4
## 攻め守り: 後退していた時間の割合がこの範囲なら「半々くらい」とみなす（くじは 2〜4 秒ごとなので、
## 30 秒 × 4 台でも 40 回ほどしか引けず、ばらつきが大きい。何回か測ると 31〜68% だった）。
const RETREAT_MIN_RATIO: float = 0.2
const RETREAT_MAX_RATIO: float = 0.8
## エンジン音が動き（前進・後退）と合っている時間の割合が、これ以上なら OK
## （くじを引いたフレームだけは、音の切りかえが1フレーム遅れる）。
const ENGINE_MIN_RATIO: float = 0.98
## 的に近づきすぎない: 的からこのマス数より近くにいた時間の割合が、NEAR_MAX_RATIO 以下なら OK
## （近づくのは 6 マスまで。ただし、後退の道が柱や地雷をよけるときに、しばらく的の近くを通ることがある。
## いちばん近い距離ではなく、時間の割合で見る。何回か測ると 0〜9% だった。的へ詰め寄る動きに
## なっていれば、半分以上の時間が近くになる）。
const NEAR_TILES: float = 4.5
const NEAR_MAX_RATIO: float = 0.15
## 的に近づいている: いちばん近づいたときの距離が、このマス数以内なら OK。
const APPROACH_MAX_TILES: float = 7.0
## 回避率: 1回に並べる白の数、くり返す回数、1回の長さ（秒）、合格の範囲（データの率 80% のまわり）。
const DODGE_PROBES: int = 20
const DODGE_ROUNDS: int = 3
const DODGE_ROUND_SECONDS: float = 2.6
const DODGE_MIN_RATIO: float = 0.6
const DODGE_MAX_RATIO: float = 0.97
const DODGE_ORIGIN: Vector2 = Vector2(600.0, 5000.0)
const DODGE_SPACING: float = 90.0
const DODGE_BULLET_OFFSET: Vector2 = Vector2(-260.0, 0.0)
const DODGE_BULLET_SPREAD: float = 10.0
## 透明化と同時弾数を測る白を置く場所（画面の外）と、的までの向きと距離。
const HIDE_ORIGIN: Vector2 = Vector2(400.0, 2000.0)
const REVEAL_ORIGIN: Vector2 = Vector2(400.0, 3000.0)
const FAR_ORIGIN: Vector2 = Vector2(400.0, 4000.0)
## 的は、白が狙える長さ（1000 px）の中で、弾が2発たまるくらい遠くに置く。
const FAR_TARGET_OFFSET: Vector2 = Vector2(900.0, 0.0)
## 味方の確認で、白・的・味方・壁を置く場所（画面の外）。的は白の右、味方は的のすぐ後ろ（まっすぐ
## 撃って外れると当たる所）、壁は白と的の上（跳ね返して的に当てられる所）に置く。
const ALLY_ORIGIN: Vector2 = Vector2(400.0, 8000.0)
const ALLY_TARGET_OFFSET: Vector2 = Vector2(256.0, 0.0)
const ALLY_BEHIND_OFFSET: Vector2 = Vector2(64.0, 0.0)
const ALLY_WALL_OFFSET: Vector2 = Vector2(128.0, -176.0)
const ALLY_WALL_SIZE: Vector2 = Vector2(640.0, 32.0)
## 的への向きとの差がこの角度（度）以内の弾は、「まっすぐ撃った弾」と数える。
const ALLY_DIRECT_TOLERANCE_DEG: float = 5.0
## 味方の確認（動く味方）: 白・的・味方を置く場所（画面の外）。味方は、白と的を結ぶ線の少し下に置き、
## 線へ向かって動いていることにする（速さだけを持たせ、じっさいには動かさない）。いまの場所は線から
## 離れているが、弾が着くころには線の上に来る。壁は無いので、ほかに撃てる線は無い。
const MOVING_ORIGIN: Vector2 = Vector2(400.0, 10000.0)
const MOVING_TARGET_OFFSET: Vector2 = Vector2(256.0, 0.0)
const MOVING_ALLY_OFFSET: Vector2 = Vector2(128.0, 70.0)
const MOVING_ALLY_VELOCITY: Vector2 = Vector2(0.0, -86.0)
## 地雷の確認（動き）: 置いてからこの秒数より古い敵の地雷だけを数える（置いた直後は、置いた本人が
## まだ爆風の中にいるため）。白の中心が、爆風の円（半径 1.5 マス）の中にあった時間を数える。
const MINE_OLD_SECONDS: float = 1.5
const MINE_REACH: float = Mine.BLAST_RADIUS
## 古い地雷の爆風の円の中にいた時間の割合が、これ以下なら OK（何回か測ると、0〜0.3% だった。
## 地雷から離れる動きを外すと、2〜12% になる）。
const MINE_NEAR_MAX_RATIO: float = 0.015
## 地雷の確認（撃ち方）: 白・的・地雷を置く場所（画面の外）。地雷は白と的の間で、爆発しても白には
## 届かないが、「巻きこまれそう」とみなす距離（2.5 マス）の中に置く。
const MINE_ORIGIN: Vector2 = Vector2(400.0, 9000.0)
const MINE_TARGET_OFFSET: Vector2 = Vector2(256.0, 0.0)
const MINE_OFFSET: Vector2 = Vector2(72.0, 0.0)
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]


## 弾が当たっても壊れない的。当たった回数を数える。
class DummyTarget:
	extends Tank

	var hits: int = 0

	func _ready() -> void:
		super()
		collision_layer = Constants.LAYER_PLAYER
		collision_mask = 0

	func take_hit() -> void:
		hits += 1


## 弾が当たっても壊れない味方（敵のなかま）。当たった回数を数える。
class DummyAlly:
	extends Tank

	var hits: int = 0

	func _ready() -> void:
		super()
		collision_layer = Constants.LAYER_ENEMY
		collision_mask = 0

	func take_hit() -> void:
		hits += 1


## 巡回で動かない白（消え方・撃ち方・弾のよけ方だけを測るため）。地雷も置かない。
class StillGhost:
	extends EnemyGhost

	func _patrol_step(_delta: float) -> void:
		pass


## 弾が当たっても壊れない白（画面で動かして、最後まで調べられるように）。
class SafeGhost:
	extends EnemyGhost

	func take_hit() -> void:
		pass


var _world: World = null
var _label: RichTextLabel = null
var _stage_number: int = 20
var _checking: bool = false
var _time: float = 0.0
var _dummy: DummyTarget = null
var _whites: Array[EnemyGhost] = []
var _max_speed: float = 0.0
var _min_tiles: float = INF
var _max_mines: int = 0
var _move_time: float = 0.0
var _retreat_time: float = 0.0
var _engine_ok_time: float = 0.0
var _hidden_time: float = 0.0
var _near_time: float = 0.0
var _probe_root: Node2D = null
var _hide_probe: EnemyGhost = null
var _hide_seconds: float = -1.0
var _reveal_probe: EnemyGhost = null
## 透明化を測る白が撃った弾を入れる所（測り終わるたびに、弾を消して撃ち直せるようにする）。
var _reveal_holder: Node2D = null
var _reveal_step: RevealStep = RevealStep.WAIT
var _reveal_step_time: float = 0.0
## 1発目を撃ってから2発目までの間、ずっと消えたままだったか。
var _first_stayed_hidden: bool = false
var _first_shots: int = 0
var _first_ok_shots: int = 0
## 1発目を撃ってから、2発目が撃てるようになるまでの秒数（撃つ間隔）。
var _shot_gap: float = -1.0
var _reveal_full_time: float = 0.0
var _reveal_time: float = 0.0
var _reveal_shots: int = 0
var _reveal_ok_shots: int = 0
var _far_probe: EnemyGhost = null
var _max_live_bullets: int = 0
var _bullet_tiles: float = 0.0
var _far_bullet: Bullet = null
var _far_bullet_last: Vector2 = Vector2.ZERO
var _dodge_round: int = 0
var _dodge_time: float = 0.0
var _dodge_probes: Array[Enemy] = []
var _dodge_survived: int = 0
var _spec_check: Check = Check.WAITING
var _ghost_check: Check = Check.WAITING
var _move_check: Check = Check.WAITING
var _track_check: Check = Check.WAITING
var _dodge_check: Check = Check.WAITING
var _ally_target: DummyTarget = null
var _ally_dummy: DummyAlly = null
var _ally_direct_shots: int = 0
var _ally_other_shots: int = 0
var _moving_ally_shots: int = 0
var _ally_check: Check = Check.WAITING
var _mine_near_time: float = 0.0
var _probe_mine: Mine = null
var _mine_shots_during: int = 0
var _mine_shots_after: int = 0
var _mine_check: Check = Check.WAITING


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	add_child(hud)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)
	_probe_root = Node2D.new()
	add_child(_probe_root)
	_start_probes()
	_start_dodge_round()
	_start_check()


func _process(_delta: float) -> void:
	if _world == null:
		return
	var head: String = "自動確認中 %.0f / %.0f 秒（自機の位置は壊れない的。画面の白も壊れない）" % [
			_time, CHECK_SECONDS]
	if not _checking:
		head = "STAGE %d  自機 %s  残りの敵 %d" % [_stage_number,
				"生存" if is_instance_valid(_world.player) else "撃破", _world.enemies_left]
	_label.text = ("%s ・ [1] 20面 ・ [R] やり直し\n"
			+ "性能 %s ・ 透明化 %s ・ 攻め守り %s ・ 濃い跡 %s ・ 回避率 %s ・ 味方 %s ・ 地雷 %s") % [
			head, CHECK_BBCODE[_spec_check], CHECK_BBCODE[_ghost_check],
			CHECK_BBCODE[_move_check], CHECK_BBCODE[_track_check],
			CHECK_BBCODE[_dodge_check], CHECK_BBCODE[_ally_check], CHECK_BBCODE[_mine_check]]


func _physics_process(delta: float) -> void:
	if _dodge_check == Check.WAITING:
		_dodge_time += delta
		if _dodge_time >= DODGE_ROUND_SECONDS:
			_finish_dodge_round()
	if not _checking:
		return
	_time += delta
	_watch_ghost_probes(delta)
	_max_live_bullets = maxi(_max_live_bullets, _far_probe.get("_live_bullets") as int)
	if is_instance_valid(_far_bullet) and not _far_bullet.is_queued_for_deletion():
		var moved: float = _far_bullet.position.distance_to(_far_bullet_last)
		if moved > 0.0:
			_bullet_tiles = moved / delta / float(Constants.TILE_SIZE)
		_far_bullet_last = _far_bullet.position
	for white: EnemyGhost in _whites:
		_max_speed = maxf(_max_speed, white.velocity.length())
		var tiles: float = (white.global_position.distance_to(_dummy.global_position)
				/ float(Constants.TILE_SIZE))
		_min_tiles = minf(_min_tiles, tiles)
		if tiles < NEAR_TILES:
			_near_time += delta
		_max_mines = maxi(_max_mines, white.get("_live_mines") as int)
		_move_time += delta
		if white.is_retreating():
			_retreat_time += delta
		if white.is_engine_low() == white.is_retreating():
			_engine_ok_time += delta
		if white.is_hidden():
			_hidden_time += delta
		if _is_near_old_mine(white.global_position):
			_mine_near_time += delta
	if _time >= CHECK_SECONDS:
		_finish_checks()


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo or _checking:
		return
	if PLAY_STAGES.has(key_event.physical_keycode):
		_start_play(PLAY_STAGES[key_event.physical_keycode])
	elif key_event.physical_keycode == KEY_R:
		_start_play(_stage_number)


## 専用の地形で、的と、壊れない白を四すみに置いて、動きの自動確認を始める。
func _start_check() -> void:
	_build_world(StageLoader.parse("\n".join(STAGE_LINES), "test_enemy_white"))
	_checking = true
	_dummy = _make_dummy()
	_dummy.position = _world.player.position
	# 消すまでの残りの1コマで、自機が同じ場所に置いた的とぶつかって押し出され、跡を残さないよう、先に止めておく
	# （自機どうしはぶつかるため。仕様書 8-1）。
	_world.player.process_mode = Node.PROCESS_MODE_DISABLED
	_world.player.queue_free()
	_world.add_child(_dummy)
	for cell: Vector2i in WHITE_CELLS:
		var white: EnemyGhost = _make_ghost(SafeGhost, WHITE_STATS)
		white.position = StageData.cell_to_position(cell)
		white.target = _dummy
		white.nav = _world.nav
		_world.add_child(white)
		_whites.append(white)


## 画面の外に、動かない白を3台置く。1台は的なし（撃たない）で、始まってから消えるまでの時間を測る。
## 1台も的なしで、ここから1発ずつ撃たせて、1発目では消えたまま・2発目で姿が出ることと、
## 撃つ間隔を測る。もう1台は遠くの的を撃たせて（くじは 100%）、同時弾数と弾の速さを測る。
func _start_probes() -> void:
	var stats: TankStats = WHITE_STATS.duplicate() as TankStats
	stats.aim_fire_rate = 1.0
	_hide_probe = _make_ghost(StillGhost, WHITE_STATS)
	_hide_probe.position = HIDE_ORIGIN
	_probe_root.add_child(_hide_probe)
	_reveal_holder = Node2D.new()
	_probe_root.add_child(_reveal_holder)
	_reveal_probe = _make_ghost(StillGhost, WHITE_STATS)
	_reveal_probe.position = REVEAL_ORIGIN
	_reveal_holder.add_child(_reveal_probe)
	var far_holder: Node2D = Node2D.new()
	_probe_root.add_child(far_holder)
	var far_target: DummyTarget = _make_dummy()
	far_target.position = FAR_ORIGIN + FAR_TARGET_OFFSET
	far_holder.add_child(far_target)
	_far_probe = _make_ghost(StillGhost, stats)
	_far_probe.position = FAR_ORIGIN
	_far_probe.target = far_target
	far_holder.child_entered_tree.connect(_on_far_child_entered)
	far_holder.add_child(_far_probe)
	_start_ally_probe(stats)
	_start_moving_ally_probe(stats)
	_start_mine_probe(stats)


## 味方の確認の場面を作る。動かない白（くじは 100%）の右に的、的のすぐ後ろに味方、上に壁を置く。
## 的へまっすぐ撃つと、外れた弾が味方に当たる。壁で跳ね返す線なら、味方のそばを通らない。
func _start_ally_probe(stats: TankStats) -> void:
	var holder: Node2D = Node2D.new()
	_probe_root.add_child(holder)
	var wall: StaticBody2D = StaticBody2D.new()
	wall.collision_layer = Constants.LAYER_WALL
	wall.collision_mask = 0
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = ALLY_WALL_SIZE
	var shape: CollisionShape2D = CollisionShape2D.new()
	shape.shape = rect
	wall.add_child(shape)
	wall.position = ALLY_ORIGIN + ALLY_WALL_OFFSET
	holder.add_child(wall)
	_ally_target = _make_dummy()
	_ally_target.position = ALLY_ORIGIN + ALLY_TARGET_OFFSET
	holder.add_child(_ally_target)
	var ally_node: Node = TANK_SCENE.instantiate()
	ally_node.set_script(DummyAlly)
	_ally_dummy = ally_node as DummyAlly
	_ally_dummy.stats = WHITE_STATS
	_ally_dummy.position = _ally_target.position + ALLY_BEHIND_OFFSET
	holder.add_child(_ally_dummy)
	var probe: EnemyGhost = _make_ghost(StillGhost, stats)
	probe.position = ALLY_ORIGIN
	probe.target = _ally_target
	holder.child_entered_tree.connect(_on_ally_child_entered)
	holder.add_child(probe)


## 味方の確認の白が撃った。的へまっすぐ撃った弾か、ほかの向きへ撃った弾かを数える。
func _on_ally_child_entered(node: Node) -> void:
	var bullet: Bullet = node as Bullet
	if bullet == null:
		return
	var off_deg: float = rad_to_deg(absf(angle_difference(
			bullet.direction.angle(), ALLY_TARGET_OFFSET.angle())))
	if off_deg <= ALLY_DIRECT_TOLERANCE_DEG:
		_ally_direct_shots += 1
	else:
		_ally_other_shots += 1


## 戦車の見た目と当たり判定はそのまま使い、スクリプトだけ差しかえて、白を作る。
func _make_ghost(script: Script, stats: TankStats) -> EnemyGhost:
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(script)
	var ghost: EnemyGhost = node as EnemyGhost
	ghost.stats = stats
	return ghost


func _make_dummy() -> DummyTarget:
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(DummyTarget)
	var dummy: DummyTarget = node as DummyTarget
	dummy.stats = PLAYER_STATS
	return dummy


## 透明化を測る2台を見る。撃たない白は、消えきった時刻を記録する。
## 撃つ白は、消えている間に1発目を撃たせ、撃てるようになりしだい2発目を撃たせる。
## 1発目から2発目までは消えたままか、2発目のあとの「はっきり見えている時間」と
## 「消えきるまでの時間」が合っているかを見る。測り終わったら弾を消して、くり返す。
func _watch_ghost_probes(delta: float) -> void:
	if _hide_seconds < 0.0 and _hide_probe.is_hidden():
		_hide_seconds = _time
	_reveal_step_time += delta
	match _reveal_step:
		RevealStep.WAIT:
			if (_reveal_probe.is_hidden() and _reveal_step_time >= REVEAL_REST_SECONDS
					and _reveal_probe.try_fire()):
				_first_stayed_hidden = true
				_set_reveal_step(RevealStep.FIRST)
		RevealStep.FIRST:
			if not _reveal_probe.is_hidden():
				_first_stayed_hidden = false
			if _reveal_probe.try_fire():
				_shot_gap = _reveal_step_time
				_first_shots += 1
				if _first_stayed_hidden:
					_first_ok_shots += 1
				_reveal_full_time = 0.0
				_reveal_time = 0.0
				_set_reveal_step(RevealStep.LAST)
		RevealStep.LAST:
			if not _reveal_probe.is_hidden():
				_reveal_time += delta
				if is_equal_approx(_reveal_probe.modulate.a, 1.0):
					_reveal_full_time += delta
				return
			_reveal_shots += 1
			if (absf(_reveal_full_time - EXPECTED_REVEAL_FULL_SECONDS) <= GHOST_TOLERANCE_SECONDS
					and absf(_reveal_time - EXPECTED_REVEAL_SECONDS) <= GHOST_TOLERANCE_SECONDS):
				_reveal_ok_shots += 1
			for child: Node in _reveal_holder.get_children():
				if child is Bullet:
					child.queue_free()
			_set_reveal_step(RevealStep.WAIT)


func _set_reveal_step(step: RevealStep) -> void:
	_reveal_step = step
	_reveal_step_time = 0.0


func _on_far_child_entered(node: Node) -> void:
	var bullet: Bullet = node as Bullet
	if bullet != null and _far_bullet == null:
		_far_bullet = bullet
		_far_bullet_last = bullet.position


func _start_play(stage_number: int) -> void:
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(stage_number))
	if data == null:
		return
	_stage_number = stage_number
	_checking = false
	_build_world(data)


func _build_world(data: StageData) -> void:
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_world = World.new()
	add_child(_world)
	_world.build(data)


## 回避率を測る1回ぶん。動かない白を並べ、1台に1発ずつ、まっすぐ当たる弾を撃ちこむ。
func _start_dodge_round() -> void:
	_dodge_time = 0.0
	_dodge_probes.clear()
	for i: int in DODGE_PROBES:
		var enemy: Enemy = _make_ghost(StillGhost, WHITE_STATS)
		enemy.position = DODGE_ORIGIN + Vector2(0.0, DODGE_SPACING * float(i))
		_probe_root.add_child(enemy)
		_dodge_probes.append(enemy)
		var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
		bullet.setup(enemy.position + DODGE_BULLET_OFFSET
				+ Vector2(0.0, randf_range(-DODGE_BULLET_SPREAD, DODGE_BULLET_SPREAD)), Vector2.RIGHT)
		_probe_root.add_child(bullet)


func _finish_dodge_round() -> void:
	for enemy: Enemy in _dodge_probes:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			_dodge_survived += 1
			enemy.queue_free()
	_dodge_probes.clear()
	_dodge_round += 1
	if _dodge_round < DODGE_ROUNDS:
		_start_dodge_round()
		return
	var ratio: float = float(_dodge_survived) / float(DODGE_PROBES * DODGE_ROUNDS)
	_dodge_check = Check.OK if ratio >= DODGE_MIN_RATIO and ratio <= DODGE_MAX_RATIO else Check.NG


## 画面の白が残した跡の数（頂点の数）。濃い跡と、ふつうの跡。
func _track_counts() -> Vector2i:
	var decals: FloorDecals = _world.get_node_or_null(FloorDecals.NODE_NAME) as FloorDecals
	if decals == null:
		return Vector2i.ZERO
	return Vector2i((decals.get("_dark_track_points") as PackedVector2Array).size(),
			(decals.get("_track_points") as PackedVector2Array).size())


func _spec_text() -> String:
	return "自機の %.2f 倍・同時 %d 発・撃つ間隔 %.2f 秒・弾 %.2f マス/秒・地雷 最大 %d 個" % [
			_max_speed / PLAYER_STATS.move_speed, _max_live_bullets, _shot_gap, _bullet_tiles,
			_max_mines]


func _ghost_text() -> String:
	return "%.2f 秒で消えた・1発目で消えたまま %d/%d・2発目で見えた %d/%d・画面の白が消えていた時間 %.0f%%" % [
			_hide_seconds, _first_ok_shots, _first_shots, _reveal_ok_shots, _reveal_shots,
			_hidden_time * 100.0 / maxf(_move_time, 0.001)]


func _move_text() -> String:
	return "後退 %.0f%%・音が合っている %.1f%%・的まで最短 %.1f マス・%.1f マスより近い時間 %.1f%%" % [
			_retreat_time * 100.0 / maxf(_move_time, 0.001),
			_engine_ok_time * 100.0 / maxf(_move_time, 0.001), _min_tiles if _min_tiles < INF else 0.0,
			NEAR_TILES, _near_time * 100.0 / maxf(_move_time, 0.001)]


func _track_text() -> String:
	var counts: Vector2i = _track_counts()
	return "濃い跡 %d・ふつうの跡 %d" % [counts.x, counts.y]


func _dodge_text() -> String:
	var total: int = DODGE_PROBES * maxi(_dodge_round, 1)
	return "%d/%d = %.0f%%・データ %.0f%%" % [_dodge_survived, total,
			float(_dodge_survived) * 100.0 / float(total), WHITE_STATS.dodge_rate * 100.0]


## 味方の確認（動く味方）の場面を作る。動かない白（くじは 100%）の右に的を置き、その間の線へ
## 向かって動いている味方を置く。
func _start_moving_ally_probe(stats: TankStats) -> void:
	var holder: Node2D = Node2D.new()
	_probe_root.add_child(holder)
	var moving_target: DummyTarget = _make_dummy()
	moving_target.position = MOVING_ORIGIN + MOVING_TARGET_OFFSET
	holder.add_child(moving_target)
	var ally_node: Node = TANK_SCENE.instantiate()
	ally_node.set_script(DummyAlly)
	var ally: DummyAlly = ally_node as DummyAlly
	ally.stats = WHITE_STATS
	ally.position = MOVING_ORIGIN + MOVING_ALLY_OFFSET
	ally.velocity = MOVING_ALLY_VELOCITY
	holder.add_child(ally)
	var probe: EnemyGhost = _make_ghost(StillGhost, stats)
	probe.position = MOVING_ORIGIN
	probe.target = moving_target
	holder.child_entered_tree.connect(_on_moving_ally_child_entered)
	holder.add_child(probe)


func _on_moving_ally_child_entered(node: Node) -> void:
	if node is Bullet:
		_moving_ally_shots += 1


## 地雷の確認（撃ち方）の場面を作る。動かない白（くじは 100%）の右に的を置き、その間の、
## 白のすぐ前に地雷を置く。的へ撃つと、弾が地雷に当たって爆発する。
func _start_mine_probe(stats: TankStats) -> void:
	var holder: Node2D = Node2D.new()
	_probe_root.add_child(holder)
	var mine_target: DummyTarget = _make_dummy()
	mine_target.position = MINE_ORIGIN + MINE_TARGET_OFFSET
	holder.add_child(mine_target)
	var probe: EnemyGhost = _make_ghost(StillGhost, stats)
	probe.position = MINE_ORIGIN
	probe.target = mine_target
	holder.add_child(probe)
	# 地雷は、白をツリーに入れてから作る（「敵が置いた地雷」かどうかを、置いた戦車の当たり判定で決めるため）。
	_probe_mine = MINE_SCENE.instantiate() as Mine
	_probe_mine.position = MINE_ORIGIN + MINE_OFFSET
	_probe_mine.setup(probe)
	holder.add_child(_probe_mine)
	holder.child_entered_tree.connect(_on_mine_child_entered)


## 地雷の確認の白が撃った。地雷がまだある間に撃った弾か、無くなってから撃った弾かを数える。
func _on_mine_child_entered(node: Node) -> void:
	if not (node is Bullet):
		return
	if is_instance_valid(_probe_mine) and not _probe_mine.is_queued_for_deletion():
		_mine_shots_during += 1
	else:
		_mine_shots_after += 1


## point が、置いてから MINE_OLD_SECONDS より古い敵の地雷の、爆風の円の中か。
func _is_near_old_mine(point: Vector2) -> bool:
	for node: Node in get_tree().get_nodes_in_group(Mine.GROUP):
		var mine: Mine = node as Mine
		if mine == null or mine.is_queued_for_deletion() or not mine.placed_by_enemy:
			continue
		if ((mine.get("_elapsed") as float) >= MINE_OLD_SECONDS
				and mine.global_position.distance_to(point) < MINE_REACH):
			return true
	return false


func _mine_text() -> String:
	return "古い地雷の爆風の円の中にいた時間 %.1f%%・地雷ごしに撃った %d 発・地雷が消えてから撃った %d 発" % [
			_mine_near_time * 100.0 / maxf(_move_time, 0.001), _mine_shots_during, _mine_shots_after]


func _ally_text() -> String:
	return ("まっすぐ撃った %d 発・別の線で撃った %d 発・的に当たった %d 回・味方に当たった %d 回"
			+ "・動く味方の前へ撃った %d 発") % [
			_ally_direct_shots, _ally_other_shots, _ally_target.hits, _ally_dummy.hits,
			_moving_ally_shots]


func _finish_checks() -> void:
	_spec_check = Check.OK if (absf(_max_speed / PLAYER_STATS.move_speed - EXPECTED_SPEED_RATIO)
			<= SPEED_TOLERANCE and _max_live_bullets == EXPECTED_MAX_BULLETS
			and WHITE_STATS.max_bullets == EXPECTED_MAX_BULLETS
			and absf(_shot_gap - EXPECTED_FIRE_INTERVAL) <= FIRE_INTERVAL_TOLERANCE
			and absf(_bullet_tiles - EXPECTED_BULLET_TILES) <= BULLET_TOLERANCE_TILES
			and _max_mines >= 1 and _max_mines <= EXPECTED_MAX_MINES
			and WHITE_STATS.max_mines == EXPECTED_MAX_MINES
			and is_equal_approx(WHITE_STATS.aim_fire_rate, EXPECTED_AIM_FIRE_RATE)) else Check.NG
	_ghost_check = Check.OK if (absf(_hide_seconds - EXPECTED_HIDE_SECONDS) <= GHOST_TOLERANCE_SECONDS
			and _first_shots > 0 and _first_ok_shots == _first_shots
			and _reveal_shots > 0 and _reveal_ok_shots == _reveal_shots) else Check.NG
	var retreat_ratio: float = _retreat_time / maxf(_move_time, 0.001)
	_move_check = Check.OK if (retreat_ratio >= RETREAT_MIN_RATIO and retreat_ratio <= RETREAT_MAX_RATIO
			and _engine_ok_time >= _move_time * ENGINE_MIN_RATIO
			and _near_time <= _move_time * NEAR_MAX_RATIO
			and _min_tiles <= APPROACH_MAX_TILES) else Check.NG
	var counts: Vector2i = _track_counts()
	# 的は動かないので、跡を残すのは白だけ。ぜんぶ濃い跡になっているはず。
	_track_check = Check.OK if counts.x > 0 and counts.y == 0 else Check.NG
	_ally_check = Check.OK if (_ally_direct_shots == 0 and _ally_other_shots > 0
			and _ally_target.hits > 0 and _ally_dummy.hits == 0
			and _moving_ally_shots == 0) else Check.NG
	_mine_check = Check.OK if (_mine_near_time <= _move_time * MINE_NEAR_MAX_RATIO
			and _mine_shots_during == 0 and _mine_shots_after > 0) else Check.NG
	print(("白の確認: 性能 %s（%s） / 透明化 %s（%s） / 攻め守り %s（%s） / 濃い跡 %s（%s）"
			+ " / 回避率 %s（%s） / 味方 %s（%s） / 地雷 %s（%s）") % [
			CHECK_PLAIN[_spec_check], _spec_text(), CHECK_PLAIN[_ghost_check], _ghost_text(),
			CHECK_PLAIN[_move_check], _move_text(), CHECK_PLAIN[_track_check], _track_text(),
			CHECK_PLAIN[_dodge_check], _dodge_text(), CHECK_PLAIN[_ally_check], _ally_text(),
			CHECK_PLAIN[_mine_check], _mine_text()])
	for child: Node in _probe_root.get_children():
		child.queue_free()
	_whites.clear()
	_start_play(20)
