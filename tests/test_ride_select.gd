extends Control
## スペシャルモードの「戦車の性能をえらぶ」画面と、タイトルの「スペシャル」ボタンの確認用。
## 次のことを自動で調べて OK / NG を出したあと、タイトル画面をそのまま手で試せる（ゲームへは移らない）:
## ・ボタン: タイトルに「スペシャル」があり、押すと「戦車の性能をえらぶ」画面が出る
## ・乗れる色: 12面に着いたセーブでは、灰・茶と、11面までに初めて出た色だけ乗れる。まだの色は押しても進まない
## ・説明: まだ乗れない色を選ぶと「◯ 面をクリアすると選べます」、命中率の高い色には「エイム線つき」と出る
## ・始め方: 色 → 性能・敵の強さ（変えずに進む）→ 相手（ランダムな敵）→ 難易度と選ぶと、GameStart にスペシャル・その色・ランダム・1人が入る
## ・もどる: 難易度の「もどる」で相手の段、そこから1つずつ、敵の強さ・性能・色の段・タイトルへ戻る
## ・枠: 「エクストラ」が出ているとき（ボタン 7 つ）も、ボタンが枠（MenuPanel）の中におさまる
## 本物のセーブと記録はよごさないよう、確認用のファイルを使い、終わったら消す。

enum Check { WAITING, OK, NG }

const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const TEST_SAVE_PATH: String = "user://test_ride_select_save.cfg"
const TEST_RECORD_PATH: String = "user://test_ride_select_records.cfg"
const TEST_SETTINGS_PATH: String = "user://test_ride_select_settings.cfg"
## 途中まで進んだセーブの、着いた面。
const TEST_TUNING_PATH: String = "user://test_ride_select_special.cfg"
const REACHED_STAGE: int = 12
## 乗れる色のうち、試しに選ぶ色。
const PICK_TYPE: String = "brown"
const PANEL_LAYER: int = 2
const PANEL_HEIGHT: float = 132.0
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const SCREEN_WIDTH: float = 832.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = ["ボタン", "乗れる色", "説明", "始め方", "もどる", "枠"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _title: Title = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_clean_up()
	await _open_title(REACHED_STAGE, false)
	_set_check(0, await _check_button())
	_set_check(1, await _check_ridable())
	_set_check(2, _check_detail())
	_set_check(3, await _check_start())
	_set_check(4, await _check_back())
	_set_check(5, await _check_fit())
	var parts: PackedStringArray = PackedStringArray()
	var failed: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
		if _checks[index] != Check.OK:
			failed.append(CHECK_NAMES[index])
	print("スペシャルの画面の確認: " + " / ".join(parts))
	_label.text = ("スペシャルの画面の確認: %d 項目すべて OK（このまま手で試せます）" % CHECK_NAMES.size()
			if failed.is_empty() else "スペシャルの画面の確認: NG（%s）" % "・".join(failed))


func _exit_tree() -> void:
	_clean_up()
	GameStart.mode = GameStart.Mode.TRIAL
	GameStart.ride_type = ""
	GameStart.random_enemies = false


func _check_button() -> bool:
	var button: Button = _find("SpecialButton") as Button
	if button == null:
		_notes[0] = "「スペシャル」ボタンが無い"
		return false
	button.pressed.emit()
	await get_tree().process_frame
	var shown: bool = _ride_select().visible
	_notes[0] = "「%s」を押すと、画面が%s" % [button.text, "出る" if shown else "出ない"]
	return shown


## セーブから決まる「乗れる色」と、画面で実際に進める色が同じかを見る。
func _check_ridable() -> bool:
	var unlocks: StageMakerUnlocks = StageMakerUnlocks.from_save(TEST_SAVE_PATH, TEST_RECORD_PATH)
	var want: Array[String] = RideTank.ridable_types(unlocks)
	var got: Array[String] = []
	for type: String in Constants.ENEMY_ORDER:
		var button: Button = _find("RideButton_%s" % type) as Button
		if button == null:
			continue
		button.pressed.emit()
		await get_tree().process_frame
		# 進めたら、性能を決める段になっている。色の段へ戻してから次の色を試す。
		if _ride_select().tune_screen().visible:
			got.append(type)
			_ride_select().tune_screen().go_back()
			await get_tree().process_frame
	_notes[1] = "%d 面に着いたセーブで進める色 %s" % [REACHED_STAGE, ",".join(got)]
	return got == want and got.has("gray") and got.has("brown") and not got.has("darkred") and got.size() < 15


func _check_detail() -> bool:
	var detail: Label = _find("DetailLabel") as Label
	(_find("RideButton_darkred") as Button).grab_focus()
	var locked_text: String = detail.text
	(_find("RideButton_white") as Button).grab_focus()
	var white_locked: String = detail.text
	# 何でも乗れるセーブに変えて、白（命中率の高い色）と茶（そうでない色）の説明を見る。
	_write_save(StageLoader.count_stages(), true)
	_ride_select().open("white")
	var white_text: String = detail.text
	(_find("RideButton_brown") as Button).grab_focus()
	var brown_text: String = detail.text
	_write_save(REACHED_STAGE, false)
	_ride_select().open(PICK_TYPE)
	_notes[2] = "「%s」「%s」・白はエイム線つき %s・茶はエイム線つき %s" % [locked_text, white_locked,
			_yes(white_text.contains("エイム線つき")), _yes(brown_text.contains("エイム線つき"))]
	return (locked_text.contains("EX-10をクリアすると選べます") and white_locked.contains("面をクリアすると選べます")
			and white_text.contains("エイム線つき") and not brown_text.contains("エイム線つき"))


func _check_start() -> bool:
	var started: Array[bool] = [false]
	_title.start_selected.connect(func() -> void: started[0] = true, CONNECT_ONE_SHOT)
	(_find("RideButton_%s" % PICK_TYPE) as Button).pressed.emit()
	await get_tree().process_frame
	_pass_tune()
	(_find("RandomButton") as Button).pressed.emit()
	await get_tree().process_frame
	var asked_level: bool = (_title.get_node("DifficultySelect") as Control).visible
	(_find("HardButton") as Button).pressed.emit()
	await get_tree().process_frame
	_notes[3] = "難易度の画面 %s・始め方 %s・色 %s・ランダム %s・%d 人・%s" % [_yes(asked_level),
			GameStart.Mode.keys()[GameStart.mode], GameStart.ride_type, _yes(GameStart.random_enemies),
			GameStart.player_count, Difficulty.LABELS[GameStart.difficulty]]
	return (started[0] and asked_level and GameStart.mode == GameStart.Mode.SPECIAL
			and GameStart.active_ride_type() == PICK_TYPE and GameStart.random_enemies
			and GameStart.player_count == GameStart.MIN_PLAYERS and GameStart.difficulty == Difficulty.Level.HARD)


func _check_back() -> bool:
	var steps: PackedStringArray = PackedStringArray()
	(_find("SpecialButton") as Button).pressed.emit()
	await get_tree().process_frame
	(_find("RideButton_%s" % PICK_TYPE) as Button).pressed.emit()
	_pass_tune()
	(_find("StagesButton") as Button).pressed.emit()
	await get_tree().process_frame
	var difficulty_select: Control = _title.get_node("DifficultySelect") as Control
	(_find("BackButton", difficulty_select) as Button).pressed.emit()
	await get_tree().process_frame
	steps.append("相手の段" if _ride_select().visible and (_find("OpponentList") as Control).visible else "？")
	(_ride_select().get_node("Content/BackButton") as Button).pressed.emit()
	await get_tree().process_frame
	var tune: RideTuneScreen = _ride_select().tune_screen()
	steps.append("敵の強さ" if tune.visible and tune.page == RideTuneScreen.Page.FOES else "？")
	tune.go_back()
	steps.append("性能" if tune.visible and tune.page == RideTuneScreen.Page.RIDE else "？")
	tune.go_back()
	await get_tree().process_frame
	steps.append("色の段" if _ride_select().visible and (_find("ColorGrid") as Control).visible else "？")
	(_ride_select().get_node("Content/BackButton") as Button).pressed.emit()
	await get_tree().process_frame
	var focused: Control = get_viewport().gui_get_focus_owner()
	steps.append("タイトル" if not _ride_select().visible and focused == _find("SpecialButton") else "？")
	_notes[4] = " → ".join(steps)
	return not steps.has("？")


## 「エクストラ」が出ているタイトルを開き直して、いちばん下のボタンが枠の中にあるかを見る。
## 手で試すときは、このタイトル（何でも乗れるセーブ）が残る。
func _check_fit() -> bool:
	await _open_title(StageLoader.count_stages(), true)
	# コンテナがボタンを並べ終わるまで 1 フレーム待つ。
	await get_tree().process_frame
	var panel: Rect2 = (_title.get_node("MenuPanel") as Control).get_global_rect()
	var hint: Rect2 = (_title.get_node("HintLabel") as Control).get_global_rect()
	var last: Rect2 = (_find("SettingsButton") as Control).get_global_rect()
	var extra_shown: bool = (_find("ExtraButton") as Button).visible
	_notes[5] = "エクストラ %s・「設定」の下 %d px・ヒントの上 %d px・枠の下 %d px" % [
			"出ている" if extra_shown else "出ていない", int(last.end.y), int(hint.position.y), int(panel.end.y)]
	return extra_shown and last.end.y <= hint.position.y and last.end.y <= panel.end.y


func _open_title(stage: int, cleared: bool) -> void:
	if _title != null:
		remove_child(_title)
		_title.queue_free()
	_write_save(stage, cleared)
	_title = TITLE_SCENE.instantiate() as Title
	_title.save_path = TEST_SAVE_PATH
	_title.record_path = TEST_RECORD_PATH
	_title.settings_path = TEST_SETTINGS_PATH
	_title.game_scene_path = ""
	add_child(_title)
	_ride_select().tune_screen().tuning_path = TEST_TUNING_PATH
	move_child(_title, 0)
	await get_tree().process_frame


func _ride_select() -> RideSelect:
	return _title.get_node("RideSelect") as RideSelect


## 性能と敵の強さを、変えずに通りすぎる。
func _pass_tune() -> void:
	_ride_select().tune_screen().go_next()
	_ride_select().tune_screen().go_next()


func _find(node_name: String, from: Node = null) -> Node:
	return (from if from != null else _title).find_child(node_name, true, false)


func _write_save(stage: int, cleared: bool) -> void:
	var save: SaveData = SaveData.new(TEST_SAVE_PATH)
	save.read()
	save.reached_stage = stage
	save.cleared_all = cleared
	save.write()


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_label.text = "\n".join(PackedStringArray(CHECK_NAMES.map(func(check_name: String) -> String:
		var at: int = CHECK_NAMES.find(check_name)
		return "%s: %s（%s）" % [check_name, CHECK_TEXT[_checks[at]], _notes[at]])))


func _make_panel() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = PANEL_LAYER
	add_child(layer)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	panel.custom_minimum_size.y = PANEL_HEIGHT
	layer.add_child(panel)
	_label = Label.new()
	_label.position = Vector2(TEXT_MARGIN, TEXT_MARGIN)
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size.x = SCREEN_WIDTH - TEXT_MARGIN * 2.0
	panel.add_child(_label)


func _clean_up() -> void:
	for path: String in [TEST_SAVE_PATH, TEST_RECORD_PATH, TEST_SETTINGS_PATH, TEST_TUNING_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"
