extends Control
## ステージメイクの「みんなで遊ぶ（協力）」（仕様書 8-2）の確認用。編集画面を出し、メニューの項目とキーの操作を
## プログラムから送って、次のことを自動で調べて OK / NG を出す:
## ・メニュー: 「メニュー」のいちばん上に「みんなで遊ぶ（協力）」、次に押せない「みんなで遊ぶ（対戦）」がある
## ・始められない: スタート位置が 1P だけ・敵が 0 台・1P がない、のどれかなら始まらず、理由が下の行に出る
## ・始まる: 1P・2P・4P を置くと 3人で始まる。自機は置いた位置に順に出て、頭上に番号が出る。
##   敵は置いたとおりの台数（人数に合わせて足さない）。上の表示に人数が出る
## ・1人やられても: 1人やられても続き、全員やられると「MISS」と出て、編集に戻る
## ・クリア: 敵を全部倒すと「CLEAR」と出て、編集に戻る
## ・Esc: すぐ編集に戻る。対戦の項目を選んでも、何も始まらない
## ・テストプレイ: スタート位置を何個置いても、テストプレイ（Enter）は 1人のまま
## 調べ終わると、1P・2P と敵を置いた編集画面を手でさわれる（「メニュー」から協力で遊べる。「もどる」でも、タイトルへは移らない）。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
## 確認に使うマス（新しいステージでは床）。敵は自機から遠い右のほうに置く。
const ENEMY_CELLS: Array[Vector2i] = [Vector2i(22, 4), Vector2i(22, 13)]
const ENEMY_TYPES: Array[String] = ["gray", "brown"]
## 2P・4P のスタート位置（1P は新しいステージにはじめからある）。
const START_2_CELL: Vector2i = Vector2i(2, 4)
const START_4_CELL: Vector2i = Vector2i(2, 13)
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
const CHECK_NAMES: Array[String] = ["メニュー", "始められない", "始まる", "1人やられても", "クリア", "Esc", "テストプレイ"]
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
	_set_check(0, await _check_menu())
	_set_check(1, await _check_cannot_start())
	_set_check(2, await _check_start())
	_set_check(3, await _check_one_down())
	_set_check(4, await _check_clear())
	_set_check(5, await _check_escape())
	_set_check(6, await _check_test_play_alone())
	var parts: PackedStringArray = PackedStringArray()
	var failed: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
		if _checks[index] != Check.OK:
			failed.append(CHECK_NAMES[index])
	print("みんなで遊ぶの確認: " + " / ".join(parts))
	# 調べ終わったら、2人で遊べる編集画面を手でさわれるようにする（待ち時間は、ふだんの長さ）。
	await _new_maker(true, [StageEdit.Part.START_2], false)
	_label.text = ("みんなで遊ぶの確認: %d 項目すべて OK" % CHECK_NAMES.size() if failed.is_empty()
			else "みんなで遊ぶの確認: NG（%s）" % "・".join(failed))
	_fit_panel()


func _check_menu() -> bool:
	await _new_maker(false, [])
	var popup: PopupMenu = (_maker.find_child("FileMenu", true, false) as MenuButton).get_popup()
	var coop_index: int = popup.get_item_index(StageMakerFileMenu.Item.PLAY_COOP)
	var versus_index: int = popup.get_item_index(StageMakerFileMenu.Item.PLAY_VERSUS)
	var coop_text: String = popup.get_item_text(coop_index) if coop_index >= 0 else ""
	var coop_ok: bool = coop_index == 0 and not popup.is_item_disabled(coop_index)
	var versus_ok: bool = versus_index == 1 and popup.is_item_disabled(versus_index)
	var count_ok: bool = popup.item_count == StageMakerFileMenu.ITEM_LABELS.size()
	_notes[0] = "%d 番目に「%s」（%s）・対戦は %d 番目で%s・項目 %d 個" % [
			coop_index + 1, coop_text, "押せる" if coop_ok else "合わない", versus_index + 1,
			"押せない" if versus_ok else "押せる", popup.item_count]
	return coop_ok and versus_ok and count_ok and coop_text.begins_with("みんなで遊ぶ")


func _check_cannot_start() -> bool:
	var hint: StageMakerHint = null
	# 1P だけ（敵はいる）。
	await _new_maker(true, [])
	hint = _maker.find_child("HintLabel", true, false) as StageMakerHint
	await _choose(StageMakerFileMenu.Item.PLAY_COOP)
	var one_start: String = hint.problem
	var stayed: bool = not _maker.is_test_playing()
	# 1P と 2P（敵はいない）。
	await _new_maker(false, [StageEdit.Part.START_2])
	hint = _maker.find_child("HintLabel", true, false) as StageMakerHint
	await _choose(StageMakerFileMenu.Item.PLAY_COOP)
	var no_enemy: String = hint.problem
	stayed = stayed and not _maker.is_test_playing()
	# 2P・4P はあるが 1P がない（敵はいる）。
	await _new_maker(true, [StageEdit.Part.START_2, StageEdit.Part.START_4])
	hint = _maker.find_child("HintLabel", true, false) as StageMakerHint
	await _click(_maker.data.player_cell, MOUSE_BUTTON_RIGHT)
	await _choose(StageMakerFileMenu.Item.PLAY_COOP)
	var no_start: String = hint.problem
	stayed = stayed and not _maker.is_test_playing()
	_notes[1] = "1P だけ →「%s」、敵 0 台 →「%s」、1P なし →「%s」、どれも%s" % [
			one_start, no_enemy, no_start, "始まらない" if stayed else "始まった"]
	return (one_start == StageEditProblem.COOP_ONE_START and no_enemy == StageEditProblem.COOP_NO_ENEMY
			and no_start == StageEditProblem.COOP_NO_START and stayed)


func _check_start() -> bool:
	await _new_maker(true, [StageEdit.Part.START_2, StageEdit.Part.START_4])
	var expected_cells: Array[Vector2i] = [_maker.data.player_cell, START_2_CELL, START_4_CELL]
	await _choose(StageMakerFileMenu.Item.PLAY_COOP)
	var started: bool = _maker.is_test_playing()
	var hidden_ui: bool = not (_maker.get_node("Bar") as Control).visible and not (_maker.get_node("View") as Node2D).visible
	var players_ok: bool = false
	var player_count: int = 0
	var enemy_count: int = 0
	var status: String = ""
	if started:
		var world: World = _play.world
		player_count = world.players.size()
		players_ok = player_count == expected_cells.size()
		for index: int in mini(player_count, expected_cells.size()):
			var player: Player = world.players[index]
			players_ok = (players_ok and player.position == StageData.cell_to_position(expected_cells[index])
					and player.player_number == index + 1 and player.show_number_label)
		enemy_count = world.get_enemies().size()
		status = (_play.get_node("Hud/StatusLabel") as Label).text
	var status_ok: bool = status.begins_with(StageTestPlay.COOP_STATUS_TEXT % [expected_cells.size(), ENEMY_CELLS.size()])
	await _press_key(KEY_ESCAPE)
	_notes[2] = "%s・欄とステージは%s・自機 %d 台（場所と番号は%s）・敵 %d 台・上の表示「%s」" % [
			"始まる" if started else "始まらない", "隠れる" if hidden_ui else "出たまま", player_count,
			"合う" if players_ok else "合わない", enemy_count, status]
	return started and hidden_ui and players_ok and enemy_count == ENEMY_CELLS.size() and status_ok


func _check_one_down() -> bool:
	await _new_maker(true, [StageEdit.Part.START_2])
	_maker.start_coop_play()
	await get_tree().create_timer(SHORT_READY_SECONDS * 2.0).timeout
	var message: Label = _play.get_node("Hud/MessageLabel") as Label
	# 撃破されると World の players から外れるので、先に写しておく。
	var players: Array[Player] = _play.world.players.duplicate()
	players[0].take_hit()
	await _wait()
	var still_playing: bool = _maker.is_test_playing() and message.text.is_empty()
	players[1].take_hit()
	await _wait()
	var shown: String = message.text
	var result: int = await _wait_result()
	_notes[3] = "1P がやられる → %s、2P もやられる →「%s」→ 結果は「%s」・編集に%s" % [
			"続く" if still_playing else "終わった", shown, _result_name(result), "戻る" if _is_editing() else "戻らない"]
	return still_playing and shown == StageTestPlay.MISS_TEXT and result == StageTestPlay.Result.MISS and _is_editing()


func _check_clear() -> bool:
	await _new_maker(true, [StageEdit.Part.START_2])
	_maker.start_coop_play()
	await get_tree().create_timer(SHORT_READY_SECONDS * 2.0).timeout
	var message: Label = _play.get_node("Hud/MessageLabel") as Label
	for enemy: Enemy in _play.world.get_enemies():
		enemy.take_hit()
	await _wait()
	var shown: String = message.text
	var result: int = await _wait_result()
	_notes[4] = "敵を全部倒す →「%s」→ 結果は「%s」・編集に%s" % [
			shown, _result_name(result), "戻る" if _is_editing() else "戻らない"]
	return shown == StageTestPlay.CLEAR_TEXT and result == StageTestPlay.Result.CLEAR and _is_editing()


func _check_escape() -> bool:
	await _new_maker(true, [StageEdit.Part.START_2])
	_back_count = 0
	_maker.start_coop_play()
	await _wait()
	await _press_key(KEY_ESCAPE)
	var result: int = _results.back() if not _results.is_empty() else NO_RESULT
	var dialog: ConfirmationDialog = _maker.find_child("BackDialog", true, false) as ConfirmationDialog
	var stayed: bool = _back_count == 0 and not dialog.visible
	var editing: bool = _is_editing()
	# 対戦はまだないので、選ばれても何も始まらない（押せない項目だが、念のため合図を直接送って確かめる）。
	await _choose(StageMakerFileMenu.Item.PLAY_VERSUS)
	var versus_idle: bool = not _maker.is_test_playing()
	_notes[5] = "Esc → 結果は「%s」・編集に%s・もどる %d 回・確かめの窓は%s、対戦を選ぶ → %s" % [
			_result_name(result), "戻る" if editing else "戻らない", _back_count, "出ない" if not dialog.visible else "出た",
			"何も始まらない" if versus_idle else "始まった"]
	return result == StageTestPlay.Result.QUIT and editing and stayed and versus_idle


func _check_test_play_alone() -> bool:
	await _new_maker(true, [StageEdit.Part.START_2, StageEdit.Part.START_4])
	await _press_key(KEY_ENTER)
	var started: bool = _maker.is_test_playing()
	var count: int = _play.world.players.size() if started else 0
	var status: String = (_play.get_node("Hud/StatusLabel") as Label).text if started else ""
	await _press_key(KEY_ESCAPE)
	_notes[6] = "スタート位置 3 つで Enter → %s・自機 %d 台・上の表示「%s」" % [
			"始まる" if started else "始まらない", count, status]
	return started and count == 1 and status == StageTestPlay.STATUS_TEXT % ENEMY_CELLS.size()


## 編集画面を新しく作り直す。with_enemies が true なら、敵を 2 台置く。starts のスタート位置（2P・4P）も置く。
## short_wait が true なら、確認を早く終えるために、遊ぶ前と後の待ち時間を短くする。
func _new_maker(with_enemies: bool, starts: Array[StageEdit.Part], short_wait: bool = true) -> void:
	if _maker != null:
		remove_child(_maker)
		_maker.queue_free()
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.back_selected.connect(func() -> void: _back_count += 1)
	_maker.test_play_finished.connect(func(result: StageTestPlay.Result) -> void: _results.append(result))
	add_child(_maker)
	# 進み具合に関係なく 12 色を置けるようにする（色の解放は test_stage_maker_unlock で調べる）。
	_maker.apply_unlocks(StageMakerUnlocks.new(StageMakerUnlocks.EVERY_STAGE, false))
	move_child(_maker, 0)
	_play = _maker.get_node("TestPlay") as StageTestPlay
	if short_wait:
		_play.ready_seconds = SHORT_READY_SECONDS
		_play.end_seconds = SHORT_END_SECONDS
	_results.clear()
	await _wait()
	for part: StageEdit.Part in starts:
		_maker.select_part(part)
		await _click(START_2_CELL if part == StageEdit.Part.START_2 else START_4_CELL, MOUSE_BUTTON_LEFT)
	if with_enemies:
		for index: int in ENEMY_CELLS.size():
			_maker.select_enemy(ENEMY_TYPES[index])
			await _click(ENEMY_CELLS[index], MOUSE_BUTTON_LEFT)
	_maker.select_part(StageEdit.Part.WALL)


## 「メニュー」の item を選ぶ（メニューを開いて押したときと同じ合図を送る）。
func _choose(item: StageMakerFileMenu.Item) -> void:
	(_maker.find_child("FileMenu", true, false) as MenuButton).get_popup().id_pressed.emit(item)
	await _wait()


## 遊び終わるのを待って、その結果を返す（待っても終わらなければ NO_RESULT）。
func _wait_result() -> int:
	var waited: float = 0.0
	while _results.is_empty() and waited < WAIT_LIMIT_SECONDS:
		await get_tree().process_frame
		waited += get_process_delta_time()
	return _results.back() if not _results.is_empty() else NO_RESULT


## 編集に戻っているか（遊び終わり、欄と編集用のステージが出ている）。
func _is_editing() -> bool:
	return (not _maker.is_test_playing() and (_maker.get_node("Bar") as Control).visible
			and (_maker.get_node("View") as Node2D).visible and _play.world == null)


static func _result_name(result: int) -> String:
	return RESULT_NAMES[result] if result >= 0 and result < RESULT_NAMES.size() else "まだ"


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
