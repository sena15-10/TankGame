extends Node2D
## 茶・青・黄（敵の弾をよけない色）が、黄緑から上の色の弾の通り道へだけ、自分から入らないかの確認用
## （BulletPathAvoid）。自動で調べ、結果を画面の上と出力に出す。R キーでやり直す。
## 本物の数値の茶・青・黄を「右へまっすぐ歩く敵」にして、たての弾の線を横切らせる:
## ・左の3列（黄緑の弾。印あり）: 通り道の手前で止まって待ち、弾が通り過ぎたら渡る。弾の線へ MIN_GAP より
##   近づかず、撃破されず、渡りきれば OK
## ・右の3列（灰の弾。印なし）: いままでどおり止まらずに入り、当たれば OK（敵同士で撃ち合わせる作戦は残す）
## ・下の段: 本物の灰・黄・黄緑・橙に1回撃たせ、黄緑と橙の弾だけに印がつけば OK（Tank・EnemyShotgun）

enum Check { WAITING, OK, NG }

const STATS_PATH: String = "res://data/enemy_%s_stats.tres"
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
## 歩く色（左の3列と右の3列で、この順に並べる）と、弾を借りる色（印あり・印なし）。
const WALKER_COLORS: Array[String] = ["brown", "blue", "yellow"]
const GUARDED_SHOOTER: String = "lime"
const OPEN_SHOOTER: String = "gray"
## 下の段で撃たせる色と、印がつくのが正しいか。
const MARK_COLORS: Array[String] = ["gray", "yellow", "lime", "orange"]
const MARK_EXPECTED: Array[bool] = [false, false, true, true]
const ENEMY_SCENE_PATH: String = "res://scenes/enemy_%s.tscn"
## 弾の線の x（px。6列）。歩く敵の y は、となりの列の敵とぶつからないように2段に分ける。
const LANE_XS: Array[float] = [112.0, 248.0, 384.0, 520.0, 656.0, 792.0]
const WALK_YS: Array[float] = [260.0, 400.0]
## 歩き始める所（弾の線の何 px 左か）と、止まる所（弾の線の何 px 右か）。
const START_LEFT: float = 90.0
const GOAL_RIGHT: float = 48.0
## 左の3列: 黄緑の弾が歩く敵の横まで来るまでの秒数（いちばん遅い茶も、先に通り道の手前に着く）。
const GUARDED_ARRIVAL: float = 1.6
## 下の段の y と、左端の x・間隔（px）。弾は下へ撃たせる（歩く敵の列に飛んでいかないように）。
const MARK_Y: float = 520.0
const MARK_X: float = 160.0
const MARK_SPACING: float = 160.0
## 弾を出してから結果を数えるまでの秒数。
const CHECK_SECONDS: float = 4.5
## 左の3列: 弾が通り過ぎるまで、敵の中心が弾の線からこれより近づかなければ OK（px。弾が当たる近さより外）。
const MIN_GAP: float = 25.0
## 左の3列: 敵の中心が弾の線をこれだけ越えたら「渡りきった」とみなす（px）。
const CROSS_MARGIN: float = 40.0
const LANE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.25)
const LANE_WIDTH: float = 2.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 62.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const CHECK_NAMES: Array[String] = ["黄緑の弾（止まって待つ）", "灰の弾（入って当たる）", "弾の印"]


## 右へまっすぐ歩き、goal_x まで来たら止まる敵（巡回のかわり。弾の通り道は Enemy.move_tank がさける）。
class Walker:
	extends Enemy

	var goal_x: float = INF

	func _patrol_step(delta: float) -> void:
		move_tank(Vector2.RIGHT if global_position.x < goal_x else Vector2.ZERO, delta)


var _label: RichTextLabel = null
var _root: Node2D = null
var _running: bool = false
var _walkers: Array[Walker] = []
var _bullets: Array[Bullet] = []
var _hit: Array[bool] = []
var _min_gaps: Array[float] = []
var _checks: Array[Check] = [Check.WAITING, Check.WAITING, Check.WAITING]
var _texts: Array[String] = ["", "", ""]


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
	_root = Node2D.new()
	add_child(_root)
	_run()


func _draw() -> void:
	var bottom: float = float(Constants.STAGE_ROWS * Constants.TILE_SIZE)
	for x: float in LANE_XS:
		draw_line(Vector2(x, 0.0), Vector2(x, bottom), LANE_COLOR, LANE_WIDTH)


func _process(_delta: float) -> void:
	var lines: PackedStringArray = PackedStringArray()
	for index: int in _checks.size():
		lines.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_BBCODE[_checks[index]], _texts[index]])
	_label.text = "茶・青・黄が黄緑から上の弾の通り道へ入らないかの確認 ・ [R] やり直し\n" + "\n".join(lines)


func _physics_process(_delta: float) -> void:
	# 左の3列: 弾が敵の横を通り過ぎるまでの間に、敵が弾の線へいちばん近づいた距離を覚える。
	# 消えた敵や弾は、型つきの変数に入れる前に確かめる（消えたものを入れるとエラーになるため）。
	if not _running:
		return
	for index: int in WALKER_COLORS.size():
		if index >= _bullets.size() or not is_instance_valid(_walkers[index]) \
				or not is_instance_valid(_bullets[index]):
			continue
		var walker: Walker = _walkers[index]
		if _bullets[index].global_position.y - walker.global_position.y \
				<= BulletDodge.TANK_RADIUS + Bullet.RADIUS:
			_min_gaps[index] = minf(_min_gaps[index], absf(walker.global_position.x - LANE_XS[index]))


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo \
			and key_event.physical_keycode == KEY_R and not _running:
		_run()


## 6列の敵と弾、下の段の撃つ敵を出し、CHECK_SECONDS 秒たってから結果を数える。
func _run() -> void:
	_running = true
	for child: Node in _root.get_children():
		child.queue_free()
	_walkers.clear()
	_bullets.clear()
	_hit.clear()
	_min_gaps.clear()
	_checks = [Check.WAITING, Check.WAITING, Check.WAITING]
	_texts = ["", "", ""]
	# 前の回の敵と弾が消えてから出す（消える前の敵の体に、新しい敵がぶつからないように）。
	await get_tree().physics_frame
	for index: int in LANE_XS.size():
		_spawn_walker(index)
	var shooters: Array[Enemy] = _spawn_mark_shooters()
	# 体が物理の世界に入ってから弾を出す（砲身の先の調べ方が、物理の世界を使うため）。
	await get_tree().physics_frame
	for index: int in LANE_XS.size():
		_bullets.append(_shoot(index))
	_check_marks(shooters)
	await get_tree().create_timer(CHECK_SECONDS).timeout
	_judge()
	_running = false


## index 列目の歩く敵を出す。左の3列と右の3列で、同じ色の順に並べる。
func _spawn_walker(index: int) -> void:
	var color: String = WALKER_COLORS[index % WALKER_COLORS.size()]
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(Walker)
	var walker: Walker = node as Walker
	walker.stats = load(STATS_PATH % color) as TankStats
	walker.goal_x = LANE_XS[index] + GOAL_RIGHT
	walker.position = Vector2(LANE_XS[index] - START_LEFT, WALK_YS[index % WALK_YS.size()])
	_hit.append(false)
	_min_gaps.append(INF)
	walker.destroyed.connect(func(_tank: Tank) -> void: _hit[index] = true)
	_root.add_child(walker)
	_walkers.append(walker)


## index 列目の弾を、上から下へ飛ばす。左の3列は黄緑の弾（印あり）を GUARDED_ARRIVAL 秒で、
## 右の3列は灰の弾（印なし）を、敵が線に着くちょうどそのときに、敵の横へ来るように出す。
func _shoot(index: int) -> Bullet:
	var guarded: bool = index < WALKER_COLORS.size()
	var shooter_stats: TankStats = load(STATS_PATH % (GUARDED_SHOOTER if guarded else OPEN_SHOOTER)) \
			as TankStats
	var walker_y: float = WALK_YS[index % WALK_YS.size()]
	var arrival: float = GUARDED_ARRIVAL if guarded else START_LEFT / _walkers[index].stats.move_speed
	var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
	bullet.setup(Vector2(LANE_XS[index], walker_y - shooter_stats.bullet_speed * arrival), Vector2.DOWN,
			0, shooter_stats.bullet_speed)
	bullet.from_enemy = true
	BulletPathAvoid.mark_shot(bullet, shooter_stats)
	_root.add_child(bullet)
	return bullet


## 下の段に、本物の灰・黄・黄緑・橙を、動かないように（物理処理を止めて）出す。
func _spawn_mark_shooters() -> Array[Enemy]:
	var shooters: Array[Enemy] = []
	for index: int in MARK_COLORS.size():
		var scene: PackedScene = load(ENEMY_SCENE_PATH % MARK_COLORS[index]) as PackedScene
		var enemy: Enemy = scene.instantiate() as Enemy
		enemy.position = Vector2(MARK_X + MARK_SPACING * float(index), MARK_Y)
		_root.add_child(enemy)
		enemy.set_physics_process(false)
		shooters.append(enemy)
	return shooters


## 下の段の敵に下へ1回撃たせ、出た弾の印が MARK_EXPECTED と合うかを調べる。
func _check_marks(shooters: Array[Enemy]) -> void:
	var wrong: Array[String] = []
	for index: int in shooters.size():
		var shooter: Enemy = shooters[index]
		shooter.aim_turret_at(shooter.global_position + Vector2.DOWN)
		var before: int = _root.get_child_count()
		var fired: bool = shooter.try_fire()
		var marks: Array[bool] = []
		for child_index: int in range(before, _root.get_child_count()):
			var bullet: Bullet = _root.get_child(child_index) as Bullet
			if bullet != null:
				marks.append(bullet.get_meta(BulletPathAvoid.GUARDED_SHOT_META, false) as bool)
				bullet.queue_free()
		if not fired or marks.is_empty() or marks.has(not MARK_EXPECTED[index]):
			wrong.append("%s（%s）" % [Constants.ENEMY_LABELS.get(MARK_COLORS[index], "") as String, "撃てない" if marks.is_empty() else str(marks)])
	_checks[2] = Check.OK if wrong.is_empty() else Check.NG
	_texts[2] = "黄緑・橙だけに印" if wrong.is_empty() else "合わない: " + ", ".join(wrong)


func _judge() -> void:
	var guarded_ok: bool = true
	var guarded_texts: Array[String] = []
	var open_ok: bool = true
	var open_texts: Array[String] = []
	for index: int in LANE_XS.size():
		var color: String = Constants.ENEMY_LABELS.get(
				WALKER_COLORS[index % WALKER_COLORS.size()], "") as String
		if index < WALKER_COLORS.size():
			var crossed: bool = (not _hit[index] and is_instance_valid(_walkers[index])
					and _walkers[index].global_position.x >= LANE_XS[index] + CROSS_MARGIN)
			guarded_ok = guarded_ok and not _hit[index] and _min_gaps[index] >= MIN_GAP and crossed
			guarded_texts.append("%s %.0fpx・%s" % [color, _min_gaps[index],
					"撃破" if _hit[index] else ("渡った" if crossed else "渡れていない")])
		else:
			open_ok = open_ok and _hit[index]
			open_texts.append("%s %s" % [color, "当たった" if _hit[index] else "当たらない"])
	_checks[0] = Check.OK if guarded_ok else Check.NG
	_texts[0] = "線に最も近づいた距離: " + "、".join(guarded_texts)
	_checks[1] = Check.OK if open_ok else Check.NG
	_texts[1] = "、".join(open_texts)
	var parts: PackedStringArray = PackedStringArray()
	for index: int in _checks.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_PLAIN[_checks[index]], _texts[index]])
	print("茶・青・黄の通り道の確認: ", " / ".join(parts))
