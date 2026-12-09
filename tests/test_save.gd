extends Node
## セーブ（つづきから）の確認用（仕様書 F-18）のうち、セーブのデータとタイトル画面。本編は test_save_game で調べる。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・データ: 書いた面を読み直せる。記録より前の面では書きかえない。無い・壊れたファイルは記録なし
## ・タイトル: 記録が無いと「つづきから」は灰色。あると押せて「つづきから（STAGE n）」と出て、
##   押すと GameStart に「つづきから」が入る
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
## 記録が無いときの「つづきから」の文字（title.tscn に書いてある文字）。
const NO_SAVE_TEXT: String = "つづきから"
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
var _title_check: Check = Check.WAITING


func _ready() -> void:
	_make_hud()
	_data_check = _check_data()
	_title_check = _check_title()
	_remove_test_file()
	# 「つづきから」を押して入った始め方を、ふだんの値（タイトルを通らない）に戻しておく。
	GameStart.mode = GameStart.Mode.TRIAL
	print("セーブ（データとタイトル）の確認: データ %s / タイトル %s" % [
			CHECK_PLAIN[_data_check], CHECK_PLAIN[_title_check]])


func _process(_delta: float) -> void:
	_label.text = "セーブ（データとタイトル）の確認\nデータ %s   タイトル %s" % [
			CHECK_BBCODE[_data_check], CHECK_BBCODE[_title_check]]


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
	ok = save.record_reached(SAVED_STAGE) == OK and ok
	# 記録より前の面では書きかえない（「はじめから」で遊び直しても、記録は戻らない）。
	ok = save.record_reached(EARLIER_STAGE) == OK and ok
	var loaded: SaveData = _read_test_save()
	ok = ok and loaded.reached_stage == SAVED_STAGE and loaded.can_continue()
	# 始める面は、面のファイルの数より先にしない。
	ok = (ok and loaded.continue_stage(SAVED_STAGE + 1) == SAVED_STAGE
			and loaded.continue_stage(EARLIER_STAGE) == EARLIER_STAGE)
	for text: String in BROKEN_FILES:
		var file: FileAccess = FileAccess.open(TEST_PATH, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var broken: SaveData = _read_test_save()
		if broken.reached_stage != BROKEN_FILES[text]:
			push_error("壊れたセーブを読むと %d 面になった: %s" % [broken.reached_stage, text.c_escape()])
			ok = false
	return Check.OK if ok else Check.NG


func _check_title() -> Check:
	_remove_test_file()
	var title: Title = _add_title()
	var button: Button = title.get_node("%ContinueButton") as Button
	var ok: bool = button.disabled and button.focus_mode == Control.FOCUS_NONE and button.text == NO_SAVE_TEXT
	_remove_title(title)
	_write_stage(SAVED_STAGE)
	title = _add_title()
	button = title.get_node("%ContinueButton") as Button
	var counts: Dictionary[String, int] = {"continue": 0}
	title.continue_selected.connect(func() -> void: counts["continue"] += 1)
	GameStart.mode = GameStart.Mode.TRIAL
	button.pressed.emit()
	# 押すと、ゲームの画面へ「つづきから」で始めることを渡す（確認用なので、ゲームの画面には移らない）。
	ok = (ok and not button.disabled and button.focus_mode == Control.FOCUS_ALL
			and button.text == Title.CONTINUE_TEXT_FORMAT % SAVED_STAGE and counts["continue"] == 1
			and GameStart.mode == GameStart.Mode.CONTINUE)
	_remove_title(title)
	# 面のファイルの数より先の記録は、最後の面にそろえて出す。
	var stage_count: int = StageLoader.count_stages()
	_write_stage(stage_count + 1)
	title = _add_title()
	ok = ok and (title.get_node("%ContinueButton") as Button).text == Title.CONTINUE_TEXT_FORMAT % stage_count
	_remove_title(title)
	return Check.OK if ok else Check.NG


## 確認用のセーブを読むタイトル画面を出す（ボタンを押しても、ゲームへは移らない）。
func _add_title() -> Title:
	var title: Title = TITLE_SCENE.instantiate() as Title
	title.game_scene_path = ""
	title.save_path = TEST_PATH
	add_child(title)
	return title


func _remove_title(title: Title) -> void:
	remove_child(title)
	title.queue_free()


func _read_test_save() -> SaveData:
	var save: SaveData = SaveData.new(TEST_PATH)
	save.read()
	return save


func _write_stage(stage: int) -> void:
	var save: SaveData = SaveData.new(TEST_PATH)
	save.reached_stage = stage
	save.write()


func _remove_test_file() -> void:
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)
