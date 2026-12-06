class_name Title
extends Control
## タイトル画面（仕様書 4-3 の 1）。「はじめから」「つづきから」「ステージメイク」「設定」を並べる。
## まだ作っていないものも、完成形の並びが今から分かるように、灰色の押せないボタンとして置いておく
## （作ったら、title.tscn でそのボタンの disabled と focus_mode を戻し、ここで pressed をつなぐ）。
## 「つづきから」は、セーブ（1 面をクリアした記録）があるときだけ押せるようにする。
## エディタから動かしたときだけ、左下に「面をえらぶ（テスト用）」を出す。好きな面から遊んで確かめるための
## もので、書き出したゲームには出さない（仕様書のタイトル画面の4つの並びは変えない）。
## ゲームを起動すると最初に開く画面なので、保存しておいた音量もここで反映する。
## どう始めるか（何面から・どのボタンで）は、ゲームの画面へ移る前に GameStart に入れて渡す。

## 「はじめから」が押された。
signal start_selected
## 「つづきから」が押された。
signal continue_selected
## 「面をえらぶ（テスト用）」で、面が選ばれた。
signal stage_selected(stage_number: int)

## セーブがあるときの「つづきから」の文字。%d に始める面が入る。
const CONTINUE_TEXT_FORMAT: String = "つづきから（STAGE %d）"
## 面を選ぶボタンの大きさ（px）と文字の大きさ。30面なら 10 個ずつ 3 段に並ぶ。
const STAGE_BUTTON_SIZE: Vector2 = Vector2(52.0, 40.0)
const STAGE_BUTTON_FONT_SIZE: int = 18

## ボタンを押して移るゲームのシーン。今は人数・モード・難易度を選ばず、1人・ふつうで遊ぶ。
## 空にすると、シーンを切り替えずに合図（start_selected など）だけを出す（確認用シーンがタイトルに残るため）。
@export_file("*.tscn") var game_scene_path: String = "res://scenes/main.tscn"
## 音量の設定のファイル。確認用シーンでは、本物の設定を書きかえないよう別のファイルにする。
var settings_path: String = GameSettings.DEFAULT_PATH
## セーブのファイル。確認用シーンでは、本物の記録を使わないよう別のファイルにする。
var save_path: String = SaveData.DEFAULT_PATH

@onready var _menu: Control = $Menu
@onready var _start_button: Button = %StartButton
@onready var _continue_button: Button = %ContinueButton
@onready var _settings_button: Button = %SettingsButton
@onready var _settings_screen: SettingsScreen = $SettingsScreen
@onready var _stage_select_button: Button = %StageSelectButton
@onready var _stage_select_panel: Control = %StageSelectPanel
@onready var _stage_grid: GridContainer = %StageGrid
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	_start_button.pressed.connect(_on_start_button_pressed)
	_continue_button.pressed.connect(_on_continue_button_pressed)
	_settings_button.pressed.connect(_on_settings_button_pressed)
	_update_continue_button()
	# 設定画面を閉じたら、選択を「設定」に戻す（Enter で続けて開け閉めできるように）。
	_settings_screen.closed.connect(_settings_button.grab_focus)
	_load_settings().apply()
	_stage_select_button.visible = OS.has_feature("editor")
	_stage_select_button.pressed.connect(_open_stage_select)
	_back_button.pressed.connect(_close_stage_select)
	_stage_select_panel.hide()
	# マウスを使わなくても Enter / Space ですぐ始められるよう、最初から「はじめから」を選んでおく。
	_start_button.grab_focus()


func _on_start_button_pressed() -> void:
	# テスト用の面えらびのあとに、タイトルへ戻ってきた場合も、「はじめから」は 1面から始める。
	GameStart.stage_number = GameStart.FIRST_STAGE
	GameStart.mode = GameStart.Mode.NEW_GAME
	start_selected.emit()
	_change_to_game()


func _on_continue_button_pressed() -> void:
	# 何面から始めるかは、ゲームの画面がセーブを読んで決める（「やり直す」のときも読み直すため）。
	GameStart.mode = GameStart.Mode.CONTINUE
	continue_selected.emit()
	_change_to_game()


## 面を選ぶ画面を出す。ボタンは、ステージファイルの数だけ並べる（面を足せば、ボタンも増える）。
func _open_stage_select() -> void:
	if _stage_grid.get_child_count() == 0:
		for stage_number: int in range(1, StageLoader.count_stages() + 1):
			var button: Button = Button.new()
			button.text = str(stage_number)
			button.custom_minimum_size = STAGE_BUTTON_SIZE
			button.add_theme_font_size_override("font_size", STAGE_BUTTON_FONT_SIZE)
			button.pressed.connect(_on_stage_button_pressed.bind(stage_number))
			_stage_grid.add_child(button)
	_menu.hide()
	_stage_select_button.hide()
	_stage_select_panel.show()
	if _stage_grid.get_child_count() > 0:
		(_stage_grid.get_child(0) as Button).grab_focus()
	else:
		_back_button.grab_focus()


func _close_stage_select() -> void:
	_stage_select_panel.hide()
	_menu.show()
	_stage_select_button.show()
	_start_button.grab_focus()


func _on_stage_button_pressed(stage_number: int) -> void:
	GameStart.stage_number = stage_number
	GameStart.mode = GameStart.Mode.STAGE_SELECT
	stage_selected.emit(stage_number)
	_change_to_game()


func _change_to_game() -> void:
	if game_scene_path.is_empty():
		return
	get_tree().change_scene_to_file(game_scene_path)


## セーブがあれば「つづきから」を押せるようにして、始める面を出す。無ければ灰色のままにする。
func _update_continue_button() -> void:
	var save: SaveData = SaveData.new(save_path)
	save.read()
	var can_continue: bool = save.can_continue()
	_continue_button.disabled = not can_continue
	# 押せないときは、Enter や矢印キーの選択が止まらないようにする。
	_continue_button.focus_mode = Control.FOCUS_ALL if can_continue else Control.FOCUS_NONE
	if can_continue:
		_continue_button.text = CONTINUE_TEXT_FORMAT % save.continue_stage(StageLoader.count_stages())


func _on_settings_button_pressed() -> void:
	_settings_screen.open(_load_settings())


func _load_settings() -> GameSettings:
	var settings: GameSettings = GameSettings.new(settings_path)
	settings.read()
	return settings
