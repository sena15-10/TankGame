extends Node2D
## 穴の確認用: 4面の地形（T2）に、自機と、撃ち返さない的（灰の敵）を置く。
## 始まってすぐ「自機と敵は穴で止まるか」「弾は穴を越えるか」を自動で調べて OK / NG を出す。
## そのあとは WASD と左クリックで、自分でも確かめられる。R キーでやり直す。

enum Check { WAITING, OK, NG }

const TERRAIN_NAME: String = "T2"
## 的にする灰の敵を置くマス（穴の列の向こう側。穴越しに撃って倒せるかを見る）。
const TARGET_CELL: Vector2i = Vector2i(17, 13)
## 弾が穴を越えるのを待つ時間の上限（秒）。
const BULLET_CHECK_TIMEOUT: float = 3.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
## Check の順番（確認中・OK・NG）に合わせた、画面用と「出力」用の文字。
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _world: World = null
var _label: RichTextLabel = null
var _player_check: Check = Check.WAITING
var _enemy_check: Check = Check.WAITING
var _bullet_check: Check = Check.WAITING
var _test_bullet: Bullet = null
var _bullet_goal_x: float = 0.0
var _bullet_time_left: float = 0.0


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
	_start()


func _physics_process(delta: float) -> void:
	if _bullet_check != Check.WAITING or _bullet_time_left <= 0.0:
		return
	_bullet_time_left -= delta
	if not is_instance_valid(_test_bullet) or _test_bullet.is_queued_for_deletion():
		# 穴に当たって消えた。
		_finish_bullet_check(false)
	elif _test_bullet.position.x >= _bullet_goal_x:
		# 越えたあとの弾が跳ね返って自機に当たらないよう、ここで消す。
		_test_bullet.queue_free()
		_finish_bullet_check(true)
	elif _bullet_time_left <= 0.0:
		# 穴で跳ね返って、向こう側に着かなかった。
		_finish_bullet_check(false)


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_R:
		_start()


## 地形を読み込んで並べ直し、自動の確認を最初からやり直す。
func _start() -> void:
	var data: StageData = StageLoader.load_terrain(StageLoader.terrain_path(TERRAIN_NAME))
	if data == null:
		return
	if not data.is_floor(TARGET_CELL):
		push_error("test_hole: 的を置くマス %s が床ではありません" % TARGET_CELL)
		return
	data.enemy_types.append("gray")
	data.enemy_cells.append(TARGET_CELL)

	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_world = World.new()
	add_child(_world)
	_world.build(data)
	# 的は撃ち返さないように止める。process_mode で止めると当たり判定まで消えるので、
	# 敵の考える処理（_physics_process）だけを止める。
	for enemy: Enemy in _world.get_enemies():
		enemy.set_physics_process(false)

	_player_check = Check.WAITING
	_enemy_check = Check.WAITING
	_bullet_check = Check.WAITING
	_bullet_time_left = 0.0
	_update_label()
	_run_checks(data)


## 穴の左が床で、穴を右へ越えた先も床になっている場所を探し、そこで3つの確認をする。
func _run_checks(data: StageData) -> void:
	var world: World = _world
	# 置いたばかりの当たり判定が物理に反映されるまで待つ。
	await get_tree().physics_frame
	await get_tree().physics_frame
	# 待っている間に R キーでやり直されたら、古いほうの確認はやめる。
	if world != _world:
		return

	var crossing: Array[Vector2i] = _find_crossing(data)
	if crossing.is_empty():
		push_error("test_hole: 地形 %s に、床・穴・床と横に並ぶ場所がありません" % TERRAIN_NAME)
		return
	var start_position: Vector2 = StageData.cell_to_position(crossing[0])
	var goal_position: Vector2 = StageData.cell_to_position(crossing[1])

	# 穴の手前のマスから穴へ1マス進めるかを、戦車を動かさずに調べる（進めなければ OK）。
	var from: Transform2D = Transform2D(0.0, start_position)
	var into_hole: Vector2 = Vector2(float(Constants.TILE_SIZE), 0.0)
	_player_check = Check.OK if world.player.test_move(from, into_hole) else Check.NG
	var enemies: Array[Enemy] = world.get_enemies()
	_enemy_check = Check.OK if (
			not enemies.is_empty() and enemies[0].test_move(from, into_hole)) else Check.NG

	# 弾は本物を1発、穴の手前から右へ撃って、穴の向こうの床まで着くかを見る。
	_test_bullet = Tank.BULLET_SCENE.instantiate() as Bullet
	_test_bullet.setup(start_position, Vector2.RIGHT)
	world.add_child(_test_bullet)
	_bullet_goal_x = goal_position.x
	_bullet_time_left = BULLET_CHECK_TIMEOUT
	_update_label()


## [穴の左どなりの床のマス, 穴を右へ越えた先の床のマス] を返す。見つからなければ空。
func _find_crossing(data: StageData) -> Array[Vector2i]:
	for hole: Vector2i in data.hole_cells:
		var start_cell: Vector2i = hole + Vector2i.LEFT
		if not data.is_floor(start_cell):
			continue
		var goal_cell: Vector2i = hole
		while data.hole_cells.has(goal_cell):
			goal_cell += Vector2i.RIGHT
		if data.is_floor(goal_cell):
			return [start_cell, goal_cell]
	return []


func _finish_bullet_check(is_ok: bool) -> void:
	_bullet_check = Check.OK if is_ok else Check.NG
	_update_label()
	print("穴の確認: 自機は穴で止まる %s / 敵は穴で止まる %s / 弾は穴を越える %s" % [
			CHECK_PLAIN[_player_check], CHECK_PLAIN[_enemy_check], CHECK_PLAIN[_bullet_check]])


func _update_label() -> void:
	_label.text = ("穴の確認（地形 %s）   WASD 移動 ・ 左クリック 発射 ・ [R] やり直し\n"
			+ "自機は穴で止まる %s   敵は穴で止まる %s   弾は穴を越える %s") % [
			TERRAIN_NAME, CHECK_BBCODE[_player_check], CHECK_BBCODE[_enemy_check],
			CHECK_BBCODE[_bullet_check]]
