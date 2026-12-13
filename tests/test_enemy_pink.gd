extends Node2D
## ピンク（リコシェ（仮））の確認用。R キーでやり直す。
## 始まると、まず 16 秒かけて自動で調べる（自機の位置には当たっても壊れない的を置く）:
## ・性能: データが仕様書 6-1・7章の値（自機の 1.3 倍・同時6発・弾 5.3 マス/秒で1回跳ね返る・撃つ間隔 0.25 秒・
##   ねらい撃ち率 85%・回避率 80%・砲台 180 度/秒・見張り 90 度/秒で左右 60 度・先読み3割・地雷なし）。
##   砲台の上に白い輪があり、車体の色は 2P の自機の色とちがう。味方は撃たない設定
## ・跳ね返り: 画面の外で、まっすぐの線と、上の壁で跳ね返る線の両方があるとき、跳ね返る線で撃って的に当てる
## ・まっすぐ: 画面の外で、壁がなく、まっすぐの線しかないときは、まっすぐ撃って的に当てる
## ・距離: 画面のピンク（弾が当たっても壊れない）が、的から 7 マスくらいを保ち、4 マスより近くにはほとんどいない
## ・くじ: 次の動きを決めるくじを何度も引くと、前進が約 20%、後退が約 25% 出る（前進と後退は同時に出ない）
## ・予測: 画面の外で、動く的をまっすぐ撃つとき、的のいまの場所より少し先（3割）を狙う
## ・地雷（弱点）: 道を探すとき、地雷のまわりを通らないマスにしない（地雷をよける設定にすると、するのに）。
##   画面の外で、自分のすぐ前の地雷を撃つ弾には回避のくじを引かず（地雷がなければ「当たる弾」とみなすのに）、
##   爆風でやられる
## 上の帯には OK・NG だけを出す。くわしい数字は、調べ終わったときに「出力」に1行で出す。
## 調べ終わったら、同じ地形で、ピンク2台と本物の自機で遊べるようにする（ピンクが出る 45 面は、まだ無いため）。

enum Check { WAITING, OK, NG }

## 柱がいくつかある広い地形。的（P）はまん中、ピンクは右上のすみから出発する。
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
const ENEMY_TYPE: String = "pink"
const ENEMY_SCENE: PackedScene = preload("res://scenes/enemy_pink.tscn")
const ENEMY_STATS: TankStats = preload("res://data/enemy_pink_stats.tres")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const MOVE_CELL: Vector2i = Vector2i(23, 2)
const PLAY_CELLS: Array[Vector2i] = [Vector2i(23, 2), Vector2i(2, 15)]
const CHECK_SECONDS: float = 16.0
## 仕様書 6-1・7章のピンクの値。
const EXPECTED_SPEED_RATIO: float = 1.3
const EXPECTED_MAX_BULLETS: int = 6
const EXPECTED_BULLET_TILES: float = 5.3
const EXPECTED_BOUNCES: int = 1
const EXPECTED_FIRE_INTERVAL: float = 0.25
const EXPECTED_AIM_FIRE_RATE: float = 0.85
const EXPECTED_DODGE_RATE: float = 0.8
const EXPECTED_TURRET_DEG: float = 180.0
const EXPECTED_WATCH_DEG: float = 90.0
const EXPECTED_SWEEP_DEG: float = 60.0
const EXPECTED_LEAD_RATIO: float = 0.3
const EXPECTED_KEEP_TILES: float = 7.0
const EXPECTED_NEAR_TILES: float = 4.0
const EXPECTED_ADVANCE: float = 0.2
const EXPECTED_RETREAT: float = 0.25
## 2P の自機の色（Player.PLAYER_COLORS）。
const PLAYER_2_NUMBER: int = 2
## 画面の外の確認は、ほかの確認の壁で跳ね返す線ができないように、遠く離して置く。
## 跳ね返り: 的は右、壁は上（壁で1回跳ね返る線がある）。まっすぐ: 壁なし。予測: 壁なしで、的が上下に動く。
const BANK_ORIGIN: Vector2 = Vector2(4000.0, 5000.0)
const DIRECT_ORIGIN: Vector2 = Vector2(2000.0, 3000.0)
const LEAD_ORIGIN: Vector2 = Vector2(6000.0, 3000.0)
const TARGET_OFFSET: Vector2 = Vector2(256.0, 0.0)
const BANK_WALL_OFFSET: Vector2 = Vector2(128.0, -120.0)
const BANK_WALL_SIZE: Vector2 = Vector2(600.0, 32.0)
## 弾の向きと、的のいる方向の差が、この角度（度）以内なら「まっすぐ的へ向いている」。
const AIM_TOLERANCE_DEG: float = 5.0
## 予測: 的が上下に往復する幅（px）と、向きを変えた直後に数えない秒数、遠くへ行った弾を消す距離（px）。
const LEAD_TARGET_RANGE: float = 300.0
const LEAD_SETTLE_SECONDS: float = 1.0
const LEAD_BULLET_LIMIT: float = 500.0
const LEAD_TOLERANCE_DEG: float = Enemy.FIRE_ANGLE_TOLERANCE_DEG + 1.0
const LEAD_MIN_RATIO: float = 0.8
## 距離: この時間（秒）がたってから数える（すみから近づいてくる間は数えない）。
const MOVE_SETTLE_SECONDS: float = 4.0
## 距離: near_limit より半マス内側を「近すぎる」とし、その時間がこの割合以下なら OK。平均はこの範囲
## （前進のくじでは 4 マスまで詰めるので、下限は 7 マスより低くする。詰めたあと 7 マスの帯へ戻るように
## 直したあと、4 回動かして平均 6.4〜6.9 マスだった。直す前は 5.2 マスまで下がった）。
const NEAR_MARGIN_TILES: float = 0.5
const NEAR_MAX_RATIO: float = 0.1
const AVERAGE_MIN_TILES: float = 5.5
const AVERAGE_MAX_TILES: float = 9.5
## 地雷: 画面の外で、ピンクの左 MINE_OFFSET に自機の地雷を置き、さらに左 MINE_BULLET_OFFSET から右へ弾を撃つ
## （弾はピンクへ向かうが、先に地雷に当たる。地雷はピンクのすぐそばなので、爆風が届く）。
## 弾は、ほかの確認が落ち着いた MINE_SHOT_SECONDS 秒に撃ち、MINE_WAIT_SECONDS 秒のうちにやられるかを見る。
const MINE_ORIGIN: Vector2 = Vector2(8000.0, 3000.0)
const MINE_OFFSET: Vector2 = Vector2(-40.0, 0.0)
const MINE_BULLET_OFFSET: Vector2 = Vector2(-240.0, 0.0)
const MINE_SHOT_SECONDS: float = 1.0
const MINE_WAIT_SECONDS: float = 3.0
## 道さがしの確認で、地雷を置くマス（画面の地形の床）。
const PATH_MINE_CELL: Vector2i = Vector2i(5, 13)
## くじ: 引く回数と、率の許す幅。
const LOTTERY_DRAWS: int = 2000
const LOTTERY_TOLERANCE: float = 0.04
## くじを必ず引かせるために、1回で進める時間（秒。くじの間隔より長い）。
const LOTTERY_STEP: float = 100.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_NAMES: Array[String] = ["性能", "跳ね返り", "まっすぐ", "距離", "くじ", "予測", "地雷"]
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]


## 弾が当たっても壊れない戦車。当たった回数を数える。
class Dummy:
	extends Tank

	var hits: int = 0
	var move_velocity: Vector2 = Vector2.ZERO

	func _ready() -> void:
		super()
		collision_layer = Constants.LAYER_PLAYER
		collision_mask = 0

	func _physics_process(delta: float) -> void:
		velocity = move_velocity
		position += move_velocity * delta

	func take_hit() -> void:
		hits += 1


## 巡回で動かないピンク（弾のよけ方だけを見るため。よけるときは動く）。
class StillPink:
	extends EnemyRicochet

	func _patrol_step(_delta: float) -> void:
		pass


## 弾が当たっても壊れないピンク（画面で動かして、最後まで調べられるように）。
class SafePink:
	extends EnemyRicochet

	func take_hit() -> void:
		pass


var _world: World = null
var _label: RichTextLabel = null
var _checking: bool = false
var _time: float = 0.0
var _checks: Array[Check] = []
var _notes: Array[String] = []
var _probe_root: Node2D = null
var _mover: EnemyRicochet = null
var _dummy: Dummy = null
var _max_speed: float = 0.0
var _move_time: float = 0.0
var _near_time: float = 0.0
var _tiles_total: float = 0.0
var _bank_target: Dummy = null
var _bank_probe: EnemyRicochet = null
var _bank_shots: int = 0
var _bank_direct_shots: int = 0
var _bullet_tiles: float = 0.0
var _bullet_bounces: int = -1
var _direct_target: Dummy = null
var _direct_probe: EnemyRicochet = null
var _direct_shots: int = 0
var _direct_bad_shots: int = 0
var _lead_probe: EnemyRicochet = null
var _lead_target: Dummy = null
var _lead_holder: Node2D = null
var _lead_turn_time: float = 0.0
var _lead_shots: int = 0
var _lead_ok_shots: int = 0
var _lead_angle_total: float = 0.0
## 地雷の確認: ピンク・撃った弾、弾が出た直後の「当たる弾か」（地雷を見る・見ない）、くじを引いたか、やられたか。
var _mine_probe: EnemyRicochet = null
var _mine_bullet: Bullet = null
var _mine_threat_seen: bool = false
var _mine_threat_ignoring_mine: bool = false
var _mine_checked: bool = false
var _mine_rolled: bool = false
var _mine_destroyed: bool = false
var _mine_gone: bool = false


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
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_probe_root = Node2D.new()
	add_child(_probe_root)
	_start_check()
	_start_probes()


func _process(_delta: float) -> void:
	if _world == null:
		return
	var head: String = "自動確認中 %.0f / %.0f 秒（自機の位置は壊れない的。画面のピンクも壊れない）" % [
			_time, CHECK_SECONDS]
	if not _checking:
		head = "ピンク2台と対戦  自機 %s  残りの敵 %d" % [
				"生存" if is_instance_valid(_world.player) else "撃破", _world.enemies_left]
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s" % [CHECK_NAMES[index], CHECK_BBCODE[_checks[index]]])
	_label.text = "%s ・ [R] やり直し\n%s" % [head, " ・ ".join(parts)]


func _physics_process(delta: float) -> void:
	if not _checking:
		return
	_time += delta
	_move_lead_target()
	_update_mine_probe()
	_max_speed = maxf(_max_speed, _mover.velocity.length())
	if _time >= MOVE_SETTLE_SECONDS:
		var tiles: float = _mover.global_position.distance_to(_dummy.global_position) / float(Constants.TILE_SIZE)
		_move_time += delta
		_tiles_total += tiles * delta
		if tiles < ENEMY_STATS.near_limit_tiles - NEAR_MARGIN_TILES:
			_near_time += delta
	if _time >= CHECK_SECONDS:
		_finish_checks()


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo or _checking:
		return
	if key_event.physical_keycode == KEY_R:
		_start_play()


## 専用の地形で、的と、壊れないピンクを1台置いて、動きの自動確認を始める。
func _start_check() -> void:
	_build_world(StageLoader.parse("\n".join(STAGE_LINES), "test_enemy_pink"))
	_checking = true
	_dummy = _make_dummy(PLAYER_STATS)
	_dummy.position = _world.player.position
	_world.player.queue_free()
	_world.add_child(_dummy)
	_mover = _make_enemy(SafePink, ENEMY_STATS)
	_mover.position = StageData.cell_to_position(MOVE_CELL)
	_mover.target = _dummy
	_mover.nav = _world.nav
	_world.add_child(_mover)


## 画面の外に、動かないピンクを3台置く（跳ね返り・まっすぐ・予測）。どれも必ず撃つ（ねらい撃ち率 100%）。
func _start_probes() -> void:
	var stats: TankStats = ENEMY_STATS.duplicate() as TankStats
	stats.move_speed = 0.0
	stats.aim_fire_rate = 1.0
	var bank_holder: Node2D = _add_holder(_on_bank_child_entered)
	bank_holder.add_child(_make_wall(BANK_ORIGIN + BANK_WALL_OFFSET, BANK_WALL_SIZE))
	_bank_probe = _add_shooter(bank_holder, stats, BANK_ORIGIN)
	_bank_target = _bank_probe.target as Dummy
	var direct_holder: Node2D = _add_holder(_on_direct_child_entered)
	_direct_probe = _add_shooter(direct_holder, stats, DIRECT_ORIGIN)
	_direct_target = _direct_probe.target as Dummy
	_lead_holder = _add_holder(_on_lead_child_entered)
	_lead_probe = _add_shooter(_lead_holder, stats, LEAD_ORIGIN)
	_lead_target = _lead_probe.target as Dummy
	_lead_target.move_velocity = Vector2(0.0, PLAYER_STATS.move_speed)
	var mine_holder: Node2D = _add_holder(func(_node: Node) -> void: pass)
	_mine_probe = _make_enemy(StillPink, ENEMY_STATS)
	_mine_probe.position = MINE_ORIGIN
	var placer: Dummy = _make_dummy(PLAYER_STATS)
	placer.position = MINE_ORIGIN + MINE_BULLET_OFFSET * 2.0
	mine_holder.add_child(placer)
	_mine_probe.target = placer
	mine_holder.add_child(_mine_probe)
	var mine: Mine = Tank.MINE_SCENE.instantiate() as Mine
	mine.position = MINE_ORIGIN + MINE_OFFSET
	mine.setup(placer)
	mine_holder.add_child(mine)


## 地雷の確認: MINE_SHOT_SECONDS 秒に、地雷へ向けて（その先にピンクがいる）弾を撃つ。
## 撃ったあとは、出た直後の「当たる弾か」を調べ、くじを引いたか・やられたかを見続ける。
func _update_mine_probe() -> void:
	if _mine_bullet == null:
		if _time >= MINE_SHOT_SECONDS:
			_mine_bullet = BULLET_SCENE.instantiate() as Bullet
			_mine_bullet.setup(MINE_ORIGIN + MINE_BULLET_OFFSET, Vector2.RIGHT)
			_mine_probe.get_parent().add_child(_mine_bullet)
		return
	if not is_instance_valid(_mine_probe) or _mine_probe.is_queued_for_deletion():
		# やられた最初のフレームで決める（あとのフレームで決め直すと、待つ時間を過ぎたときに false に戻るため）。
		if not _mine_gone:
			_mine_gone = true
			_mine_destroyed = _time <= MINE_SHOT_SECONDS + MINE_WAIT_SECONDS
		return
	var dodge: BulletDodge = _mine_probe.get("_dodge") as BulletDodge
	if is_instance_valid(_mine_bullet) and not _mine_checked:
		_mine_checked = true
		_mine_threat_seen = dodge._is_threat(_mine_probe, _mine_bullet, BulletDodge.HIT_MARGIN)
		_mine_threat_ignoring_mine = BulletDodge.new()._is_threat(_mine_probe, _mine_bullet, BulletDodge.HIT_MARGIN)
	if is_instance_valid(_mine_bullet) and dodge._rolled.has(_mine_bullet.get_instance_id()):
		_mine_rolled = true


## 道さがしの確認: 画面の地形に地雷を置き、ピンクが通らないマスに数えるか（地雷をよける設定とくらべる）。
func _count_mine_blocked() -> Vector2i:
	var mine: Mine = Tank.MINE_SCENE.instantiate() as Mine
	mine.position = StageData.cell_to_position(PATH_MINE_CELL)
	mine.setup(_dummy)
	_world.add_child(mine)
	var blocked: int = _mover._get_blocked_cells().count(PATH_MINE_CELL)
	var real_stats: TankStats = _mover.stats
	var careful: TankStats = ENEMY_STATS.duplicate() as TankStats
	careful.avoid_mines = true
	_mover.stats = careful
	var careful_blocked: int = _mover._get_blocked_cells().count(PATH_MINE_CELL)
	_mover.stats = real_stats
	mine.queue_free()
	return Vector2i(blocked, careful_blocked)


## 予測を測る的を、上下に往復させる。遠くへ行った弾は消す（壁が無いので、消さないと弾が残り続ける）。
func _move_lead_target() -> void:
	var offset: float = _lead_target.position.y - LEAD_ORIGIN.y
	if absf(offset) > LEAD_TARGET_RANGE and signf(offset) == signf(_lead_target.move_velocity.y):
		_lead_target.move_velocity = -_lead_target.move_velocity
		_lead_turn_time = _time
	for holder: Node in [_lead_holder, _direct_probe.get_parent()]:
		for child: Node in holder.get_children():
			var bullet: Bullet = child as Bullet
			if bullet != null and bullet.global_position.distance_to(
					(holder.get_child(1) as Node2D).global_position) > LEAD_BULLET_LIMIT:
				bullet.queue_free()


## 跳ね返りの確認のピンクが撃った。的へまっすぐ向いていない（壁で跳ね返す）弾かを見る。
func _on_bank_child_entered(node: Node) -> void:
	var bullet: Bullet = node as Bullet
	if bullet == null:
		return
	_bank_shots += 1
	_bullet_tiles = bullet.get_speed() / float(Constants.TILE_SIZE)
	_bullet_bounces = bullet.get("_bounces_left") as int
	var wanted: float = (_bank_target.global_position - _bank_probe.global_position).angle()
	if rad_to_deg(absf(angle_difference(bullet.direction.angle(), wanted))) <= AIM_TOLERANCE_DEG:
		_bank_direct_shots += 1


func _on_direct_child_entered(node: Node) -> void:
	var bullet: Bullet = node as Bullet
	if bullet == null:
		return
	_direct_shots += 1
	var wanted: float = (_direct_target.global_position - _direct_probe.global_position).angle()
	if rad_to_deg(absf(angle_difference(bullet.direction.angle(), wanted))) > AIM_TOLERANCE_DEG:
		_direct_bad_shots += 1


## 予測を測るピンクが撃った。撃った向きが、「3割予測した場所」への向きと合っているかを見る。
func _on_lead_child_entered(node: Node) -> void:
	var bullet: Bullet = node as Bullet
	if bullet == null or not _checking or _time - _lead_turn_time < LEAD_SETTLE_SECONDS:
		return
	var origin: Vector2 = _lead_probe.global_position
	var now_angle: float = (_lead_target.global_position - origin).angle()
	var lead_angle: float = (_lead_probe.get_lead_point() - origin).angle()
	_lead_shots += 1
	_lead_angle_total += rad_to_deg(angle_difference(now_angle, bullet.direction.angle())) \
			* signf(angle_difference(now_angle, lead_angle))
	if absf(angle_difference(bullet.direction.angle(), lead_angle)) <= deg_to_rad(LEAD_TOLERANCE_DEG):
		_lead_ok_shots += 1


## 撃った弾を数えるための入れ物（弾は、撃った戦車の親に足される）を作る。
func _add_holder(on_child_entered: Callable) -> Node2D:
	var holder: Node2D = Node2D.new()
	_probe_root.add_child(holder)
	holder.child_entered_tree.connect(on_child_entered)
	return holder


## holder の中に、的（origin の右）と、それを狙うピンク（origin）を置く。
func _add_shooter(holder: Node2D, stats: TankStats, origin: Vector2) -> EnemyRicochet:
	var dummy: Dummy = _make_dummy(PLAYER_STATS)
	dummy.position = origin + TARGET_OFFSET
	holder.add_child(dummy)
	var enemy: EnemyRicochet = _make_enemy(EnemyRicochet, stats)
	enemy.position = origin
	enemy.target = dummy
	holder.add_child(enemy)
	return enemy


func _make_enemy(script: Script, stats: TankStats) -> EnemyRicochet:
	var node: Node = ENEMY_SCENE.instantiate()
	node.set_script(script)
	var enemy: EnemyRicochet = node as EnemyRicochet
	enemy.stats = stats
	return enemy


func _make_dummy(stats: TankStats) -> Dummy:
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(Dummy)
	var dummy: Dummy = node as Dummy
	dummy.stats = stats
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


## 次の動きを決めるくじを、画面のピンクで何度も引いて、前進・後退の出る割合を数える。
func _count_lottery() -> Vector3:
	var advances: int = 0
	var retreats: int = 0
	var both: int = 0
	for _draw_index: int in LOTTERY_DRAWS:
		_mover._update_move_decision(LOTTERY_STEP)
		advances += 1 if _mover.is_advancing() else 0
		retreats += 1 if _mover.is_retreating() else 0
		both += 1 if _mover.is_advancing() and _mover.is_retreating() else 0
	return Vector3(float(advances) / float(LOTTERY_DRAWS), float(retreats) / float(LOTTERY_DRAWS), float(both))


func _finish_checks() -> void:
	_checking = false
	var s: TankStats = ENEMY_STATS
	var ring: Line2D = _mover.get_node_or_null("Turret/" + EnemyRicochet.RING_NODE_NAME) as Line2D
	var ring_ok: bool = ring != null and ring.default_color.is_equal_approx(EnemyRicochet.RING_COLOR)
	var color_ok: bool = not s.body_color.is_equal_approx(Player.PLAYER_COLORS[PLAYER_2_NUMBER])
	var speed_ratio: float = s.move_speed / PLAYER_STATS.move_speed
	_set_check(0, is_equal_approx(speed_ratio, EXPECTED_SPEED_RATIO) and s.max_bullets == EXPECTED_MAX_BULLETS
			and is_equal_approx(s.bullet_speed / float(Constants.TILE_SIZE), EXPECTED_BULLET_TILES)
			and s.max_bounces == EXPECTED_BOUNCES and is_equal_approx(s.fire_interval, EXPECTED_FIRE_INTERVAL)
			and is_equal_approx(s.aim_fire_rate, EXPECTED_AIM_FIRE_RATE)
			and is_equal_approx(s.dodge_rate, EXPECTED_DODGE_RATE) and is_equal_approx(s.enemy_bullet_dodge_rate, 1.0)
			and is_equal_approx(s.turret_turn_speed_deg, EXPECTED_TURRET_DEG)
			and is_equal_approx(s.watch_turn_speed_deg, EXPECTED_WATCH_DEG)
			and is_equal_approx(s.watch_sweep_deg, EXPECTED_SWEEP_DEG)
			and is_equal_approx(s.aim_lead_ratio, EXPECTED_LEAD_RATIO) and s.max_mines == 0
			and is_equal_approx(s.approach_distance_tiles, EXPECTED_KEEP_TILES)
			and is_equal_approx(s.near_limit_tiles, EXPECTED_NEAR_TILES)
			and s.avoid_ally_fire and ring_ok and color_ok and _max_speed <= s.move_speed + 0.5,
			"自機の %.2f 倍・同時 %d 発・弾 %.2f マス/秒（撃った弾 %.2f・跳ね返り %d 回）・間隔 %.1f 秒・ねらい %.0f%%・回避 %.0f%%・砲台 %.0f 度/秒・白い輪 %s・2P と色ちがい %s" % [
			speed_ratio, s.max_bullets, s.bullet_speed / float(Constants.TILE_SIZE), _bullet_tiles, _bullet_bounces,
			s.fire_interval, s.aim_fire_rate * 100.0, s.dodge_rate * 100.0, s.turret_turn_speed_deg,
			"○" if ring_ok else "×", "○" if color_ok else "×"])
	_set_check(1, _bank_shots > 0 and _bank_direct_shots == 0 and _bank_target.hits > 0
			and is_equal_approx(_bullet_tiles, EXPECTED_BULLET_TILES) and _bullet_bounces == EXPECTED_BOUNCES,
			"撃った %d 発・まっすぐ向いた弾 %d 発・的に当たった %d 回" % [_bank_shots, _bank_direct_shots, _bank_target.hits])
	_set_check(2, _direct_shots > 0 and _direct_bad_shots == 0 and _direct_target.hits > 0,
			"撃った %d 発・的から外れた向き %d 発・的に当たった %d 回" % [_direct_shots, _direct_bad_shots, _direct_target.hits])
	var average: float = _tiles_total / maxf(_move_time, 0.001)
	_set_check(3, _near_time <= _move_time * NEAR_MAX_RATIO and average >= AVERAGE_MIN_TILES
			and average <= AVERAGE_MAX_TILES,
			"平均 %.1f マス・%.1f マスより近い時間 %.1f%%" % [average,
			ENEMY_STATS.near_limit_tiles - NEAR_MARGIN_TILES, _near_time * 100.0 / maxf(_move_time, 0.001)])
	var lottery: Vector3 = _count_lottery()
	_set_check(4, absf(lottery.x - s.advance_chance) <= LOTTERY_TOLERANCE
			and absf(lottery.y - s.retreat_chance) <= LOTTERY_TOLERANCE and lottery.z == 0.0
			and is_equal_approx(s.advance_chance, EXPECTED_ADVANCE)
			and is_equal_approx(s.retreat_chance, EXPECTED_RETREAT),
			"%d 回で前進 %.1f%%・後退 %.1f%%・両方 %d 回" % [LOTTERY_DRAWS, lottery.x * 100.0, lottery.y * 100.0, int(lottery.z)])
	_set_check(5, _lead_shots > 0 and _lead_angle_total > 0.0
			and float(_lead_ok_shots) >= float(_lead_shots) * LEAD_MIN_RATIO,
			"合っている弾 %d/%d・的のいまの場所より平均 %.1f 度先" % [_lead_ok_shots, _lead_shots,
			_lead_angle_total / float(maxi(_lead_shots, 1))])
	var path_blocked: Vector2i = _count_mine_blocked()
	_set_check(6, not s.avoid_mines and path_blocked.x == 0 and path_blocked.y > 0
			and _mine_checked and not _mine_threat_seen and _mine_threat_ignoring_mine
			and not _mine_rolled and _mine_destroyed,
			"道さがしで地雷のマスを通らない数 %d（よける設定なら %d）・地雷を撃つ弾を当たる弾と%s（地雷を見なければ%s）・くじ%s・爆風で%s" % [
			path_blocked.x, path_blocked.y, "みた" if _mine_threat_seen else "みない",
			"みる" if _mine_threat_ignoring_mine else "みない", "を引いた" if _mine_rolled else "は引かない",
			"やられた" if _mine_destroyed else "残った"])
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_PLAIN[_checks[index]], _notes[index]])
	print("ピンクの確認: " + " / ".join(parts))
	for child: Node in _probe_root.get_children():
		child.queue_free()
	_start_play()


func _set_check(index: int, ok: bool, note: String) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_notes[index] = note


func _start_play() -> void:
	var data: StageData = StageLoader.parse("\n".join(STAGE_LINES), "test_enemy_pink")
	for cell: Vector2i in PLAY_CELLS:
		data.enemy_types.append(ENEMY_TYPE)
		data.enemy_cells.append(cell)
	_checking = false
	_build_world(data)


func _build_world(data: StageData) -> void:
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_world = World.new()
	add_child(_world)
	_world.build(data)
