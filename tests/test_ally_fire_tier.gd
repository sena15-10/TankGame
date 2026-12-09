extends Node2D
## 同士討ちの色分けの確認用（TankStats.avoid_ally_fire）。自動で調べ、結果を画面の上と出力に出す。
## 自機の代わりに「壊れない的」を置き、撃つ敵は調べやすいように、ねらい撃ち率を 100% にしてある:
## ・上: avoid_ally_fire が false の灰が的を撃つ。的の後ろに動けない灰がいる → 撃つ（同士討ちが起きる色）
## ・下: 同じ場面で、avoid_ally_fire を true にした灰 → 撃たない（味方を撃たないようにする色）

enum Check { WAITING, OK, NG }

const GRAY_STATS: TankStats = preload("res://data/enemy_gray_stats.tres")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
## 場面ごとの、撃つ敵の場所（px）と、場面の説明。
const ROW_POSITIONS: Array[Vector2] = [Vector2(96.0, 160.0), Vector2(96.0, 400.0)]
const ROW_NOTES: Array[String] = [
	"avoid_ally_fire = false の灰。的の後ろに動けない灰 → 撃つ",
	"avoid_ally_fire = true の灰。的の後ろに動けない灰 → 撃たない",
]
## 撃つ敵から的までと、的から味方までの距離（マス）。撃つかを見る時間（秒）。
const TARGET_TILES: float = 5.0
const ALLY_TILES: float = 4.0
const WAIT_SECONDS: float = 3.0
## 場面の説明を出す場所（撃つ敵からのずれ）と、画面の上の結果の表示。
const NOTE_OFFSET: Vector2 = Vector2(-64.0, -48.0)
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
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


## 巡回で動かない敵（撃つ敵と味方）。
class StillEnemy:
	extends Enemy

	func _patrol_step(_delta: float) -> void:
		pass


var _label: RichTextLabel = null
var _check: Check = Check.WAITING
var _text: String = ""
## 場面ごとの、撃った弾の数。
var _shots: Array[int] = [0, 0]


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
	_run_checks()


func _process(_delta: float) -> void:
	_label.text = "同士討ちの色分けの確認（avoid_ally_fire）\nしくみ %s（%s）" % [
			CHECK_BBCODE[_check], _text]


func _run_checks() -> void:
	for index: int in ROW_POSITIONS.size():
		var shooter_stats: TankStats = GRAY_STATS.duplicate() as TankStats
		shooter_stats.aim_fire_rate = 1.0
		shooter_stats.avoid_ally_fire = index == 1
		_start_scene(index, shooter_stats)
	await get_tree().create_timer(WAIT_SECONDS).timeout
	var ok: bool = _shots[0] > 0 and _shots[1] == 0
	_check = Check.OK if ok else Check.NG
	_text = "false の灰 %s・true の灰 %s" % [_fired_text(_shots[0]), _fired_text(_shots[1])]
	print("同士討ちの色分けの確認（しくみ）: %s（%s）" % [CHECK_PLAIN[_check], _text])


## 場面を1つ作る。撃つ敵から TARGET_TILES 先に的、その ALLY_TILES 先に動けない灰を置く。
## 撃った弾は、場面ごとに _shots で数える。
func _start_scene(index: int, shooter_stats: TankStats) -> void:
	var root: Node2D = Node2D.new()
	add_child(root)
	root.child_entered_tree.connect(_on_scene_child_entered.bind(index))
	var origin: Vector2 = ROW_POSITIONS[index]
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
	_spawn_still(GRAY_STATS, dummy.position + Vector2.RIGHT * ALLY_TILES * float(Constants.TILE_SIZE),
			root)


func _on_scene_child_entered(node: Node, index: int) -> void:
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


func _fired_text(shots: int) -> String:
	return "撃った（%d発）" % shots if shots > 0 else "撃たない"
