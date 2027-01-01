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
## いまタイトルへもどったら「つづきから」で始まる面の呼び方（例: 「STAGE 12」）。空なら、セーブしない遊び方。
## game.gd が止めるときに入れる（タッチの「タイトルへ」の下に、やめると何がなくなるかを出すのに使う）。
var continue_label: String = ""

## タッチで遊ぶときの並べ方と、「タイトルへ」の2回押し。
var _touch: PauseMenuTouch = null
## 「この面の敵の強化」の表（「強化あり」だけ。はじめて出すときに作る）。
var _boosts_panel: PauseBoosts = null

@onready var _resume_button: Button = %ResumeButton
@onready var _settings_button: Button = %SettingsButton
@onready var _title_button: Button = %TitleButton
@onready var _settings_screen: SettingsScreen = $SettingsScreen


func _ready() -> void:
	_resume_button.pressed.connect(resume_selected.emit)
	_settings_button.pressed.connect(_on_settings_button_pressed)
	_title_button.pressed.connect(_on_title_button_pressed)
	# 設定画面を閉じたら、選択を「設定」に戻す。
	_settings_screen.closed.connect(_settings_button.grab_focus)
	_settings_screen.closed.connect(settings_toggled.emit.bind(false))
	_touch = PauseMenuTouch.new(self, resume_selected.emit)
	add_child(_touch)
	# この画面を出している間は、タッチのスティックやボタンを隠す（画面のボタンと重ならないように）。
	visibility_changed.connect(func() -> void: TouchControls.set_covered(self, is_visible_in_tree()))
	tree_exiting.connect(func() -> void: TouchControls.set_covered(self, false))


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


## 「タイトルへ」の字を、もどる先に合わせて変える（作ったステージで遊ぶ画面では、作ったステージの一覧へもどるため）。
## armed_text は、タッチで1回押したときの字。
func set_leave_text(text: String, armed_text: String) -> void:
	_title_button.text = text
	_touch.armed_text = armed_text


## 「この面の敵の強化」を出す（「強化あり」で、敵が強くなった面だけ）。boosts が null なら出さない。
## game.gd が、止めるときに入れる。
func show_enemy_boosts(boosts: EnemyBoosts) -> void:
	if _boosts_panel == null:
		if boosts == null:
			return
		_boosts_panel = PauseBoosts.new()
		add_child(_boosts_panel)
		# 設定画面を開いたときに、その上に出ないよう、設定画面より後ろに置く。
		move_child(_boosts_panel, _settings_screen.get_index())
	_boosts_panel.show_boosts(boosts)


## 一時停止の画面を出す。
func open() -> void:
	show()
	# マウスを使わなくても Enter ですぐ戻れるよう、「つづける」を選んでおく。
	_resume_button.grab_focus()
	# 「II」を押した指で、そのまま「つづける」まで押さないよう、タッチでは少しの間は押せなくする。
	_touch.kit.lock()


## 一時停止の画面を消す。
func close() -> void:
	# 設定を開いている間に、Wi-Fi の相手との通信が切れたときなど。開いたままだと、次に止めたときも設定が出る。
	if _settings_screen.visible:
		_settings_screen.close()
	hide()


## タッチでは2回押してはじめてタイトルへもどる（PauseMenuTouch）。PC は1回で。
func _on_title_button_pressed() -> void:
	if _touch.confirm_title(continue_label):
		title_selected.emit()


func _on_settings_button_pressed() -> void:
	# 開くたびに読み直して、最後に保存した音量を出す（タイトル画面で変えた分も入るように）。
	var settings: GameSettings = GameSettings.new(settings_path)
	settings.read()
	_settings_screen.open(settings)
	settings_toggled.emit(true)
