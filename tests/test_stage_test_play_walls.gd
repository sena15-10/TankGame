extends Control
## ステージメイクのテストプレイで、「倒した敵の場所を撃つと弾がはね返る」不具合の回帰テスト。
## 原因: テストプレイの間も、隠した編集用のステージ（縮めて置いてある）の壁の当たり判定が残り、
## 面の右と下の端より内側に「見えない壁」ができていた。敵が生きている間は敵に当たるので気づかず、
## 倒したあとにその場所を撃つと、残骸ではね返ったように見えた。
## 次のことを自動で調べて OK / NG を出す:
## ・見えない壁: テストプレイの間、編集用のステージの壁と穴の当たり判定が、どのマスにもない
## ・倒した敵の場所: 右の端の近く（23, 4）の敵を倒し、左から撃った弾が、その場所を通りぬけて本物の壁ではね返る
## ・編集にもどる: テストプレイが終わると、編集用のステージは元どおり（止めたままにしない）

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const TEST_SAVE_PATH: String = "user://test_stage_test_play_walls_save.cfg"
## 倒す敵のマス（右の端の壁のとなりのとなり。もとは、ここに見えない壁があった）と、残しておく敵のマス
## （全滅するとテストプレイが終わってしまうため）。
const TARGET_CELL: Vector2i = Vector2i(23, 4)
const OTHER_ENEMY_CELL: Vector2i = Vector2i(22, 15)
## 弾を撃ち始めるマス（同じ行の、倒す敵より左）。
const SHOT_CELL: Vector2i = Vector2i(18, 4)
## 弾がはね返るまで待つ物理フレームの上限（6マス ÷ 4.8 マス/秒 ≒ 1.3 秒 を十分にこえる長さ）。
const MAX_BULLET_FRAMES: int = 180
## テストプレイが始まる前の止まっている時間（StageTestPlay.ready_seconds）より少し長く待つ。
const START_WAIT_SECONDS: float = 1.2
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = ["見えない壁", "倒した敵の場所", "編集にもどる"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _maker: StageMaker = null
var _panel: ColorRect = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = TEST_SAVE_PATH
	add_child(_maker)
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	await _wait()
	StageEdit.place_enemy(_maker.data, "gray", TARGET_CELL, StageEdit.MAX_ENEMIES)
	StageEdit.place_enemy(_maker.data, "gray", OTHER_ENEMY_CELL, StageEdit.MAX_ENEMIES)
	var started: bool = _maker.start_test_play()
	await get_tree().create_timer(START_WAIT_SECONDS).timeout
	_set_check(0, started and _check_no_hidden_walls())
	_set_check(1, await _check_shot_through())
	_set_check(2, await _check_back_to_edit())
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	print("テストプレイの見えない壁の確認: " + " / ".join(parts))


## どのマスの中心にも、編集用のステージ（StageMaker/View の下）の当たり判定がないか。
func _check_no_hidden_walls() -> bool:
	var found: int = _count_editor_hits()
	_notes[0] = "編集用のステージの当たり判定があるマス %d" % found
	return found == 0


func _check_shot_through() -> bool:
	var world: World = (_maker.get_node("TestPlay") as StageTestPlay).world
	for enemy: Enemy in world.get_enemies():
		if enemy.position.distance_to(StageData.cell_to_position(TARGET_CELL)) < Constants.TILE_SIZE * 0.5:
			enemy.take_hit()
	await _wait()
	var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
	bullet.setup(StageData.cell_to_position(SHOT_CELL), Vector2.RIGHT)
	world.add_child(bullet)
	var turn_x: float = -1.0
	for frame: int in MAX_BULLET_FRAMES:
		await get_tree().physics_frame
		if not is_instance_valid(bullet):
			break
		if bullet.direction.x < 0.0:
			turn_x = bullet.position.x
			break
	# 本物の右の壁（いちばん右のマス）の内側の面の手前、弾の半径くらいの所ではね返るはず。
	# 1フレームに進む分のずれを見込んで、面から半マス以内なら本物の壁とみなす（見えない壁は面より 50px 以上手前）。
	var wall_face: float = float((Constants.STAGE_COLS - 1) * Constants.TILE_SIZE)
	var ok: bool = turn_x >= wall_face - Constants.TILE_SIZE * 0.5
	_notes[1] = "はね返った位置 x = %.0f（本物の壁の面 x = %.0f、倒した敵の場所 x = %.0f）" % [
			turn_x, wall_face, StageData.cell_to_position(TARGET_CELL).x]
	if is_instance_valid(bullet):
		bullet.queue_free()
	return ok


func _check_back_to_edit() -> bool:
	(_maker.get_node("TestPlay") as StageTestPlay).finished.emit(StageTestPlay.Result.QUIT)
	await _wait()
	var view: Node = _maker.get_node("View")
	var restored: bool = view.process_mode == Node.PROCESS_MODE_INHERIT and (view as Node2D).visible
	_notes[2] = "編集用のステージ 動く %s・見える %s、テストプレイ中 %s" % [
			_yes(view.process_mode == Node.PROCESS_MODE_INHERIT), _yes((view as Node2D).visible),
			_yes(_maker.is_test_playing())]
	return restored and not _maker.is_test_playing()


func _count_editor_hits() -> int:
	var space: PhysicsDirectSpaceState2D = get_viewport().world_2d.direct_space_state
	var view: Node = _maker.get_node("View")
	var found: int = 0
	for y: int in Constants.STAGE_ROWS:
		for x: int in Constants.STAGE_COLS:
			var query: PhysicsPointQueryParameters2D = PhysicsPointQueryParameters2D.new()
			query.position = StageData.cell_to_position(Vector2i(x, y))
			for hit: Dictionary in space.intersect_point(query):
				if view.is_ancestor_of(hit["collider"] as Node):
					found += 1
					break
	return found


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"


func _wait() -> void:
	for frame: int in INPUT_FRAMES:
		await get_tree().process_frame


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_update_label()


func _make_panel() -> void:
	_panel = ColorRect.new()
	_panel.color = PANEL_COLOR
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_label = Label.new()
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_panel.add_child(_label)


func _update_label() -> void:
	var lines: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		lines.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	_label.text = "\n".join(lines)
	_label.reset_size()
	_panel.size = _label.get_minimum_size() + Vector2(TEXT_MARGIN * 2.0, 4.0)
