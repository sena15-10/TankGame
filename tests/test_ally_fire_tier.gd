extends Node2D
## 同士討ちの色分けの確認用。灰・茶・青・黄は、これまでどおり味方ごしでも撃ち、敵の弾もよけない
## （同士討ちが起きる色）。黄緑から上の色は、よけきれない味方に当たる線では撃たない
## （TankStats.avoid_ally_fire・enemy_bullet_dodge_rate。線の選び方は test_ally_line_choice で調べる）。自動で調べ、結果を画面の上と出力に出す。
## 自機の代わりに「壊れない的」を置き、撃つ敵は調べやすいように、ねらい撃ち率を 100% にしてある:
## ・1段目: avoid_ally_fire を false にした灰。的の後ろに動けない灰 → 撃つ（しくみ）
## ・2段目: avoid_ally_fire を true にした灰。同じ場面 → 撃たない（しくみ）
## ・3段目: 本物の数値の灰。同じ場面 → 撃つ（灰は同士討ちが起きる色）
## ・4段目: 本物の数値の紫。的の後ろの遠くに茶 → 撃たない（茶は敵の弾をよけないので、よけきれない味方）
## ・右: 茶・青・黄に、敵の弾を撃ちこむ → よけずに当たる
## ・色の表: data/ の 12 色で、灰・茶・青・黄だけが avoid_ally_fire = false・enemy_bullet_dodge_rate = 0

enum Check { WAITING, OK, NG }

const STATS_PATH: String = "res://data/enemy_%s_stats.tres"
const COLORS: Array[String] = [
	"gray", "brown", "blue", "yellow", "lime", "purple", "red", "black", "white", "orange", "cyan",
	"graybrown",
]
## 同士討ちが起きる色（味方ごしでも撃ち、敵の弾をよけない）。
const FRIENDLY_FIRE_COLORS: Array[String] = ["gray", "brown", "blue", "yellow"]
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
## 段ごとの、撃つ色・avoid_ally_fire の上書き（-1 は上書きしない、0 は false、1 は true）・後ろの味方の色・
## 撃つのが正しいか・説明。
const ROW_SHOOTERS: Array[String] = ["gray", "gray", "gray", "purple"]
const ROW_OVERRIDES: Array[int] = [0, 1, -1, -1]
const ROW_ALLIES: Array[String] = ["gray", "gray", "gray", "brown"]
const ROW_EXPECT_FIRE: Array[bool] = [true, false, true, false]
const ROW_NOTES: Array[String] = [
	"false にした灰。後ろに動けない灰 → 撃つ",
	"true にした灰。後ろに動けない灰 → 撃たない",
	"本物の灰。後ろに動けない灰 → 撃つ",
	"本物の紫。後ろの遠くに茶 → 撃たない",
]
## 1段目の撃つ敵の場所と、段の間隔（px）。撃つ敵から的までと、的から味方までの距離（マス）。
const ROW_ORIGIN: Vector2 = Vector2(64.0, 128.0)
const ROW_SPACING: float = 120.0
const TARGET_TILES: float = 5.0
const ALLY_TILES: float = 4.0
## 右の、敵の弾を撃ちこむ台（茶・青・黄）。いちばん上の台の場所、台の間隔（px）、弾を撃ちこむ距離（マス）。
const PROBE_COLORS: Array[String] = ["brown", "blue", "yellow"]
const PROBE_ORIGIN: Vector2 = Vector2(736.0, 160.0)
const PROBE_SPACING: float = 128.0
const PROBE_SHOT_TILES: float = 4.0
## 撃つか・当たるかを見る時間（秒）。
const WAIT_SECONDS: float = 3.0
## 段の説明を出す場所（撃つ敵からのずれ）と、画面の上の結果の表示。
const NOTE_OFFSET: Vector2 = Vector2(-32.0, -44.0)
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 62.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]


## 弾が当たっても壊れない的。
class DummyTarget:
	extends Tank

	func _ready() -> void:
		super()
		collision_layer = Constants.LAYER_PLAYER
		collision_mask = 0

	func take_hit() -> void:
		pass


## 巡回で動かない敵（撃つ敵・味方・弾を撃ちこむ台。弾をよけるときだけ動く）。
class StillEnemy:
	extends Enemy

	func _patrol_step(_delta: float) -> void:
		pass


var _label: RichTextLabel = null
## [段の撃ち方, 灰〜黄がよけないか, 色の表] の結果と説明。
var _checks: Array[Check] = [Check.WAITING, Check.WAITING, Check.WAITING]
var _texts: Array[String] = ["", "", ""]
## 段ごとの、撃った弾の数。
var _shots: Array[int] = [0, 0, 0, 0]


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
	_check_table()
	_run_scenes()


func _process(_delta: float) -> void:
	_label.text = "同士討ちの色分けの確認\n撃ち方 %s（%s）\n灰〜黄はよけない %s（%s）  色の表 %s（%s）" % [
			CHECK_BBCODE[_checks[0]], _texts[0], CHECK_BBCODE[_checks[1]], _texts[1],
			CHECK_BBCODE[_checks[2]], _texts[2]]


## data/ の 12 色の数値が、同士討ちが起きる色（灰・茶・青・黄）と、起きない色に分かれているか。
func _check_table() -> void:
	var wrong: Array[String] = []
	for color: String in COLORS:
		var stats: TankStats = load(STATS_PATH % color) as TankStats
		var friendly_fire: bool = FRIENDLY_FIRE_COLORS.has(color)
		var expected_rate: float = 0.0 if friendly_fire else 1.0
		if (stats.avoid_ally_fire == friendly_fire
				or not is_equal_approx(stats.enemy_bullet_dodge_rate, expected_rate)):
			wrong.append(color)
	_checks[2] = Check.OK if wrong.is_empty() else Check.NG
	_texts[2] = "12 色とも合う" if wrong.is_empty() else "合わない色: " + ", ".join(wrong)


func _run_scenes() -> void:
	for index: int in ROW_SHOOTERS.size():
		var shooter_stats: TankStats = (load(STATS_PATH % ROW_SHOOTERS[index]) as TankStats).duplicate()
		shooter_stats.aim_fire_rate = 1.0
		if ROW_OVERRIDES[index] >= 0:
			shooter_stats.avoid_ally_fire = ROW_OVERRIDES[index] == 1
		_start_row(index, shooter_stats, load(STATS_PATH % ROW_ALLIES[index]) as TankStats)
	var probes: Array[Enemy] = []
	for index: int in PROBE_COLORS.size():
		var at: Vector2 = PROBE_ORIGIN + Vector2(0.0, PROBE_SPACING * float(index))
		probes.append(_spawn_still(load(STATS_PATH % PROBE_COLORS[index]) as TankStats, at, self))
	# 体が物理の世界に入ってから、弾を撃ちこむ。
	await get_tree().physics_frame
	for probe: Enemy in probes:
		var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
		var start: Vector2 = probe.position + Vector2.LEFT * PROBE_SHOT_TILES * float(Constants.TILE_SIZE)
		bullet.setup(start, Vector2.RIGHT, 0, probe.stats.bullet_speed)
		bullet.from_enemy = true
		add_child(bullet)
	await get_tree().create_timer(WAIT_SECONDS).timeout
	var row_ok: bool = true
	var row_texts: Array[String] = []
	for index: int in ROW_SHOOTERS.size():
		row_ok = row_ok and (_shots[index] > 0) == ROW_EXPECT_FIRE[index]
		row_texts.append("%d段目 %s" % [index + 1, "撃った" if _shots[index] > 0 else "撃たない"])
	_checks[0] = Check.OK if row_ok else Check.NG
	_texts[0] = "・".join(row_texts)
	var dodged: Array[String] = []
	for index: int in probes.size():
		if is_instance_valid(probes[index]) and not probes[index].is_queued_for_deletion():
			dodged.append(PROBE_COLORS[index])
	_checks[1] = Check.OK if dodged.is_empty() else Check.NG
	_texts[1] = "3 台とも当たった" if dodged.is_empty() else "よけた色: " + ", ".join(dodged)
	print("同士討ちの色分けの確認: 撃ち方 %s（%s） / 灰〜黄はよけない %s（%s） / 色の表 %s（%s）" % [
			CHECK_PLAIN[_checks[0]], _texts[0], CHECK_PLAIN[_checks[1]], _texts[1],
			CHECK_PLAIN[_checks[2]], _texts[2]])


## 段を1つ作る。撃つ敵から TARGET_TILES 先に的、その ALLY_TILES 先に動かない味方を置く。
## 撃った弾は、段ごとに _shots で数える。
func _start_row(index: int, shooter_stats: TankStats, ally_stats: TankStats) -> void:
	var root: Node2D = Node2D.new()
	add_child(root)
	root.child_entered_tree.connect(_on_row_child_entered.bind(index))
	var origin: Vector2 = ROW_ORIGIN + Vector2(0.0, ROW_SPACING * float(index))
	var note: Label = Label.new()
	note.text = ROW_NOTES[index]
	note.position = origin + NOTE_OFFSET
	root.add_child(note)
	var shooter: Enemy = _spawn_still(shooter_stats, origin, root)
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(DummyTarget)
	var dummy: DummyTarget = node as DummyTarget
	dummy.stats = PLAYER_STATS
	dummy.position = origin + Vector2.RIGHT * TARGET_TILES * float(Constants.TILE_SIZE)
	root.add_child(dummy)
	shooter.target = dummy
	_spawn_still(ally_stats, dummy.position + Vector2.RIGHT * ALLY_TILES * float(Constants.TILE_SIZE),
			root)


func _on_row_child_entered(node: Node, index: int) -> void:
	if node is Bullet:
		_shots[index] += 1


func _spawn_still(stats: TankStats, at: Vector2, parent: Node) -> Enemy:
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(StillEnemy)
	var enemy: Enemy = node as Enemy
	enemy.stats = stats
	enemy.position = at
	parent.add_child(enemy)
	return enemy
