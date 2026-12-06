class_name PauseMenu
extends Control
## 一時停止の画面（仕様書 4-1。Esc で止める）。「つづける」「タイトルへ」を出す。
## ゲームを止めている間（SceneTree.paused）もボタンと Esc が効くよう、この画面だけは止めない
## （pause_menu.tscn で process_mode を「いつも動く」にしてある）。
## 止める・動かすのは game.gd が行うので、ここはボタンや Esc が押されたことをシグナルで知らせるだけ。

## 「つづける」が押されたか、画面を出している間に Esc が押された。
signal resume_selected
## 「タイトルへ」が押された。
signal title_selected

@onready var _resume_button: Button = %ResumeButton
@onready var _title_button: Button = %TitleButton


func _ready() -> void:
	_resume_button.pressed.connect(resume_selected.emit)
	_title_button.pressed.connect(title_selected.emit)


func _unhandled_key_input(event: InputEvent) -> void:
	# 画面を出していないときの Esc は、game.gd が「止める」のに使うので、ここでは何もしない。
	if not visible:
		return
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_ESCAPE:
		# 先に「使い終わった」にしておく。つづけたあとに、同じ Esc で game.gd がまた止めないように。
		get_viewport().set_input_as_handled()
		resume_selected.emit()


## 一時停止の画面を出す。
func open() -> void:
	show()
	# マウスを使わなくても Enter ですぐ戻れるよう、「つづける」を選んでおく。
	_resume_button.grab_focus()


## 一時停止の画面を消す。
func close() -> void:
	hide()
