extends Node2D
## 灰＋茶（パトロール・トーチカ）の確認用。R キーでやり直す。
## 始まると、まず 20 秒かけて自動で調べる（自機の位置には当たっても壊れない的を置く）:
## ・性能: 自機の 1.0 倍で動く・同時に5発まで・弾は 5.0 マス/秒で1回跳ね返る・撃つ間隔は 0.3 秒・
##   ねらい撃ち率 100%・砲台は毎秒 180 度・車体は前が灰、後ろが茶の2色
## ・ねらい: 画面の外で、撃った弾が的のほうへ向いていて、的に当たる
## ・動き: 画面の灰＋茶（弾が当たっても壊れない）が、的へ 4 マスくらいまで近づき、
##   それより近くにはほとんどいない
## ・回避率: 画面の外で、まっすぐ飛んでくる弾を、データの率（80%）でよける
## ・味方: 画面の外で、的との間に味方がいる間は撃たず、味方がいなくなったら撃つ。
##   壁で跳ね返す線があるときは、味方がいても、その線で撃って的に当てる（味方には当てない）
## ・予測: 画面の外で、動く的に対して、的のいまの場所ではなく、動く先（3割）を狙って撃つ
## 上の帯には OK・NG だけを出す。くわしい数字は、調べ終わったときに「出力」に1行で出す。
## 調べ終わったら、同じ地形で、灰＋茶2台と本物の自機で遊べるようにする
## （灰＋茶が出る面は 25 面からで、まだ無いため）。

enum Check { WAITING, OK, NG }

## 柱がいくつかある広い地形。的（P）はまん中、灰＋茶は右上と左下のすみから出発する。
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
const ENEMY_TYPE: String = "graybrown"
const ENEMY_SCENE: PackedScene = preload("res://scenes/enemy_graybrown.tscn")
const ENEMY_STATS: TankStats = preload("res://data/enemy_graybrown_stats.tres")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const ENEMY_CELLS: Array[Vector2i] = [Vector2i(23, 2), Vector2i(2, 15)]
const CHECK_SECONDS: float = 20.0
## 仕様書 6-1 の灰＋茶の性能（移動の倍率・同時弾数・弾の速さ・跳ね返る回数）と、撃つ間隔（秒）。
const EXPECTED_SPEED_RATIO: float = 1.0
const SPEED_TOLERANCE: float = 0.02
const EXPECTED_MAX_BULLETS: int = 5
const EXPECTED_BULLET_TILES: float = 5.0
const BULLET_TOLERANCE_TILES: float = 0.05
const EXPECTED_BOUNCES: int = 1
const EXPECTED_FIRE_INTERVAL: float = 0.3
const FIRE_INTERVAL_TOLERANCE: float = 0.04
## 仕様書 7章の灰＋茶のねらい撃ち率と、砲台を自機へ向ける速さ（度/秒）。
const EXPECTED_AIM_FIRE_RATE: float = 1.0
const EXPECTED_TURRET_DEG: float = 180.0
## 画面の外の確認は、画面の地形や、ほかの確認の壁で跳ね返す線ができないように、右へ遠く離して置く
## （灰＋茶は、遠くの壁でも、跳ね返して当たる線があれば見つけて撃つため）。
## 撃つ間隔を測る場所。すぐ前に的を置いて、弾がすぐ消えるようにする（間隔だけが効くように）。
const RAPID_ORIGIN: Vector2 = Vector2(2000.0, 2000.0)
const RAPID_TARGET_OFFSET: Vector2 = Vector2(100.0, 0.0)
## 同時に出せる弾の数とねらいを測る場所。的を遠くに置いて弾を長く残す（的まで約 6 秒。
## 当たる線を探す長さが 1000 px までなので、それより少し近くに置く）。
const SHOT_ORIGIN: Vector2 = Vector2(2000.0, 3000.0)
const SHOT_TARGET_OFFSET: Vector2 = Vector2(960.0, 0.0)
## 弾の向きと、的のいる方向の差が、この角度（度）以内なら「的へ向いている」。
const AIM_TOLERANCE_DEG: float = 5.0
## 的までこのマス数より近くにいた時間が、動いていた時間のこの割合以下なら OK
## （4 マスで止まったあと、その場のまわりを動き回るので、少しだけ内側に入ることがある）。
const NEAR_TILES: float = 3.0
const NEAR_MAX_RATIO: float = 0.1
## 的へ、このマス数までは近づいているはず。
const APPROACH_MAX_TILES: float = 5.0
## 味方の確認をする場所（画面の外）。動かない灰＋茶の右に的を置き、その間に味方を置く。
## 1つ目は壁が無い（ほかの線が無い）ので、味方がいる間は撃てない。途中で味方を消す。
## 2つ目は上に壁があるので、壁で跳ね返す線で撃てる。
const ALLY_ORIGIN: Vector2 = Vector2(2000.0, 4000.0)
const BANK_ORIGIN: Vector2 = Vector2(4000.0, 5000.0)
const ALLY_TARGET_OFFSET: Vector2 = Vector2(256.0, 0.0)
const ALLY_OFFSET: Vector2 = Vector2(128.0, 0.0)
const BANK_WALL_OFFSET: Vector2 = Vector2(128.0, -120.0)
const BANK_WALL_SIZE: Vector2 = Vector2(600.0, 32.0)
const ALLY_REMOVE_SECONDS: float = 8.0
## 回避率: 1回に並べる数、くり返す回数、1回の長さ（秒）、合格の範囲（データの率 80% のまわり）。
const DODGE_PROBES: int = 20
const DODGE_ROUNDS: int = 3
const DODGE_ROUND_SECONDS: float = 2.6
const DODGE_MIN_RATIO: float = 0.6
const DODGE_MAX_RATIO: float = 0.95
const DODGE_ORIGIN: Vector2 = Vector2(600.0, 6000.0)
const DODGE_SPACING: float = 90.0
const DODGE_BULLET_OFFSET: Vector2 = Vector2(-260.0, 0.0)
const DODGE_BULLET_SPREAD: float = 10.0
## 予測: 動く的は、灰＋茶からこの距離（px）の所を、自機と同じ速さで、この幅（px）を上下に往復する。
## ほかの確認の壁で跳ね返す線ができないように、右へ遠く離して置く。
const LEAD_ORIGIN: Vector2 = Vector2(6000.0, 3000.0)
const LEAD_TARGET_OFFSET: Vector2 = Vector2(256.0, 0.0)
const LEAD_TARGET_RANGE: float = 300.0
## 的が向きを変えてからこの秒数の間に撃った弾は数えない（向きを変えた直後は予測が合わないため）。
const LEAD_SETTLE_SECONDS: float = 1.0
## 仕様書 6-2 の予測の強さ（動く先の3割）。撃った向きと、予測した場所への向きの差が、
## この角度（度）以内なら合っているとみなす。敵は、砲台が狙いから Enemy.FIRE_ANGLE_TOLERANCE_DEG
## 度以内に入ったら撃つので、その幅に 1 度の余裕を足す（黒の確認と同じ 6 度）。
## 予測していないと、弾は的のいまの場所のほう（予測した場所より後ろ）へ飛ぶので、
## 「平均して的のいまの場所より先を撃っている」ことも合わせて調べる。
const EXPECTED_LEAD_RATIO: float = 0.3
const LEAD_TOLERANCE_DEG: float = Enemy.FIRE_ANGLE_TOLERANCE_DEG + 1.0
## 合っている弾が、撃った弾のこの割合以上なら OK。
const LEAD_MIN_RATIO: float = 0.8
## 予測を測る灰＋茶の弾は、この距離（px）より遠くへ行ったら消す（壁が無いので、消さないと
## 弾が残り続けて、同時に出せる数の上限で撃てなくなる）。
const LEAD_BULLET_LIMIT: float = 500.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]


## 弾が当たっても壊れない戦車。当たった回数を数える。layer を入れかえて、的にも味方にも使う。
class Dummy:
	extends Tank

	var hits: int = 0
	var layer: int = Constants.LAYER_PLAYER
	## この速さで動く（灰＋茶が予測に使う velocity も入る）。
	var move_velocity: Vector2 = Vector2.ZERO

	func _ready() -> void:
		super()
		collision_layer = layer
		collision_mask = 0

	func _physics_process(delta: float) -> void:
		velocity = move_velocity
		position += move_velocity * delta

	func take_hit() -> void:
		hits += 1


## 弾が当たっても壊れない灰＋茶（画面で動かして、最後まで調べられるように）。
class SafeGrayBrown:
	extends EnemyGrayBrown

	func take_hit() -> void:
		pass


## 巡回で動かない灰＋茶（弾のよけ方だけを測るため）。
class StillGrayBrown:
	extends EnemyGrayBrown

	func _patrol_step(_delta: float) -> void:
		pass


var _world: World = null
var _label: RichTextLabel = null
var _checking: bool = false
var _time: float = 0.0
var _dummy: Dummy = null
var _enemies: Array[EnemyGrayBrown] = []
var _max_speed: float = 0.0
var _min_tiles: float = INF
var _move_time: float = 0.0
var _near_time: float = 0.0
var _probe_root: Node2D = null
## 撃つ間隔を測る灰＋茶（考えさせず、ここから撃てるかぎり撃たせる）。
var _rapid_probe: EnemyGrayBrown = null
var _rapid_last_time: float = -1.0
var _rapid_min_gap: float = INF
## 同時に出せる弾の数とねらいを測る灰＋茶と、その的。
var _shot_probe: EnemyGrayBrown = null
var _shot_target: Dummy = null
var _shots: int = 0
var _bad_aim_shots: int = 0
var _max_live_bullets: int = 0
var _bullet_tiles: float = 0.0
var _bullet_bounces: int = -1
## 味方の確認: 味方がいる間・消したあとに撃った弾の数と、味方に当たった回数。
var _ally: Dummy = null
var _ally_hits: int = 0
var _ally_shots_during: int = 0
var _ally_shots_after: int = 0
## 味方の確認（壁で跳ね返す線があるほう）: 撃った弾の数と、味方・的。
var _bank_ally: Dummy = null
var _bank_target: Dummy = null
var _bank_shots: int = 0
## 予測を測る灰＋茶と、動く的。
var _lead_probe: EnemyGrayBrown = null
var _lead_target: Dummy = null
var _lead_holder: Node2D = null
var _lead_turn_time: float = 0.0
var _lead_shots: int = 0
var _lead_ok_shots: int = 0
var _lead_angle_total: float = 0.0
var _lead_check: Check = Check.WAITING
var _dodge_round: int = 0
var _dodge_time: float = 0.0
var _dodge_probes: Array[Enemy] = []
var _dodge_survived: int = 0
var _spec_check: Check = Check.WAITING
var _aim_check: Check = Check.WAITING
var _move_check: Check = Check.WAITING
var _dodge_check: Check = Check.WAITING
var _ally_check: Check = Check.WAITING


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
	_start_probes()
	_start_dodge_round()


func _process(_delta: float) -> void:
	if _world == null:
		return
	var head: String = "自動確認中 %.0f / %.0f 秒（自機の位置は壊れない的。画面の灰＋茶も壊れない）" % [
			_time, CHECK_SECONDS]
	if not _checking:
		head = "灰＋茶2台と対戦  自機 %s  残りの敵 %d" % [
				"生存" if is_instance_valid(_world.player) else "撃破", _world.enemies_left]
	_label.text = ("%s ・ [R] やり直し\n"
			+ "性能 %s ・ ねらい %s ・ 動き %s ・ 回避率 %s ・ 味方 %s ・ 予測 %s") % [
			head, CHECK_BBCODE[_spec_check], CHECK_BBCODE[_aim_check], CHECK_BBCODE[_move_check],
			CHECK_BBCODE[_dodge_check], CHECK_BBCODE[_ally_check], CHECK_BBCODE[_lead_check]]


func _physics_process(delta: float) -> void:
	if not _checking:
		return
	_time += delta
	if _dodge_check == Check.WAITING:
		_dodge_time += delta
		if _dodge_time >= DODGE_ROUND_SECONDS:
			_finish_dodge_round()
	if _time >= ALLY_REMOVE_SECONDS and _is_ally_present():
		_ally_hits = _ally.hits
		_ally.queue_free()
	# 考える処理を止めてあるので、撃つ間隔を数えるのも、撃つのも、ここからやらせる。
	_rapid_probe.update_fire_cooldown(delta)
	_rapid_probe.try_fire()
	_max_live_bullets = maxi(_max_live_bullets, _shot_probe.get("_live_bullets") as int)
	_move_lead_target()
	for enemy: EnemyGrayBrown in _enemies:
		_max_speed = maxf(_max_speed, enemy.velocity.length())
		var tiles: float = (enemy.global_position.distance_to(_dummy.global_position)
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
	if key_event.physical_keycode == KEY_R:
		_start_play()


## 専用の地形で、的と、壊れない灰＋茶を2台置いて、動きの自動確認を始める。
func _start_check() -> void:
	_build_world(StageLoader.parse("\n".join(STAGE_LINES), "test_enemy_graybrown"))
	_checking = true
	_dummy = _make_dummy(PLAYER_STATS, Constants.LAYER_PLAYER)
	_dummy.position = _world.player.position
	_world.player.queue_free()
	_world.add_child(_dummy)
	for cell: Vector2i in ENEMY_CELLS:
		var enemy: EnemyGrayBrown = _make_enemy(SafeGrayBrown, ENEMY_STATS)
		enemy.position = StageData.cell_to_position(cell)
		enemy.target = _dummy
		enemy.nav = _world.nav
		_world.add_child(enemy)
		_enemies.append(enemy)


## 画面の外に、動かない灰＋茶を4台置く。
## 1台目は考えさせず、すぐ前の的へ撃てるかぎり撃たせる（撃つ間隔 0.3 秒を測る。自分で狙わせると、
## くじを待つ時間や砲台を向け直す時間が入って測れないため）。
## 2台目は遠い的を狙う（弾が長く残るので、同時に5発まで・ねらいを測れる）。
## 3台目は、的との間に味方がいて、ほかの線が無い（味方がいる間は撃てない）。
## 4台目は、的との間に味方がいるが、上の壁で跳ね返す線がある（その線で撃てる）。
## 5台目は、上下に往復する的を撃つ（動く先を予測して撃つかを測る）。
func _start_probes() -> void:
	var stats: TankStats = ENEMY_STATS.duplicate() as TankStats
	stats.move_speed = 0.0
	var rapid_holder: Node2D = _add_holder(_on_rapid_child_entered)
	_rapid_probe = _add_shooter(rapid_holder, stats, RAPID_ORIGIN, RAPID_TARGET_OFFSET)
	_rapid_probe.set_physics_process(false)
	_rapid_probe.aim_turret_at(RAPID_ORIGIN + RAPID_TARGET_OFFSET)
	var shot_holder: Node2D = _add_holder(_on_shot_child_entered)
	_shot_probe = _add_shooter(shot_holder, stats, SHOT_ORIGIN, SHOT_TARGET_OFFSET)
	_shot_target = _shot_probe.target as Dummy

	var ally_holder: Node2D = _add_holder(_on_ally_child_entered)
	_ally = _add_ally(ally_holder, ALLY_ORIGIN + ALLY_OFFSET)
	_add_shooter(ally_holder, stats, ALLY_ORIGIN, ALLY_TARGET_OFFSET)

	var bank_holder: Node2D = _add_holder(_on_bank_child_entered)
	bank_holder.add_child(_make_wall(BANK_ORIGIN + BANK_WALL_OFFSET, BANK_WALL_SIZE))
	_bank_ally = _add_ally(bank_holder, BANK_ORIGIN + ALLY_OFFSET)
	_bank_target = _add_shooter(bank_holder, stats, BANK_ORIGIN, ALLY_TARGET_OFFSET).target as Dummy

	_lead_holder = _add_holder(_on_lead_child_entered)
	_lead_probe = _add_shooter(_lead_holder, stats, LEAD_ORIGIN, LEAD_TARGET_OFFSET)
	_lead_target = _lead_probe.target as Dummy
	_lead_target.move_velocity = Vector2(0.0, PLAYER_STATS.move_speed)


## 予測を測る的を、上下に往復させる。遠くへ行った弾は消す。
func _move_lead_target() -> void:
	var offset: float = _lead_target.position.y - LEAD_ORIGIN.y
	if absf(offset) > LEAD_TARGET_RANGE and signf(offset) == signf(_lead_target.move_velocity.y):
		_lead_target.move_velocity = -_lead_target.move_velocity
		_lead_turn_time = _time
	for child: Node in _lead_holder.get_children():
		var bullet: Bullet = child as Bullet
		if bullet != null and bullet.position.distance_to(LEAD_ORIGIN) > LEAD_BULLET_LIMIT:
			bullet.queue_free()


## 予測を測る灰＋茶が撃った。撃った向きが、「3割予測した場所」への向きと合っているかを見る。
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


## すぐ前の的へ撃ち続ける灰＋茶が撃った。前の1発からの間隔を測る。
func _on_rapid_child_entered(node: Node) -> void:
	if not (node is Bullet):
		return
	if _rapid_last_time >= 0.0:
		_rapid_min_gap = minf(_rapid_min_gap, _time - _rapid_last_time)
	_rapid_last_time = _time


## 遠い的を狙う灰＋茶が撃った。弾の速さ・跳ね返る回数、的へ向いているかを見る。
func _on_shot_child_entered(node: Node) -> void:
	var bullet: Bullet = node as Bullet
	if bullet == null:
		return
	_shots += 1
	_bullet_tiles = bullet.get_speed() / float(Constants.TILE_SIZE)
	_bullet_bounces = bullet.get("_bounces_left") as int
	var wanted: float = (_shot_target.global_position - _shot_probe.global_position).angle()
	if rad_to_deg(absf(angle_difference(bullet.direction.angle(), wanted))) > AIM_TOLERANCE_DEG:
		_bad_aim_shots += 1


func _on_ally_child_entered(node: Node) -> void:
	if not (node is Bullet):
		return
	if _is_ally_present():
		_ally_shots_during += 1
	else:
		_ally_shots_after += 1


func _on_bank_child_entered(node: Node) -> void:
	if node is Bullet:
		_bank_shots += 1


func _is_ally_present() -> bool:
	return is_instance_valid(_ally) and not _ally.is_queued_for_deletion()


## 撃った弾を数えるための入れ物（弾は、撃った戦車の親に足される）を作る。
func _add_holder(on_child_entered: Callable) -> Node2D:
	var holder: Node2D = Node2D.new()
	_probe_root.add_child(holder)
	holder.child_entered_tree.connect(on_child_entered)
	return holder


## holder の中に、的（origin + target_offset）と、それを狙う灰＋茶（origin）を置く。
func _add_shooter(holder: Node2D, stats: TankStats, origin: Vector2,
		target_offset: Vector2) -> EnemyGrayBrown:
	var dummy: Dummy = _make_dummy(PLAYER_STATS, Constants.LAYER_PLAYER)
	dummy.position = origin + target_offset
	holder.add_child(dummy)
	var enemy: EnemyGrayBrown = _make_enemy(EnemyGrayBrown, stats)
	enemy.position = origin
	enemy.target = dummy
	holder.add_child(enemy)
	return enemy


func _add_ally(holder: Node2D, ally_position: Vector2) -> Dummy:
	var ally: Dummy = _make_dummy(ENEMY_STATS, Constants.LAYER_ENEMY)
	ally.position = ally_position
	holder.add_child(ally)
	return ally


## 灰＋茶のシーン（2色の見た目）はそのまま使い、スクリプトと性能だけ差しかえる。
func _make_enemy(script: Script, stats: TankStats) -> EnemyGrayBrown:
	var node: Node = ENEMY_SCENE.instantiate()
	node.set_script(script)
	var enemy: EnemyGrayBrown = node as EnemyGrayBrown
	enemy.stats = stats
	return enemy


func _make_dummy(stats: TankStats, layer: int) -> Dummy:
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(Dummy)
	var dummy: Dummy = node as Dummy
	dummy.stats = stats
	dummy.layer = layer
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


## 回避率を測る1回ぶん。動かない灰＋茶を並べ、1台に1発ずつ、まっすぐ当たる弾を撃ちこむ。
func _start_dodge_round() -> void:
	_dodge_time = 0.0
	_dodge_probes.clear()
	for i: int in DODGE_PROBES:
		var enemy: Enemy = _make_enemy(StillGrayBrown, ENEMY_STATS)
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


## 同じ地形に、灰＋茶2台と本物の自機を置いて遊ぶ。
func _start_play() -> void:
	var data: StageData = StageLoader.parse("\n".join(STAGE_LINES), "test_enemy_graybrown")
	for cell: Vector2i in ENEMY_CELLS:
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


## 車体が2色（前が性能データの灰、後ろがシーンの茶）になっているか。
func _is_two_tone() -> bool:
	var enemy: EnemyGrayBrown = _enemies[0]
	var rear: Sprite2D = enemy.get_node("Body/RearSprite") as Sprite2D
	var front: Sprite2D = enemy.get_node("Body/BodySprite") as Sprite2D
	return (rear.modulate.is_equal_approx(enemy.rear_color)
			and front.modulate.is_equal_approx(ENEMY_STATS.body_color)
			and not rear.modulate.is_equal_approx(front.modulate))


func _finish_checks() -> void:
	var two_tone: bool = _is_two_tone()
	_spec_check = Check.OK if (absf(_max_speed / PLAYER_STATS.move_speed - EXPECTED_SPEED_RATIO)
			<= SPEED_TOLERANCE and _max_live_bullets == EXPECTED_MAX_BULLETS
			and ENEMY_STATS.max_bullets == EXPECTED_MAX_BULLETS
			and absf(_bullet_tiles - EXPECTED_BULLET_TILES) <= BULLET_TOLERANCE_TILES
			and _bullet_bounces == EXPECTED_BOUNCES
			and absf(_rapid_min_gap - EXPECTED_FIRE_INTERVAL) <= FIRE_INTERVAL_TOLERANCE
			and is_equal_approx(ENEMY_STATS.aim_fire_rate, EXPECTED_AIM_FIRE_RATE)
			and is_equal_approx(ENEMY_STATS.turret_turn_speed_deg, EXPECTED_TURRET_DEG)
			and ENEMY_STATS.max_mines == 0 and two_tone) else Check.NG
	_aim_check = Check.OK if (_shots > 0 and _bad_aim_shots == 0
			and _shot_target.hits > 0) else Check.NG
	_move_check = Check.OK if (_near_time <= _move_time * NEAR_MAX_RATIO
			and _min_tiles <= APPROACH_MAX_TILES) else Check.NG
	_ally_check = Check.OK if (_ally_shots_during == 0 and _ally_shots_after > 0 and _ally_hits == 0
			and _bank_shots > 0 and _bank_ally.hits == 0 and _bank_target.hits > 0) else Check.NG
	_lead_check = Check.OK if (is_equal_approx(ENEMY_STATS.aim_lead_ratio, EXPECTED_LEAD_RATIO)
			and _lead_shots > 0 and _lead_angle_total > 0.0
			and float(_lead_ok_shots) >= float(_lead_shots) * LEAD_MIN_RATIO) else Check.NG
	var dodge_total: int = DODGE_PROBES * maxi(_dodge_round, 1)
	print(("灰＋茶の確認: 性能 %s（自機の %.2f 倍・同時 %d 発・弾 %.2f マス/秒・跳ね返り %d 回・"
			+ "撃つ間隔 %.2f 秒・ねらい撃ち率 %.0f%%・砲台 %.0f 度/秒・地雷 %d 個・車体2色 %s）"
			+ " / ねらい %s（撃った %d 発・的から外れた向き %d 発・的に当たった %d 回）"
			+ " / 動き %s（的まで最短 %.1f マス・%.1f マスより近い時間 %.1f%%）"
			+ " / 回避率 %s（%d/%d = %.0f%%・データ %.0f%%）"
			+ " / 味方 %s（線が無いとき: 味方がいる間 %d 発・消したあと %d 発・味方に当たった %d 回。"
			+ "跳ね返す線があるとき: 撃った %d 発・味方に当たった %d 回・的に当たった %d 回）"
			+ " / 予測 %s（データ %.0f%%・合っている弾 %d/%d・的のいまの場所より平均 %.1f 度先）") % [
			CHECK_PLAIN[_spec_check], _max_speed / PLAYER_STATS.move_speed, _max_live_bullets,
			_bullet_tiles, _bullet_bounces, _rapid_min_gap, ENEMY_STATS.aim_fire_rate * 100.0,
			ENEMY_STATS.turret_turn_speed_deg, ENEMY_STATS.max_mines, "○" if two_tone else "×",
			CHECK_PLAIN[_aim_check], _shots, _bad_aim_shots, _shot_target.hits,
			CHECK_PLAIN[_move_check], _min_tiles, NEAR_TILES,
			_near_time * 100.0 / maxf(_move_time, 0.001),
			CHECK_PLAIN[_dodge_check], _dodge_survived, dodge_total,
			float(_dodge_survived) * 100.0 / float(dodge_total), ENEMY_STATS.dodge_rate * 100.0,
			CHECK_PLAIN[_ally_check], _ally_shots_during, _ally_shots_after, _ally_hits,
			_bank_shots, _bank_ally.hits, _bank_target.hits,
			CHECK_PLAIN[_lead_check], ENEMY_STATS.aim_lead_ratio * 100.0, _lead_ok_shots, _lead_shots,
			_lead_angle_total / float(maxi(_lead_shots, 1))])
	for child: Node in _probe_root.get_children():
		child.queue_free()
	_enemies.clear()
	_start_play()
