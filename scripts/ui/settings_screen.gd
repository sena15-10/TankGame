class_name SettingsScreen
extends Control
## 設定画面（仕様書 F-17「音量を設定できる」）。BGM と効果音の音量を 0〜100%（10% きざみ）で変える。
## スライダーを動かすと、すぐに音量が変わる。保存は「もどる」か Esc で閉じるときに 1 回だけ行う
## （動かしている間に、何度もファイルへ書かないため）。
## タイトル画面と一時停止の画面の両方の上に重ねて出すので、閉じたことはシグナルで知らせるだけにする。

## 画面を閉じた（設定はもう保存してある）。
signal closed

const PERCENT_FORMAT: String = "%d%%"
## 効果音の大きさを確かめるために鳴らす音。
const PREVIEW_SOUND: AudioStream = Sfx.FIRE

var _settings: GameSettings = null
var _preview_player: AudioStreamPlayer = null

@onready var _bgm_slider: HSlider = %BgmSlider
@onready var _sfx_slider: HSlider = %SfxSlider
@onready var _bgm_value: Label = %BgmValue
@onready var _sfx_value: Label = %SfxValue
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	for slider: HSlider in [_bgm_slider, _sfx_slider]:
		slider.min_value = 0.0
		slider.max_value = float(GameSettings.MAX_VOLUME)
		slider.step = float(GameSettings.VOLUME_STEP)
	_bgm_slider.value_changed.connect(_on_bgm_slider_changed)
	_sfx_slider.value_changed.connect(_on_sfx_slider_changed)
	_back_button.pressed.connect(close)
	# 後ろの画面（タイトルや一時停止）のボタンへ選択が移らないよう、上下の移動をこの画面の中で回す。
	var focus_order: Array[Control] = [_bgm_slider, _sfx_slider, _back_button]
	_link_focus(focus_order)
	# 一時停止の上で開いても鳴るよう、この画面の子にする（この画面は一時停止の画面と同じく止まらない）。
	_preview_player = AudioStreamPlayer.new()
	_preview_player.stream = PREVIEW_SOUND
	_preview_player.bus = GameSettings.BUS_SFX
	add_child(_preview_player)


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
	show()
	_bgm_slider.grab_focus()


## 設定を保存して、画面を閉じる。
func close() -> void:
	if not visible:
		return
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


func _update_labels() -> void:
	_bgm_value.text = PERCENT_FORMAT % _settings.bgm_volume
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
