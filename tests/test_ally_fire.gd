extends Node2D
## 撃つ側の確認用（敵が、よけきれない味方に当たる線では撃たずに待つか）。画面に3つの場面を並べ、自動で調べる。
## 撃つ敵は、味方を撃たないようにする色（avoid_ally_fire が true。黄緑から上）の紫と水色にしてある
## （灰・茶・青・黄は、味方ごしでも撃つ色。そちらは test_ally_fire_tier で調べる）。
## 自機の代わりに「壊れない的」を置き、撃つ敵は調べやすいように、ねらい撃ち率を 100% にしてある:
## ・上: 紫が的を撃つ。的の後ろに、動けない灰がいる → 撃たない。3 秒たったら後ろの灰を下へどける → 撃つ
## ・中: 紫が的を撃つ。的の後ろの遠くに、動ける紫がいる → 撃つ（紫は敵の弾を自分でよけられる）
## ・下: 水色（速い弾）が近くの的を撃つ。的のすぐ後ろに紫がいる → 撃たない（よけるのが間に合わない）
## 弾の通り道は、的の後ろまで数える（自機がよけると、弾はその先まで飛ぶため）。

enum Check { WAITING, OK, NG }

const STATS_PATH: String = "res://data/enemy_%s_stats.tres"
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
## 場面ごとの、撃つ敵の場所（px）と、場面の説明。
const ROW_POSITIONS: Array[Vector2] = [Vector2(96.0, 140.0), Vector2(96.0, 300.0), Vector2(96.0, 460.0)]
const ROW_NOTES: Array[String] = [
	"紫が的を撃つ。的の後ろに、動けない灰（3 秒後に下へどける）",
	"紫が的を撃つ。的の後ろの遠くに、動ける紫",
	"水色（速い弾）が近くの的を撃つ。的のすぐ後ろに紫",
]
## 撃つ敵から的までと、的から味方までの距離（マス）。遠い場面と、近い場面。
const FAR_TARGET_TILES: float = 5.0
const FAR_ALLY_TILES: float = 4.0
const NEAR_TARGET_TILES: float = 2.0
const NEAR_ALLY_TILES: float = 1.0
## 上の場面で、後ろの灰を下へどける距離（マス）と、撃つかを見る時間（秒）。
const ASIDE_TILES: float = 3.0
const WAIT_SECONDS: float = 3.0
## 場面の説明を出す場所（撃つ敵からのずれ）。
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


## 巡回で動かない敵（撃つ敵と味方。味方は、弾をよけるときだけ動く）。
class StillEnemy:
	extends Enemy

	func _patrol_step(_delta: float) -> void:
		pass


var _label: RichTextLabel = null
var _check: Check = Check.WAITING
var _text: String = ""
## 場面ごとの、撃った弾の数。
var _shots: Array[int] = [0, 0, 0]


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
	_label.text = "撃つ側の確認（よけきれない味方に当たる線では撃たずに待つ）\n撃つ側 %s（%s）" % [
			CHECK_BBCODE[_check], _text]


func _run_checks() -> void:
	var gray: TankStats = load(STATS_PATH % "gray") as TankStats
	var purple: TankStats = load(STATS_PATH % "purple") as TankStats
	var cyan: TankStats = load(STATS_PATH % "cyan") as TankStats
	var behind: Enemy = _start_scene(0, purple, FAR_TARGET_TILES, gray, FAR_ALLY_TILES)
	_start_scene(1, purple, FAR_TARGET_TILES, purple, FAR_ALLY_TILES)
	_start_scene(2, cyan, NEAR_TARGET_TILES, purple, NEAR_ALLY_TILES)
	await get_tree().create_timer(WAIT_SECONDS).timeout
	var results: Array[bool] = [_shots[0] > 0, false, _shots[1] > 0, _shots[2] > 0]
	# 後ろの灰を線の外へどけると、撃つようになる。
	behind.position.y += ASIDE_TILES * float(Constants.TILE_SIZE)
	_shots[0] = 0
	await get_tree().create_timer(WAIT_SECONDS).timeout
	results[1] = _shots[0] > 0
	var ok: bool = not results[0] and results[1] and results[2] and not results[3]
	_check = Check.OK if ok else Check.NG
	_text = "後ろに灰 %s・灰をどける %s・遠くに紫 %s・すぐ後ろに紫 %s" % [
			_fired_text(results[0]), _fired_text(results[1]), _fired_text(results[2]),
			_fired_text(results[3])]
	print("撃つ側の確認: %s（%s）" % [CHECK_PLAIN[_check], _text])


## 場面を1つ作る。撃つ敵（ねらい撃ち率 100%）から target_tiles 先に的、その ally_tiles 先に味方を置き、
## 味方を返す。撃った弾は、場面ごとに _shots で数える。
func _start_scene(index: int, shooter_stats: TankStats, target_tiles: float, ally_stats: TankStats,
		ally_tiles: float) -> Enemy:
	var root: Node2D = Node2D.new()
	add_child(root)
	root.child_entered_tree.connect(_on_scene_child_entered.bind(index))
	var origin: Vector2 = ROW_POSITIONS[index]
	var note: Label = Label.new()
	note.text = ROW_NOTES[index]
	note.position = origin + NOTE_OFFSET
	root.add_child(note)
	var sure_stats: TankStats = shooter_stats.duplicate() as TankStats
	sure_stats.aim_fire_rate = 1.0
	var shooter: Enemy = _spawn_still(sure_stats, origin, root)
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(DummyTarget)
	var dummy: DummyTarget = node as DummyTarget
	dummy.stats = PLAYER_STATS
	dummy.position = origin + Vector2.RIGHT * target_tiles * float(Constants.TILE_SIZE)
	root.add_child(dummy)
	shooter.target = dummy
	return _spawn_still(ally_stats,
			dummy.position + Vector2.RIGHT * ally_tiles * float(Constants.TILE_SIZE), root)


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


func _fired_text(fired: bool) -> String:
	return "撃った" if fired else "撃たない"
