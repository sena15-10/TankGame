class_name Title
extends Control
## タイトル画面（仕様書 4-3 の 1）。「はじめから」「つづきから」「ステージメイク」「設定」を並べる。
## まだ作っていないものも、完成形の並びが今から分かるように、灰色の押せないボタンとして置いておく
## （作ったら、title.tscn でそのボタンの disabled と focus_mode を戻し、ここで pressed をつなぐ）。
## 「つづきから」は、セーブ（1 面をクリアした記録）があるときだけ押せるようにする。
## ゲームを起動すると最初に開く画面なので、保存しておいた音量もここで反映する。

## 「はじめから」が押された。
signal start_selected
## 「つづきから」が押された。
signal continue_selected

## セーブがあるときの「つづきから」の文字。%d に始める面が入る。
const CONTINUE_TEXT_FORMAT: String = "つづきから（STAGE %d）"

## 「はじめから」「つづきから」で移るゲームのシーン。今は人数・モード・難易度を選ばず、1人・ふつうで遊ぶ。
## 空にすると、シーンを切り替えずに合図（start_selected / continue_selected）だけを出す
## （確認用シーンがタイトルに残るため）。
@export_file("*.tscn") var game_scene_path: String = "res://scenes/main.tscn"
## 音量の設定のファイル。確認用シーンでは、本物の設定を書きかえないよう別のファイルにする。
var settings_path: String = GameSettings.DEFAULT_PATH
## セーブのファイル。確認用シーンでは、本物の記録を使わないよう別のファイルにする。
var save_path: String = SaveData.DEFAULT_PATH

@onready var _start_button: Button = %StartButton
@onready var _continue_button: Button = %ContinueButton
@onready var _settings_button: Button = %SettingsButton
@onready var _settings_screen: SettingsScreen = $SettingsScreen


func _ready() -> void:
	_start_button.pressed.connect(_on_start_button_pressed)
	_continue_button.pressed.connect(_on_continue_button_pressed)
	_settings_button.pressed.connect(_on_settings_button_pressed)
	_update_continue_button()
	# 設定画面を閉じたら、選択を「設定」に戻す（Enter で続けて開け閉めできるように）。
	_settings_screen.closed.connect(_settings_button.grab_focus)
	_load_settings().apply()
	# マウスを使わなくても Enter / Space ですぐ始められるよう、最初から「はじめから」を選んでおく。
	_start_button.grab_focus()


func _on_start_button_pressed() -> void:
	start_selected.emit()
	_go_to_game(Game.StartMode.NEW_GAME)


func _on_continue_button_pressed() -> void:
	continue_selected.emit()
	_go_to_game(Game.StartMode.CONTINUE)


## 本編へ移る。どう始めるかは、シーンを切り替える前に Game のクラスの変数で伝える。
func _go_to_game(mode: Game.StartMode) -> void:
	if game_scene_path.is_empty():
		return
	Game.next_start_mode = mode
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
