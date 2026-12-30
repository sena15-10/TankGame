extends Node
## 横長の画面（スマホや、PC の全画面）での、ステージメイクのテストプレイ（仕様書 4-1・8-2）の確認用。
## 横長の画面では、編集画面が真ん中の箱（832×576）へずれる（WideFrame）。そのとき面までいっしょにずれると、
## 弾が砲口からはなれた所に出て、敵は 1 マスも合わない所を歩いてしまう（前は、そうなっていた）。
## 画面の形（ふつう・PC の全画面・スマホ）ごとに、次のことを自動で調べて OK / NG を出す:
## ・弾: 敵と自機の撃った弾が、砲口から出る
## ・マス: 敵が、置いたマスにいるつもりでいる（道探しは、面の左上が原点のときだけ正しい）
## ・見た目: 面が、画面の真ん中の箱にぴったり出る。編集画面の背景が、左右の帯の上に出ない
## ・ねらい: 画面のマスの上のマウスと指が、面の中の同じマスを指す
## ・途中で変える: 遊んでいる間に窓の形を変えても、同じ
## ・もどる: 編集に戻ると、画面の映し方も元にもどり、クリックしたマスに置ける

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
## 本物のセーブを使わないよう、確認用のファイル（ないので、使える色は灰と茶だけ）。
const SAVE_PATH: String = "user://test_stage_test_play_wide_save.cfg"
const WINDOW_NAMES: Array[String] = ["ふつう", "PC の全画面", "スマホ"]
const WINDOWS: Array[Vector2i] = [Vector2i(1248, 864), Vector2i(1920, 1080), Vector2i(2340, 1080)]
## 敵を置くマス（自機からは遠い右がわ）と、ねらいを調べるマス、戻ってから壁を置くマス。どれも新しいステージでは床。
const ENEMY_CELL: Vector2i = Vector2i(20, 4)
const AIM_CELL: Vector2i = Vector2i(14, 13)
const EDIT_CELL: Vector2i = Vector2i(9, 5)
## 面が動き始めるまでの待ち（確認を早く終えるために短くする。秒）。
const SHORT_READY_SECONDS: float = 0.1
## 位置のずれを、同じとみなす大きさ（px）。見える広さは、窓を整数の倍率で割るため 1 px ほどずれることがある。
const EPSILON: float = 1.5
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)

var _label: Label = null
var _maker: StageMaker = null
var _play: StageTestPlay = null


func _ready() -> void:
	TouchControls.active = false
	WideFrame.install(get_tree())
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = SAVE_PATH
	get_tree().root.add_child.call_deferred(_maker)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_label = Label.new()
	_label.position = LABEL_POSITION
	layer.add_child(_label)
	await _frames(6)
	_play = _maker.get_node("TestPlay") as StageTestPlay
	_play.ready_seconds = SHORT_READY_SECONDS
	_maker.select_enemy("brown")
	await _click(ENEMY_CELL)
	_maker.select_part(StageEdit.Part.WALL)
	var parts: PackedStringArray = PackedStringArray()
	for index: int in WINDOWS.size():
		var ok: bool = await _check_window(index)
		parts.append("%s %s" % [WINDOW_NAMES[index], CHECK_PLAIN[Check.OK if ok else Check.NG]])
	parts.append("途中で変える %s" % CHECK_PLAIN[Check.OK if await _check_resize() else Check.NG])
	_label.text = "横長の画面のテストプレイの確認: " + " / ".join(parts)
	print(_label.text)


## 窓を index 番の形にして、テストプレイを始め、弾・マス・見た目・ねらいを調べて、編集に戻す。
func _check_window(index: int) -> bool:
	get_window().size = WINDOWS[index]
	await _frames(4)
	if not await _start():
		return _report(WINDOW_NAMES[index], [false], "始まる %s")
	var ok: bool = await _check_play(WINDOW_NAMES[index])
	return await _check_back(WINDOW_NAMES[index]) and ok


## 遊んでいる間に、ふつうの形からスマホの形へ変える。
func _check_resize() -> bool:
	get_window().size = WINDOWS[0]
	await _frames(4)
	if not await _start():
		return _report("途中で変える", [false], "始まる %s")
	get_window().size = WINDOWS[2]
	await _frames(4)
	var ok: bool = await _check_play("途中で変える")
	return await _check_back("途中で変える") and ok


## テストプレイを始めて、面が動き出すまで待つ。
func _start() -> bool:
	if not _maker.start_test_play():
		return false
	await get_tree().create_timer(SHORT_READY_SECONDS * 2.0).timeout
	for frame: int in 2:
		await get_tree().physics_frame
	return _play.world != null and _play.world.process_mode == Node.PROCESS_MODE_INHERIT


func _check_play(label: String) -> bool:
	var world: World = _play.world
	var enemy: Enemy = world.get_enemies()[0]
	var box: Rect2 = WideFrame.game_rect(get_viewport())
	var enemy_gap: float = _bullet_gap(enemy)
	var player_gap: float = _bullet_gap(world.players[0])
	var cell: Vector2i = NavGrid.position_to_cell(enemy.global_position)
	var shown_at: Vector2 = get_viewport().get_canvas_transform() * world.global_position
	var background: Control = _maker.get_node("Background") as Control
	var band_clear: bool = not background.is_visible_in_tree()
	# 画面の AIM_CELL の真ん中に、マウスを置く・指を置く。
	var aim_screen: Vector2 = box.position + StageData.cell_to_position(AIM_CELL)
	await _move_mouse(aim_screen)
	var mouse_gap: float = world.players[0].get_global_mouse_position().distance_to(StageData.cell_to_position(AIM_CELL)) \
			if not world.players.is_empty() else INF
	TouchControls.aim_screen = aim_screen
	var finger_gap: float = TouchControls.aim_world(get_viewport()).distance_to(StageData.cell_to_position(AIM_CELL))
	var ok: bool = _report(label, [enemy_gap <= EPSILON, player_gap <= EPSILON, cell == ENEMY_CELL,
			shown_at.distance_to(box.position) <= EPSILON, band_clear, mouse_gap <= EPSILON, finger_gap <= EPSILON],
			"敵の弾が砲口から %s・自機の弾が砲口から %s・敵のマス %s・真ん中に出る %s・背景を隠す %s・マウス %s・指 %s")
	if not ok:
		print("    砲口からのずれ: 敵 %.0f px・自機 %.0f px / 敵のいるつもりのマス %s（置いたのは %s）/ マウス %.0f px・指 %.0f px" % [
				enemy_gap, player_gap, cell, ENEMY_CELL, mouse_gap, finger_gap])
	return ok


## tank に 1 発撃たせて、出た弾と砲口のはなれ（px）を返す。撃てなければ INF。
func _bullet_gap(tank: Tank) -> float:
	var muzzle: Node2D = tank.get_node("Turret/Muzzle") as Node2D
	if not tank.try_fire():
		return INF
	for child: Node in _play.world.get_children():
		var bullet: Bullet = child as Bullet
		if bullet != null and bullet.shooter_id == tank.get_instance_id() and not bullet.is_queued_for_deletion():
			var gap: float = bullet.global_position.distance_to(muzzle.global_position)
			bullet.queue_free()
			return gap
	return INF


## Esc で編集に戻し、映し方が元にもどって、クリックしたマスに置けるか。置いた壁は消しておく。
func _check_back(label: String) -> bool:
	await _press_escape()
	var back: bool = not _maker.is_test_playing()
	var plain: bool = get_viewport().get_canvas_transform().is_equal_approx(Transform2D.IDENTITY)
	var background: bool = (_maker.get_node("Background") as Control).is_visible_in_tree()
	await _click(EDIT_CELL)
	var placed: bool = StageEdit.part_at(_maker.data, EDIT_CELL) == StageEdit.Part.WALL
	_maker.data.wall_cells.erase(EDIT_CELL)
	return _report(label + "（もどる）", [back, plain, background, placed],
			"編集に戻る %s・映し方が元どおり %s・背景が出る %s・クリックしたマスに置ける %s")


func _move_mouse(at: Vector2) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = get_tree().root.get_final_transform() * at
	event.global_position = event.position
	Input.parse_input_event(event)
	await _frames(2)


func _click(cell: Vector2i) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = get_tree().root.get_final_transform() * _maker.cell_to_screen(cell)
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = (MOUSE_BUTTON_MASK_LEFT if pressed else 0) as MouseButtonMask
		Input.parse_input_event(event)
		await _frames(2)


func _press_escape() -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = KEY_ESCAPE
		event.pressed = pressed
		Input.parse_input_event(event)
		await _frames(2)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


## 項目が全部 true なら true。ちがえば、どれがだめかを format の文で出す。
func _report(label: String, items: Array[bool], format: String) -> bool:
	if not items.has(false):
		return true
	print("  %s: %s" % [label, format % items])
	return false
