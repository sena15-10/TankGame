extends Node2D
## 弾どうしが当たって消えた（相殺した）あと、消えたはずの弾が何かに当たらないかの確認用。
## 戦車（または地雷）のすぐ手前にいる弾へ、上から別の弾を当てて相殺させ、次のことを自動で調べて OK / NG を出す:
## ・相殺した弾は戦車を倒さない: 戦車までのすき間が 1・2・4 px の3通りで、戦車が残る
## ・相殺した弾は地雷を爆発させない
## ・ふつうの弾は当たる: 相殺しなければ、同じ場所の弾が戦車を倒す（調べ方が正しいことの確かめ）
## [R] やり直し

enum Check { WAITING, OK, NG }

const TANK_SCENE: PackedScene = preload("res://scenes/player.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const MINE_SCENE: PackedScene = preload("res://scenes/mine.tscn")
## 戦車の当たり判定の、中心から左の端までの長さ（px）。弾を端からちょうど GAPS だけ離して置くのに使う。
const TANK_HALF_WIDTH: float = 14.0
## 相殺する弾と戦車のすき間（px）。どれも1コマで弾が進む長さ（約5.3px）より短い。
const GAPS: Array[float] = [1.0, 2.0, 4.0]
const MINE_GAP: float = 2.0
## 弾の速さ（px/秒）。黒の弾と同じ 10 マス/秒。
const BULLET_SPEED: float = 320.0
## 当てる弾を、相殺する弾の真上のどれだけ離れた所に置くか（px）。弾2つぶんの半径より少しだけ長くする。
const HITTER_DISTANCE: float = Bullet.RADIUS * 2.0 + 0.5
const FIRST_ROW: Vector2 = Vector2(400.0, 130.0)
const ROW_HEIGHT: float = 90.0
## 弾が当たり終わるまで待つコマ数。
const WAIT_FRAMES: int = 6
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.65)
const PANEL_HEIGHT: float = 48.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _world: Node2D = null
var _label: RichTextLabel = null
## 上から順に: 戦車を倒さない、地雷を爆発させない、ふつうの弾は当たる。
var _checks: Array[Check] = [Check.WAITING, Check.WAITING, Check.WAITING]
## 今の回で出た、相殺の演出の数。本当に相殺が起きたかを確かめるのに使う。
var _cancel_count: int = 0


func _ready() -> void:
	_make_hud()
	_run()


func _process(_delta: float) -> void:
	_label.text = ("相殺した弾の確認   [R] やり直し\n"
			+ "戦車を倒さない %s   地雷を爆発させない %s   ふつうの弾は当たる %s") % [
			CHECK_BBCODE[_checks[0]], CHECK_BBCODE[_checks[1]], CHECK_BBCODE[_checks[2]]]


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo \
			and key_event.physical_keycode == KEY_R and not _checks.has(Check.WAITING):
		_run()


func _run() -> void:
	_checks.fill(Check.WAITING)
	if _world != null:
		_world.queue_free()
	_world = Node2D.new()
	_world.child_entered_tree.connect(_on_child_entered)
	add_child(_world)
	_cancel_count = 0

	var cancelled_tanks: Array[Tank] = []
	for index: int in GAPS.size():
		var tank_position: Vector2 = FIRST_ROW + Vector2(0.0, ROW_HEIGHT * float(index))
		cancelled_tanks.append(_add_tank(tank_position))
		_add_cancelled_bullet(tank_position - Vector2(TANK_HALF_WIDTH + Bullet.RADIUS + GAPS[index], 0.0))
	var mine_position: Vector2 = FIRST_ROW + Vector2(0.0, ROW_HEIGHT * float(GAPS.size()))
	var mine: Mine = MINE_SCENE.instantiate() as Mine
	mine.position = mine_position
	_world.add_child(mine)
	_add_cancelled_bullet(mine_position - Vector2(Mine.RADIUS + Bullet.RADIUS + MINE_GAP, 0.0))
	var hit_position: Vector2 = FIRST_ROW + Vector2(0.0, ROW_HEIGHT * float(GAPS.size() + 1))
	var hit_tank: Tank = _add_tank(hit_position)
	_add_bullet(hit_position - Vector2(TANK_HALF_WIDTH + Bullet.RADIUS + MINE_GAP, 0.0), Vector2.RIGHT)

	for _frame: int in WAIT_FRAMES:
		await get_tree().physics_frame
	var all_cancelled: bool = _cancel_count == GAPS.size() + 1
	var tanks_left: int = 0
	for tank: Variant in cancelled_tanks:
		tanks_left += 1 if is_instance_valid(tank) else 0
	var mine_left: bool = is_instance_valid(mine)
	var normal_hit: bool = not is_instance_valid(hit_tank)
	_checks[0] = Check.OK if all_cancelled and tanks_left == GAPS.size() else Check.NG
	_checks[1] = Check.OK if all_cancelled and mine_left else Check.NG
	_checks[2] = Check.OK if normal_hit else Check.NG
	print("相殺した弾の確認: 戦車を倒さない %s（%d 台中 %d 台残った） / 地雷を爆発させない %s / ふつうの弾は当たる %s（相殺 %d 回）" % [
			CHECK_PLAIN[_checks[0]], GAPS.size(), tanks_left, CHECK_PLAIN[_checks[1]],
			CHECK_PLAIN[_checks[2]], _cancel_count])


## 自分では動かない戦車を置く（弾が当たるかだけを見るため、操作は止めておく）。
func _add_tank(at: Vector2) -> Tank:
	var tank: Tank = TANK_SCENE.instantiate() as Tank
	tank.position = at
	_world.add_child(tank)
	tank.set_physics_process(false)
	return tank


## 右へ進む弾と、それに上から当たる弾を置く。当てる弾を先に置くので、同じコマの中で当てる弾が先に動き、
## 右へ進む弾は「もう消えることが決まったあと」に動く番が来る。
func _add_cancelled_bullet(at: Vector2) -> void:
	_add_bullet(at - Vector2(0.0, HITTER_DISTANCE), Vector2.DOWN)
	_add_bullet(at, Vector2.RIGHT)


func _add_bullet(at: Vector2, direction: Vector2) -> void:
	var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
	bullet.setup(at, direction, 0, BULLET_SPEED)
	_world.add_child(bullet)


func _on_child_entered(node: Node) -> void:
	if node is Vfx:
		_cancel_count += 1


func _make_hud() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	add_child(hud)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.position = Vector2(TEXT_MARGIN, 0.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 0.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)
