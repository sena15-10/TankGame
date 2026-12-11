extends Control
## ステージメイクのテストプレイ（仕様書 8-2）の確認用。編集画面を出し、マウスとキーの操作をプログラムから送って、
## 次のことを自動で調べて OK / NG を出す:
## ・始まる: 「テストプレイ」ボタンと Enter キーで始まる。欄と編集用のステージが隠れ、
##   自機が 1P のスタート位置に、敵が置いたマスに、置いた色でいる
## ・始められない: 敵が 0 台、または 1P のスタート位置がないときは始まらず、理由が下の行に出る
## ・止まってから: 始まる前の少しの間は面が止まっていて、そのあと動き出す
## ・クリア: 敵を全部倒すと「CLEAR」と出て、編集に戻る
## ・ミス: 自機がやられると「MISS」と出て、編集に戻る
## ・Esc: すぐ編集に戻る（タイトルへはもどらず、確かめの窓も出ない）
## ・元どおり: 遊んでいる間に赤い壁を壊し、敵を倒しても、戻ると遊ぶ前のステージのまま。もう一度すぐ遊べる
## ・編集できない: 遊んでいる間は、クリックや数字キーで編集中のステージが変わらない
## 調べ終わると、敵を 2 台置いた編集画面を手でさわれる（「テストプレイ」で遊べる。「もどる」でも、タイトルへは移らない）。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
## 確認に使うマス（新しいステージでは床）。敵は自機から遠い右のほうに置く。
const ENEMY_CELLS: Array[Vector2i] = [Vector2i(22, 4), Vector2i(22, 13)]
const ENEMY_TYPES: Array[String] = ["gray", "brown"]
const BREAKABLE_CELL: Vector2i = Vector2i(12, 8)
const EDIT_CELL: Vector2i = Vector2i(6, 14)
## 確認を早く終えるために短くした、始まる前の待ちと、結果を見せる時間（秒）。
const SHORT_READY_SECONDS: float = 0.3
const SHORT_END_SECONDS: float = 0.2
## 結果が出るのを待つ、いちばん長い時間（秒）。これを過ぎたら NG にする。
const WAIT_LIMIT_SECONDS: float = 3.0
## 入力を送ってから、画面が受け取るまでに待つフレーム数。
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = [
	"始まる", "始められない", "止まってから", "クリア", "ミス", "Esc", "元どおり", "編集できない",
]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]
const RESULT_NAMES: Array[String] = ["クリア", "ミス", "やめた"]
const NO_RESULT: int = -1

var _maker: StageMaker = null
var _play: StageTestPlay = null
var _panel: ColorRect = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []
var _back_count: int = 0
var _results: Array[int] = []


func _ready() -> void:
	# この確認の画面がクリックを受け取ってしまわないよう、マウスは下の編集画面へ通す。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	_set_check(0, await _check_start())
	_set_check(1, await _check_cannot_start())
	_set_check(2, await _check_ready())
	_set_check(3, await _check_clear())
	_set_check(4, await _check_miss())
	_set_check(5, await _check_escape())
	_set_check(6, await _check_restore())
	_set_check(7, await _check_no_edit())
	var parts: PackedStringArray = PackedStringArray()
	var failed: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
		if _checks[index] != Check.OK:
			failed.append(CHECK_NAMES[index])
	print("テストプレイの確認: " + " / ".join(parts))
	# 調べ終わったら、敵を置いた編集画面を手でさわれるようにする（待ち時間は、ふだんの長さ）。
	await _new_maker(true, false)
	_label.text = ("テストプレイの確認: %d 項目すべて OK" % CHECK_NAMES.size() if failed.is_empty()
			else "テストプレイの確認: NG（%s）" % "・".join(failed))
	_fit_panel()


func _check_start() -> bool:
	await _new_maker(true)
	await _click_control(_maker.find_child("TestPlayButton", true, false) as Control)
	var started: bool = _maker.is_test_playing()
	var bar: Control = _maker.get_node("Bar") as Control
	var view: Node2D = _maker.get_node("View") as Node2D
	var hidden_ui: bool = not bar.visible and not view.visible
	var placed: bool = false
	var enemy_notes: PackedStringArray = PackedStringArray()
	if started:
		var world: World = _play.world
		placed = (world.players.size() == 1
				and world.players[0].position == StageData.cell_to_position(_maker.data.player_cell))
		for enemy: Enemy in world.get_enemies():
			var index: int = ENEMY_CELLS.find(Vector2i((enemy.position / float(Constants.TILE_SIZE)).floor()))
			var color_ok: bool = index >= 0 and enemy.scene_file_path.contains(ENEMY_TYPES[index])
			enemy_notes.append("合う" if color_ok else "合わない")
		placed = placed and enemy_notes.size() == ENEMY_CELLS.size() and enemy_notes.count("合う") == ENEMY_CELLS.size()
	await _press_key(KEY_ESCAPE)
	# Enter キーでも始まる。
	await _press_key(KEY_ENTER)
	var by_key: bool = _maker.is_test_playing()
	await _press_key(KEY_ESCAPE)
	_notes[0] = "ボタン → %s・欄とステージは%s・自機と敵 %d 台の場所と色は%s、Enter → %s" % [
			"始まる" if started else "始まらない", "隠れる" if hidden_ui else "出たまま", enemy_notes.size(),
			"合う" if placed else "合わない", "始まる" if by_key else "始まらない"]
	return started and hidden_ui and placed and by_key


func _check_cannot_start() -> bool:
	await _new_maker(false)
	var hint: StageMakerHint = _maker.find_child("HintLabel", true, false) as StageMakerHint
	await _press_key(KEY_ENTER)
	var no_enemy: String = hint.problem
	var stayed: bool = not _maker.is_test_playing()
	# 敵を置いて 1P を消すと、今度は 1P がない理由が出る。
	_maker.select_enemy(ENEMY_TYPES[0])
	await _click(ENEMY_CELLS[0], MOUSE_BUTTON_LEFT)
	await _click(_maker.data.player_cell, MOUSE_BUTTON_RIGHT)
	await _click_control(_maker.find_child("TestPlayButton", true, false) as Control)
	var no_start: String = hint.problem
	stayed = stayed and not _maker.is_test_playing()
	_notes[1] = "敵 0 台 →「%s」、1P なし →「%s」、どちらも%s" % [no_enemy, no_start, "始まらない" if stayed else "始まった"]
	return no_enemy == StageEditProblem.PLAY_NO_ENEMY and no_start == StageEditProblem.PLAY_NO_START and stayed


func _check_ready() -> bool:
	await _new_maker(true)
	_maker.start_test_play()
	await _wait()
	var stopped: bool = _play.world.process_mode == Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(SHORT_READY_SECONDS * 2.0).timeout
	var running: bool = _maker.is_test_playing() and _play.world.process_mode == Node.PROCESS_MODE_INHERIT
	var status: String = (_play.get_node("Hud/StatusLabel") as Label).text
	await _press_key(KEY_ESCAPE)
	_notes[2] = "始まった直後は%s、%.1f 秒後は%s、上の表示「%s」" % [
			"止まっている" if stopped else "動いている", SHORT_READY_SECONDS * 2.0,
			"動いている" if running else "止まったまま", status]
	return stopped and running and status == StageTestPlay.STATUS_TEXT % ENEMY_CELLS.size()


func _check_clear() -> bool:
	await _new_maker(true)
	_maker.start_test_play()
	await get_tree().create_timer(SHORT_READY_SECONDS * 2.0).timeout
	var message: Label = _play.get_node("Hud/MessageLabel") as Label
	var enemies: Array[Enemy] = _play.world.get_enemies()
	enemies[0].take_hit()
	await _wait()
	# 1台残っている間は、まだ終わらない。
	var still_playing: bool = _maker.is_test_playing() and message.text.is_empty()
	enemies[1].take_hit()
	await _wait()
	var shown: String = message.text
	var result: int = await _wait_result()
	_notes[3] = "1台倒す → %s、全部倒す →「%s」→ 結果は「%s」・編集に%s" % [
			"続く" if still_playing else "終わった", shown, _result_name(result), "戻る" if _is_editing() else "戻らない"]
	return still_playing and shown == StageTestPlay.CLEAR_TEXT and result == StageTestPlay.Result.CLEAR and _is_editing()


func _check_miss() -> bool:
	await _new_maker(true)
	_maker.start_test_play()
	await get_tree().create_timer(SHORT_READY_SECONDS * 2.0).timeout
	var message: Label = _play.get_node("Hud/MessageLabel") as Label
	_play.world.players[0].take_hit()
	await _wait()
	var shown: String = message.text
	var result: int = await _wait_result()
	_notes[4] = "自機がやられる →「%s」→ 結果は「%s」・編集に%s" % [
			shown, _result_name(result), "戻る" if _is_editing() else "戻らない"]
	return shown == StageTestPlay.MISS_TEXT and result == StageTestPlay.Result.MISS and _is_editing()


func _check_escape() -> bool:
	await _new_maker(true)
	_back_count = 0
	_maker.start_test_play()
	await _wait()
	await _press_key(KEY_ESCAPE)
	var result: int = _results.back() if not _results.is_empty() else NO_RESULT
	var dialog: ConfirmationDialog = _maker.find_child("BackDialog", true, false) as ConfirmationDialog
	var stayed: bool = _back_count == 0 and not dialog.visible
	_notes[5] = "Esc → 結果は「%s」・編集に%s・もどる %d 回・確かめの窓は%s" % [
			_result_name(result), "戻る" if _is_editing() else "戻らない", _back_count, "出ない" if not dialog.visible else "出た"]
	return result == StageTestPlay.Result.QUIT and _is_editing() and stayed


func _check_restore() -> bool:
	await _new_maker(true)
	var before: String = _describe(_maker.data)
	_maker.start_test_play()
	await get_tree().create_timer(SHORT_READY_SECONDS * 2.0).timeout
	# 遊んでいる間に、赤い壁を壊し、敵を1台倒す。
	var broken: int = 0
	for child: Node in _play.world.get_children():
		var wall: BreakableWall = child as BreakableWall
		if wall != null:
			wall.destroy()
			broken += 1
	_play.world.get_enemies()[0].take_hit()
	await _wait()
	await _press_key(KEY_ESCAPE)
	var same: bool = _describe(_maker.data) == before
	# もう一度すぐ遊べて、敵も赤い壁も最初の数に戻っている。
	_maker.start_test_play()
	await _wait()
	var enemies_again: int = _play.world.get_enemies().size() if _maker.is_test_playing() else 0
	var walls_again: int = 0
	if _maker.is_test_playing():
		for child: Node in _play.world.get_children():
			if child is BreakableWall:
				walls_again += 1
	await _press_key(KEY_ESCAPE)
	# 遊ぶ用の写しは、編集中のステージと別物であること（写しを変えても、元は変わらない）。
	# 置いていないスタート位置（2P〜4P）は、写しには入れない（本編の World は「置いていない」を知らないため）。
	var copy: StageData = StageEdit.make_play_data(_maker.data)
	copy.breakable_cells.clear()
	copy.enemy_cells.clear()
	copy.enemy_types.clear()
	copy.wall_cells.clear()
	var separate: bool = _describe(_maker.data) == before
	var starts_ok: bool = copy.player_starts == ([_maker.data.player_cell] as Array[Vector2i])
	_notes[6] = "赤い壁 %d 個を壊し、敵を1台倒して戻る → 編集中のステージは%s、もう一度遊ぶ → 敵 %d 台・赤い壁 %d 個、遊ぶ用の写しは%s・スタート位置は%s" % [
			broken, "遊ぶ前と同じ" if same else "変わった", enemies_again, walls_again,
			"別物" if separate else "元とつながっている", "置いたものだけ" if starts_ok else "合わない"]
	return (broken == 1 and same and enemies_again == ENEMY_CELLS.size() and walls_again == 1
			and separate and starts_ok)


func _check_no_edit() -> bool:
	await _new_maker(true)
	_maker.select_part(StageEdit.Part.WALL)
	var before: String = _describe(_maker.data)
	_maker.start_test_play()
	await _wait()
	await _click(EDIT_CELL, MOUSE_BUTTON_LEFT)
	await _click(ENEMY_CELLS[0], MOUSE_BUTTON_RIGHT)
	await _press_key(KEY_3)
	await _press_key(KEY_E)
	var menu: StageMakerEnemyMenu = _maker.find_child("EnemyMenu", true, false) as StageMakerEnemyMenu
	var same: bool = _describe(_maker.data) == before
	var same_part: bool = _maker.selected_part == StageEdit.Part.WALL and not menu.is_open()
	var still_playing: bool = _maker.is_test_playing()
	await _press_key(KEY_ESCAPE)
	_notes[7] = "遊んでいる間にクリック・右クリック・数字キー・E キー → ステージは%s・選ぶ部品は%s・テストプレイは%s" % [
			"変わらない" if same else "変わった", "変わらない" if same_part else "変わった",
			"続く" if still_playing else "終わった"]
	return same and same_part and still_playing


## 編集画面を新しく作り直す。with_enemies が true なら、敵を 2 台と赤い壁を 1 個置く。
## short_wait が true なら、確認を早く終えるために、テストプレイの待ち時間を短くする。
func _new_maker(with_enemies: bool, short_wait: bool = true) -> void:
	if _maker != null:
		remove_child(_maker)
		_maker.queue_free()
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.back_selected.connect(func() -> void: _back_count += 1)
	_maker.test_play_finished.connect(func(result: StageTestPlay.Result) -> void: _results.append(result))
	add_child(_maker)
	# 進み具合に関係なく 12 色を置けるようにする（上限は、はじめの 8 台のまま。色の解放は test_stage_maker_unlock で調べる）。
	_maker.apply_unlocks(StageMakerUnlocks.new(StageMakerUnlocks.EVERY_STAGE, false))
	move_child(_maker, 0)
	_play = _maker.get_node("TestPlay") as StageTestPlay
	if short_wait:
		_play.ready_seconds = SHORT_READY_SECONDS
		_play.end_seconds = SHORT_END_SECONDS
	_results.clear()
	await _wait()
	if not with_enemies:
		return
	for index: int in ENEMY_CELLS.size():
		_maker.select_enemy(ENEMY_TYPES[index])
		await _click(ENEMY_CELLS[index], MOUSE_BUTTON_LEFT)
	_maker.select_part(StageEdit.Part.BREAKABLE)
	await _click(BREAKABLE_CELL, MOUSE_BUTTON_LEFT)
	_maker.select_part(StageEdit.Part.WALL)


## テストプレイが終わるのを待って、その結果を返す（待っても終わらなければ NO_RESULT）。
func _wait_result() -> int:
	var waited: float = 0.0
	while _results.is_empty() and waited < WAIT_LIMIT_SECONDS:
		await get_tree().process_frame
		waited += get_process_delta_time()
	return _results.back() if not _results.is_empty() else NO_RESULT


## 編集に戻っているか（テストプレイが終わり、欄と編集用のステージが出ている）。
func _is_editing() -> bool:
	return (not _maker.is_test_playing() and (_maker.get_node("Bar") as Control).visible
			and (_maker.get_node("View") as Node2D).visible and _play.world == null)


static func _result_name(result: int) -> String:
	return RESULT_NAMES[result] if result >= 0 and result < RESULT_NAMES.size() else "まだ"


## ステージの中身を1つの文字にまとめる（遊ぶ前とあとで、同じかをくらべるため）。
static func _describe(data: StageData) -> String:
	return str([data.wall_cells, data.breakable_cells, data.hole_cells, data.player_cell, data.player_starts,
			data.enemy_types, data.enemy_cells])


## control の真ん中を左クリックする。
func _click_control(control: Control) -> void:
	var point: Vector2 = control.get_global_rect().get_center()
	await _send_button(point, MOUSE_BUTTON_LEFT, true)
	await _send_button(point, MOUSE_BUTTON_LEFT, false)


func _click(cell: Vector2i, button: MouseButton) -> void:
	var point: Vector2 = _maker.cell_to_screen(cell)
	await _send_button(point, button, true)
	await _send_button(point, button, false)


func _send_button(screen_position: Vector2, button: MouseButton, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = _to_window(screen_position)
	event.global_position = event.position
	event.button_index = button
	event.pressed = pressed
	event.button_mask = (_mask_of(button) if pressed else 0) as MouseButtonMask
	Input.parse_input_event(event)
	await _wait()


func _press_key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		await _wait()


static func _mask_of(button: MouseButton) -> int:
	return MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT


## マウスの操作はウィンドウの座標で送るので、画面の引きのばし（ウィンドウの大きさとの比）を掛けて直す。
func _to_window(screen_position: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * screen_position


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
	_fit_panel()


## 結果の欄を、文字の大きさに合わせる。
func _fit_panel() -> void:
	_label.reset_size()
	_panel.size = _label.get_minimum_size() + Vector2(TEXT_MARGIN * 2.0, 4.0)
