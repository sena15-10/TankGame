class_name Title
extends Control
## タイトル画面（仕様書 4-3 の 1）。「はじめから」「つづきから」「ステージメイク」「設定」を並べる。
## まだ作っていないものも、完成形の並びが今から分かるように、灰色の押せないボタンとして置いておく
## （作ったら、title.tscn でそのボタンの disabled と focus_mode を戻し、ここで pressed をつなぐ）。
## ゲームを起動すると最初に開く画面なので、保存しておいた音量もここで反映する。

## 「はじめから」が押された。
signal start_selected

## 「はじめから」で移るゲームのシーン。今は人数・モード・難易度を選ばず、1人・ふつうで1面から始める。
## 空にすると、シーンを切り替えずに start_selected だけを出す（確認用シーンがタイトルに残るため）。
@export_file("*.tscn") var game_scene_path: String = "res://scenes/main.tscn"
## 音量の設定のファイル。確認用シーンでは、本物の設定を書きかえないよう別のファイルにする。
var settings_path: String = GameSettings.DEFAULT_PATH

@onready var _start_button: Button = %StartButton
@onready var _settings_button: Button = %SettingsButton
@onready var _settings_screen: SettingsScreen = $SettingsScreen


func _ready() -> void:
	_start_button.pressed.connect(_on_start_button_pressed)
	_settings_button.pressed.connect(_on_settings_button_pressed)
	# 設定画面を閉じたら、選択を「設定」に戻す（Enter で続けて開け閉めできるように）。
	_settings_screen.closed.connect(_settings_button.grab_focus)
	_load_settings().apply()
	# マウスを使わなくても Enter / Space ですぐ始められるよう、最初から「はじめから」を選んでおく。
	_start_button.grab_focus()


func _on_start_button_pressed() -> void:
	start_selected.emit()
	if game_scene_path.is_empty():
		return
	get_tree().change_scene_to_file(game_scene_path)


func _on_settings_button_pressed() -> void:
	_settings_screen.open(_load_settings())


func _load_settings() -> GameSettings:
	var settings: GameSettings = GameSettings.new(settings_path)
	settings.read()
	return settings
