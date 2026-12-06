extends Node2D
## 橙（ショットガン）の確認用。[1] 21面・[2] 22面・[3] 24面、R キーで同じ面をやり直す。
## 始まると、まず 20 秒かけて自動で調べる（自機の位置には当たっても壊れない的を置く）:
## ・性能: 自機の 0.9 倍で動く・同時に6発（3発×2回ぶん）まで・弾は 7.2 マス/秒・撃つ間隔は 1.0 秒・
##   ねらい撃ち率 70%・砲台は毎秒 180 度
## ・扇形: 画面の外で1回撃たせると、同じ瞬間に3発が、正面と左右15度の向きへ出る。
##   3発はたがいにぶつかって消えたりせず、壁に当たると跳ね返らずに消える
## ・2回まで: 画面の外で、弾が遠くまで飛んで残っている間でも、2回目の3発は撃つ（同時に6発になる）。
##   3回目は、1回ぶん（3発）の空きができるまで撃たない
## ・ねらい: 真ん中の弾が的のほうへ向いていて、的に当たる
## ・動き: 画面の橙（弾が当たっても壊れない）が、的へ 4 マスくらいまで近づき、
##   それより近くにはほとんどいない
## ・回避率: 画面の外で、まっすぐ飛んでくる弾を、データの率（40%）でよける。
##   よけるときの速さは自機の 0.3 倍（ふだんの移動より遅い）
## ・味方: 画面の外で、右の弾の通り道に味方がいる間は撃たず、味方がいなくなったら撃つ
## 上の帯には OK・NG だけを出す。くわしい数字は、調べ終わったときに「出力」に1行で出す。
## 調べ終わったら、21面を本物の自機で遊べるようにする。

enum Check { WAITING, OK, NG }

## 柱がいくつかある広い地形。的（P）はまん中、橙は右上と左下のすみから出発する。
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
const ORANGE_SCENE: PackedScene = preload("res://scenes/enemy_orange.tscn")
const ORANGE_STATS: TankStats = preload("res://data/enemy_orange_stats.tres")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const ORANGE_CELLS: Array[Vector2i] = [Vector2i(23, 2), Vector2i(2, 15)]
const PLAY_STAGES: Dictionary[Key, int] = {KEY_1: 21, KEY_2: 22, KEY_3: 24}
const CHECK_SECONDS: float = 20.0
## 仕様書 6-1 の橙の性能（移動の倍率・同時弾数・弾の速さ）と、撃つ間隔（秒）。
const EXPECTED_SPEED_RATIO: float = 0.9
const SPEED_TOLERANCE: float = 0.02
const EXPECTED_MAX_BULLETS: int = 6
## 1回に同時に撃つ弾の数。
const EXPECTED_FAN_SHOTS: int = 3
const EXPECTED_BULLET_TILES: float = 7.2
## 仕様書 7章の橙のねらい撃ち率と、砲台を自機へ向ける速さ（度/秒）。
const EXPECTED_AIM_FIRE_RATE: float = 0.7
const EXPECTED_TURRET_DEG: float = 180.0
const BULLET_TOLERANCE_TILES: float = 0.05
const EXPECTED_FIRE_INTERVAL: float = 1.0
const FIRE_INTERVAL_TOLERANCE: float = 0.04
## 扇形の、となりの弾との角度（度）と、測った向きのずれをゆるす幅（度）。
const EXPECTED_FAN_ANGLE_DEG: float = 15.0
const FAN_TOLERANCE_DEG: float = 0.5
## 扇形を測る場所（画面の外）。右の壁へ向けて1回撃たせる。
const FAN_ORIGIN: Vector2 = Vector2(400.0, 2000.0)
const FAN_WALL_OFFSET: Vector2 = Vector2(300.0, 0.0)
const FAN_WALL_SIZE: Vector2 = Vector2(32.0, 400.0)
## 撃ってからこの秒数たったときに、3発とも残っているかを見る（たがいにぶつかっていないか）。
const FAN_ALIVE_SECONDS: float = 0.5
## 撃ってからこの秒数たったときに、3発とも壁で消えているかを見る。
const FAN_GONE_SECONDS: float = 4.0
## 撃つ間隔を測る場所（画面の外）。上下と前を壁で囲んで、3発とも 1 秒より早く消えるようにする。
const RAPID_ORIGIN: Vector2 = Vector2(400.0, 3000.0)
const RAPID_WALL_OFFSET: Vector2 = Vector2(150.0, 48.0)
const RAPID_WALL_SIZE: Vector2 = Vector2(500.0, 32.0)
const RAPID_END_WALL_OFFSET: Vector2 = Vector2(160.0, 0.0)
const RAPID_END_WALL_SIZE: Vector2 = Vector2(32.0, 64.0)
## 「2回までは続けて撃ち、3回目は空きを待つ」を測る場所（画面の外）。的と壁を遠くに置いて、
## 弾を長く残す（真ん中の弾は的まで約 2.2 秒、左右の弾は壁まで約 4.4 秒飛ぶ）。
const WAIT_ORIGIN: Vector2 = Vector2(400.0, 4000.0)
const WAIT_TARGET_OFFSET: Vector2 = Vector2(560.0, 0.0)
const WAIT_WALL_OFFSET: Vector2 = Vector2(1000.0, 0.0)
const WAIT_WALL_SIZE: Vector2 = Vector2(32.0, 700.0)
## 3回目は、弾が消えて空きができるまで待つので、いちばん長い間隔は、これより長くなるはず（秒）。
const WAIT_LONG_GAP: float = 2.0
const WAIT_MIN_VOLLEYS: int = 4
## 真ん中の弾の向きと、的のいる方向の差が、この角度（度）以内なら「的へ向いている」。
const AIM_TOLERANCE_DEG: float = 5.0
## 的までこのマス数より近くにいた時間が、動いていた時間のこの割合以下なら OK
## （4 マスで止まったあと、その場のまわりを動き回るので、少しだけ内側に入ることがある）。
const NEAR_TILES: float = 3.0
const NEAR_MAX_RATIO: float = 0.1
## 的へ、このマス数までは近づいているはず。
const APPROACH_MAX_TILES: float = 5.0
## 味方の確認をする場所（画面の外）。動かない橙の右に的を置き、右15度の弾の通り道の上に
## 味方を置く（真ん中の弾の線からは離れている）。途中で味方を消して、撃ち始めるかを見る。
const ALLY_ORIGIN: Vector2 = Vector2(400.0, 5000.0)
const ALLY_TARGET_OFFSET: Vector2 = Vector2(256.0, 0.0)
const ALLY_SIDE_OFFSET: Vector2 = Vector2(150.0, 40.0)
const ALLY_WALL_OFFSET: Vector2 = Vector2(700.0, 0.0)
const ALLY_REMOVE_SECONDS: float = 8.0
## 回避率: 1回に並べる橙の数、くり返す回数、1回の長さ（秒）、合格の範囲（データの率 40% のまわり）。
const DODGE_PROBES: int = 20
const DODGE_ROUNDS: int = 3
const DODGE_ROUND_SECONDS: float = 2.6
const DODGE_MIN_RATIO: float = 0.2
const DODGE_MAX_RATIO: float = 0.6
## よけるときの速さ（自機の何倍か）。ふだんの移動（0.9 倍）の 3 分の 1。
const EXPECTED_DODGE_SPEED_RATIO: float = 0.3
const DODGE_ORIGIN: Vector2 = Vector2(600.0, 6000.0)
const DODGE_SPACING: float = 90.0
const DODGE_BULLET_OFFSET: Vector2 = Vector2(-260.0, 0.0)
const DODGE_BULLET_SPREAD: float = 10.0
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


## 弾が当たっても壊れない橙（画面で動かして、最後まで調べられるように）。
class SafeShotgun:
	extends EnemyShotgun

	func take_hit() -> void:
		pass


## 巡回で動かない橙（弾のよけ方だけを測るため）。
class StillShotgun:
	extends EnemyShotgun

	func _patrol_step(_delta: float) -> void:
		pass


var _world: World = null
var _label: RichTextLabel = null
var _stage_number: int = 21
var _checking: bool = false
var _time: float = 0.0
var _dummy: DummyTarget = null
var _oranges: Array[EnemyShotgun] = []
var _max_speed: float = 0.0
var _min_tiles: float = INF
var _move_time: float = 0.0
var _near_time: float = 0.0
var _probe_root: Node2D = null
## 扇形を測る1回ぶんの弾と、撃った瞬間の向き（度）。
var _fan_bullets: Array[Bullet] = []
var _fan_angles_deg: Array[float] = []
var _fan_fire_time: float = -1.0
var _fan_alive_mid: int = -1
var _fan_alive_end: int = -1
var _fan_turned: bool = false
var _fan_last_position: Vector2 = Vector2.ZERO
var _bullet_tiles: float = 0.0
## 撃つ間隔を測る橙（壁で囲んだ中。考えさせず、ここから撃てるかぎり撃たせる）。
var _rapid_probe: EnemyShotgun = null
var _rapid_last_time: float = -1.0
var _rapid_min_gap: float = INF
var _max_live_bullets: int = 0
## 「2回までは続けて撃ち、3回目は空きを待つ」を測る橙と、その的・撃った弾。
var _wait_probe: EnemyShotgun = null
var _wait_target: DummyTarget = null
var _wait_bullets: Array[Bullet] = []
var _wait_last_time: float = -1.0
var _wait_min_gap: float = INF
var _wait_max_gap: float = 0.0
var _wait_volleys: int = 0
var _wait_early_volleys: int = 0
var _aim_bad_volleys: int = 0
## 味方の確認用の味方と、味方がいる間・消したあとに橙が撃った弾の数、味方に当たった回数。
var _ally_dummy: DummyAlly = null
var _ally_shots_during: int = 0
var _ally_shots_after: int = 0
var _ally_hits: int = 0
var _ally_check: Check = Check.WAITING
var _dodge_round: int = 0
var _dodge_time: float = 0.0
var _dodge_probes: Array[Enemy] = []
var _dodge_survived: int = 0
## よけている橙の、いちばん速かったときの速さ（px/秒）。
var _dodge_max_speed: float = 0.0
var _dodge_check: Check = Check.WAITING
var _spec_check: Check = Check.WAITING
var _fan_check: Check = Check.WAITING
var _wait_check: Check = Check.WAITING
var _aim_check: Check = Check.WAITING
var _move_check: Check = Check.WAITING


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
	_start_check()
	_start_shot_probes()
	_start_fan_probe()
	_start_dodge_round()
	_start_ally_probe()


func _process(_delta: float) -> void:
	if _world == null:
		return
	var head: String = "自動確認中 %.0f / %.0f 秒（自機の位置は壊れない的。画面の橙も壊れない）" % [
			_time, CHECK_SECONDS]
	if not _checking:
		head = "STAGE %d  自機 %s  残りの敵 %d" % [_stage_number,
				"生存" if is_instance_valid(_world.player) else "撃破", _world.enemies_left]
	_label.text = ("%s ・ [1] 21面 [2] 22面 [3] 24面 ・ [R] やり直し\n"
			+ "性能 %s ・ 扇形 %s ・ 2回まで %s ・ ねらい %s ・ 動き %s ・ 回避率 %s ・ 味方 %s") % [
			head, CHECK_BBCODE[_spec_check], CHECK_BBCODE[_fan_check],
			CHECK_BBCODE[_wait_check], CHECK_BBCODE[_aim_check], CHECK_BBCODE[_move_check],
			CHECK_BBCODE[_dodge_check], CHECK_BBCODE[_ally_check]]


func _physics_process(delta: float) -> void:
	if not _checking:
		return
	_time += delta
	if _dodge_check == Check.WAITING:
		_dodge_time += delta
		for enemy: Enemy in _dodge_probes:
			if is_instance_valid(enemy):
				_dodge_max_speed = maxf(_dodge_max_speed, enemy.velocity.length())
		if _dodge_time >= DODGE_ROUND_SECONDS:
			_finish_dodge_round()
	_watch_fan(delta)
	if _time >= ALLY_REMOVE_SECONDS and _is_ally_present():
		_ally_hits = _ally_dummy.hits
		_ally_dummy.queue_free()
	# 考える処理を止めてあるので、撃つ間隔を数えるのも、撃つのも、ここからやらせる。
	_rapid_probe.update_fire_cooldown(delta)
	_rapid_probe.try_fire()
	_max_live_bullets = maxi(_max_live_bullets, _wait_probe.get("_live_bullets") as int)
	for orange: EnemyShotgun in _oranges:
		_max_speed = maxf(_max_speed, orange.velocity.length())
		var tiles: float = (orange.global_position.distance_to(_dummy.global_position)
				/ float(Constants.TILE_SIZE))
		_min_tiles = minf(_min_tiles, tiles)
		_move_time += delta
		if tiles < NEAR_TILES:
			_near_time += delta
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


## 専用の地形で、的と、壊れない橙を2台置いて、動きの自動確認を始める。
func _start_check() -> void:
	_build_world(StageLoader.parse("\n".join(STAGE_LINES), "test_enemy_orange"))
	_checking = true
	_dummy = _make_dummy()
	_dummy.position = _world.player.position
	_world.player.queue_free()
	_world.add_child(_dummy)
	for cell: Vector2i in ORANGE_CELLS:
		var orange: EnemyShotgun = _make_orange(SafeShotgun, ORANGE_STATS)
		orange.position = StageData.cell_to_position(cell)
		orange.target = _dummy
		orange.nav = _world.nav
		_world.add_child(orange)
		_oranges.append(orange)


## 画面の外に、橙を2台置く。
## 1台は壁で囲んだ中で、考えさせずに撃てるかぎり撃たせる。3発ともすぐ壁で消えるので、
## 撃つ間隔（1.0 秒）を測れる（自分で狙わせると、砲台を向け直す時間が入って測れないため）。
## もう1台は動かない橙（くじは 100%）に的を狙わせる。壁が遠く、左右の弾が長く残るので、
## 「2回目は弾が残っていても撃つ・3回目は1回ぶんの空きを待つ」を測れる。
func _start_shot_probes() -> void:
	var rapid_holder: Node2D = _add_holder(_on_rapid_child_entered)
	for side: float in [-1.0, 1.0]:
		rapid_holder.add_child(_make_wall(RAPID_ORIGIN
				+ Vector2(RAPID_WALL_OFFSET.x, RAPID_WALL_OFFSET.y * side), RAPID_WALL_SIZE))
	rapid_holder.add_child(_make_wall(RAPID_ORIGIN + RAPID_END_WALL_OFFSET, RAPID_END_WALL_SIZE))
	_rapid_probe = _make_orange(EnemyShotgun, ORANGE_STATS)
	_rapid_probe.position = RAPID_ORIGIN
	rapid_holder.add_child(_rapid_probe)
	_rapid_probe.set_physics_process(false)
	_rapid_probe.aim_turret_at(_rapid_probe.global_position + Vector2.RIGHT)

	var stats: TankStats = ORANGE_STATS.duplicate() as TankStats
	stats.move_speed = 0.0
	stats.aim_fire_rate = 1.0
	var wait_holder: Node2D = _add_holder(_on_wait_child_entered)
	wait_holder.add_child(_make_wall(WAIT_ORIGIN + WAIT_WALL_OFFSET, WAIT_WALL_SIZE))
	_wait_probe = _add_shooter(wait_holder, stats, WAIT_ORIGIN, WAIT_TARGET_OFFSET)
	_wait_target = _wait_probe.target as DummyTarget


## 画面の外に、考えない橙と壁を置き、壁へ向けて1回だけ撃たせる。
func _start_fan_probe() -> void:
	var holder: Node2D = _add_holder(_on_fan_child_entered)
	holder.add_child(_make_wall(FAN_ORIGIN + FAN_WALL_OFFSET, FAN_WALL_SIZE))
	var orange: EnemyShotgun = _make_orange(EnemyShotgun, ORANGE_STATS)
	orange.position = FAN_ORIGIN
	holder.add_child(orange)
	# 自分では動かず撃たないように、敵の考える処理だけを止める（当たり判定は残す）。
	orange.set_physics_process(false)
	orange.aim_turret_at(orange.global_position + Vector2.RIGHT)
	# 置いたばかりの当たり判定が物理に反映されるまで待ってから撃つ。
	await get_tree().physics_frame
	await get_tree().physics_frame
	if orange.try_fire():
		_fan_fire_time = _time


## 扇形の3発を見る。途中で向きが変わっていないか（跳ね返っていないか）、決まった時刻に
## 何発残っているか、弾の速さを測る。
func _watch_fan(delta: float) -> void:
	if _fan_fire_time < 0.0 or _fan_alive_end >= 0:
		return
	var alive: int = 0
	for index: int in _fan_bullets.size():
		var bullet: Bullet = _fan_bullets[index]
		if not is_instance_valid(bullet) or bullet.is_queued_for_deletion():
			continue
		alive += 1
		if absf(rad_to_deg(bullet.direction.angle()) - _fan_angles_deg[index]) > FAN_TOLERANCE_DEG:
			_fan_turned = true
		if index == 0:
			var moved: float = bullet.position.distance_to(_fan_last_position)
			if moved > 0.0:
				_bullet_tiles = moved / delta / float(Constants.TILE_SIZE)
			_fan_last_position = bullet.position
	var elapsed: float = _time - _fan_fire_time
	if _fan_alive_mid < 0 and elapsed >= FAN_ALIVE_SECONDS:
		_fan_alive_mid = alive
	if elapsed >= FAN_GONE_SECONDS:
		_fan_alive_end = alive


func _on_fan_child_entered(node: Node) -> void:
	var bullet: Bullet = node as Bullet
	if bullet == null:
		return
	if _fan_bullets.is_empty():
		_fan_last_position = bullet.position
	_fan_bullets.append(bullet)
	_fan_angles_deg.append(rad_to_deg(bullet.direction.angle()))


## 壁で囲んだ橙が撃った。同じ瞬間の3発を1回と数えて、前の1回からの間隔を測る。
func _on_rapid_child_entered(node: Node) -> void:
	if not (node is Bullet) or is_equal_approx(_time, _rapid_last_time):
		return
	if _rapid_last_time >= 0.0:
		_rapid_min_gap = minf(_rapid_min_gap, _time - _rapid_last_time)
	_rapid_last_time = _time


## 壁の遠い橙が撃った。1回の最初の弾（真ん中の弾）のときに、1回ぶんの空きがあったか
## （前の弾が3発より多く残っていないか）、的のほうへ向いているかを見る。
func _on_wait_child_entered(node: Node) -> void:
	var bullet: Bullet = node as Bullet
	if bullet == null:
		return
	if not is_equal_approx(_time, _wait_last_time):
		_wait_volleys += 1
		var alive: Array[Bullet] = []
		for old: Bullet in _wait_bullets:
			if is_instance_valid(old) and not old.is_queued_for_deletion():
				alive.append(old)
		_wait_bullets = alive
		if alive.size() + EXPECTED_FAN_SHOTS > EXPECTED_MAX_BULLETS:
			_wait_early_volleys += 1
		if _wait_last_time >= 0.0:
			_wait_min_gap = minf(_wait_min_gap, _time - _wait_last_time)
			_wait_max_gap = maxf(_wait_max_gap, _time - _wait_last_time)
		_wait_last_time = _time
		var wanted: float = (_wait_target.global_position - _wait_probe.global_position).angle()
		var error_deg: float = rad_to_deg(absf(angle_difference(bullet.direction.angle(), wanted)))
		if error_deg > AIM_TOLERANCE_DEG:
			_aim_bad_volleys += 1
	_wait_bullets.append(bullet)


## 撃った弾を数えるための入れ物（弾は、撃った戦車の親に足される）を作る。
func _add_holder(on_child_entered: Callable) -> Node2D:
	var holder: Node2D = Node2D.new()
	_probe_root.add_child(holder)
	holder.child_entered_tree.connect(on_child_entered)
	return holder


## holder の中に、的（origin + target_offset）と、それを狙う橙（origin）を置く。
func _add_shooter(holder: Node2D, stats: TankStats, origin: Vector2,
		target_offset: Vector2) -> EnemyShotgun:
	var dummy: DummyTarget = _make_dummy()
	dummy.position = origin + target_offset
	holder.add_child(dummy)
	var orange: EnemyShotgun = _make_orange(EnemyShotgun, stats)
	orange.position = origin
	orange.target = dummy
	holder.add_child(orange)
	return orange


## 橙のシーン（砲身3本の見た目）はそのまま使い、スクリプトと性能だけ差しかえる。
func _make_orange(script: Script, stats: TankStats) -> EnemyShotgun:
	var node: Node = ORANGE_SCENE.instantiate()
	node.set_script(script)
	var orange: EnemyShotgun = node as EnemyShotgun
	orange.stats = stats
	return orange


func _make_dummy() -> DummyTarget:
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(DummyTarget)
	var dummy: DummyTarget = node as DummyTarget
	dummy.stats = PLAYER_STATS
	return dummy


## 当たり判定だけの壁（見えない場所に置くので、絵は付けない）を作る。
func _make_wall(wall_position: Vector2, wall_size: Vector2) -> StaticBody2D:
	var wall: StaticBody2D = StaticBody2D.new()
	wall.collision_layer = Constants.LAYER_WALL
	wall.collision_mask = 0
	wall.position = wall_position
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = wall_size
	var collision: CollisionShape2D = CollisionShape2D.new()
	collision.shape = shape
	wall.add_child(collision)
	return wall


## 味方の確認の場面を作る。動かない橙（くじは 100%）の右に的を置き、右の弾の通り道に味方を置く。
func _start_ally_probe() -> void:
	var stats: TankStats = ORANGE_STATS.duplicate() as TankStats
	stats.move_speed = 0.0
	stats.aim_fire_rate = 1.0
	var holder: Node2D = _add_holder(_on_ally_child_entered)
	holder.add_child(_make_wall(ALLY_ORIGIN + ALLY_WALL_OFFSET, WAIT_WALL_SIZE))
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(DummyAlly)
	_ally_dummy = node as DummyAlly
	_ally_dummy.stats = ORANGE_STATS
	_ally_dummy.position = ALLY_ORIGIN + ALLY_SIDE_OFFSET
	holder.add_child(_ally_dummy)
	_add_shooter(holder, stats, ALLY_ORIGIN, ALLY_TARGET_OFFSET)


func _is_ally_present() -> bool:
	return is_instance_valid(_ally_dummy) and not _ally_dummy.is_queued_for_deletion()


func _on_ally_child_entered(node: Node) -> void:
	if not (node is Bullet):
		return
	if _is_ally_present():
		_ally_shots_during += 1
	else:
		_ally_shots_after += 1


## 回避率を測る1回ぶん。動かない橙を並べ、1台に1発ずつ、まっすぐ当たる弾を撃ちこむ。
func _start_dodge_round() -> void:
	_dodge_time = 0.0
	_dodge_probes.clear()
	for i: int in DODGE_PROBES:
		var enemy: Enemy = _make_orange(StillShotgun, ORANGE_STATS)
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
	_dodge_check = Check.OK if (ratio >= DODGE_MIN_RATIO and ratio <= DODGE_MAX_RATIO
			and absf(_dodge_max_speed / PLAYER_STATS.move_speed - EXPECTED_DODGE_SPEED_RATIO)
			<= SPEED_TOLERANCE) else Check.NG


func _dodge_text() -> String:
	var total: int = DODGE_PROBES * maxi(_dodge_round, 1)
	return "%d/%d = %.0f%%・データ %.0f%%・よける速さ 自機の %.2f 倍" % [_dodge_survived, total,
			float(_dodge_survived) * 100.0 / float(total), ORANGE_STATS.dodge_rate * 100.0,
			_dodge_max_speed / PLAYER_STATS.move_speed]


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


## 扇形の3発の向き（度）が、小さい順に −15・0・+15 になっているか。
func _is_fan_shape_ok() -> bool:
	if _fan_angles_deg.size() != EXPECTED_FAN_SHOTS:
		return false
	var sorted_deg: Array[float] = _fan_angles_deg.duplicate()
	sorted_deg.sort()
	for index: int in sorted_deg.size():
		var wanted: float = EXPECTED_FAN_ANGLE_DEG * float(index - 1)
		if absf(sorted_deg[index] - wanted) > FAN_TOLERANCE_DEG:
			return false
	return true


func _fan_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for angle_deg: float in _fan_angles_deg:
		parts.append("%.1f" % angle_deg)
	return "同時に %d 発・向き %s 度・%.1f 秒後に残り %d 発・%.0f 秒後に残り %d 発・跳ね返り %s" % [
			_fan_bullets.size(), " / ".join(parts), FAN_ALIVE_SECONDS, _fan_alive_mid,
			FAN_GONE_SECONDS, _fan_alive_end, "あり" if _fan_turned else "なし"]


func _finish_checks() -> void:
	_spec_check = Check.OK if (absf(_max_speed / PLAYER_STATS.move_speed - EXPECTED_SPEED_RATIO)
			<= SPEED_TOLERANCE and _max_live_bullets == EXPECTED_MAX_BULLETS
			and ORANGE_STATS.max_bullets == EXPECTED_MAX_BULLETS
			and absf(_bullet_tiles - EXPECTED_BULLET_TILES) <= BULLET_TOLERANCE_TILES
			and absf(_rapid_min_gap - EXPECTED_FIRE_INTERVAL) <= FIRE_INTERVAL_TOLERANCE
			and is_equal_approx(ORANGE_STATS.aim_fire_rate, EXPECTED_AIM_FIRE_RATE)
			and is_equal_approx(ORANGE_STATS.turret_turn_speed_deg, EXPECTED_TURRET_DEG)) else Check.NG
	_fan_check = Check.OK if (_is_fan_shape_ok() and _fan_alive_mid == EXPECTED_FAN_SHOTS
			and _fan_alive_end == 0 and not _fan_turned) else Check.NG
	_wait_check = Check.OK if (_wait_volleys >= WAIT_MIN_VOLLEYS and _wait_early_volleys == 0
			and _wait_min_gap >= EXPECTED_FIRE_INTERVAL - FIRE_INTERVAL_TOLERANCE
			and _wait_max_gap >= WAIT_LONG_GAP) else Check.NG
	_aim_check = Check.OK if (_wait_volleys > 0 and _aim_bad_volleys == 0
			and _wait_target.hits > 0) else Check.NG
	_move_check = Check.OK if (_near_time <= _move_time * NEAR_MAX_RATIO
			and _min_tiles <= APPROACH_MAX_TILES) else Check.NG
	_ally_check = Check.OK if (_ally_shots_during == 0 and _ally_shots_after > 0
			and _ally_hits == 0) else Check.NG
	print(("橙の確認: 性能 %s（自機の %.2f 倍・同時 %d 発・弾 %.2f マス/秒・撃つ間隔 %.2f 秒・"
			+ "ねらい撃ち率 %.0f%%・砲台 %.0f 度/秒）"
			+ " / 扇形 %s（%s） / 2回まで %s（撃った %d 回・空きが無いのに撃った %d 回・"
			+ "間隔 いちばん短い %.2f 秒 いちばん長い %.2f 秒） / ねらい %s（的から外れた向き %d 回・的に当たった %d 回）"
			+ " / 動き %s（的まで最短 %.1f マス・%.1f マスより近い時間 %.1f%%） / 回避率 %s（%s）"
			+ " / 味方 %s（味方がいる間 %d 発・消したあと %d 発・味方に当たった %d 回）") % [
			CHECK_PLAIN[_spec_check], _max_speed / PLAYER_STATS.move_speed, _max_live_bullets,
			_bullet_tiles, _rapid_min_gap, ORANGE_STATS.aim_fire_rate * 100.0,
			ORANGE_STATS.turret_turn_speed_deg, CHECK_PLAIN[_fan_check], _fan_text(),
			CHECK_PLAIN[_wait_check], _wait_volleys, _wait_early_volleys, _wait_min_gap,
			_wait_max_gap,
			CHECK_PLAIN[_aim_check], _aim_bad_volleys, _wait_target.hits,
			CHECK_PLAIN[_move_check], _min_tiles, NEAR_TILES,
			_near_time * 100.0 / maxf(_move_time, 0.001),
			CHECK_PLAIN[_dodge_check], _dodge_text(),
			CHECK_PLAIN[_ally_check], _ally_shots_during, _ally_shots_after, _ally_hits])
	for child: Node in _probe_root.get_children():
		child.queue_free()
	_oranges.clear()
	_start_play(_stage_number)
