extends Node2D
## 敵が、敵の弾の通り道へ自分から入らないかの確認用（BulletPathAvoid）。R キーでやり直す。
## 赤の数値の敵（自機の弾はよけない）を「歩く敵」にして、3つの列で、横から弾を飛ばす:
## ・上（敵の弾）: 通り道の手前で止まって待ち、弾が通り過ぎたら渡る。弾の線へ MIN_GAP より近づかず、
##   撃破されず、渡りきれば OK
## ・中（自機の弾）: いままでどおり止まらずに入り、当たれば OK（自機の弾には使わない）
## ・下（2発）: 先に来る弾の線の上から、あとの弾の通り道の側へよけて逃げ、あとの弾もよければ OK

enum Check { WAITING, OK, NG }

const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
## 歩く敵の数値（赤: 自機の弾をよけない。敵の弾は、ほかの色と同じく必ずよける）。
const WALKER_STATS: TankStats = preload("res://data/enemy_red_stats.tres")
## 弾の速さを借りる色（灰はふつうの弾、青は高速弾）。
const NORMAL_BULLET_STATS: TankStats = preload("res://data/enemy_gray_stats.tres")
const FAST_BULLET_STATS: TankStats = preload("res://data/enemy_blue_stats.tres")
## 歩く敵の x と、列ごとの弾の線の y（px）。下の列は、弾の線が2本（LANE_C と、その SECOND_LANE_GAP 下）。
const WALK_X: float = 416.0
const LANE_A: float = 160.0
const LANE_B: float = 340.0
const LANE_C: float = 480.0
const SECOND_LANE_GAP: float = 40.0
## 上と中の列の敵が歩き始める所（弾の線の何 px 上か）と、止まる所（弾の線の何 px 下か）。
const START_ABOVE: float = 90.0
const GOAL_BELOW: float = 50.0
## 下の列の敵がいる所（先に来る弾の線の何 px 下か。線の上なので、よけないと当たる）。
const C_OFFSET: float = 8.0
## 弾が歩く敵の横まで来るまでの秒数（上は敵が通り道の手前に着いたあと。下は先の弾がすぐ、あとの弾は少しあと）。
const A_ARRIVAL: float = 1.2
const C_FIRST_ARRIVAL: float = 0.45
const C_SECOND_ARRIVAL: float = 1.3
## 弾を撃ちこんでから結果を数えるまでの秒数。
const CHECK_SECONDS: float = 3.0
## 上の列: 弾が通り過ぎるまで、敵の中心が弾の線からこれより近づかなければ OK（px）。
## 弾が当たる近さ（戦車の半径＋弾の半径）と、よけ始める近さ（それに HIT_MARGIN を足した近さ）より外。
const MIN_GAP: float = 25.0
## 上の列: 敵の中心が弾の線をこれだけ越えたら「渡りきった」とみなす（px）。
const CROSS_MARGIN: float = 40.0
const LANE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.25)
const LANE_WIDTH: float = 2.0
const NOTE_X: float = 16.0
const NOTE_OFFSET_Y: float = -28.0
const NOTES: Array[String] = [
	"敵の弾: 通り道の手前で止まって待ち、通り過ぎたら渡る",
	"自機の弾: いままでどおり止まらない（当たる）",
	"2発: 先の弾から、あとの弾の通り道の側へよけて逃げる",
]
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const ROW_NAMES: Array[String] = ["上", "中", "下"]


## 決まった向きへまっすぐ歩き、goal_y まで来たら止まる敵（巡回のかわり。よけるのは Enemy のまま）。
class Walker:
	extends Enemy

	var walk: Vector2 = Vector2.ZERO
	var goal_y: float = INF

	func _patrol_step(delta: float) -> void:
		move_tank(walk if global_position.y < goal_y else Vector2.ZERO, delta)


var _label: RichTextLabel = null
var _root: Node2D = null
var _running: bool = false
var _walkers: Array[Walker] = []
var _hit: Array[bool] = [false, false, false]
var _bullet_a: Bullet = null
var _min_gap_a: float = INF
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
	var lanes: Array[float] = [LANE_A, LANE_B, LANE_C]
	for index: int in NOTES.size():
		var note: Label = Label.new()
		note.text = NOTES[index]
		note.position = Vector2(NOTE_X, lanes[index] + NOTE_OFFSET_Y)
		add_child(note)
	_root = Node2D.new()
	add_child(_root)
	_run()


func _draw() -> void:
	var right: float = float(Constants.STAGE_COLS * Constants.TILE_SIZE)
	for y: float in [LANE_A, LANE_B, LANE_C, LANE_C + SECOND_LANE_GAP]:
		draw_line(Vector2(0.0, y), Vector2(right, y), LANE_COLOR, LANE_WIDTH)


func _process(_delta: float) -> void:
	var parts: PackedStringArray = PackedStringArray()
	for index: int in _checks.size():
		parts.append("%s %s（%s）" % [ROW_NAMES[index], CHECK_BBCODE[_checks[index]], _texts[index]])
	_label.text = "敵の弾の通り道へ入らないかの確認 ・ [R] やり直し\n" + "  ".join(parts)


func _physics_process(_delta: float) -> void:
	# 上の列: 弾が敵の横を通り過ぎるまでの間に、敵が弾の線へいちばん近づいた距離を覚える。
	# 消えた敵や弾は、型つきの変数に入れる前に確かめる（消えたものを入れるとエラーになるため）。
	if not _running or _walkers.is_empty() or not is_instance_valid(_walkers[0]) \
			or not is_instance_valid(_bullet_a):
		return
	var walker: Walker = _walkers[0]
	if _bullet_a.global_position.x - walker.global_position.x <= BulletDodge.TANK_RADIUS + Bullet.RADIUS:
		_min_gap_a = minf(_min_gap_a, absf(walker.global_position.y - LANE_A))


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo \
			and key_event.physical_keycode == KEY_R and not _running:
		_run()


## 3つの列の敵と弾を出し、CHECK_SECONDS 秒たってから結果を数える。
func _run() -> void:
	_running = true
	for child: Node in _root.get_children():
		child.queue_free()
	_walkers.clear()
	_hit = [false, false, false]
	_min_gap_a = INF
	_checks = [Check.WAITING, Check.WAITING, Check.WAITING]
	_texts = ["", "", ""]
	# 前の回の敵と弾が消えてから出す（消える前の敵の体に、新しい敵がぶつからないように）。
	await get_tree().physics_frame
	_walkers.append(_spawn_walker(0, LANE_A - START_ABOVE, Vector2.DOWN, LANE_A + GOAL_BELOW))
	_walkers.append(_spawn_walker(1, LANE_B - START_ABOVE, Vector2.DOWN, LANE_B + GOAL_BELOW))
	_walkers.append(_spawn_walker(2, LANE_C + C_OFFSET, Vector2.ZERO, INF))
	# 体が物理の世界に入ってから弾を出す（よける先のすき間を調べられるように）。
	await get_tree().physics_frame
	var normal_speed: float = NORMAL_BULLET_STATS.bullet_speed
	_bullet_a = _shoot(LANE_A, true, normal_speed, A_ARRIVAL, true)
	_shoot(LANE_B, true, normal_speed, START_ABOVE / WALKER_STATS.move_speed, false)
	_shoot(LANE_C, true, FAST_BULLET_STATS.bullet_speed, C_FIRST_ARRIVAL, true)
	_shoot(LANE_C + SECOND_LANE_GAP, false, normal_speed, C_SECOND_ARRIVAL, true)
	await get_tree().create_timer(CHECK_SECONDS).timeout
	_judge()
	_running = false


func _spawn_walker(index: int, start_y: float, walk: Vector2, goal_y: float) -> Walker:
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(Walker)
	var walker: Walker = node as Walker
	walker.stats = WALKER_STATS
	walker.walk = walk
	walker.goal_y = goal_y
	walker.position = Vector2(WALK_X, start_y)
	walker.destroyed.connect(func(_tank: Tank) -> void: _hit[index] = true)
	_root.add_child(walker)
	return walker


## lane_y の線を、左から（from_left）か右から、arrival 秒で歩く敵の横に来るように飛ぶ弾を出す。
func _shoot(lane_y: float, from_left: bool, speed: float, arrival: float, from_enemy: bool) -> Bullet:
	var direction: Vector2 = Vector2.RIGHT if from_left else Vector2.LEFT
	var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
	bullet.setup(Vector2(WALK_X, lane_y) - direction * speed * arrival, direction, 0, speed)
	bullet.from_enemy = from_enemy
	_root.add_child(bullet)
	return bullet


func _judge() -> void:
	var crossed: bool = (not _hit[0] and is_instance_valid(_walkers[0])
			and (_walkers[0] as Walker).global_position.y >= LANE_A + CROSS_MARGIN)
	_checks[0] = Check.OK if not _hit[0] and _min_gap_a >= MIN_GAP and crossed else Check.NG
	_texts[0] = "線に最も近づいた %.0fpx・%s・%s" % [_min_gap_a,
			"撃破された" if _hit[0] else "撃破されず", "渡りきった" if crossed else "渡れていない"]
	_checks[1] = Check.OK if _hit[1] else Check.NG
	_texts[1] = "止まらずに入って当たった" if _hit[1] else "当たらなかった"
	_checks[2] = Check.OK if not _hit[2] else Check.NG
	_texts[2] = "2発ともよけた" if not _hit[2] else "当たった"
	var parts: PackedStringArray = PackedStringArray()
	for index: int in _checks.size():
		parts.append("%s %s（%s）" % [ROW_NAMES[index], CHECK_PLAIN[_checks[index]], _texts[index]])
	print("通り道の確認: ", " / ".join(parts))
