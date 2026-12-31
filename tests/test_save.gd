extends Node
## セーブ（つづきから）の確認用（仕様書 F-18）のうち、セーブのデータとタイトル画面。本編は test_save_game で調べる。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・データ: 書いた面を読み直せる。記録より前の面では書きかえない。無い・壊れたファイルは記録なし
## ・難易度: 面といっしょに難易度を名前（easy・normal・hard）で書き、読み直せる。記録より前の面では
##   難易度も書きかえない。難易度を書く前のセーブや、知らない名前・文字でない値は、ふつう（知らない
##   難易度の値を書くときも、ふつうの名前で書く）
## ・タイトル: 記録が無いと「ロード」は出ない。あると出て、押すと「ロード」の画面に「本編・難易度　STAGE n から」
##   の行が出る。行を押すと GameStart に「つづきから」と、その難易度が入る
## 本物のセーブ（user://save.cfg）は使わない。確認用のファイルは、終わったら消す。

enum Check { WAITING, OK, NG }

const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const TEST_PATH: String = "user://test_save.cfg"
## データとタイトルの確認で記録する面と、それより前の面。
const SAVED_STAGE: int = 7
const EARLIER_STAGE: int = 3
## 手で書きかえられたようなセーブと、読んだあとの面。
const BROKEN_FILES: Dictionary[String, int] = {
	"[progress]\nreached_stage=\"abc\"\n": GameStart.FIRST_STAGE,
	"[progress]\nreached_stage=-3\n": GameStart.FIRST_STAGE,
	"[progress]\nreached_stage=4.0\n": 4,
	"[other]\nreached_stage=5\n": GameStart.FIRST_STAGE,
}
## 難易度を書く前の版のセーブ（面だけ）と、読んだあとの面。
const OLD_SAVE_TEXT: String = "[progress]\nreached_stage=5\n"
const OLD_SAVE_STAGE: int = 5
## 難易度のところを手で書きかえられたようなセーブと、読んだあとの難易度（知らない名前・文字でない値は、ふつう）。
const DIFFICULTY_FILES: Dictionary[String, Difficulty.Level] = {
	"[progress]\nreached_stage=5\ndifficulty=\"easy\"\n": Difficulty.Level.EASY,
	"[progress]\nreached_stage=5\ndifficulty=\"expert\"\n": Difficulty.Level.NORMAL,
	"[progress]\nreached_stage=5\ndifficulty=2\n": Difficulty.Level.NORMAL,
	OLD_SAVE_TEXT: Difficulty.Level.NORMAL,
}
## 難易度をファイルに書くときの名前（ステージファイルの enemies と同じ名前。仕様書 8章）。
const HARD_KEY: String = "hard"
const NORMAL_KEY: String = "normal"
## 「ロード」のボタンの文字（title.tscn に書いてある文字）。
const NO_SAVE_TEXT: String = "ロード"
## タイトル画面より手前に、確認の結果を出す。
const PANEL_LAYER: int = 2
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _label: RichTextLabel = null
var _data_check: Check = Check.WAITING
var _difficulty_check: Check = Check.WAITING
var _title_check: Check = Check.WAITING


func _ready() -> void:
	_make_hud()
	_data_check = _check_data()
	_difficulty_check = _check_difficulty()
	_title_check = _check_title()
	_remove_test_file()
	# 「つづきから」を押して入った始め方を、ふだんの値（タイトルを通らない）に戻しておく。
	GameStart.mode = GameStart.Mode.TRIAL
	print("セーブ（データとタイトル）の確認: データ %s / 難易度 %s / タイトル %s" % [
			CHECK_PLAIN[_data_check], CHECK_PLAIN[_difficulty_check], CHECK_PLAIN[_title_check]])


func _process(_delta: float) -> void:
	_label.text = "セーブ（データとタイトル）の確認\nデータ %s   難易度 %s   タイトル %s" % [
			CHECK_BBCODE[_data_check], CHECK_BBCODE[_difficulty_check], CHECK_BBCODE[_title_check]]


func _make_hud() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = PANEL_LAYER
	add_child(hud)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)


func _check_data() -> Check:
	_remove_test_file()
	var save: SaveData = _read_test_save()
	var ok: bool = save.reached_stage == GameStart.FIRST_STAGE and not save.can_continue()
	ok = save.record_reached(SAVED_STAGE, Difficulty.Level.NORMAL) == OK and ok
	# 記録より前の面では書きかえない（「はじめから」で遊び直しても、記録は戻らない）。
	ok = save.record_reached(EARLIER_STAGE, Difficulty.Level.NORMAL) == OK and ok
	var loaded: SaveData = _read_test_save()
	ok = ok and loaded.reached_stage == SAVED_STAGE and loaded.can_continue()
	# 始める面は、面のファイルの数より先にしない。
	ok = (ok and loaded.continue_stage(SAVED_STAGE + 1) == SAVED_STAGE
			and loaded.continue_stage(EARLIER_STAGE) == EARLIER_STAGE)
	for text: String in BROKEN_FILES:
		_write_text(text)
		var broken: SaveData = _read_test_save()
		if broken.reached_stage != BROKEN_FILES[text]:
			push_error("壊れたセーブを読むと %d 面になった: %s" % [broken.reached_stage, text.c_escape()])
			ok = false
	return Check.OK if ok else Check.NG


## 面といっしょに難易度を書き、名前で書いてあるか。記録より前の面では難易度も書きかえないか
## （いちばん先の面にたどり着いたときの難易度を残す）。記録が無い・難易度を書く前・手で書きかえたセーブ。
## 同じ SaveData で読み直したとき、ファイルが無くなっていれば、前に読んだ記録は残らないか。
func _check_difficulty() -> Check:
	_remove_test_file()
	var save: SaveData = _read_test_save()
	var ok: bool = save.difficulty == Difficulty.Level.NORMAL
	ok = save.record_reached(SAVED_STAGE, Difficulty.Level.HARD) == OK and ok
	ok = save.record_reached(EARLIER_STAGE, Difficulty.Level.EASY) == OK and ok
	ok = ok and save.reached_stage == SAVED_STAGE and save.difficulty == Difficulty.Level.HARD
	var file: ConfigFile = ConfigFile.new()
	ok = file.load(TEST_PATH) == OK and ok
	# 書いていなければ空の文字にする（既定の値を渡さないと、エラーが出るため）。
	var written: Variant = file.get_value(SaveData.SECTION, SaveData.KEY_DIFFICULTY, "")
	var loaded: SaveData = _read_test_save()
	ok = (ok and typeof(written) == TYPE_STRING and written == HARD_KEY
			and loaded.reached_stage == SAVED_STAGE and loaded.difficulty == Difficulty.Level.HARD)
	_remove_test_file()
	loaded.read()
	ok = ok and loaded.reached_stage == GameStart.FIRST_STAGE and loaded.difficulty == Difficulty.Level.NORMAL
	# 難易度の数より先の値（コードのまちがいでしか入らない）は、ふつうの名前で書く。
	var level_count: int = Difficulty.Level.size()
	loaded.difficulty = level_count as Difficulty.Level
	ok = loaded.write() == OK and file.load(TEST_PATH) == OK and ok
	var fallback: Variant = file.get_value(SaveData.SECTION, SaveData.KEY_DIFFICULTY, "")
	ok = ok and typeof(fallback) == TYPE_STRING and fallback == NORMAL_KEY
	for text: String in DIFFICULTY_FILES:
		_write_text(text)
		var hand_written: SaveData = _read_test_save()
		if hand_written.difficulty != DIFFICULTY_FILES[text]:
			push_error("手で書きかえたセーブを読むと、難易度が %s になった: %s" % [
					Difficulty.KEYS[hand_written.difficulty], text.c_escape()])
			ok = false
	return Check.OK if ok else Check.NG


func _check_title() -> Check:
	_remove_test_file()
	var title: Title = _add_title()
	var button: Button = title.get_node("%ContinueButton") as Button
	var ok: bool = not button.visible and button.focus_mode == Control.FOCUS_NONE and button.text == NO_SAVE_TEXT
	_remove_title(title)
	_write_save(SAVED_STAGE, Difficulty.Level.HARD)
	title = _add_title()
	button = title.get_node("%ContinueButton") as Button
	var counts: Dictionary[String, int] = {"continue": 0}
	title.continue_selected.connect(func() -> void: counts["continue"] += 1)
	GameStart.mode = GameStart.Mode.TRIAL
	GameStart.continues_chosen_level = false
	button.pressed.emit()
	var rows: Array[Button] = (title.get_node("LoadScreen") as LoadScreen).row_buttons()
	ok = (ok and button.visible and not button.disabled and button.focus_mode == Control.FOCUS_ALL and rows.size() == 1
			and rows[0].text == LoadRows.MAIN_FORMAT % ["むずかしい", SAVED_STAGE] and counts["continue"] == 0)
	if not rows.is_empty():
		rows[0].pressed.emit()
	# 行を押すと、ゲームの画面へ「つづきから」で始めることを渡す（確認用なので、ゲームの画面には移らない）。
	ok = (ok and counts["continue"] == 1 and GameStart.mode == GameStart.Mode.CONTINUE
			and GameStart.continues_chosen_level and GameStart.difficulty == Difficulty.Level.HARD)
	GameStart.continues_chosen_level = false
	GameStart.difficulty = Difficulty.DEFAULT_LEVEL
	_remove_title(title)
	# 面のファイルの数より先の記録は、最後の面にそろえて出す。
	var stage_count: int = StageLoader.count_stages()
	_write_save(stage_count + 1, Difficulty.Level.EASY)
	ok = ok and _continue_text() == LoadRows.MAIN_FORMAT % ["やさしい", stage_count]
	# 難易度を書く前のセーブは、ふつうで続ける。
	_write_text(OLD_SAVE_TEXT)
	ok = ok and _continue_text() == LoadRows.MAIN_FORMAT % ["ふつう", OLD_SAVE_STAGE]
	return Check.OK if ok else Check.NG


## いまの確認用のセーブを読んだタイトル画面で「ロード」を押したときの、いちばん上の行の文字。
func _continue_text() -> String:
	var title: Title = _add_title()
	(title.get_node("%ContinueButton") as Button).pressed.emit()
	var rows: Array[Button] = (title.get_node("LoadScreen") as LoadScreen).row_buttons()
	var text: String = "" if rows.is_empty() else rows[0].text
	_remove_title(title)
	return text


## 確認用のセーブを読むタイトル画面を出す（ボタンを押しても、ゲームへは移らない）。
func _add_title() -> Title:
	var title: Title = TITLE_SCENE.instantiate() as Title
	title.game_scene_path = ""
	title.save_path = TEST_PATH
	# 本物のステージ集の進み具合で、「ロード」が出たり消えたりしないように。
	title.stage_sets_folder = "user://test_no_stage_sets"
	title.stage_set_record_path = "user://test_no_stage_set_records.cfg"
	add_child(title)
	return title


func _remove_title(title: Title) -> void:
	remove_child(title)
	title.queue_free()


func _read_test_save() -> SaveData:
	var save: SaveData = SaveData.new(TEST_PATH)
	save.read()
	return save


func _write_save(stage: int, level: Difficulty.Level) -> void:
	var save: SaveData = SaveData.new(TEST_PATH)
	save.reached_stage = stage
	save.difficulty = level
	save.write()


## 手で書いたようなセーブを作る。
func _write_text(text: String) -> void:
	var file: FileAccess = FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _remove_test_file() -> void:
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)
