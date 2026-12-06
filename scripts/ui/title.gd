class_name Title
extends Control
## タイトル画面（仕様書 4-3 の 1）。「はじめから」「つづきから」「ステージメイク」「設定」を並べる。
## まだ作っていない3つも、完成形の並びが今から分かるように、灰色の押せないボタンとして置いておく
## （作ったら、title.tscn でそのボタンの disabled と focus_mode を戻し、ここで pressed をつなぐ）。

## 「はじめから」が押された。
signal start_selected

## 「はじめから」で移るゲームのシーン。今は人数・モード・難易度を選ばず、1人・ふつうで1面から始める。
## 空にすると、シーンを切り替えずに start_selected だけを出す（確認用シーンがタイトルに残るため）。
@export_file("*.tscn") var game_scene_path: String = "res://scenes/main.tscn"

@onready var _start_button: Button = %StartButton


func _ready() -> void:
	_start_button.pressed.connect(_on_start_button_pressed)
	# マウスを使わなくても Enter / Space ですぐ始められるよう、最初から「はじめから」を選んでおく。
	_start_button.grab_focus()


func _on_start_button_pressed() -> void:
	start_selected.emit()
	if game_scene_path.is_empty():
		return
	get_tree().change_scene_to_file(game_scene_path)
