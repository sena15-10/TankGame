class_name PauseMenu
extends Control
## 一時停止の画面（仕様書 4-1。Esc で止める）。「つづける」「設定」「タイトルへ」を出す。
## ゲームを止めている間（SceneTree.paused）もボタンと Esc が効くよう、この画面だけは止めない
## （pause_menu.tscn で process_mode を「いつも動く」にしてある）。
## 止める・動かすのは game.gd が行うので、ここはボタンや Esc が押されたことをシグナルで知らせるだけ。

## 「つづける」が押されたか、画面を出している間に Esc が押された。
signal resume_selected
## 「タイトルへ」が押された。
signal title_selected
## 設定画面を開いた（true）・閉じた（false）。
signal settings_toggled(is_open: bool)

## 音量の設定のファイル。確認用シーンでは、本物の設定を書きかえないよう別のファイルにする。
var settings_path: String = GameSettings.DEFAULT_PATH

@onready var _resume_button: Button = %ResumeButton
@onready var _settings_button: Button = %SettingsButton
@onready var _title_button: Button = %TitleButton
@onready var _settings_screen: SettingsScreen = $SettingsScreen


func _ready() -> void:
	_resume_button.pressed.connect(resume_selected.emit)
	_settings_button.pressed.connect(_on_settings_button_pressed)
	_title_button.pressed.connect(title_selected.emit)
	# 設定画面を閉じたら、選択を「設定」に戻す。
	_settings_screen.closed.connect(_settings_button.grab_focus)
	_settings_screen.closed.connect(settings_toggled.emit.bind(false))


func _unhandled_key_input(event: InputEvent) -> void:
	# 画面を出していないときの Esc は、game.gd が「止める」のに使うので、ここでは何もしない。
	# 設定画面を重ねているときの Esc は、設定画面を閉じるのに使う（ゲームはまだ動かさない）。
	if not visible or _settings_screen.visible:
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


func _on_settings_button_pressed() -> void:
	# 開くたびに読み直して、最後に保存した音量を出す（タイトル画面で変えた分も入るように）。
	var settings: GameSettings = GameSettings.new(settings_path)
	settings.read()
	_settings_screen.open(settings)
	settings_toggled.emit(true)
