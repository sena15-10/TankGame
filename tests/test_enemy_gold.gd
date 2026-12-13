extends Node2D
## 金（トリックスター（仮））の確認用。R キーでやり直す。
## 始まると、まず 12 秒かけて自動で調べる（自機の位置には当たっても壊れない的を置く）:
## ・性能: データが仕様書 6-1・7章の値（自機と同じ速さ・同時2発・弾 7.5 マス/秒で1回跳ね返る・撃つ間隔 1.0 秒・
##   ねらい撃ち率 60%・回避率 自機の弾 65%・敵の弾 90%・砲台 200 度/秒でいつも自機へ向ける・先読みなし・
##   6 マスまで近づく・4 マスより近いと下がる・地雷なし）。車体に黒いふちどりがあり、
##   車体の色は 3P の自機・黄の敵の色とちがう。味方は撃たない設定
## ・跳ね返り: 画面の外で、まっすぐの線と、上の壁で跳ね返る線の両方があるとき、跳ね返る線で撃って的に当てる
## ・正面: 画面の外で、壁がなく、まっすぐの線しかないときは、1発も撃たない。砲台は的のほうへ向けている
## ・引き撃ち: 画面の外で、的の 2.5 マス右に金を8台置くと、どれも的から離れる向き（斜めもふくむ）へ下がって、
##   4 マスより遠くまで離れる。選ぶ向きは台によってちがい、斜めを選ぶ台もある
## ・距離: 画面の金（弾が当たっても壊れない）が、的から 6 マスくらいまで近づき、4 マスより近くにはほとんどいない
## ・くじ: 次の動きを決めるくじを何度も引くと、後退が約 25% 出る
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
const EXPECTED_BULLET_TILES: float = 7.5
const EXPECTED_BOUNCES: int = 1
const EXPECTED_FIRE_INTERVAL: float = 1.0
const EXPECTED_AIM_FIRE_RATE: float = 0.6
const EXPECTED_DODGE_RATE: float = 0.65
const EXPECTED_ENEMY_DODGE_RATE: float = 0.9
const EXPECTED_TURRET_DEG: float = 200.0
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
## 正面: 砲台を的へ向け終わるまで待つ秒数（200 度/秒なので、半周でも 1 秒かからない）。
const TRACK_SETTLE_SECONDS: float = 2.0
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
const CHECK_NAMES: Array[String] = ["性能", "跳ね返り", "正面", "引き撃ち", "距離", "くじ"]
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


## 弾が当たっても壊れない金（画面で動かして、最後まで調べられるように）。
class SafeGold:
	extends EnemyTrickster

	func take_hit() -> void:
		pass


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
## 正面: 砲台の向きと、的のいる方向の差（度）の、落ち着いてからの最大。
var _direct_turret_error: float = 0.0
## 引き撃ち: 金・的、はじめに選んだ下がる向き、離れる向きとの内積の最小、いちばん離れた距離（マス）。
var _back_probes: Array[EnemyTrickster] = []
var _back_targets: Array[Dummy] = []
var _back_first: Array[Vector2] = []
var _back_min_dot: Array[float] = []
var _back_max_tiles: Array[float] = []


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
			and is_zero_approx(s.aim_lead_ratio) and s.max_mines == 0
			and is_equal_approx(s.approach_distance_tiles, EXPECTED_KEEP_TILES)
			and is_equal_approx(s.near_limit_tiles, EXPECTED_NEAR_TILES)
			and s.avoid_ally_fire and s.avoid_mines and outline_ok and color_ok and _max_speed <= s.move_speed + 0.5,
			"自機の %.2f 倍・同時 %d 発・弾 %.2f マス/秒（撃った弾 %.2f・跳ね返り %d 回）・間隔 %.1f 秒・ねらい %.0f%%・回避 %.0f%%（敵の弾 %.0f%%）・砲台 %.0f 度/秒・黒いふちどり %s・3P と黄と色ちがい %s" % [
			speed_ratio, s.max_bullets, s.bullet_speed / float(Constants.TILE_SIZE), _bullet_tiles, _bullet_bounces,
			s.fire_interval, s.aim_fire_rate * 100.0, s.dodge_rate * 100.0, s.enemy_bullet_dodge_rate * 100.0,
			s.turret_turn_speed_deg, "○" if outline_ok else "×", "○" if color_ok else "×"])
	_set_check(1, _bank_shots > 0 and _bank_direct_shots == 0 and _bank_target.hits > 0
			and is_equal_approx(_bullet_tiles, EXPECTED_BULLET_TILES) and _bullet_bounces == EXPECTED_BOUNCES,
			"撃った %d 発・まっすぐ向いた弾 %d 発・的に当たった %d 回" % [_bank_shots, _bank_direct_shots, _bank_target.hits])
	_set_check(2, _direct_shots == 0 and _direct_target.hits == 0 and _direct_turret_error <= AIM_TOLERANCE_DEG,
			"撃った %d 発・的に当たった %d 回・砲台と的の向きの差 最大 %.1f 度" % [
			_direct_shots, _direct_target.hits, _direct_turret_error])
	_finish_back_check()
	var average: float = _tiles_total / maxf(_move_time, 0.001)
	_set_check(4, _near_time <= _move_time * NEAR_MAX_RATIO and average >= AVERAGE_MIN_TILES
			and average <= AVERAGE_MAX_TILES,
			"平均 %.1f マス・%.1f マスより近い時間 %.1f%%" % [average,
			ENEMY_STATS.near_limit_tiles - NEAR_MARGIN_TILES, _near_time * 100.0 / maxf(_move_time, 0.001)])
	var retreat: float = _count_lottery()
	_set_check(5, absf(retreat - s.retreat_chance) <= LOTTERY_TOLERANCE
			and is_equal_approx(s.retreat_chance, EXPECTED_RETREAT) and is_zero_approx(s.advance_chance),
			"%d 回で後退 %.1f%%" % [LOTTERY_DRAWS, retreat * 100.0])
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
	_set_check(3, all_away and min_tiles >= ENEMY_STATS.near_limit_tiles and kinds.size() >= 2 and diagonal > 0,
			"%d 台とも離れる向きへ %s（向きと離れる向きの内積 最小 %.2f）・いちばん離れた距離の最小 %.1f マス・向き %d 種類・斜め %d 台" % [
			BACK_COUNT, "下がった" if all_away else "下がらなかった", worst_dot, min_tiles, kinds.size(), diagonal])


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
