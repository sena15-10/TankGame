class_name SettingsTouch
extends Node
## タッチで遊ぶとき（スマホなど）の設定画面（SettingsScreen）の並べ方（仕様書 4-1）。設定画面の _ready で子に足す。
## タイトルの上でも、一時停止の画面の中でも同じに動く。共通の部品（TouchMenuKit）で、左上の大きな「もどる」・
## 左右の帯までの濃い幕・開いてすぐは押せない時間をつけ、そのうえで:
## ・「画面」（ウィンドウ・全画面）の行を隠す（スマホでは意味がないため）。キーの割り当ては TouchTexts が隠す
## ・BGM と効果音は、スライダーの左右に大きな「−」「＋」を足し、数を大きく出す（SettingsTouchVolume）
## ・見出し「設定」の行の右に、「影」と「光」のボタンを出す（SettingsTouchHeader。行を足すと画面に収まらないため）
## ・エイム線と「自分と味方の弾」は、2つ並べた選ぶボタンにする（SettingsTouchAim）
## ・指で変えたもの（「−」「＋」、つまみを離したとき、エイム線）は、その場で保存する（スマホでは「もどる」を押さずに
## 　アプリを閉じることがあるため。PC は、これまでどおり閉じるときに1回だけ保存する）
## PC の並べ方はシーンのまま。タッチ用の部品は、はじめてタッチになったときに作る。マウスやキーを使ったら、
## タッチ用の部品を隠し、変えた値をすべて元にもどす。

## 音量の表の列（名前・−・スライダー・＋・数）とすきま（となりの部品を押しにくいすきま）。
const COLUMNS: int = 5
const H_SEPARATION: int = 20
const V_SEPARATION: int = 22
## 見出し・音量・エイム線の間のすきま。
const CONTENT_SEPARATION: int = 24
## タッチのときに隠す PC の部品。名前と数はタッチ用のものを出す。元の「もどる」と説明は、左上の「もどる」があるので
## 出さない（DifficultySelect と同じ）。
const HIDDEN_PATHS: Array[String] = [
	"Content/Volumes/BgmName", "%BgmValue", "Content/Volumes/SfxName", "%SfxValue", "Content/DisplayRow",
	"Content/LightRow", "Content/AimGuideRow", "Content/AllyBulletsRow", "%BackButton", "Content/HintLabel", "Content/HeadingLabel",
]

var _screen: SettingsScreen = null
var _kit: TouchMenuKit = null
var _grid: GridContainer = null
## 音量の行（BGM・効果音の順）と、エイム線の行、「自分と味方の弾」の行。
var _volumes: Array[SettingsTouchVolume] = []
var _aim: SettingsTouchAim = null
var _ally: SettingsTouchAim = null
## 見出しと、影・光のボタンの行。
var _header: SettingsTouchHeader = null
## タッチのときだけ出す部品。
var _parts: Array[CanvasItem] = []
## 音量の表の元の値 [列の数, h_separation を上書きしていたか, その値, v_separation を上書きしていたか, その値]。
var _saved_grid: Array = []


func _init(screen: SettingsScreen) -> void:
	name = "SettingsTouch"
	_screen = screen


func _ready() -> void:
	var content: VBoxContainer = _screen.get_node("Content") as VBoxContainer
	_kit = TouchMenuKit.new(_screen, _screen.close, content)
	# 16:9 などで「もどる」がゲームの画面の中に入ると、下の「もどる」の字が BGM の行の名前に重なるので、字は出さない。
	_kit.caption_in_band_only = true
	var hidden: Array[CanvasItem] = []
	for path: String in HIDDEN_PATHS:
		hidden.append(_screen.get_node(path) as CanvasItem)
	_kit.look.hide_in_touch(hidden)
	_kit.look.spread(content, CONTENT_SEPARATION)
	_kit.touch_changed.connect(_on_touch_changed)
	_screen.add_child(_kit)
	_screen.visibility_changed.connect(_refresh)


## 音量の行（BGM・効果音の順。確認用シーンが調べる）。タッチになる前は空。
func volumes() -> Array[SettingsTouchVolume]:
	return _volumes


## エイム線の行（確認用シーンが調べる）。タッチになる前は null。
func aim() -> SettingsTouchAim:
	return _aim


## 「自分と味方の弾」の行（確認用シーンが調べる）。タッチになる前は null。
func ally() -> SettingsTouchAim:
	return _ally


## 見出しと、影・光のボタンの行（確認用シーンが調べる）。タッチになる前は null。
func header() -> SettingsTouchHeader:
	return _header


func _on_touch_changed(touch: bool) -> void:
	if touch:
		_make_controls()
		_apply()
	else:
		_restore()


func _apply() -> void:
	_saved_grid = [_grid.columns, _grid.has_theme_constant_override(&"h_separation"),
			_grid.get_theme_constant(&"h_separation"), _grid.has_theme_constant_override(&"v_separation"),
			_grid.get_theme_constant(&"v_separation")]
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override(&"h_separation", H_SEPARATION)
	_grid.add_theme_constant_override(&"v_separation", V_SEPARATION)
	for volume: SettingsTouchVolume in _volumes:
		volume.look.apply()
	for part: CanvasItem in _parts:
		part.show()
	_refresh()


func _restore() -> void:
	if _saved_grid.is_empty():
		return
	_grid.columns = _saved_grid[0]
	_restore_constant(&"h_separation", _saved_grid[1], _saved_grid[2])
	_restore_constant(&"v_separation", _saved_grid[3], _saved_grid[4])
	_saved_grid = []
	for volume: SettingsTouchVolume in _volumes:
		volume.look.restore()
	for part: CanvasItem in _parts:
		part.hide()


func _restore_constant(constant: StringName, had_override: bool, value: int) -> void:
	if had_override:
		_grid.add_theme_constant_override(constant, value)
	else:
		_grid.remove_theme_constant_override(constant)


## タッチ用の部品は、はじめてタッチになったときに1回だけ作る（PC で遊ぶ間は、画面の中身を何も足さないように）。
func _make_controls() -> void:
	if _aim != null:
		return
	_grid = _screen.get_node("Content/Volumes") as GridContainer
	_volumes.append(SettingsTouchVolume.new(_grid, _screen.get_node("%BgmSlider") as HSlider,
			_grid.get_node("BgmName") as Label, "Bgm", GameSettings.DEFAULT_BGM_VOLUME))
	_volumes.append(SettingsTouchVolume.new(_grid, _screen.get_node("%SfxSlider") as HSlider,
			_grid.get_node("SfxName") as Label, "Sfx", -1))
	for volume: SettingsTouchVolume in _volumes:
		volume.slider.value_changed.connect(_refresh.unbind(1))
		volume.changed.connect(_on_volume_changed)
		_parts.append_array(volume.parts)
	_aim = SettingsTouchAim.new(_screen)
	_aim.choice_pressed.connect(_on_aim_choice_pressed)
	_parts.append(_aim.block)
	_ally = SettingsTouchAim.for_ally_bullets(_screen)
	_ally.choice_pressed.connect(_on_ally_choice_pressed)
	_parts.append(_ally.block)
	_header = SettingsTouchHeader.new(_screen)
	_header.shadow_button.pressed.connect(_on_header_pressed.bind("%ShadowButton"))
	_header.light_button.pressed.connect(_on_header_pressed.bind("%LightButton"))
	_parts.append(_header.row)


## 数・「−」「＋」が押せるか・エイム線の印を、いまの設定に合わせる。
func _refresh() -> void:
	var settings: GameSettings = _screen.get_settings()
	if not _kit.is_touch() or settings == null or _aim == null:
		return
	for volume: SettingsTouchVolume in _volumes:
		volume.refresh()
	_kit.look.clear_marks()
	_aim.mark(_kit.look, settings.aim_guide)
	_ally.mark(_kit.look, settings.ally_bullets_hit)
	_header.refresh()


func _on_volume_changed() -> void:
	if _kit.is_touch():
		_save()


## いまでない方を押したら、PC のボタンを押したのと同じ道で入れかえる（すぐにゲームへ当たる）。
func _on_aim_choice_pressed(guide: bool) -> void:
	var settings: GameSettings = _screen.get_settings()
	if settings == null or settings.aim_guide == guide:
		return
	(_screen.get_node("%AimGuideButton") as Button).pressed.emit()
	_save()
	_refresh()


func _on_ally_choice_pressed(hits: bool) -> void:
	var settings: GameSettings = _screen.get_settings()
	if settings == null or settings.ally_bullets_hit == hits:
		return
	(_screen.get_node("%AllyBulletsButton") as Button).pressed.emit()
	_save()
	_refresh()


## 影と光のボタンは、PC のボタンを押したのと同じ道で次の値に進め、その場で保存する。
func _on_header_pressed(pc_button: String) -> void:
	if _screen.get_settings() == null:
		return
	(_screen.get_node(pc_button) as Button).pressed.emit()
	_save()
	_refresh()


func _save() -> void:
	var settings: GameSettings = _screen.get_settings()
	if settings != null:
		settings.write()


## タッチ用の字（はじめは隠しておく）。字は行の高さのまん中に出す。
static func make_label(node_name: String, text: String, font_size: int, width: float) -> Label:
	var label: Label = Label.new()
	label.name = node_name
	label.text = text
	label.custom_minimum_size = Vector2(width, 0.0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.hide()
	return label


## タッチ用のボタン（はじめは隠しておく）。
static func make_button(node_name: String, text: String, min_size: Vector2, font_size: int) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = min_size
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override(&"font_size", font_size)
	# キーやパッドでは選ばない（タッチのときだけの部品なので。キーを使えば PC の並べ方にもどる）。
	button.focus_mode = Control.FOCUS_NONE
	button.hide()
	return button
