class_name PlayerSelect
extends Control
## 遊ぶ人数とモードをえらぶ画面（仕様書 4-3 の 1・8-1）。タイトル画面の「はじめから」と「面をえらぶ（テスト用）」の
## あと、難易度をえらぶ画面の前に、タイトル画面の上に重ねて出す。
## 1つの画面の中で2つの段に分ける: まず人数（1人〜4人）、2人以上ならモード（協力プレイ／対戦プレイ）。
## 対戦プレイはまだ作っていないので、タイトルの「ステージメイク」と同じく、灰色の押せないボタンとして置いておく
## （完成形の並びが今から分かるように）。作ったら、player_select.tscn で disabled と focus_mode を戻し、ここでつなぐ。
## 2P からはゲームパッドで動かすので（scripts/player_input.gd）、パッドが足りないときは注意を出す。
## 選べなくはしない。あとからパッドをつないでも動かせる作りなので（Godot はつないだ順に番号を付けるため）。
## 「Wi-Fi で2人」は、部屋の画面（TitleWifi）へ進む。ブラウザ版では通信のしくみが使えないので出さない（仕様書 8-1）。
## タッチで遊んでいてパッドが1台もないときは、「1人」と「Wi-Fi で2人」だけを出す。Wi-Fi も使えなければ、1人しか
## 選べないので、この画面は出さずに1人で進む（スマホの1人用。仕様書 4-1）。
## 選んだ人数はシグナルで知らせるだけにして、何面からどう始めるかはタイトル画面が決める。

## 人数（とモード）が選ばれた（画面はもう閉じてある）。
signal players_selected(count: int)
## 人数の段で「もどる」か Esc を押して、選ばずに閉じた。
signal cancelled
## 「Wi-Fi で2人」が選ばれた（画面はもう閉じてある）。
signal wifi_selected

enum Step {
	COUNT,  ## 人数をえらぶ段。
	MODE,  ## モードをえらぶ段（2人以上のときだけ）。
}

const COUNT_HEADING: String = "人数をえらぶ"
const MODE_HEADING: String = "モードをえらぶ"
## 人数のボタンの文字。%d に人数が入る。
const COUNT_TEXT: String = "%d人"
## 人数のボタンのノード名。%d に人数が入る（例: 2人は Players2Button）。
const COUNT_BUTTON_NAME: String = "Players%dButton"
const WIFI_TEXT: String = "Wi-Fi で2人"
const WIFI_BUTTON_NAME: String = "WifiButton"
## 人数のボタンの大きさ（px）と文字の大きさ。難易度をえらぶ画面のボタンにそろえる。
const COUNT_BUTTON_SIZE: Vector2 = Vector2(240.0, 46.0)
const COUNT_BUTTON_FONT_SIZE: int = 22
## パッドの説明。%d に、つないであるパッドの台数が入る。
const PAD_INFO_FORMAT: String = "2P からはゲームパッドで動かします（つないであるパッド %d 台）"
## パッドが足りないときの注意。%d に、人数・いるパッドの台数・つないであるパッドの台数が入る。
const PAD_SHORT_FORMAT: String = "パッドが足りません（%d人で遊ぶには %d 台いります。つないであるパッド %d 台）\nあとからつないでも動かせます"
## タッチで遊んでいて、パッドが1台もないときの説明。
const TOUCH_SOLO_TEXT: String = "ゲームパッドをつなぐと、この1台で 2人〜4人 でも遊べます"
const PAD_INFO_COLOR: Color = Color(0.85, 0.85, 0.85)
const PAD_SHORT_COLOR: Color = Color(1.0, 0.65, 0.25)
## タッチで遊ぶときのボタンの大きさ・文字の大きさ・すきま（難易度をえらぶ画面にそろえる。仕様書 4-1）。
const TOUCH_SEPARATION: int = DifficultySelect.TOUCH_SEPARATION
## 人数の段は、パッドがあるとボタンが5つになるので、画面に入るようにすきまをつめる。
const TOUCH_COUNT_SEPARATION: int = 12

## Wi-Fi で遊べるか（確認用シーンで、ブラウザ版の画面を確かめるときだけ変える）。
static var wifi_available: bool = not OS.has_feature("web")

## えらべる、いちばん多い人数。作ったステージで遊ぶとき（MyStages）は、そのステージのスタート位置の数。
var max_players: int = GameStart.MAX_PLAYERS
## 「Wi-Fi で2人」を出すか（作ったステージは、Wi-Fi では遊べないので出さない）。
var offers_wifi: bool = true
var _step: Step = Step.COUNT
## 人数の段で選んだ人数。モードの段から「もどる」で戻ったときも、この人数のボタンを選んでおく。
var _count: int = GameStart.MIN_PLAYERS
## 人数 → そのボタン。
var _count_buttons: Dictionary[int, Button] = {}
var _wifi_button: Button = null
var _touch_kit: TouchMenuKit = null

@onready var _heading_label: Label = %HeadingLabel
@onready var _count_list: VBoxContainer = %CountList
@onready var _mode_list: VBoxContainer = %ModeList
@onready var _coop_button: Button = %CoopButton
@onready var _pad_label: Label = %PadLabel
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	for count: int in range(GameStart.MIN_PLAYERS, GameStart.MAX_PLAYERS + 1):
		var button: Button = Button.new()
		button.name = COUNT_BUTTON_NAME % count
		button.text = COUNT_TEXT % count
		button.custom_minimum_size = COUNT_BUTTON_SIZE
		button.add_theme_font_size_override("font_size", COUNT_BUTTON_FONT_SIZE)
		button.pressed.connect(_on_count_pressed.bind(count))
		_count_list.add_child(button)
		_count_buttons[count] = button
	_wifi_button = Button.new()
	_wifi_button.name = WIFI_BUTTON_NAME
	_wifi_button.text = WIFI_TEXT
	_wifi_button.custom_minimum_size = COUNT_BUTTON_SIZE
	_wifi_button.add_theme_font_size_override("font_size", COUNT_BUTTON_FONT_SIZE)
	_wifi_button.pressed.connect(_on_wifi_pressed)
	_wifi_button.visible = wifi_available
	_count_list.add_child(_wifi_button)
	_coop_button.pressed.connect(_finish)
	_back_button.pressed.connect(_back)
	# 画面を出している間にパッドを抜き差ししても、パッドの説明が今の台数になるようにする。
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_touch_kit = TouchMenuKit.new(self, _back, $Content)
	_touch_kit.look.hide_in_touch([_back_button, $Content/HintLabel] as Array[CanvasItem])
	var buttons: Array[Button] = []
	buttons.assign(_count_buttons.values())
	buttons.append_array([_wifi_button, _coop_button, %VersusButton as Button] as Array[Button])
	_touch_kit.look.enlarge(buttons, DifficultySelect.TOUCH_BUTTON_SIZE, DifficultySelect.TOUCH_FONT_SIZE)
	_touch_kit.look.spread(_count_list, TOUCH_COUNT_SEPARATION)
	_touch_kit.look.spread(_mode_list, TOUCH_SEPARATION)
	_touch_kit.touch_changed.connect(_on_touch_changed)
	add_child(_touch_kit)


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_ESCAPE:
		# 先に「使い終わった」にしておく。同じ Esc が、ほかの画面で使われないように。
		get_viewport().set_input_as_handled()
		_back()


## 画面を出す。人数の段から始め、count のボタンを選んだ状態にする（前に選んだ人数なら、Enter だけで同じ人数で
## 始められる）。at_mode が true で count が2人以上なら、モードの段から始める（難易度の画面から戻ったとき）。
func open(count: int, at_mode: bool = false) -> void:
	_count = clampi(count, GameStart.MIN_PLAYERS, max_players)
	if _touch_solo() and not _shows_wifi():
		# タッチでパッドも Wi-Fi もないときは、この画面を出さない。難易度の画面から「もどる」で戻ってきたとき（at_mode）は、
		# この画面も通りこして、タイトルまでもどす（もどった先に、選べない画面が出ないように）。
		_count = GameStart.MIN_PLAYERS
		hide()
		if at_mode:
			cancelled.emit()
		else:
			players_selected.emit(_count)
		return
	show()
	if at_mode and _count > GameStart.MIN_PLAYERS:
		_show_mode_step()
	else:
		_show_count_step()


func _show_count_step() -> void:
	_step = Step.COUNT
	_heading_label.text = COUNT_HEADING
	_mode_list.hide()
	_count_list.show()
	_update_count_buttons()
	_update_pad_label()
	_count_buttons[_count].grab_focus()
	# 段が変わったあとも少しの間は押せなくする（同じ場所のボタンを、すばやい2回押しで決めてしまわないように）。
	_touch_kit.lock()


func _show_mode_step() -> void:
	_step = Step.MODE
	_heading_label.text = MODE_HEADING
	_count_list.hide()
	_mode_list.show()
	# 対戦プレイはまだ押せない（focus_mode が NONE）ので、選択の輪には入れない。
	DifficultySelect._link_focus([_coop_button, _back_button] as Array[Control])
	_update_pad_label()
	_coop_button.grab_focus()
	_touch_kit.lock()


func _on_count_pressed(count: int) -> void:
	_count = count
	# 1人ならモード（協力／対戦）は関係ないので、すぐ決める。
	if count <= GameStart.MIN_PLAYERS:
		_finish()
	else:
		_show_mode_step()


func _on_wifi_pressed() -> void:
	hide()
	wifi_selected.emit()


func _finish() -> void:
	hide()
	players_selected.emit(_count)


## 「もどる」・Esc: モードの段なら人数の段へ、人数の段なら画面を閉じる。
func _back() -> void:
	if _step == Step.MODE:
		_show_count_step()
		return
	hide()
	cancelled.emit()


## パッドの説明を出す。人数の段では台数だけ、モードの段では、選んだ人数にパッドが足りないときに注意を出す。
## 1P はキーボード＋マウスなので、いるパッドは「人数 − 1」台。
func _update_pad_label() -> void:
	if _step == Step.COUNT and _touch_solo():
		_pad_label.text = TOUCH_SOLO_TEXT
		_pad_label.add_theme_color_override("font_color", PAD_INFO_COLOR)
		return
	var pads: int = Input.get_connected_joypads().size()
	var needed: int = _count - 1
	var short: bool = _step == Step.MODE and pads < needed
	_pad_label.text = PAD_SHORT_FORMAT % [_count, needed, pads] if short else PAD_INFO_FORMAT % pads
	_pad_label.add_theme_color_override("font_color", PAD_SHORT_COLOR if short else PAD_INFO_COLOR)


## タッチで遊んでいてパッドが1台もないときは、2人からのボタンを出さない（2P からはパッドで動かすため）。
func _update_count_buttons() -> void:
	_wifi_button.visible = _shows_wifi()
	var solo: bool = _touch_solo()
	for count: int in _count_buttons:
		_count_buttons[count].visible = count <= (GameStart.MIN_PLAYERS if solo else max_players)
	if solo:
		_count = GameStart.MIN_PLAYERS
	# 後ろのタイトル画面のボタンへ選択が移らないよう、選択をこの画面の中で回す（難易度の画面と同じつなぎ方）。
	var focus_order: Array[Control] = []
	for button: Button in _count_buttons.values() + [_wifi_button, _back_button]:
		if button.visible or button == _back_button:
			focus_order.append(button)
	DifficultySelect._link_focus(focus_order)


func _shows_wifi() -> bool:
	return wifi_available and offers_wifi


func _touch_solo() -> bool:
	return TouchTexts.prefers_touch() and Input.get_connected_joypads().is_empty()


## 画面を出したままマウスやキーに持ちかえたら、隠していた「2人」〜「4人」を出す。逆に、さわったときは隠さない
## （タッチ画面つきの PC で「2人」をさわったとたんに、ボタンが消えてしまわないように）。
func _on_touch_changed(touch: bool) -> void:
	if not touch:
		# モードの段で人数のボタンをつなぎ直すと、「もどる」から、隠れたボタンへ選択が行ってしまう。
		if _step == Step.COUNT:
			_update_count_buttons()
		_update_pad_label()


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	if visible:
		if _step == Step.COUNT:
			_update_count_buttons()
		_update_pad_label()
