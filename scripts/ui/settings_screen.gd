class_name SettingsScreen
extends Control
## 設定画面（仕様書 F-17「音量を設定できる」）。BGM と効果音の音量を 0〜100%（10% きざみ）で変える。
## キー配置も変えられる。操作のボタンを押すと「キーを押す…」と出て、次に押したキーかマウスのボタンが
## その操作に割り当たる（Esc でやめる）。ほかの操作と同じキーなら、2つを入れかえる（scripts/key_bindings.gd）。
## スライダーを動かすと、すぐに音量が変わる。保存は「もどる」か Esc で閉じるときに 1 回だけ行う
## （動かしている間に、何度もファイルへ書かないため）。
## ただしタッチのときは SettingsTouch が、指で変えるたびにその場で保存する
## （スマホでは「もどる」を押さずにアプリを閉じることがあるため。scripts/ui/settings_touch.gd）。
## タイトル画面と一時停止の画面の両方の上に重ねて出すので、閉じたことはシグナルで知らせるだけにする。

## 画面を閉じた（設定はもう保存してある）。
signal closed

const PERCENT_FORMAT: String = "%d%%"
## BGM がはじめの値（おすすめ）のときの表示。
const RECOMMENDED_FORMAT: String = "%d%%（おすすめ）"
## 効果音の大きさを確かめるために鳴らす音。
const PREVIEW_SOUND: AudioStream = Sfx.FIRE
## キーを待っている間、操作のボタンに出す文字。
const WAITING_TEXT: String = "キーを押す…"
## 操作の名前の欄と、キーのボタンの大きさ（px）、文字の大きさ。
const KEY_LABEL_WIDTH: float = 64.0
const KEY_BUTTON_SIZE: Vector2 = Vector2(150.0, 30.0)
const KEY_FONT_SIZE: int = 18
## 「どの操作のキーも待っていない」。
const NOT_WAITING: int = -1
## 全画面モード切り替えボタンに出す文字。
const FULLSCREEN_ON_TEXT: String = "全画面"
const FULLSCREEN_OFF_TEXT: String = "ウィンドウ"
## 影の切り替えボタンに出す文字。
const SHADOW_ON_TEXT: String = "あり"
const SHADOW_OFF_TEXT: String = "なし"
## 光の演出のボタンに出す文字と、押すたびに進む順番。
const LIGHT_TEXTS: Dictionary[VisualStyle.Light, String] = {
	VisualStyle.Light.NORMAL: "ふつう",
	VisualStyle.Light.STRONG: "強め",
	VisualStyle.Light.OFF: "なし",
}
## エイム線（スペシャルモードで、跳ね返りの先まで見せるか）の切り替えボタンに出す文字。
const AIM_GUIDE_ON_TEXT: String = "オン（跳ね返りの先まで）"
const AIM_GUIDE_OFF_TEXT: String = "オフ（カーソルまで）"

## 「自分と味方の弾」の切り替えボタンに出す文字。
const ALLY_BULLETS_ON_TEXT: String = "当たる"
const ALLY_BULLETS_OFF_TEXT: String = "当たらない（記録なし）"

var _settings: GameSettings = null
var _preview_player: AudioStreamPlayer = null
## 操作ごとのボタン（KeyBindings.SLOTS と同じ順番）と、いまキーを待っている操作の番号。
var _key_buttons: Array[Button] = []
var _waiting_slot: int = NOT_WAITING

@onready var _bgm_slider: HSlider = %BgmSlider
@onready var _sfx_slider: HSlider = %SfxSlider
@onready var _bgm_value: Label = %BgmValue
@onready var _sfx_value: Label = %SfxValue
@onready var _fullscreen_button: Button = %FullscreenButton
@onready var _shadow_button: Button = %ShadowButton
@onready var _light_button: Button = %LightButton
@onready var _aim_guide_button: Button = %AimGuideButton
@onready var _ally_bullets_button: Button = %AllyBulletsButton
@onready var _back_button: Button = %BackButton
@onready var _keys_grid: GridContainer = %Keys
@onready var _reset_keys_button: Button = %ResetKeysButton


func _ready() -> void:
	for slider: HSlider in [_bgm_slider, _sfx_slider]:
		slider.min_value = 0.0
		slider.max_value = float(GameSettings.MAX_VOLUME)
		slider.step = float(GameSettings.VOLUME_STEP)
	_bgm_slider.value_changed.connect(_on_bgm_slider_changed)
	_sfx_slider.value_changed.connect(_on_sfx_slider_changed)
	_fullscreen_button.pressed.connect(_on_fullscreen_button_pressed)
	_shadow_button.pressed.connect(_on_shadow_button_pressed)
	_light_button.pressed.connect(_on_light_button_pressed)
	_aim_guide_button.pressed.connect(_on_aim_guide_button_pressed)
	_ally_bullets_button.pressed.connect(_on_ally_bullets_button_pressed)
	_back_button.pressed.connect(close)
	_reset_keys_button.pressed.connect(_on_reset_keys_pressed)
	_make_key_buttons()
	# 後ろの画面（タイトルや一時停止）のボタンへ選択が移らないよう、上下の移動をこの画面の中で回す。
	var focus_order: Array[Control] = [_bgm_slider, _sfx_slider, _fullscreen_button, _shadow_button,
			_light_button, _aim_guide_button, _ally_bullets_button]
	focus_order.append_array(_key_buttons)
	focus_order.append_array([_reset_keys_button, _back_button])
	_link_focus(focus_order)
	# 一時停止の上で開いても鳴るよう、この画面の子にする（この画面は一時停止の画面と同じく止まらない）。
	_preview_player = AudioStreamPlayer.new()
	_preview_player.stream = PREVIEW_SOUND
	_preview_player.bus = GameSettings.BUS_SFX
	add_child(_preview_player)
	# タッチで遊ぶとき（スマホなど）の並べ方は、別のスクリプトにまかせる（このスクリプトを長くしないため）。
	add_child(SettingsTouch.new(self))


## キーを待っている間は、押されたキー・マウスのボタンを、ほかのどこよりも先に受け取る
## （ボタンや後ろの画面が、同じ入力で動かないように）。
func _input(event: InputEvent) -> void:
	if not visible or _waiting_slot == NOT_WAITING:
		return
	var is_key: bool = event is InputEventKey
	if not is_key and not event is InputEventMouseButton:
		return
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or event.is_echo():
		return
	var is_escape: bool = is_key and (event as InputEventKey).physical_keycode == KEY_ESCAPE
	var code: String = KeyBindings.event_to_code(event)
	if not is_escape and code.is_empty():
		# 割り当てられないボタン（ホイールの回転など）は、押されなかったことにして待ち続ける。
		return
	if not is_escape:
		_settings.keys.assign(_waiting_slot, code)
		_settings.keys.apply()
	_waiting_slot = NOT_WAITING
	UiSound.play(UiSound.Kind.BACK if is_escape else UiSound.Kind.DECIDE)
	_update_key_buttons()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_ESCAPE:
		# 先に「使い終わった」にしておく。後ろの一時停止の画面が、同じ Esc でゲームを動かさないように。
		get_viewport().set_input_as_handled()
		close()


## settings の音量をスライダーに出して、画面を出す。閉じるときに settings を保存する。
func open(settings: GameSettings) -> void:
	_settings = settings
	# 値を入れるだけなので、value_changed は出さない（開いただけで音を鳴らさないため）。
	_bgm_slider.set_value_no_signal(float(settings.bgm_volume))
	_sfx_slider.set_value_no_signal(float(settings.sfx_volume))
	_update_labels()
	_update_fullscreen_button()
	_update_shadow_button()
	_update_light_button()
	_update_aim_guide_button()
	_update_ally_bullets_button()
	_waiting_slot = NOT_WAITING
	_update_key_buttons()
	show()
	_bgm_slider.grab_focus()


## いま開いている設定（タッチの並べ方が、いまの値を出したり、その場で保存したりするのに使う）。開く前は null。
func get_settings() -> GameSettings:
	return _settings


## 設定を保存して、画面を閉じる。
func close() -> void:
	if not visible:
		return
	_waiting_slot = NOT_WAITING
	hide()
	if _settings != null:
		_settings.write()
	closed.emit()


func _on_bgm_slider_changed(value: float) -> void:
	if _settings == null:
		return
	_settings.bgm_volume = roundi(value)
	_settings.apply()
	_update_labels()


func _on_sfx_slider_changed(value: float) -> void:
	if _settings == null:
		return
	_settings.sfx_volume = roundi(value)
	_settings.apply()
	_update_labels()
	_preview_player.play()


func _on_fullscreen_button_pressed() -> void:
	if _settings == null:
		return
	_settings.fullscreen = not _settings.fullscreen
	_settings.apply()
	_update_fullscreen_button()


func _update_fullscreen_button() -> void:
	_fullscreen_button.text = FULLSCREEN_ON_TEXT if _settings.fullscreen else FULLSCREEN_OFF_TEXT


## 押すたびに、影のありとなしを入れかえる。遊んでいる途中でも変わる。
func _on_shadow_button_pressed() -> void:
	if _settings == null:
		return
	_settings.shadows = not _settings.shadows
	_settings.apply()
	_update_shadow_button()


func _update_shadow_button() -> void:
	_shadow_button.text = SHADOW_ON_TEXT if _settings.shadows else SHADOW_OFF_TEXT


## 押すたびに、光の演出を ふつう → 強め → なし の順に変える。遊んでいる途中でも変わる。
func _on_light_button_pressed() -> void:
	if _settings == null:
		return
	_settings.light = ((_settings.light + 1) % LIGHT_TEXTS.size()) as VisualStyle.Light
	_settings.apply()
	_update_light_button()


func _update_light_button() -> void:
	_light_button.text = LIGHT_TEXTS[_settings.light]


## 押すたびに、スペシャルモードのエイム線のオンとオフを入れかえる。遊んでいる途中でも、すぐに変わる。
func _on_aim_guide_button_pressed() -> void:
	if _settings == null:
		return
	_settings.aim_guide = not _settings.aim_guide
	_settings.apply()
	_update_aim_guide_button()


func _update_aim_guide_button() -> void:
	_aim_guide_button.text = AIM_GUIDE_ON_TEXT if _settings.aim_guide else AIM_GUIDE_OFF_TEXT


## 押すたびに、自分と味方の弾が自分たちに当たるかを入れかえる。遊んでいる途中でも、すぐに変わる。
func _on_ally_bullets_button_pressed() -> void:
	if _settings == null:
		return
	_settings.ally_bullets_hit = not _settings.ally_bullets_hit
	_settings.apply()
	_update_ally_bullets_button()


func _update_ally_bullets_button() -> void:
	_ally_bullets_button.text = ALLY_BULLETS_ON_TEXT if _settings.ally_bullets_hit else ALLY_BULLETS_OFF_TEXT


## 操作ごとに、名前とボタンを1組ずつ並べる（数が多いので、シーンではなくここで作る）。
func _make_key_buttons() -> void:
	for index: int in KeyBindings.SLOTS.size():
		var label: Label = Label.new()
		label.text = KeyBindings.SLOTS[index]["label"] as String
		label.custom_minimum_size = Vector2(KEY_LABEL_WIDTH, 0.0)
		label.add_theme_font_size_override(&"font_size", KEY_FONT_SIZE)
		_keys_grid.add_child(label)
		var button: Button = Button.new()
		button.name = "KeyButton%d" % index
		button.custom_minimum_size = KEY_BUTTON_SIZE
		button.add_theme_font_size_override(&"font_size", KEY_FONT_SIZE)
		button.pressed.connect(_on_key_button_pressed.bind(index))
		_keys_grid.add_child(button)
		_key_buttons.append(button)


func _on_key_button_pressed(slot: int) -> void:
	if _settings == null:
		return
	# 待ち始めるのは次のフレームから。ボタンを押した Enter やクリックを、新しいキーとして受け取らないため。
	_start_waiting.call_deferred(slot)


func _start_waiting(slot: int) -> void:
	_waiting_slot = slot
	_update_key_buttons()


func _on_reset_keys_pressed() -> void:
	if _settings == null:
		return
	_settings.keys.reset()
	_settings.keys.apply()
	_update_key_buttons()


func _update_key_buttons() -> void:
	for index: int in _key_buttons.size():
		_key_buttons[index].text = (WAITING_TEXT if index == _waiting_slot
				else KeyBindings.code_to_text(_settings.keys.codes[index]))


func _update_labels() -> void:
	_bgm_value.text = (RECOMMENDED_FORMAT if _settings.bgm_volume == GameSettings.DEFAULT_BGM_VOLUME
			else PERCENT_FORMAT) % _settings.bgm_volume
	_sfx_value.text = PERCENT_FORMAT % _settings.sfx_volume


## controls を上から順に、上下（と Tab）で次・前へ移るようにつなぐ。端まで行ったら反対の端へ戻る。
static func _link_focus(controls: Array[Control]) -> void:
	var count: int = controls.size()
	for i: int in count:
		var current: Control = controls[i]
		var next_path: NodePath = current.get_path_to(controls[(i + 1) % count])
		var previous_path: NodePath = current.get_path_to(controls[(i + count - 1) % count])
		current.focus_neighbor_bottom = next_path
		current.focus_neighbor_top = previous_path
		current.focus_next = next_path
		current.focus_previous = previous_path
