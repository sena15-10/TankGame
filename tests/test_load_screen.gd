extends Node
## タイトルの「ロード」の確認用（SaveData・LoadRows・LoadScreen・Title）。始まるとすぐ、次のことを自動で調べて
## OK / NG を出す:
## ・データ: 難易度ごとに、いちばん先の面を書いて読み直せる。さいごに進めた難易度が先頭になる。前の形のセーブも読める
## ・行: 本編は難易度ごとに1行。ステージ集は、途中まで進んだものだけ（1面目のまま・最後までクリアしたものは出ない）
## ・画面: 「ロード」を押すと行が並び、いちばん上が選ばれている。Esc でもどると「ロード」が選ばれている
## ・選ぶ: 本編の行は、その難易度の「つづきから」を 1人で始める。ステージ集の行は、着いた面から 1人で始める
## ・タッチ: タッチのときは、ステージ集の行は出ず、行のボタンが大きい。タイトルの ≡ は隠れる
## ・ゲーム: 選んだ難易度の、いちばん先の面から始まる（ほかの難易度の面からは始まらない）
## 本物のセーブやステージ集は使わない。確認用のファイルは、終わったら消す。

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const SAVE_PATH: String = "user://test_load_screen_save.cfg"
const SETTINGS_PATH: String = "user://test_load_screen_settings.cfg"
const RECORD_PATH: String = "user://test_load_screen_record.cfg"
const STAGES_FOLDER: String = "user://test_load_screen_stages"
const SETS_FOLDER: String = "user://test_load_screen_sets"
const SET_RECORD_PATH: String = "user://test_load_screen_set_records.cfg"
## 難易度ごとに、たどり着いたことにする面。
const NORMAL_STAGE: int = 5
const HARD_STAGE: int = 3
## 前の形のセーブ（難易度ごとの面を書いていない）。
const OLD_SAVE_TEXT: String = "[progress]\nreached_stage=4\ndifficulty=\"easy\"\n"
const OLD_SAVE_STAGE: int = 4
## 途中まで進んだことにするステージ集と、その着いた面。
const SET_FILE: String = "set_02.txt"
const SET_NAME: String = "とちゅう"
const SET_REACHED: int = 2
const STAGE_FILES: Array[String] = ["my_stage_01.txt", "my_stage_02.txt", "my_stage_03.txt"]
const STATUS_STAGE_KEY: String = "STAGE"
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)
const WAIT_FRAMES: int = 600

var _label: Label = null
var _title: Title = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	TouchControls.active = false
	_clean()
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_label = Label.new()
	_label.position = LABEL_POSITION
	layer.add_child(_label)
	var data: Check = _result(_check_data(), "データ")
	_write_fixtures()
	var rows: Check = _result(_check_rows(), "行")
	await _open_title()
	var screen: Check = _result(await _check_screen(), "画面")
	var choose: Check = _result(await _check_choose(), "選ぶ")
	var touch: Check = _result(await _check_touch(), "タッチ")
	_title.queue_free()
	await _frames(2)
	var game: Check = _result(await _check_game(), "ゲーム")
	_clean()
	GameStart.mode = GameStart.Mode.TRIAL
	GameStart.continues_chosen_level = false
	GameStart.difficulty = Difficulty.DEFAULT_LEVEL
	_label.text = "ロードの確認: データ %s / 行 %s / 画面 %s / 選ぶ %s / タッチ %s / ゲーム %s" % [CHECK_PLAIN[data],
			CHECK_PLAIN[rows], CHECK_PLAIN[screen], CHECK_PLAIN[choose], CHECK_PLAIN[touch], CHECK_PLAIN[game]]
	print(_label.text)


func _check_data() -> bool:
	var save: SaveData = _save()
	save.record_reached(NORMAL_STAGE, Difficulty.Level.NORMAL)
	save.record_reached(HARD_STAGE, Difficulty.Level.HARD)
	# 前より手前の面では、書きかえない。
	save.record_reached(NORMAL_STAGE - 1, Difficulty.Level.NORMAL)
	save = _save()
	var levels: Array[Difficulty.Level] = save.levels_in_progress()
	var kept: bool = save.reached_for(Difficulty.Level.NORMAL) == NORMAL_STAGE \
			and save.reached_for(Difficulty.Level.HARD) == HARD_STAGE \
			and save.reached_for(Difficulty.Level.EASY) == GameStart.FIRST_STAGE
	# いちばん先の面と、その難易度は、前と同じ決め方のまま。
	var furthest: bool = save.reached_stage == NORMAL_STAGE and save.difficulty == Difficulty.Level.NORMAL
	var order: bool = levels.size() == 2 and levels[0] == Difficulty.Level.HARD and levels[1] == Difficulty.Level.NORMAL
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(OLD_SAVE_TEXT)
	file.close()
	save = _save()
	levels = save.levels_in_progress()
	var old: bool = levels.size() == 1 and levels[0] == Difficulty.Level.EASY \
			and save.reached_for(Difficulty.Level.EASY) == OLD_SAVE_STAGE
	if not (kept and furthest and order and old):
		print("  データ: 難易度ごと %s / いちばん先 %s / 順 %s / 前の形 %s" % [kept, furthest, order, old])
	return kept and furthest and order and old


func _check_rows() -> bool:
	var main: Array[LoadRows.Row] = LoadRows.main_rows(SAVE_PATH, StageLoader.count_stages())
	var main_ok: bool = main.size() == 2 and main[0].text == LoadRows.MAIN_FORMAT % ["むずかしい", HARD_STAGE] \
			and main[1].text == LoadRows.MAIN_FORMAT % ["ふつう", NORMAL_STAGE] and main[1].set_path.is_empty()
	var sets: Array[LoadRows.Row] = LoadRows.set_rows(SETS_FOLDER, STAGES_FOLDER, SET_RECORD_PATH)
	var set_ok: bool = sets.size() == 1 and sets[0].set_path == SETS_FOLDER.path_join(SET_FILE) \
			and sets[0].stage == SET_REACHED and sets[0].text == LoadRows.SET_FORMAT % [SET_NAME, SET_REACHED, 3]
	if not (main_ok and set_ok):
		print("  行: 本編 %s（%d 行）/ ステージ集 %s（%d 行）" % [main_ok, main.size(), set_ok, sets.size()])
	return main_ok and set_ok


func _check_screen() -> bool:
	var button: Button = _title.get_node("%ContinueButton") as Button
	var shown: bool = button.visible and button.text == "ロード" and button.has_focus()
	button.pressed.emit()
	await _frames(2)
	var rows: Array[Button] = _screen().row_buttons()
	var listed: bool = _screen().visible and rows.size() == 3 and rows[0].has_focus()
	# いちばん下の「もどる」から ↓ で、いちばん上へ回る。
	var back: Button = _screen().get_node("Content/BackButton") as Button
	var wraps: bool = listed and back.find_valid_focus_neighbor(SIDE_BOTTOM) == rows[0] \
			and rows[0].find_valid_focus_neighbor(SIDE_TOP) == back
	back.pressed.emit()
	await _frames(2)
	var closed: bool = not _screen().visible and button.has_focus()
	if not (shown and listed and wraps and closed):
		print("  画面: ボタン %s / 行 %s（%d 行）/ 回る %s / もどる %s" % [shown, listed, rows.size(), wraps, closed])
	return shown and listed and wraps and closed


func _check_choose() -> bool:
	GameStart.player_count = 2
	(_title.get_node("%ContinueButton") as Button).pressed.emit()
	await _frames(2)
	_screen().row_buttons()[1].pressed.emit()
	var main_ok: bool = GameStart.mode == GameStart.Mode.CONTINUE and GameStart.continues_chosen_level \
			and GameStart.difficulty == Difficulty.Level.NORMAL and GameStart.player_count == GameStart.MIN_PLAYERS \
			and not _screen().visible
	GameStart.player_count = 2
	(_title.get_node("%ContinueButton") as Button).pressed.emit()
	await _frames(2)
	_screen().row_buttons()[2].pressed.emit()
	var set_ok: bool = GameStart.mode == GameStart.Mode.STAGE_SET and GameStart.stage_number == SET_REACHED \
			and GameStart.stage_set_path == SETS_FOLDER.path_join(SET_FILE) \
			and GameStart.player_count == GameStart.MIN_PLAYERS
	if not (main_ok and set_ok):
		print("  選ぶ: 本編 %s / ステージ集 %s" % [main_ok, set_ok])
	return main_ok and set_ok


func _check_touch() -> bool:
	TouchControls.active = true
	await _frames(3)
	(_title.get_node("%ContinueButton") as Button).pressed.emit()
	await _frames(3)
	var rows: Array[Button] = _screen().row_buttons()
	var ok: bool = rows.size() == 2 and rows[0].custom_minimum_size.y >= LoadScreen.TOUCH_ROW_SIZE.y
	# 左上の「もどる」に、タイトルの ≡ が重ならない。
	ok = ok and not (_title.get_node("TouchMenuButton") as CanvasItem).visible
	_screen().hide()
	TouchControls.active = false
	await _frames(3)
	if not ok:
		print("  タッチ: %d 行" % rows.size())
	return ok


func _check_game() -> bool:
	GameStart.mode = GameStart.Mode.CONTINUE
	GameStart.continues_chosen_level = true
	GameStart.difficulty = Difficulty.Level.HARD
	GameStart.course = RunRecord.Course.MAIN
	GameStart.player_count = GameStart.MIN_PLAYERS
	var main: Node2D = MAIN_SCENE.instantiate() as Node2D
	main.set("save_path", SAVE_PATH)
	main.set("record_path", RECORD_PATH)
	add_child(main)
	var stage: int = 0
	for i: int in WAIT_FRAMES:
		await get_tree().process_frame
		var text: String = (main.get_node("Hud/StatusLabel") as Label).text
		stage = text.get_slice(STATUS_STAGE_KEY, 1).strip_edges().get_slice(" ", 0).to_int()
		if stage > 0:
			break
	var level_ok: bool = main.get("_difficulty") == Difficulty.Level.HARD
	main.queue_free()
	await _frames(2)
	if not (stage == HARD_STAGE and level_ok):
		print("  ゲーム: STAGE %d・難易度 %s" % [stage, level_ok])
	return stage == HARD_STAGE and level_ok


## 本編のセーブ（ふつう 5 面・むずかしい 3 面。さいごに進めたのは、むずかしい）と、ステージ集を3つ書く:
## 1面目のまま・途中まで（SET_FILE）・最後までクリアした。
func _write_fixtures() -> void:
	_remove(SAVE_PATH)
	var save: SaveData = _save()
	save.record_reached(NORMAL_STAGE, Difficulty.Level.NORMAL)
	save.record_reached(HARD_STAGE, Difficulty.Level.HARD)
	for file_name: String in STAGE_FILES:
		var data: StageData = StageEdit.make_new()
		StageEdit.place_enemy(data, "gray", Vector2i(22, 3), 8)
		CustomStageStore.new(STAGES_FOLDER).write(STAGES_FOLDER.path_join(file_name), data, file_name.get_basename())
	var record: StageSetRecord = StageSetRecord.new(SET_RECORD_PATH)
	for index: int in 3:
		var stage_set: StageSet = StageSet.new()
		stage_set.set_name = ["はじめ", SET_NAME, "クリアずみ"][index]
		for stage_file: String in STAGE_FILES:
			stage_set.add_stage(stage_file, 0)
		var file_name: String = "set_%02d.txt" % (index + 1)
		StageSetStore.new(SETS_FOLDER).write(SETS_FOLDER.path_join(file_name), stage_set)
		if index > 0:
			record.record_reached(file_name, SET_REACHED + index - 1)
		if index == 2:
			record.set_cleared(file_name, true)


func _open_title() -> void:
	_title = TITLE_SCENE.instantiate() as Title
	# 確認用シーンに残って結果を見られるよう、ほかの画面へは移らない設定にする。
	_title.game_scene_path = ""
	_title.stage_set_scene_path = ""
	_title.stage_maker_scene_path = ""
	_title.tutorial_scene_path = ""
	_title.settings_path = SETTINGS_PATH
	_title.save_path = SAVE_PATH
	_title.record_path = RECORD_PATH
	_title.my_stages_folder = STAGES_FOLDER
	_title.stage_sets_folder = SETS_FOLDER
	_title.stage_set_record_path = SET_RECORD_PATH
	add_child(_title)
	await _frames(6)


func _screen() -> LoadScreen:
	return _title.get_node("LoadScreen") as LoadScreen


func _save() -> SaveData:
	var save: SaveData = SaveData.new(SAVE_PATH)
	save.read()
	return save


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _clean() -> void:
	for path: String in [SAVE_PATH, SETTINGS_PATH, RECORD_PATH, SET_RECORD_PATH]:
		_remove(path)
	for folder: String in [STAGES_FOLDER, SETS_FOLDER]:
		if DirAccess.dir_exists_absolute(folder):
			for file_name: String in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder.path_join(file_name))
			DirAccess.remove_absolute(folder)


func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _result(ok: bool, label: String) -> Check:
	if not ok:
		print("  %s: NG" % label)
	return Check.OK if ok else Check.NG
