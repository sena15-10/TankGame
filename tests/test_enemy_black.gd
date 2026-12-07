extends Node2D
## 黒（エース）の確認用。[1] 19面 ・ [2] 20面、R キーで同じ面をやり直す。
## 始まると、まず 30 秒かけて自動で調べる（自機の位置には当たっても壊れない的を置く）:
## ・性能: 自機の 1.5 倍で動く・同時に2発まで・1発撃ってから次まで 1.5 秒・弾は 10.6 マス/秒
## ・距離: 画面の黒（弾が当たっても壊れない）が、的に近づきすぎず、8マスくらいの距離を保って回る
## ・地雷: 画面の黒が地雷を置く（同時に2個まで）
## ・後退: 画面の黒（2台）が、ときどき（くじ 25%）的から離れるほうへ下がり、下がる間も撃つ
## ・先読み: 画面の外で、動く的に対して、的のいまの場所ではなく、動く先（6割）を狙って撃つ
## ・回避率: 画面の外で、まっすぐ飛んでくる弾を、データの率（60%）でよける
## ・味方を撃たない: 画面の外で、的の後ろ（弾の通り道のすぐ横）に味方がいる間は撃たず、いなくなると撃つ
## 調べ終わったら、19面を本物の自機で遊べるようにする。

enum Check { WAITING, OK, NG }

## 柱がいくつかある広い地形。的（P）はまん中、黒は右上と左下から出発する。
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
const BLACK_STATS: TankStats = preload("res://data/enemy_black_stats.tres")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const BLACK_CELL: Vector2i = Vector2i(23, 2)
## 後退のくじを引く回数を増やすために置く、2台目の黒の場所（距離・速さ・地雷は1台目だけで測る）。
const SECOND_BLACK_CELL: Vector2i = Vector2i(2, 15)
const PLAY_STAGES: Dictionary[Key, int] = {KEY_1: 19, KEY_2: 20}
const CHECK_SECONDS: float = 30.0
## 仕様書の値: 黒は自機の 1.5 倍の速さ、同時に2発、1発撃ってから次まで 1.5 秒、
## 高速弾 10.6 マス/秒（青より少し遅い）、地雷2個。
const EXPECTED_SPEED_RATIO: float = 1.5
const SPEED_TOLERANCE: float = 0.02
const EXPECTED_MAX_BULLETS: int = 2
## 撃つ間隔は、遠くの的を撃ち続ける黒の「撃ってから次を撃つまで」のいちばん短いもので確かめる。
## 撃つのはフレームの区切りなので、1フレーム（1/60 秒）ぶんずれて見えることがある（FIRE_INTERVAL_TOLERANCE）。
## また、撃つかどうかのくじは 0.25 秒ごとなので、間隔が空いてから次のくじまで少し待つことがある
## （FIRE_INTERVAL_MAX_EXTRA。いちばん短い間隔が、これより長ければ NG）。
const EXPECTED_FIRE_INTERVAL: float = 1.5
const FIRE_INTERVAL_TOLERANCE: float = 0.02
const FIRE_INTERVAL_MAX_EXTRA: float = 0.3
const EXPECTED_BULLET_TILES: float = 10.6
const BULLET_TOLERANCE_TILES: float = 0.05
const EXPECTED_MAX_MINES: int = 2
## 距離: 的の近く（approach_distance_tiles マス）に着いたあと、的からの距離がこの範囲（マス）に
## 入っているフレームの割合が KEEP_MIN_RATIO 以上なら「距離を保っている」とみなす。
const KEEP_MIN_TILES: float = 6.0
const KEEP_MAX_TILES: float = 10.5
const KEEP_MIN_RATIO: float = 0.9
## 後退: 下がり始めてから、的との距離がこのマス数以上増えたら「下がった」とみなす（茶と同じ）。
const RETREAT_MIN_GAIN_TILES: float = 1.0
## 先読み: 動く的は、黒からこの距離（px）の所を、自機と同じ速さで、この幅（px）を上下に往復する。
const LEAD_TARGET_OFFSET: Vector2 = Vector2(256.0, 0.0)
const LEAD_TARGET_RANGE: float = 300.0
## 的が折り返してからこの秒数の間に撃った弾は数えない（砲台を向け直している途中のため）。
const LEAD_SETTLE_SECONDS: float = 1.0
## 撃った向きと、「6割先読みした場所」への向きの差が、この角度（度）以内なら合っているとみなす
## （撃つときの砲台の向きの許し幅が 5 度あるため）。
const LEAD_TOLERANCE_DEG: float = 6.0
## 数えた弾のうち、この割合以上が合っていれば OK。
const LEAD_MIN_RATIO: float = 0.8
## 回避率: 1回に並べる黒の数、くり返す回数、1回の長さ（秒）、合格の範囲（データの率 60% のまわり）。
const DODGE_PROBES: int = 20
const DODGE_ROUNDS: int = 3
const DODGE_ROUND_SECONDS: float = 2.6
const DODGE_MIN_RATIO: float = 0.4
const DODGE_MAX_RATIO: float = 0.8
const DODGE_ORIGIN: Vector2 = Vector2(600.0, 5000.0)
const DODGE_SPACING: float = 90.0
const DODGE_BULLET_OFFSET: Vector2 = Vector2(-260.0, 0.0)
const DODGE_BULLET_SPREAD: float = 10.0
## 味方を撃たない: 黒を置く場所（画面の外）、的までの向きと距離、的から見た味方の場所。
## 味方は的の後ろで、弾の通り道から少し横（弾がそのまま通っても当たらないが、調べる幅には入る所）に置く。
const ALLY_ORIGIN: Vector2 = Vector2(400.0, 2000.0)
const ALLY_TARGET_OFFSET: Vector2 = Vector2(256.0, 0.0)
const ALLY_OFFSET_FROM_TARGET: Vector2 = Vector2(200.0, 25.0)
## 味方を置いておく時間（秒）。この間は1発も撃たず、どかしたあとは撃つことを確かめる。
const ALLY_SECONDS: float = 15.0
## 先読みと同時弾数を測る黒を置く場所（画面の外）。
const LEAD_ORIGIN: Vector2 = Vector2(400.0, 3000.0)
const FAR_ORIGIN: Vector2 = Vector2(400.0, 4000.0)
## 的は、黒が狙える長さ（1000 px）の中で、弾が2発たまるくらい遠くに置く（900 px 先なので、弾は
## 2.5 秒ほど飛ぶ。1.5 秒おきに撃つと、2発目を撃つときに1発目がまだ飛んでいる）。
const FAR_TARGET_OFFSET: Vector2 = Vector2(900.0, 0.0)
## 先読みを測る黒の弾は、黒からこの距離（px）より遠くへ行ったら消す（画面の外には壁が無く、
## 外れた弾が消えないままだと、同時弾数がいっぱいになって次を撃てなくなるため）。
const LEAD_BULLET_LIMIT: float = 500.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 62.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]


## 弾が当たっても壊れない的。move_velocity を入れると、その速さで動く（黒が先読みに使う velocity も入る）。
class DummyTarget:
	extends Tank

	var move_velocity: Vector2 = Vector2.ZERO

	func _ready() -> void:
		super()
		collision_layer = Constants.LAYER_PLAYER
		collision_mask = 0

	func _physics_process(delta: float) -> void:
		velocity = move_velocity
		position += move_velocity * delta

	func take_hit() -> void:
		pass


## 弾が当たっても壊れない、動かない味方（敵の戦車と同じ当たり判定）。
class DummyAlly:
	extends Tank

	func _ready() -> void:
		super()
		collision_layer = Constants.LAYER_ENEMY
		collision_mask = 0

	func take_hit() -> void:
		pass


## 巡回で動かない黒（撃ち方と、弾のよけ方だけを測るため）。
class StillAce:
	extends EnemyAce

	func _patrol_step(_delta: float) -> void:
		pass


## 弾が当たっても壊れない黒（画面で動かして、最後まで調べられるように）。
class SafeAce:
	extends EnemyAce

	func take_hit() -> void:
		pass


var _world: World = null
var _label: RichTextLabel = null
var _stage_number: int = 19
var _checking: bool = false
var _time: float = 0.0
var _dummy: DummyTarget = null
var _black: EnemyAce = null
## 画面の黒2台（後退を見る）。先頭は _black。
var _screen_blacks: Array[EnemyAce] = []
## 後退の記録: 下がっていたフレーム数、黒を見たフレーム数、下がり始めたときの的との距離（マス）、
## 下がって増えた距離のいちばん大きいもの（マス）、下がっている間に撃った弾の数。
var _retreat_frames: int = 0
var _watch_frames: int = 0
var _retreat_start_tiles: Array[float] = []
var _retreat_max_gain: float = 0.0
var _retreat_shots: int = 0
var _last_live_bullets: Array[int] = []
var _max_speed: float = 0.0
var _min_tiles: float = INF
var _keep_frames: int = 0
var _keep_ok_frames: int = 0
var _max_mines: int = 0
var _probe_root: Node2D = null
var _lead_probe: EnemyAce = null
var _lead_target: DummyTarget = null
var _lead_holder: Node2D = null
var _lead_turn_time: float = 0.0
var _lead_shots: int = 0
var _lead_ok_shots: int = 0
var _lead_angle_total: float = 0.0
var _far_probe: EnemyAce = null
var _max_live_bullets: int = 0
var _bullet_tiles: float = 0.0
var _far_bullet: Bullet = null
var _far_bullet_last: Vector2 = Vector2.ZERO
## 遠くの的を撃つ黒が、前に撃った時刻（_time。まだ撃っていなければ負）と、撃つ間隔のいちばん短いもの（秒）。
var _last_far_shot_time: float = -1.0
var _min_fire_interval: float = INF
var _ally: DummyAlly = null
var _ally_shots_blocked: int = 0
var _ally_shots_free: int = 0
var _dodge_round: int = 0
var _dodge_time: float = 0.0
var _dodge_probes: Array[Enemy] = []
var _dodge_survived: int = 0
var _spec_check: Check = Check.WAITING
var _keep_check: Check = Check.WAITING
var _mine_check: Check = Check.WAITING
var _lead_check: Check = Check.WAITING
var _dodge_check: Check = Check.WAITING
var _ally_check: Check = Check.WAITING
var _retreat_check: Check = Check.WAITING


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
	get_tree().node_added.connect(_on_node_added)
	_start_probes()
	_start_dodge_round()
	_start_check()


func _process(_delta: float) -> void:
	if _world == null:
		return
	var head: String = "自動確認中 %.0f / %.0f 秒（自機の位置は壊れない的。画面の黒も壊れない）" % [
			_time, CHECK_SECONDS]
	if not _checking:
		head = "STAGE %d  自機 %s  残りの敵 %d" % [_stage_number,
				"生存" if is_instance_valid(_world.player) else "撃破", _world.enemies_left]
	_label.text = ("%s ・ [1] 19面 ・ [2] 20面 ・ [R] やり直し\n"
			+ "性能 %s 距離 %s 地雷 %s 先読み %s（%s） 回避率 %s（%s） 味方を撃たない %s（%s） 後退 %s（%s）") % [
			head, CHECK_BBCODE[_spec_check], CHECK_BBCODE[_keep_check], CHECK_BBCODE[_mine_check],
			CHECK_BBCODE[_lead_check], _lead_text(), CHECK_BBCODE[_dodge_check], _dodge_text(),
			CHECK_BBCODE[_ally_check], _ally_text(), CHECK_BBCODE[_retreat_check], _retreat_text()]


func _physics_process(delta: float) -> void:
	if _dodge_check == Check.WAITING:
		_dodge_time += delta
		if _dodge_time >= DODGE_ROUND_SECONDS:
			_finish_dodge_round()
	if not _checking:
		return
	_time += delta
	_move_lead_target()
	if _time >= ALLY_SECONDS and is_instance_valid(_ally):
		_ally.queue_free()
		_ally = null
	_max_live_bullets = maxi(_max_live_bullets, _far_probe.get("_live_bullets") as int)
	if is_instance_valid(_far_bullet) and not _far_bullet.is_queued_for_deletion():
		var moved: float = _far_bullet.position.distance_to(_far_bullet_last)
		if moved > 0.0:
			_bullet_tiles = moved / delta / float(Constants.TILE_SIZE)
		_far_bullet_last = _far_bullet.position
	var tiles: float = _black.global_position.distance_to(_dummy.global_position) \
			/ float(Constants.TILE_SIZE)
	_max_speed = maxf(_max_speed, _black.velocity.length())
	_min_tiles = minf(_min_tiles, tiles)
	# 距離を保つのは、的の近くで近づくのをやめている間だけ数える（下がっている間と、下がったあと
	# また近づいてくる間は、離れていてよい）。
	if not _black.is_retreating() and _black.get("_holding_distance") as bool:
		_keep_frames += 1
		if tiles >= KEEP_MIN_TILES and tiles <= KEEP_MAX_TILES:
			_keep_ok_frames += 1
	# 地雷は、1台目の黒が置いて、まだ爆発していない数を数える（2台目の地雷は数えない）。
	_max_mines = maxi(_max_mines, _black.get("_live_mines") as int)
	for index: int in _screen_blacks.size():
		_watch_retreat(index)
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


## 専用の地形で、的と、壊れない黒1台を置いて、動きの自動確認を始める。
func _start_check() -> void:
	_build_world(StageLoader.parse("\n".join(STAGE_LINES), "test_enemy_black"))
	_checking = true
	_dummy = _make_dummy()
	_dummy.position = _world.player.position
	_world.player.queue_free()
	_world.add_child(_dummy)
	for cell: Vector2i in [BLACK_CELL, SECOND_BLACK_CELL]:
		var black: EnemyAce = _make_ace(SafeAce, BLACK_STATS)
		black.position = StageData.cell_to_position(cell)
		black.target = _dummy
		black.nav = _world.nav
		_world.add_child(black)
		_screen_blacks.append(black)
		_retreat_start_tiles.append(-1.0)
		_last_live_bullets.append(0)
	_black = _screen_blacks[0]


## 画面の外に、動かない黒を3台置く。1台は動く的を撃たせて先読みを測り、
## もう1台は遠くの的を撃たせて、同時弾数と弾の速さを測る。3台目は、的の後ろに味方を置いて、
## 味方がいる間は撃たないことを確かめる。どれも、くじは 100% にする。
func _start_probes() -> void:
	var stats: TankStats = BLACK_STATS.duplicate() as TankStats
	stats.aim_fire_rate = 1.0
	var lead_holder: Node2D = Node2D.new()
	_probe_root.add_child(lead_holder)
	_lead_holder = lead_holder
	_lead_target = _make_dummy()
	_lead_target.position = LEAD_ORIGIN + LEAD_TARGET_OFFSET
	_lead_target.move_velocity = Vector2(0.0, PLAYER_STATS.move_speed)
	lead_holder.add_child(_lead_target)
	_lead_probe = _make_ace(StillAce, stats)
	_lead_probe.position = LEAD_ORIGIN
	_lead_probe.target = _lead_target
	lead_holder.child_entered_tree.connect(_on_lead_child_entered)
	lead_holder.add_child(_lead_probe)
	var far_holder: Node2D = Node2D.new()
	_probe_root.add_child(far_holder)
	var far_target: DummyTarget = _make_dummy()
	far_target.position = FAR_ORIGIN + FAR_TARGET_OFFSET
	far_holder.add_child(far_target)
	_far_probe = _make_ace(StillAce, stats)
	_far_probe.position = FAR_ORIGIN
	_far_probe.target = far_target
	far_holder.child_entered_tree.connect(_on_far_child_entered)
	far_holder.add_child(_far_probe)


	# 味方を撃たないかを測る組。的の後ろに味方を置く。
	var ally_holder: Node2D = Node2D.new()
	_probe_root.add_child(ally_holder)
	var ally_target: DummyTarget = _make_dummy()
	ally_target.position = ALLY_ORIGIN + ALLY_TARGET_OFFSET
	ally_holder.add_child(ally_target)
	var ally_node: Node = TANK_SCENE.instantiate()
	ally_node.set_script(DummyAlly)
	_ally = ally_node as DummyAlly
	_ally.stats = BLACK_STATS
	_ally.position = ally_target.position + ALLY_OFFSET_FROM_TARGET
	ally_holder.add_child(_ally)
	var ally_probe: EnemyAce = _make_ace(StillAce, stats)
	ally_probe.position = ALLY_ORIGIN
	ally_probe.target = ally_target
	ally_holder.child_entered_tree.connect(_on_ally_child_entered)
	ally_holder.add_child(ally_probe)


## 戦車の見た目と当たり判定はそのまま使い、スクリプトだけ差しかえて、黒を作る。
func _make_ace(script: Script, stats: TankStats) -> EnemyAce:
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(script)
	var ace: EnemyAce = node as EnemyAce
	ace.stats = stats
	return ace


func _make_dummy() -> DummyTarget:
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(DummyTarget)
	var dummy: DummyTarget = node as DummyTarget
	dummy.stats = PLAYER_STATS
	return dummy


## 先読みを測る的を、上下に往復させる。遠くへ行った弾は消す。
func _move_lead_target() -> void:
	var offset: float = _lead_target.position.y - LEAD_ORIGIN.y
	if absf(offset) > LEAD_TARGET_RANGE and signf(offset) == signf(_lead_target.move_velocity.y):
		_lead_target.move_velocity = -_lead_target.move_velocity
		_lead_turn_time = _time
	for child: Node in _lead_holder.get_children():
		var bullet: Bullet = child as Bullet
		if bullet != null and bullet.position.distance_to(LEAD_ORIGIN) > LEAD_BULLET_LIMIT:
			bullet.queue_free()


## 先読みを測る黒が撃った。撃った向きが、「6割先読みした場所」への向きと合っているかを見る。
func _on_lead_child_entered(node: Node) -> void:
	var bullet: Bullet = node as Bullet
	if bullet == null or not _checking or _time - _lead_turn_time < LEAD_SETTLE_SECONDS:
		return
	var origin: Vector2 = _lead_probe.global_position
	var now_angle: float = (_lead_target.global_position - origin).angle()
	var lead_angle: float = (_lead_probe.get_lead_point() - origin).angle()
	_lead_shots += 1
	# 的のいまの場所より、どれだけ先（動く向きの側）を撃ったか（度）。
	_lead_angle_total += rad_to_deg(angle_difference(now_angle, bullet.direction.angle())) \
			* signf(angle_difference(now_angle, lead_angle))
	if absf(angle_difference(bullet.direction.angle(), lead_angle)) <= deg_to_rad(LEAD_TOLERANCE_DEG):
		_lead_ok_shots += 1


## 味方を撃たないかを測る黒が撃った。味方がいる間の弾と、どかしたあとの弾を分けて数える。
func _on_ally_child_entered(node: Node) -> void:
	if not (node is Bullet) or not _checking:
		return
	if is_instance_valid(_ally):
		_ally_shots_blocked += 1
	else:
		_ally_shots_free += 1


## 遠くの的を撃つ黒が撃った。弾の速さを測る1発目を覚え、撃つ間隔のいちばん短いものを記録する。
func _on_far_child_entered(node: Node) -> void:
	var bullet: Bullet = node as Bullet
	if bullet == null:
		return
	if _far_bullet == null:
		_far_bullet = bullet
		_far_bullet_last = bullet.position
	# _time は自動の確認の間だけ進むので、間隔もその間だけ測る。
	if not _checking:
		return
	if _last_far_shot_time >= 0.0:
		_min_fire_interval = minf(_min_fire_interval, _time - _last_far_shot_time)
	_last_far_shot_time = _time


## 画面の外に置く戦車は、戦車のグループ（Tank.GROUP）から外す。画面の黒が後退のくじで
## 下がる先の味方を選ぶとき、道の無い画面の外の戦車を選ばないようにする（本物の面と同じ条件にする）。
## 画面の外の測定は、当たり判定で味方を見つけるので、グループから外しても変わらない。
## グループには Tank._ready で入るので、_ready が終わってから外す。
func _on_node_added(node: Node) -> void:
	if node is Tank and _probe_root.is_ancestor_of(node):
		node.ready.connect(node.remove_from_group.bind(Tank.GROUP), CONNECT_ONE_SHOT)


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


## 回避率を測る1回ぶん。動かない黒を並べ、1台に1発ずつ、まっすぐ当たる弾を撃ちこむ。
func _start_dodge_round() -> void:
	_dodge_time = 0.0
	_dodge_probes.clear()
	for i: int in DODGE_PROBES:
		var enemy: Enemy = _make_ace(StillAce, BLACK_STATS)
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


func _spec_text() -> String:
	return "自機の %.2f 倍・同時 %d 発・間隔 %.2f 秒・弾 %.2f マス/秒" % [
			_max_speed / PLAYER_STATS.move_speed, _max_live_bullets,
			_min_fire_interval if _min_fire_interval < INF else 0.0, _bullet_tiles]


func _keep_text() -> String:
	return "最短 %.1f マス・範囲内 %.0f%%" % [_min_tiles if _min_tiles < INF else 0.0,
			float(_keep_ok_frames) * 100.0 / float(maxi(_keep_frames, 1))]


## 画面の黒が下がっているかを見て、下がり始めてから的との距離がどれだけ増えたかと、
## 下がっている間に撃った弾の数を記録する。
func _watch_retreat(index: int) -> void:
	var black: EnemyAce = _screen_blacks[index]
	var tiles: float = black.global_position.distance_to(_dummy.global_position) \
			/ float(Constants.TILE_SIZE)
	var live: int = black.get("_live_bullets") as int
	_watch_frames += 1
	if black.is_retreating():
		_retreat_frames += 1
		if _retreat_start_tiles[index] < 0.0:
			_retreat_start_tiles[index] = tiles
		_retreat_max_gain = maxf(_retreat_max_gain, tiles - _retreat_start_tiles[index])
		# 飛んでいる弾が増えたら、撃ったところ。
		if live > _last_live_bullets[index]:
			_retreat_shots += live - _last_live_bullets[index]
	else:
		_retreat_start_tiles[index] = -1.0
	_last_live_bullets[index] = live


func _retreat_text() -> String:
	return "後退の時間 %.0f%%・下がった距離 %.1f マス・下がる間に %d 発" % [
			float(_retreat_frames) * 100.0 / float(maxi(_watch_frames, 1)), _retreat_max_gain,
			_retreat_shots]


func _mine_text() -> String:
	return "同時に最大 %d 個" % _max_mines


func _lead_text() -> String:
	return "合っている弾 %d/%d・的のいまの場所より平均 %.1f 度先" % [
			_lead_ok_shots, _lead_shots, _lead_angle_total / float(maxi(_lead_shots, 1))]


func _ally_text() -> String:
	return "味方がいる間 %d 発・どかしたあと %d 発" % [_ally_shots_blocked, _ally_shots_free]


func _dodge_text() -> String:
	var total: int = DODGE_PROBES * maxi(_dodge_round, 1)
	return "%d/%d = %.0f%%・データ %.0f%%" % [_dodge_survived, total,
			float(_dodge_survived) * 100.0 / float(total), BLACK_STATS.dodge_rate * 100.0]


func _finish_checks() -> void:
	_spec_check = Check.OK if (absf(_max_speed / PLAYER_STATS.move_speed - EXPECTED_SPEED_RATIO)
			<= SPEED_TOLERANCE and _max_live_bullets == EXPECTED_MAX_BULLETS
			and BLACK_STATS.max_bullets == EXPECTED_MAX_BULLETS
			and is_equal_approx(BLACK_STATS.fire_interval, EXPECTED_FIRE_INTERVAL)
			and _min_fire_interval >= EXPECTED_FIRE_INTERVAL - FIRE_INTERVAL_TOLERANCE
			and _min_fire_interval <= EXPECTED_FIRE_INTERVAL + FIRE_INTERVAL_MAX_EXTRA
			and absf(_bullet_tiles - EXPECTED_BULLET_TILES) <= BULLET_TOLERANCE_TILES) else Check.NG
	_keep_check = Check.OK if (_keep_frames > 0 and _min_tiles >= KEEP_MIN_TILES
			and float(_keep_ok_frames) >= float(_keep_frames) * KEEP_MIN_RATIO) else Check.NG
	_mine_check = Check.OK if (_max_mines >= 1 and _max_mines <= EXPECTED_MAX_MINES
			and BLACK_STATS.max_mines == EXPECTED_MAX_MINES) else Check.NG
	_lead_check = Check.OK if (_lead_shots > 0 and _lead_angle_total > 0.0
			and float(_lead_ok_shots) >= float(_lead_shots) * LEAD_MIN_RATIO) else Check.NG
	_ally_check = Check.OK if _ally_shots_blocked == 0 and _ally_shots_free > 0 else Check.NG
	# 後退: ときどき的から離れるほうへ下がり、下がる間も撃つ。
	_retreat_check = Check.OK if (_retreat_max_gain >= RETREAT_MIN_GAIN_TILES
			and _retreat_shots > 0) else Check.NG
	print(("黒の確認: 性能 %s（%s） / 距離 %s（%s） / 地雷 %s（%s） / 先読み %s（%s） / 回避率 %s（%s）"
			+ " / 味方を撃たない %s（%s） / 後退 %s（%s）") % [
			CHECK_PLAIN[_spec_check], _spec_text(), CHECK_PLAIN[_keep_check], _keep_text(),
			CHECK_PLAIN[_mine_check], _mine_text(), CHECK_PLAIN[_lead_check], _lead_text(),
			CHECK_PLAIN[_dodge_check], _dodge_text(), CHECK_PLAIN[_ally_check], _ally_text(),
			CHECK_PLAIN[_retreat_check], _retreat_text()])
	for child: Node in _probe_root.get_children():
		child.queue_free()
	_start_play(19)
