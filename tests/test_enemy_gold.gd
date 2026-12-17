extends Node2D
## 金（トリックスター（仮））の確認用。R キーでやり直す。
## 始まると、まず 12 秒かけて自動で調べる（自機の位置には当たっても壊れない的を置く）:
## ・性能: データが仕様書 6-1・7章の値（自機と同じ速さ・同時2発・高速弾 10.0 マス/秒で1回跳ね返る・撃つ間隔 0.8 秒・
##   ねらい撃ち率 95%・回避率 自機の弾 55%・敵の弾 90%・砲台 138 度/秒でいつも自機へ向ける・先読み2割・
##   6 マスまで近づく・4 マスより近いと下がる・地雷1個で歩きながらは置かない）。画面の金は地雷を置かない。
##   車体に黒いふちどりがあり、車体と砲台は光沢のある金色（GoldShine のシェーダー）で、
##   車体の色は 3P の自機・黄の敵の色とちがう。味方は撃たない設定
## ・跳ね返り: 画面の外で、まっすぐの線と、上の壁で跳ね返る線の両方があるとき、跳ね返る線で撃って的に当てる
## ・跳ね返り予測: 画面の外で、左右に往復する的を上の壁で跳ね返して撃つとき、的のいまの場所より少し先（2割）を
##   狙う（壁を鏡にして映した点で比べる。的が向きを変えた直後の弾は数えない）
## ・正面: 画面の外で、壁がなく、まっすぐの線しかないときは、1発も撃たない。砲台は的のほうへ向けている
## ・引き撃ち: 画面の外で、的の 2.5 マス右に金を8台置くと、どれも的から離れる向き（斜めもふくむ）へ下がって、
##   4 マスより遠くまで離れる。選ぶ向きは台によってちがい、斜めを選ぶ台もある
## ・距離: 画面の金（弾が当たっても壊れない）が、的から 6 マスくらいまで近づき、4 マスより近くにはほとんどいない
## ・くじ: 次の動きを決めるくじを何度も引くと、後退が約 25% 出る
## ・地雷撃ち: 画面の外で、動かない金が、的のそばにある自機の地雷を撃って爆発させ、爆風で的に当てる
## ・壁こわし: 画面の外で、金に「次のマスが赤い壁」と伝えると、その場に地雷を置いて下がり、爆風の外から
##   撃って爆発させる（金はやられない）
## ・地雷よけ: 画面の外で、敵の地雷のすぐそばに置いた金が、爆風の円から出て、爆発でやられない。
##   道を探すときは、地雷から 3 マス離れたマスも通らない（白と同じ広さ）
## 上の帯には OK・NG だけを出す。くわしい数字は、調べ終わったときに「出力」に1行で出す。
## 調べ終わったら、同じ地形で、金2台と本物の自機で遊べるようにする（金が出る 50 面は、まだ無いため）。

enum Check { WAITING, OK, NG }

## 柱がいくつかある広い地形。的（P）はまん中、金は右上のすみから出発する。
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
const ENEMY_TYPE: String = "gold"
const ENEMY_SCENE: PackedScene = preload("res://scenes/enemy_gold.tscn")
const ENEMY_STATS: TankStats = preload("res://data/enemy_gold_stats.tres")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const YELLOW_STATS: TankStats = preload("res://data/enemy_yellow_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const MOVE_CELL: Vector2i = Vector2i(23, 2)
const PLAY_CELLS: Array[Vector2i] = [Vector2i(23, 2), Vector2i(2, 15)]
const CHECK_SECONDS: float = 12.0
## 仕様書 6-1・7章の金の値。
const EXPECTED_SPEED_RATIO: float = 1.0
const EXPECTED_MAX_BULLETS: int = 2
const EXPECTED_BULLET_TILES: float = 10.0
const EXPECTED_BOUNCES: int = 1
const EXPECTED_FIRE_INTERVAL: float = 0.8
const EXPECTED_AIM_FIRE_RATE: float = 0.95
const EXPECTED_DODGE_RATE: float = 0.55
const EXPECTED_LEAD_RATIO: float = 0.2
const EXPECTED_ENEMY_DODGE_RATE: float = 0.9
const EXPECTED_TURRET_DEG: float = 138.0
const EXPECTED_KEEP_TILES: float = 6.0
const EXPECTED_NEAR_TILES: float = 4.0
const EXPECTED_RETREAT: float = 0.25
## 3P の自機の色（Player.PLAYER_COLORS）。
const PLAYER_3_NUMBER: int = 3
## 画面の外の確認は、ほかの確認の壁で跳ね返す線ができないように、遠く離して置く。
## 跳ね返り: 的は右、壁は上（壁で1回跳ね返る線がある）。正面: 壁なし。
const BANK_ORIGIN: Vector2 = Vector2(4000.0, 5000.0)
const DIRECT_ORIGIN: Vector2 = Vector2(2000.0, 3000.0)
const TARGET_OFFSET: Vector2 = Vector2(256.0, 0.0)
const BANK_WALL_OFFSET: Vector2 = Vector2(128.0, -120.0)
const BANK_WALL_SIZE: Vector2 = Vector2(600.0, 32.0)
## 弾の向きと、的のいる方向の差が、この角度（度）以内なら「まっすぐ的へ向いている」。
const AIM_TOLERANCE_DEG: float = 5.0
## 正面: 砲台を的へ向け終わるまで待つ秒数（138 度/秒なので、半周に約 1.3 秒かかる）。
const TRACK_SETTLE_SECONDS: float = 2.0
## 跳ね返り予測: 金の場所と、的の動き（左右に LEAD_TARGET_RANGE px の幅で往復する）。壁は跳ね返りと同じ置き方。
## 先読みの差は、的の速さが大きいほど開くので、自機より速く動かす。向きを変えたあと LEAD_SETTLE_SECONDS 秒の弾は
## 数えない（砲台が向き直す前に撃つことがあるため）。外れた弾は遠くの何もない所へ飛び続けて、同時に撃てる数を
## ふさぐので、金から LEAD_BULLET_LIMIT px より離れたら消す。
const LEAD_ORIGIN: Vector2 = Vector2(12000.0, 3000.0)
const LEAD_TARGET_SPEED: float = 192.0
const LEAD_TARGET_RANGE: float = 96.0
const LEAD_SETTLE_SECONDS: float = 0.25
const LEAD_BULLET_LIMIT: float = 800.0
const LEAD_MIN_RATIO: float = 0.8
## 引き撃ち: 金を置く場所（BACK_COUNT 台を BACK_SPACING ずつ下へずらす）と、的からの距離。
const BACK_ORIGIN: Vector2 = Vector2(8000.0, 3000.0)
const BACK_COUNT: int = 8
const BACK_SPACING: Vector2 = Vector2(0.0, 1000.0)
const BACK_START_TILES: float = 2.5
## 距離: この時間（秒）がたってから数える（すみから近づいてくる間は数えない）。
const MOVE_SETTLE_SECONDS: float = 4.0
## 距離: near_limit より半マス内側を「近すぎる」とし、その時間がこの割合以下なら OK。平均はこの範囲
## （6 マスまで近づいたあと、8 マスより離れるまでは近づき直さず、後退のくじでも離れるので、上限は 6 マスより
## 高くする。6 回動かして平均 6.8〜9.0 マスだった）。
const NEAR_MARGIN_TILES: float = 0.5
const NEAR_MAX_RATIO: float = 0.1
const AVERAGE_MIN_TILES: float = 4.0
const AVERAGE_MAX_TILES: float = 10.0
## くじ: 引く回数と、率の許す幅。
const LOTTERY_DRAWS: int = 2000
const LOTTERY_TOLERANCE: float = 0.04
## くじを必ず引かせるために、1回で進める時間（秒。くじの間隔より長い）。
const LOTTERY_STEP: float = 100.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
## 地雷撃ち: 金の右 ATTACK_MINE_OFFSET に地雷、その下 ATTACK_TARGET_OFFSET に的（爆風の中・地雷が反応する距離の外）。
const ATTACK_ORIGIN: Vector2 = Vector2(2000.0, 6000.0)
const ATTACK_MINE_OFFSET: Vector2 = Vector2(220.0, 0.0)
const ATTACK_TARGET_OFFSET: Vector2 = Vector2(0.0, 40.0)
## 壁こわし: BREACH_START_SECONDS 秒に「右が赤い壁」と伝える。的は遠く（近づかない・狙えない所）に置く。
const BREACH_ORIGIN: Vector2 = Vector2(6000.0, 6000.0)
const BREACH_TARGET_OFFSET: Vector2 = Vector2(0.0, 1000.0)
const BREACH_START_SECONDS: float = 0.5
## 地雷よけ: 金の左 AVOID_MINE_OFFSET に金自身の地雷を置く。AVOID_SETTLE_SECONDS 秒（爆風の外へ出るのに
## かかる時間より長い）たってから、地雷が残っている間に、爆風の円（Mine.BLAST_RADIUS）の中にいた時間を数え、
## AVOID_MAX_RATIO 以下なら OK（白の確認と同じ基準）。爆風が届きそうな所（MINE_AVOID_DISTANCE）は、
## 出たあとも巡回で境目を出入りするので数えない。地雷は 10 秒で爆発するので、そのときに無事かも見る。
const AVOID_ORIGIN: Vector2 = Vector2(10000.0, 6000.0)
const AVOID_MINE_OFFSET: Vector2 = Vector2(-40.0, 0.0)
const AVOID_SETTLE_SECONDS: float = 1.0
const AVOID_MAX_RATIO: float = 0.1
## 道さがしの確認で、地雷を置くマス（画面の地形の床）と、通らないはずのマス（地雷から右へ 3 マス）。
const PATH_MINE_CELL: Vector2i = Vector2i(5, 14)
const PATH_FAR_CELL: Vector2i = Vector2i(8, 14)
const CHECK_NAMES: Array[String] = ["性能", "跳ね返り", "跳ね返り予測", "正面", "引き撃ち", "距離", "くじ", "地雷撃ち", "壁こわし", "地雷よけ"]
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]


## 弾が当たっても壊れない戦車。当たった回数を数える。
class Dummy:
	extends Tank

	var hits: int = 0

	func _ready() -> void:
		super()
		collision_layer = Constants.LAYER_PLAYER
		collision_mask = 0

	func _physics_process(_delta: float) -> void:
		pass

	func take_hit() -> void:
		hits += 1


## 弾が当たっても壊れず、左右に往復する的。
class MovingDummy:
	extends Tank

	var center_x: float = 0.0
	var speed: float = 0.0
	var span: float = 0.0
	## 最後に向きを変えたときの、物理フレームの番号。
	var turned_frame: int = 0

	func _ready() -> void:
		super()
		collision_layer = Constants.LAYER_PLAYER
		collision_mask = 0
		center_x = position.x
		velocity = Vector2(speed, 0.0)

	func _physics_process(delta: float) -> void:
		var offset: float = position.x - center_x
		if absf(offset) > span and signf(offset) == signf(velocity.x):
			velocity = -velocity
			turned_frame = Engine.get_physics_frames()
		position += velocity * delta

	func take_hit() -> void:
		pass


## 弾が当たっても壊れない金（画面で動かして、最後まで調べられるように）。当たった回数は数える。
class SafeGold:
	extends EnemyTrickster

	var hits: int = 0

	func take_hit() -> void:
		hits += 1


var _world: World = null
var _label: RichTextLabel = null
var _checking: bool = false
var _time: float = 0.0
var _checks: Array[Check] = []
var _notes: Array[String] = []
var _probe_root: Node2D = null
var _mover: EnemyTrickster = null
var _dummy: Dummy = null
var _max_speed: float = 0.0
var _move_time: float = 0.0
var _near_time: float = 0.0
var _tiles_total: float = 0.0
var _bank_target: Dummy = null
var _bank_probe: EnemyTrickster = null
var _bank_shots: int = 0
var _bank_direct_shots: int = 0
var _bullet_tiles: float = 0.0
var _bullet_bounces: int = -1
var _direct_target: Dummy = null
var _direct_probe: EnemyTrickster = null
var _direct_shots: int = 0
## 跳ね返り予測: 金・的、数えた弾、予測した場所を狙った弾、いまの場所を狙った弾。
var _lead_probe: EnemyTrickster = null
var _lead_target: MovingDummy = null
var _lead_shots: int = 0
var _lead_on_lead: int = 0
var _lead_on_now: int = 0
## 正面: 砲台の向きと、的のいる方向の差（度）の、落ち着いてからの最大。
var _direct_turret_error: float = 0.0
## 引き撃ち: 金・的、はじめに選んだ下がる向き、離れる向きとの内積の最小、いちばん離れた距離（マス）。
var _back_probes: Array[EnemyTrickster] = []
var _back_targets: Array[Dummy] = []
var _back_first: Array[Vector2] = []
var _back_min_dot: Array[float] = []
var _back_max_tiles: Array[float] = []
## 画面の金が地雷を置いたか。
var _mover_placed_mine: bool = false
var _attack_target: Dummy = null
var _attack_mine: Mine = null
var _breach_probe: SafeGold = null
var _breach_started: bool = false
## 壁こわし: 置いた地雷と、それが爆発したときの金との距離（px）。
var _breach_mine: Mine = null
var _breach_placed: bool = false
var _breach_gone: bool = false
var _breach_distance: float = 0.0
var _avoid_probe: SafeGold = null
var _avoid_mine: Mine = null
## 地雷よけ: 数えた時間と、そのうち爆風の円の中にいた時間（秒）。
var _avoid_time: float = 0.0
var _avoid_in_zone_time: float = 0.0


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
	var head: String = "自動確認中 %.0f / %.0f 秒（自機の位置は壊れない的。画面の金も壊れない）" % [
			_time, CHECK_SECONDS]
	if not _checking:
		head = "金2台と対戦  自機 %s  残りの敵 %d" % [
				"生存" if is_instance_valid(_world.player) else "撃破", _world.enemies_left]
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s" % [CHECK_NAMES[index], CHECK_BBCODE[_checks[index]]])
	_label.text = "%s ・ [R] やり直し\n%s" % [head, " ・ ".join(parts)]


func _physics_process(delta: float) -> void:
	if not _checking:
		return
	_time += delta
	_update_back_probes()
	_update_mine_probes()
	_free_far_lead_bullets()
	if _time >= TRACK_SETTLE_SECONDS:
		var turret: Node2D = _direct_probe.get("_turret") as Node2D
		var wanted: float = (_direct_target.global_position - _direct_probe.global_position).angle()
		_direct_turret_error = maxf(_direct_turret_error,
				rad_to_deg(absf(angle_difference(turret.global_rotation, wanted))))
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


## 専用の地形で、的と、壊れない金を1台置いて、動きの自動確認を始める。
func _start_check() -> void:
	_build_world(StageLoader.parse("\n".join(STAGE_LINES), "test_enemy_gold"))
	_checking = true
	_dummy = _make_dummy(PLAYER_STATS)
	_dummy.position = _world.player.position
	_world.player.queue_free()
	_world.add_child(_dummy)
	_mover = _make_enemy(SafeGold, ENEMY_STATS)
	_mover.position = StageData.cell_to_position(MOVE_CELL)
	_mover.target = _dummy
	_mover.nav = _world.nav
	_world.add_child(_mover)


## 画面の外に、動かない金を2台（跳ね返り・正面）と、下がり方を見る金を BACK_COUNT 台置く。
## 動かない金は必ず撃つ（ねらい撃ち率 100%）。
func _start_probes() -> void:
	var stats: TankStats = ENEMY_STATS.duplicate() as TankStats
	stats.move_speed = 0.0
	stats.aim_fire_rate = 1.0
	var bank_holder: Node2D = _add_holder(_on_bank_child_entered)
	bank_holder.add_child(_make_wall(BANK_ORIGIN + BANK_WALL_OFFSET, BANK_WALL_SIZE))
	_bank_probe = _add_shooter(bank_holder, stats, BANK_ORIGIN, TARGET_OFFSET)
	_bank_target = _bank_probe.target as Dummy
	var direct_holder: Node2D = _add_holder(_on_direct_child_entered)
	_direct_probe = _add_shooter(direct_holder, stats, DIRECT_ORIGIN, TARGET_OFFSET)
	_direct_target = _direct_probe.target as Dummy
	_start_lead_probe(stats)
	var back_offset: Vector2 = Vector2(-BACK_START_TILES * float(Constants.TILE_SIZE), 0.0)
	for index: int in BACK_COUNT:
		var holder: Node2D = _add_holder(func(_node: Node) -> void: pass)
		var probe: EnemyTrickster = _add_shooter(holder, ENEMY_STATS, BACK_ORIGIN + BACK_SPACING * float(index),
				back_offset)
		_back_probes.append(probe)
		_back_targets.append(probe.target as Dummy)
		_back_first.append(Vector2.ZERO)
		_back_min_dot.append(INF)
		_back_max_tiles.append(0.0)
	_start_mine_probes()


## 跳ね返り予測の金と、上の壁と、左右に往復する的を置く。
func _start_lead_probe(stats: TankStats) -> void:
	var holder: Node2D = _add_holder(_on_lead_child_entered)
	holder.add_child(_make_wall(LEAD_ORIGIN + BANK_WALL_OFFSET, BANK_WALL_SIZE))
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(MovingDummy)
	_lead_target = node as MovingDummy
	_lead_target.stats = PLAYER_STATS
	_lead_target.speed = LEAD_TARGET_SPEED
	_lead_target.span = LEAD_TARGET_RANGE
	_lead_target.position = LEAD_ORIGIN + TARGET_OFFSET
	holder.add_child(_lead_target)
	_lead_probe = _make_enemy(SafeGold, stats)
	_lead_probe.position = LEAD_ORIGIN
	_lead_probe.target = _lead_target
	holder.add_child(_lead_probe)


## 跳ね返り予測の金が撃った弾のうち、遠くへ外れたものを消す。
func _free_far_lead_bullets() -> void:
	for child: Node in _lead_probe.get_parent().get_children():
		var bullet: Bullet = child as Bullet
		if bullet != null and bullet.global_position.distance_to(_lead_probe.global_position) > LEAD_BULLET_LIMIT:
			bullet.queue_free()


## 跳ね返り予測の金が撃った。上の壁を鏡にして、予測した場所・いまの場所を壁の向こうへ映した点を求め、
## 撃った向きがどちらに近いかを数える（跳ね返る所の弾の中心は、壁の下の面から弾の半径ぶん下）。
func _on_lead_child_entered(node: Node) -> void:
	var bullet: Bullet = node as Bullet
	var settle_frames: float = LEAD_SETTLE_SECONDS * float(Engine.physics_ticks_per_second)
	if bullet == null or float(Engine.get_physics_frames() - _lead_target.turned_frame) < settle_frames:
		return
	var origin: Vector2 = _lead_probe.global_position
	var mirror_y: float = LEAD_ORIGIN.y + BANK_WALL_OFFSET.y + BANK_WALL_SIZE.y * 0.5 + Bullet.RADIUS
	var now_point: Vector2 = _lead_target.global_position
	var now_mirror: Vector2 = Vector2(now_point.x, 2.0 * mirror_y - now_point.y)
	# 跳ね返る所は、金から映した点への線と、鏡の線が交わる所。
	var bounce: Vector2 = origin.lerp(now_mirror, (mirror_y - origin.y) / (now_mirror.y - origin.y))
	var lead_point: Vector2 = LeadAim.get_ricochet_lead_point(_lead_probe, _lead_target, bounce)
	var lead_mirror: Vector2 = Vector2(lead_point.x, 2.0 * mirror_y - lead_point.y)
	var shot: float = bullet.direction.angle()
	var lead_error: float = absf(angle_difference(shot, (lead_mirror - origin).angle()))
	var now_error: float = absf(angle_difference(shot, (now_mirror - origin).angle()))
	_lead_shots += 1
	if lead_error < now_error:
		_lead_on_lead += 1
	else:
		_lead_on_now += 1


## 地雷撃ち・壁こわし・地雷よけの金を置く。
func _start_mine_probes() -> void:
	var still: TankStats = ENEMY_STATS.duplicate() as TankStats
	still.move_speed = 0.0
	var attack_holder: Node2D = _add_holder(func(_node: Node) -> void: pass)
	var attack_probe: EnemyTrickster = _add_shooter(attack_holder, still, ATTACK_ORIGIN,
			ATTACK_MINE_OFFSET + ATTACK_TARGET_OFFSET)
	_attack_target = attack_probe.target as Dummy
	_attack_mine = _place_mine(attack_holder, ATTACK_ORIGIN + ATTACK_MINE_OFFSET, _attack_target)
	var breach_holder: Node2D = _add_holder(func(_node: Node) -> void: pass)
	_breach_probe = _add_shooter(breach_holder, ENEMY_STATS, BREACH_ORIGIN, BREACH_TARGET_OFFSET) as SafeGold
	var avoid_holder: Node2D = _add_holder(func(_node: Node) -> void: pass)
	_avoid_probe = _add_shooter(avoid_holder, ENEMY_STATS, AVOID_ORIGIN, BREACH_TARGET_OFFSET) as SafeGold
	_avoid_mine = _place_mine(avoid_holder, AVOID_ORIGIN + AVOID_MINE_OFFSET, _avoid_probe)


## 地雷の確認を1フレームぶん進める。
func _update_mine_probes() -> void:
	for node: Node in get_tree().get_nodes_in_group(Mine.GROUP):
		var mine: Mine = node as Mine
		if mine == null:
			continue
		if mine.placer_id == _mover.get_instance_id():
			_mover_placed_mine = true
		elif mine.placer_id == _breach_probe.get_instance_id() and _breach_mine == null:
			_breach_mine = mine
			_breach_placed = true
	if not _breach_started and _time >= BREACH_START_SECONDS:
		_breach_started = true
		_breach_probe._breach_wall_ahead(Vector2.RIGHT)
	# 地雷があるうちは距離を測り続ける。爆発したら、その直前の距離が残る。
	if _breach_placed and _is_alive(_breach_mine):
		_breach_distance = _breach_probe.global_position.distance_to(_breach_mine.global_position)
	elif _breach_placed:
		_breach_gone = true
	if _time >= AVOID_SETTLE_SECONDS and _is_alive(_avoid_mine):
		_avoid_time += get_physics_process_delta_time()
		if _avoid_probe.global_position.distance_to(_avoid_mine.global_position) < Mine.BLAST_RADIUS:
			_avoid_in_zone_time += get_physics_process_delta_time()


## 引き撃ちの確認: 下がっている間の向き（的から離れる向きか）と、いちばん離れた距離を記録する。
func _update_back_probes() -> void:
	for index: int in BACK_COUNT:
		var probe: EnemyTrickster = _back_probes[index]
		var target_position: Vector2 = _back_targets[index].global_position
		_back_max_tiles[index] = maxf(_back_max_tiles[index],
				probe.global_position.distance_to(target_position) / float(Constants.TILE_SIZE))
		if not probe.is_backing() or probe.velocity.length() < 1.0:
			continue
		var heading: Vector2 = probe.velocity.normalized()
		if _back_first[index].is_zero_approx():
			_back_first[index] = heading
		var away: Vector2 = (probe.global_position - target_position).normalized()
		_back_min_dot[index] = minf(_back_min_dot[index], heading.dot(away))


## 跳ね返りの確認の金が撃った。的へまっすぐ向いていない（壁で跳ね返す）弾かを見る。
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
	if node is Bullet:
		_direct_shots += 1


## placer が置いたことにした地雷を mine_position に置く。
func _place_mine(parent: Node, mine_position: Vector2, placer: Tank) -> Mine:
	var mine: Mine = Tank.MINE_SCENE.instantiate() as Mine
	mine.position = mine_position
	mine.setup(placer)
	parent.add_child(mine)
	return mine


## 爆発して消えた地雷（もう無いオブジェクト）も渡せるように、引数の型は Variant にしてある。
func _is_alive(node: Variant) -> bool:
	return is_instance_valid(node) and not (node as Node).is_queued_for_deletion()


## 道さがしの確認: 画面の地形に金自身の地雷を置き、3 マス離れたマスを通らないマスに数えるか。
func _is_far_cell_blocked() -> bool:
	var mine: Mine = _place_mine(_world, StageData.cell_to_position(PATH_MINE_CELL), _mover)
	var blocked: bool = _mover._get_blocked_cells().has(PATH_FAR_CELL)
	mine.queue_free()
	return blocked


## 撃った弾を数えるための入れ物（弾は、撃った戦車の親に足される）を作る。
func _add_holder(on_child_entered: Callable) -> Node2D:
	var holder: Node2D = Node2D.new()
	_probe_root.add_child(holder)
	holder.child_entered_tree.connect(on_child_entered)
	return holder


## holder の中に、的（origin + target_offset）と、それを狙う金（origin）を置く。
func _add_shooter(holder: Node2D, stats: TankStats, origin: Vector2, target_offset: Vector2) -> EnemyTrickster:
	var dummy: Dummy = _make_dummy(PLAYER_STATS)
	dummy.position = origin + target_offset
	holder.add_child(dummy)
	var enemy: EnemyTrickster = _make_enemy(SafeGold, stats)
	enemy.position = origin
	enemy.target = dummy
	holder.add_child(enemy)
	return enemy


func _make_enemy(script: Script, stats: TankStats) -> EnemyTrickster:
	var node: Node = ENEMY_SCENE.instantiate()
	node.set_script(script)
	var enemy: EnemyTrickster = node as EnemyTrickster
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


## 次の動きを決めるくじを、画面の金で何度も引いて、後退の出る割合を数える。
func _count_lottery() -> float:
	var retreats: int = 0
	for _draw_index: int in LOTTERY_DRAWS:
		_mover._update_move_decision(LOTTERY_STEP)
		retreats += 1 if _mover.is_retreating() else 0
	return float(retreats) / float(LOTTERY_DRAWS)


func _finish_checks() -> void:
	_checking = false
	var s: TankStats = ENEMY_STATS
	var outline: Sprite2D = _mover.get_node_or_null("Body/" + EnemyTrickster.OUTLINE_NODE_NAME) as Sprite2D
	var outline_ok: bool = (outline != null and outline.get_index() == 0
			and outline.modulate.is_equal_approx(EnemyTrickster.OUTLINE_COLOR))
	var body_sprite: Sprite2D = _mover.get_node("Body/BodySprite") as Sprite2D
	var turret_sprite: Sprite2D = _mover.get_node("Turret/TurretSprite") as Sprite2D
	var shine_ok: bool = (body_sprite.material == GoldShine.get_material()
			and turret_sprite.material == GoldShine.get_material())
	var color_ok: bool = (not s.body_color.is_equal_approx(Player.PLAYER_COLORS[PLAYER_3_NUMBER])
			and not s.body_color.is_equal_approx(YELLOW_STATS.body_color))
	var speed_ratio: float = s.move_speed / PLAYER_STATS.move_speed
	_set_check(0, is_equal_approx(speed_ratio, EXPECTED_SPEED_RATIO) and s.max_bullets == EXPECTED_MAX_BULLETS
			and is_equal_approx(s.bullet_speed / float(Constants.TILE_SIZE), EXPECTED_BULLET_TILES)
			and s.max_bounces == EXPECTED_BOUNCES and is_equal_approx(s.fire_interval, EXPECTED_FIRE_INTERVAL)
			and is_equal_approx(s.aim_fire_rate, EXPECTED_AIM_FIRE_RATE)
			and is_equal_approx(s.dodge_rate, EXPECTED_DODGE_RATE)
			and is_equal_approx(s.enemy_bullet_dodge_rate, EXPECTED_ENEMY_DODGE_RATE)
			and is_equal_approx(s.turret_turn_speed_deg, EXPECTED_TURRET_DEG) and s.track_target_while_patrol
			and is_equal_approx(s.aim_lead_ratio, EXPECTED_LEAD_RATIO) and s.max_mines == 1 and is_zero_approx(s.mine_interval)
			and not _mover_placed_mine
			and is_equal_approx(s.approach_distance_tiles, EXPECTED_KEEP_TILES)
			and is_equal_approx(s.near_limit_tiles, EXPECTED_NEAR_TILES)
			and s.avoid_ally_fire and s.avoid_mines and outline_ok and shine_ok and color_ok and _max_speed <= s.move_speed + 0.5,
			"自機の %.2f 倍・同時 %d 発・弾 %.2f マス/秒（撃った弾 %.2f・跳ね返り %d 回）・間隔 %.1f 秒・ねらい %.0f%%・回避 %.0f%%（敵の弾 %.0f%%）・砲台 %.0f 度/秒・先読み %.0f%%・黒いふちどり %s・光沢 %s・3P と黄と色ちがい %s・画面の金が地雷を%s" % [
			speed_ratio, s.max_bullets, s.bullet_speed / float(Constants.TILE_SIZE), _bullet_tiles, _bullet_bounces,
			s.fire_interval, s.aim_fire_rate * 100.0, s.dodge_rate * 100.0, s.enemy_bullet_dodge_rate * 100.0,
			s.turret_turn_speed_deg, s.aim_lead_ratio * 100.0, "○" if outline_ok else "×", "○" if shine_ok else "×", "○" if color_ok else "×",
			"置いた" if _mover_placed_mine else "置かない"])
	_set_check(1, _bank_shots > 0 and _bank_direct_shots == 0 and _bank_target.hits > 0
			and is_equal_approx(_bullet_tiles, EXPECTED_BULLET_TILES) and _bullet_bounces == EXPECTED_BOUNCES,
			"撃った %d 発・まっすぐ向いた弾 %d 発・的に当たった %d 回" % [_bank_shots, _bank_direct_shots, _bank_target.hits])
	_set_check(2, _lead_shots > 0 and float(_lead_on_lead) >= float(_lead_shots) * LEAD_MIN_RATIO,
			"撃った %d 発・予測した場所 %d 発・いまの場所 %d 発" % [_lead_shots, _lead_on_lead, _lead_on_now])
	_set_check(3, _direct_shots == 0 and _direct_target.hits == 0 and _direct_turret_error <= AIM_TOLERANCE_DEG,
			"撃った %d 発・的に当たった %d 回・砲台と的の向きの差 最大 %.1f 度" % [
			_direct_shots, _direct_target.hits, _direct_turret_error])
	_finish_back_check()
	var average: float = _tiles_total / maxf(_move_time, 0.001)
	_set_check(5, _near_time <= _move_time * NEAR_MAX_RATIO and average >= AVERAGE_MIN_TILES
			and average <= AVERAGE_MAX_TILES,
			"平均 %.1f マス・%.1f マスより近い時間 %.1f%%" % [average,
			ENEMY_STATS.near_limit_tiles - NEAR_MARGIN_TILES, _near_time * 100.0 / maxf(_move_time, 0.001)])
	var retreat: float = _count_lottery()
	_set_check(6, absf(retreat - s.retreat_chance) <= LOTTERY_TOLERANCE
			and is_equal_approx(s.retreat_chance, EXPECTED_RETREAT) and is_zero_approx(s.advance_chance),
			"%d 回で後退 %.1f%%" % [LOTTERY_DRAWS, retreat * 100.0])
	_finish_mine_checks()
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_PLAIN[_checks[index]], _notes[index]])
	print("金の確認: " + " / ".join(parts))
	for child: Node in _probe_root.get_children():
		child.queue_free()
	_start_play()


## 引き撃ちの確認をまとめる。どの台も離れる向きだけへ下がって 4 マスより遠くまで離れ、
## はじめに選んだ向きが台によってちがい（でたらめに選ぶ）、斜めを選んだ台もあれば OK。
func _finish_back_check() -> void:
	var all_away: bool = true
	var min_tiles: float = INF
	var worst_dot: float = INF
	var kinds: Array[Vector2] = []
	var diagonal: int = 0
	for index: int in BACK_COUNT:
		var first: Vector2 = _back_first[index]
		min_tiles = minf(min_tiles, _back_max_tiles[index])
		worst_dot = minf(worst_dot, _back_min_dot[index])
		if first.is_zero_approx():
			all_away = false
			continue
		var rounded: Vector2 = first.snapped(Vector2(0.5, 0.5))
		if not kinds.has(rounded):
			kinds.append(rounded)
		if absf(first.x) > 0.3 and absf(first.y) > 0.3:
			diagonal += 1
	all_away = all_away and worst_dot > EnemyPatrol.NEAR_TOWARD_DOT
	_set_check(4, all_away and min_tiles >= ENEMY_STATS.near_limit_tiles and kinds.size() >= 2 and diagonal > 0,
			"%d 台とも離れる向きへ %s（向きと離れる向きの内積 最小 %.2f）・いちばん離れた距離の最小 %.1f マス・向き %d 種類・斜め %d 台" % [
			BACK_COUNT, "下がった" if all_away else "下がらなかった", worst_dot, min_tiles, kinds.size(), diagonal])


## 地雷撃ち・壁こわし・地雷よけの確認をまとめる。
func _finish_mine_checks() -> void:
	var attack_mine_gone: bool = not _is_alive(_attack_mine)
	_set_check(7, attack_mine_gone and _attack_target.hits > 0,
			"地雷が%s・的が爆風に%s" % ["爆発した" if attack_mine_gone else "残った",
			"かかった" if _attack_target.hits > 0 else "かからない"])
	_set_check(8, _breach_placed and _breach_gone and _breach_probe.hits == 0
			and _breach_distance >= EnemyMineLayer.MINE_AVOID_DISTANCE - 1.0,
			"地雷を%s・%s（そのときの距離 %.0f px）・金が%s" % ["置いた" if _breach_placed else "置かない",
			"撃って爆発させた" if _breach_gone else "爆発しない", _breach_distance,
			"やられた" if _breach_probe.hits > 0 else "無事"])
	var far_blocked: bool = _is_far_cell_blocked()
	_set_check(9, _avoid_time > 0.0 and _avoid_in_zone_time <= _avoid_time * AVOID_MAX_RATIO
			and _avoid_probe.hits == 0 and far_blocked,
			"爆風の円（%.0f px 以内）にいた時間 %.1f / %.1f 秒・爆発で金が%s・道さがしで 3 マス先を%s" % [
			Mine.BLAST_RADIUS, _avoid_in_zone_time, _avoid_time,
			"やられた" if _avoid_probe.hits > 0 else "無事", "通らない" if far_blocked else "通る"])


func _set_check(index: int, ok: bool, note: String) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_notes[index] = note


func _start_play() -> void:
	var data: StageData = StageLoader.parse("\n".join(STAGE_LINES), "test_enemy_gold")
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
